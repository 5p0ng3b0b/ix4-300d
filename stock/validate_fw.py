#!/usr/bin/env python3
"""Validate a LenovoEMC LifeLine encrypted firmware archive (.tgz)."""

import argparse
import hashlib
import io
import subprocess
import sys
import tarfile
import xml.etree.ElementTree as ET

# Known stock root-level scripts/helpers present in h4c-4.1.414.34909.tgz.
# Keep these in INFO so baseline rebuilds don't look broken; anything outside
# this set + core images/manifests still triggers WARN.
STOCK_ROOT_ENTRIES = {
    "S50sshd",
    "afpd_start.py",
    "avahi-autoipd.action",
    "avahi_upgd.sh",
    "bfdlv_remount.sh",
    "change-probetime.py",
    "change-probetime.sh",
    "create-preupgrade-config.sh",
    "deleteMediaOldDB.py",
    "increase_initrd_size.sh",
    "inittab",
    "iscsi_rename.py",
    "krbupdate.py",
    "lease_audit",
    "noproxy_localhost.py",
    "reconfig_af.py",
    "reconfigure_af.py",
    "reconfigure_fb.py",
    "remove-oldcores.sh",
    "remove-oldudev.sh",
    "rm_securemind_icon.py",
    "sdk_atmos.py",
    "sdk_securemind.py",
    "update_sshd_config.sh",
    "updateacl",
    "upgd_data_collect_pol.py",
    "upgd_dhclient.sh",
    "zzz_avahi-autoipd",
}

def decrypt_tar_bytes(archive_path: str, passphrase: str) -> bytes:
    proc = subprocess.run(
        [
            "openssl",
            "enc",
            "-d",
            "-md",
            "md5",
            "-aes-128-cbc",
            "-in",
            archive_path,
            "-k",
            passphrase,
        ],
        capture_output=True,
        check=False,
    )
    if proc.returncode != 0:
        raise RuntimeError(f"openssl decrypt failed: {proc.stderr.decode(errors='replace').strip()}")
    return proc.stdout


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate repacked LifeLine firmware archive.")
    parser.add_argument("archive", help="Path to encrypted .tgz archive")
    parser.add_argument("--key", default="EMCNTGSOHO", help="AES-128-CBC passphrase")
    parser.add_argument(
        "--stock-root-list",
        help="Optional newline-delimited file of additional allowlisted stock root entries",
    )
    args = parser.parse_args()

    stock_root = set(STOCK_ROOT_ENTRIES)
    if args.stock_root_list:
        with open(args.stock_root_list, "r", encoding="utf-8") as fh:
            stock_root.update(line.strip() for line in fh if line.strip() and not line.lstrip().startswith("#"))

    raw = decrypt_tar_bytes(args.archive, args.key)

    members: dict[str, bytes] = {}
    with tarfile.open(fileobj=io.BytesIO(raw), mode="r:gz") as tf:
        for member in tf.getmembers():
            if member.isfile():
                name = member.name.lstrip("./")
                extracted = tf.extractfile(member)
                if extracted is not None:
                    members[name] = extracted.read()

    failures = 0

    def check(ok: bool, msg: str) -> None:
        nonlocal failures
        status = "PASS" if ok else "FAIL"
        print(f"{status}: {msg}")
        if not ok:
            failures += 1

    # 1. Core entries present
    for req in ("zImage", "initrd", "apps", "oem", "upgrade.xml"):
        check(req in members and len(members[req]) > 0, f"entry {req} present and non-empty")

    # 2. .md5 sidecars match payload bytes
    for name, md5_bytes in sorted(members.items()):
        if not name.endswith(".md5"):
            continue
        target = name[:-4]
        if target not in members:
            check(False, f"{name} references missing {target}")
            continue
        expected = md5_bytes.decode("utf-8", errors="replace").strip().split()[0].lower()
        actual = hashlib.md5(members[target]).hexdigest()
        check(expected == actual, f"{name} matches {target} ({actual})")

    # 3. upgrade.xml MD5 and Size match payload bytes
    if "upgrade.xml" in members:
        try:
            root = ET.fromstring(members["upgrade.xml"])
            images = list(root.iter("Image"))
            check(len(images) > 0, "upgrade.xml contains <Image> entries")
            for img in images:
                name = img.attrib.get("Name", "")
                exp_md5 = (img.attrib.get("MD5") or "").strip().lower()
                exp_size = (img.attrib.get("Size") or "").strip()
                if name not in members:
                    check(False, f"upgrade.xml image {name} missing from archive")
                    continue
                data = members[name]
                actual_md5 = hashlib.md5(data).hexdigest()
                actual_size = str(len(data))
                check(actual_md5 == exp_md5, f"upgrade.xml {name} md5={actual_md5} (expected {exp_md5})")
                if exp_size:
                    check(actual_size == exp_size, f"upgrade.xml {name} size={actual_size} (expected {exp_size})")
        except ET.ParseError as exc:
            check(False, f"upgrade.xml parse error: {exc}")

    # 4. Container magic headers (matches repack.sh output formats)
    if "initrd" in members:
        check(members["initrd"][:4] == b"\x27\x05\x19\x56", "initrd U-Boot legacy header")
    if "oem" in members:
        check(members["oem"][:4] == b"hsqs", "oem Squashfs 4.0 magic")
    if "apps" in members and len(members["apps"]) >= 1082:
        check(members["apps"][1080:1082] == b"\x53\xef", "apps ext2 superblock magic")

    # 5. Separate known stock root scripts (INFO) from unexpected files (WARN)
    allowed_prefixes = ("zImage", "initrd", "apps", "oem", "upgrade.xml")
    extras = sorted(k for k in members if not k.startswith(allowed_prefixes))
    known_extras = [k for k in extras if k in stock_root]
    unexpected_extras = [k for k in extras if k not in stock_root]

    if known_extras:
        print(f"INFO: {len(known_extras)} known stock root entries present")
    if unexpected_extras:
        preview = ", ".join(unexpected_extras[:10])
        suffix = " ..." if len(unexpected_extras) > 10 else ""
        print(f"WARN: {len(unexpected_extras)} extra root entries: {preview}{suffix}")

    if failures:
        print(f"RESULT: FAIL ({failures} failure(s))")
        return 1

    print("RESULT: PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())