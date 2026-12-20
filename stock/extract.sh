#!/bin/sh
# Decrypt and unpack a stock LenovoEMC LifeLine firmware archive (.tgz)
# into userspace directories without requiring root or loop mounts.
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
# Standard LenovoEMC/Iomega LifeLine AES-128-CBC firmware passphrase
FW_KEY="EMCNTGSOHO"
WORK_DIR="$SCRIPT_DIR/work"
OUT_DIR="$WORK_DIR/extracted"
DEFAULT_FW_URL="https://github.com/5p0ng3b0b/ix4-300d/releases/download/stock-4.1.414.34909/h4c-4.1.414.34909.tgz"

mkdir -p "$WORK_DIR"

# Verify that all required userspace extraction utilities are installed
echo "==> Checking host dependencies..."
missing=""
for cmd in openssl tar dd bzip2 md5sum awk unsquashfs; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        missing="$missing $cmd"
    fi
done

DEBUGFS_BIN=""
if command -v debugfs >/dev/null 2>&1; then
    DEBUGFS_BIN="$(command -v debugfs)"
elif test -x /usr/sbin/debugfs; then
    DEBUGFS_BIN="/usr/sbin/debugfs"
else
    missing="$missing debugfs"
fi

if test -n "$missing"; then
    echo "Error: Missing required host tool(s):$missing" >&2
    echo "Install on Debian/Ubuntu: sudo apt update && sudo apt install -y openssl e2fsprogs squashfs-tools bzip2 tar coreutils gawk" >&2
    exit 1
fi

# Use explicit archive path argument if given; otherwise auto-detect first *.tgz in stock/work/
if test -n "${1:-}"; then
    FW_ENC="$1"
else
    FW_ENC=""
    for f in "$WORK_DIR"/*.tgz; do
        if test -f "$f"; then
            FW_ENC="$f"
            break
        fi
    done
fi

# Auto-download stock firmware into work/ if no local archive was found
if test -z "$FW_ENC" || test ! -f "$FW_ENC"; then
    DL_URL="${FW_URL:-$DEFAULT_FW_URL}"
    FW_ENC="$WORK_DIR/$(basename "${DL_URL%%\?*}")"
    tmp_dl="$FW_ENC.part"
    echo "==> No local firmware found in $WORK_DIR; downloading $(basename "$FW_ENC")..."
    if command -v curl >/dev/null 2>&1; then
        curl -fL --retry 3 -o "$tmp_dl" "$DL_URL"
    elif command -v wget >/dev/null 2>&1; then
        wget -O "$tmp_dl" "$DL_URL"
    else
        echo "Error: Neither curl nor wget is installed to download firmware." >&2
        echo "Download $DL_URL manually and place it in $WORK_DIR/" >&2
        exit 1
    fi
    if ! test -s "$tmp_dl"; then
        rm -f "$tmp_dl"
        echo "Error: Downloaded firmware archive is empty." >&2
        exit 1
    fi
    mv -f "$tmp_dl" "$FW_ENC"
fi

echo "==> Firmware archive: $(basename "$FW_ENC")"
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR/firmware"

# Decrypt AES-128-CBC (-md md5) stream and unpack outer tarball into stock/work/extracted/firmware/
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
    "$DEBUGFS_BIN" -R "rdump / $OUT_DIR/apps" "$OUT_DIR/firmware/apps" >/dev/null 2>&1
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
    "$DEBUGFS_BIN" -R "rdump / $OUT_DIR/initrd" "$OUT_DIR/firmware/initrd.ext2" >/dev/null 2>&1
fi

echo "==> Extraction complete: $OUT_DIR"