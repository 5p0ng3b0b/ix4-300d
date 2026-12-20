#!/bin/sh
# Decrypt and unpack a stock LenovoEMC LifeLine firmware archive (.tgz)
# into userspace directories without requiring root or loop mounts.
set -e

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
# Standard LenovoEMC/Iomega LifeLine AES-128-CBC firmware passphrase
FW_KEY="EMCNTGSOHO"
OUT_DIR="$SCRIPT_DIR/extracted"

# Verify that all required userspace extraction utilities are installed
echo "==> Checking host dependencies..."
missing=""
for cmd in openssl tar dd bzip2 md5sum awk unsquashfs; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        missing="$missing $cmd"
    fi
done
if ! command -v debugfs >/dev/null 2>&1 && test ! -x /usr/sbin/debugfs; then
    missing="$missing debugfs"
fi
if test -n "$missing"; then
    echo "Error: Missing required host tool(s):$missing" >&2
    echo "Install on Debian/Ubuntu: sudo apt update && sudo apt install -y openssl e2fsprogs squashfs-tools bzip2 tar coreutils gawk" >&2
    exit 1
fi

# Use explicit archive path argument if given; otherwise auto-detect first *.tgz in stock/
if test -n "${1:-}"; then
    FW_ENC="$1"
else
    FW_ENC=""
    for f in "$SCRIPT_DIR"/*.tgz; do
        if test -f "$f"; then
            FW_ENC="$f"
            break
        fi
    done
fi

if test -z "$FW_ENC" || test ! -f "$FW_ENC"; then
    echo "Error: No encrypted .tgz firmware found in $SCRIPT_DIR" >&2
    exit 1
fi

echo "==> Firmware archive: $(basename "$FW_ENC")"
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR/firmware"

# Decrypt AES-128-CBC (-md md5) stream and unpack outer tarball into extracted/firmware/
echo "==> Decrypting and unpacking outer archive..."
openssl enc -d -md md5 -aes-128-cbc -in "$FW_ENC" -k "$FW_KEY" 2>/dev/null \
    | tar -xzf - -C "$OUT_DIR/firmware"

# Validate each payload image (apps, initrd, oem, zImage) against its .md5 file
echo "==> Verifying inner MD5 checksums..."
for md5file in "$OUT_DIR/firmware"/*.md5; do
    test -f "$md5file" || continue
    target="${md5file%.md5}"
    if test -f "$target"; then
        expected="$(tr -d ' \r\n' < "$md5file")"
        actual="$(md5sum "$target" | awk '{print $1}')"
        if test "$expected" != "$actual"; then
            echo "Checksum mismatch for $(basename "$target"): expected $expected, got $actual" >&2
            exit 1
        fi
        echo "    OK: $(basename "$target") ($actual)"
    fi
done

# Unpack main OS root/application image (ext2 rev 0) in userspace via debugfs
if test -f "$OUT_DIR/firmware/apps"; then
    echo "==> Extracting apps (ext2) via debugfs..."
    mkdir -p "$OUT_DIR/apps"
    /usr/sbin/debugfs -R "rdump / $OUT_DIR/apps" "$OUT_DIR/firmware/apps" >/dev/null 2>&1
    if test -f "$OUT_DIR/apps/usr/local/cfg/Firmware.xml"; then
        model="$(grep 'Model=' "$OUT_DIR/apps/usr/local/cfg/Firmware.xml" | awk -F '"' '{print $4}')"
        version="$(grep 'Version=' "$OUT_DIR/apps/usr/local/cfg/Firmware.xml" | awk -F '"' '{print $4}')"
        echo "    Detected firmware: ${model:-unknown} ${version:-}"
    fi
fi

# Unpack OEM branding and UI asset image (Squashfs 4.0) via unsquashfs
if test -f "$OUT_DIR/firmware/oem"; then
    echo "==> Extracting oem (Squashfs) via unsquashfs..."
    unsquashfs -no-progress -d "$OUT_DIR/oem" "$OUT_DIR/firmware/oem" >/dev/null
fi

# Strip 64-byte U-Boot legacy uImage header, decompress bzip2 payload, and unpack ext2 ramdisk
if test -f "$OUT_DIR/firmware/initrd"; then
    echo "==> Extracting initrd (U-Boot bzip2 ext2)..."
    mkdir -p "$OUT_DIR/initrd"
    dd if="$OUT_DIR/firmware/initrd" bs=64 skip=1 2>/dev/null \
        | bzip2 -dc > "$OUT_DIR/firmware/initrd.ext2"
    /usr/sbin/debugfs -R "rdump / $OUT_DIR/initrd" "$OUT_DIR/firmware/initrd.ext2" >/dev/null 2>&1
fi

echo "==> Extraction complete: $OUT_DIR"
