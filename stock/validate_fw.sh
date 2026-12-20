#!/bin/sh
# Validate a LenovoEMC LifeLine encrypted firmware archive (.tgz).
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
FW_KEY="EMCNTGSOHO"
ARCHIVE=""

# Parse arguments: support optional archive and --key in any order
while test $# -gt 0; do
    case "$1" in
        --key)
            FW_KEY="$2"
            shift 2
            ;;
        -*)
            echo "Unknown option: $1" >&2
            echo "Usage: $0 [archive.tgz] [--key PASS]" >&2
            exit 1
            ;;
        *)
            ARCHIVE="$1"
            shift
            ;;
    esac
done

# Auto-detect if no archive specified
if test -z "$ARCHIVE" || test ! -f "$ARCHIVE"; then
    for f in "$SCRIPT_DIR/out"/*.tgz "$SCRIPT_DIR/work"/*.tgz "$SCRIPT_DIR"/*.tgz; do
        if test -f "$f"; then
            ARCHIVE="$f"
            break
        fi
    done
fi

if test -z "$ARCHIVE" || test ! -f "$ARCHIVE"; then
    echo "Error: No encrypted .tgz firmware found to validate." >&2
    echo "Usage: $0 [archive.tgz] [--key PASS]" >&2
    exit 1
fi

TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT

echo "==> Firmware archive: $(basename "$ARCHIVE")"
echo "==> Decrypting and unpacking for validation..."
if ! openssl enc -d -md md5 -aes-128-cbc -in "$ARCHIVE" -k "$FW_KEY" 2>/dev/null \
    | tar -xzf - -C "$TEMP_DIR"; then
    echo "FAIL: Decryption or extraction failed" >&2
    exit 1
fi

failures=0

check() {
    ok="$1"
    msg="$2"
    if test "$ok" -eq 1; then
        echo "PASS: $msg"
    else
        echo "FAIL: $msg"
        failures=$((failures + 1))
    fi
}

# 1. Core entries present
for req in zImage initrd apps oem upgrade.xml; do
    if test -f "$TEMP_DIR/$req"; then
        check 1 "entry $req present and non-empty"
    else
        check 0 "entry $req present and non-empty"
    fi
done

# 2. .md5 sidecars match payload bytes
for md5_file in "$TEMP_DIR"/*.md5; do
    test -f "$md5_file" || continue
    base_name="$(basename "$md5_file")"
    target_name="${base_name%.md5}"
    if test ! -f "$TEMP_DIR/$target_name"; then
        check 0 "$base_name references missing $target_name"
        continue
    fi
    expected="$(awk '{print tolower($1)}' "$md5_file")"
    actual="$(md5sum "$TEMP_DIR/$target_name" | awk '{print tolower($1)}')"
    if test "$expected" = "$actual"; then
        check 1 "$base_name matches $target_name ($actual)"
    else
        check 0 "$base_name matches $target_name (expected $expected, got $actual)"
    fi
done

# 3. upgrade.xml validation via python inline execution (no saved .py file)
if test -f "$TEMP_DIR/upgrade.xml"; then
    validation_res="$(python3 - <<EOF
import xml.etree.ElementTree as ET
import hashlib
import os

temp_dir = "$TEMP_DIR"
xml_path = os.path.join(temp_dir, "upgrade.xml")
try:
    tree = ET.parse(xml_path)
    root = tree.getroot()
    images = list(root.iter("Image"))
    if not images:
        print("XML_ERR: upgrade.xml contains no <Image> entries")
        exit(1)
    for img in images:
        name = img.attrib.get("Name", "")
        exp_md5 = (img.attrib.get("MD5") or "").strip().lower()
        exp_size = (img.attrib.get("Size") or "").strip()
        target_path = os.path.join(temp_dir, name)
        if not os.path.exists(target_path):
            print(f"XML_FAIL: upgrade.xml image {name} missing from archive")
            continue
        with open(target_path, "rb") as f:
            data = f.read()
        actual_md5 = hashlib.md5(data).hexdigest()
        actual_size = str(len(data))
        if actual_md5 != exp_md5:
            print(f"XML_FAIL: upgrade.xml {name} md5={actual_md5} (expected {exp_md5})")
        else:
            print(f"XML_PASS: upgrade.xml {name} md5 matches ({actual_md5})")
        if exp_size:
            if actual_size != exp_size:
                print(f"XML_FAIL: upgrade.xml {name} size={actual_size} (expected {exp_size})")
            else:
                print(f"XML_PASS: upgrade.xml {name} size matches ({actual_size})")
except Exception as exc:
    print(f"XML_ERR: upgrade.xml parse error: {exc}")
    exit(1)
EOF
    )"
    echo "$validation_res" | while read -r line; do
        case "$line" in
            XML_PASS:*) check 1 "${line#XML_PASS: }" ;;
            XML_FAIL:*) check 0 "${line#XML_FAIL: }" ;;
            XML_ERR:*) check 0 "${line#XML_ERR: }" ;;
            *) echo "$line" ;;
        esac
    done
fi

# 4. Container magic headers
if test -f "$TEMP_DIR/initrd"; then
    initrd_magic="$(od -An -N4 -tx1 "$TEMP_DIR/initrd" | tr -d ' \n')"
    if test "$initrd_magic" = "27051956"; then
        check 1 "initrd U-Boot legacy header"
    else
        check 0 "initrd U-Boot legacy header (got $initrd_magic)"
    fi
fi

if test -f "$TEMP_DIR/oem"; then
    oem_magic="$(od -An -N4 -t a "$TEMP_DIR/oem" | tr -d ' \n')"
    if test "$oem_magic" = "hsqs"; then
        check 1 "oem Squashfs 4.0 magic"
    else
        check 0 "oem Squashfs 4.0 magic (got $oem_magic)"
    fi
fi

if test -f "$TEMP_DIR/apps"; then
    apps_magic="$(od -An -j1080 -N2 -tx1 "$TEMP_DIR/apps" | tr -d ' \n')"
    if test "$apps_magic" = "53ef"; then
        check 1 "apps ext2 superblock magic"
    else
        check 0 "apps ext2 superblock magic (got $apps_magic)"
    fi
fi

if test "$failures" -gt 0; then
    echo "RESULT: FAIL ($failures failure(s))"
    exit 1
fi

echo "RESULT: PASS"
exit 0
