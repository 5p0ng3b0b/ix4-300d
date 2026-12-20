#!/bin/sh
# Rebuild a LenovoEMC ix4-300d firmware archive (and optional USB recovery zip)
# from the extracted tree under work/extracted/.
set -eu

# Resolve paths relative to this script so it works regardless of cwd.
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
FW_KEY="EMCNTGSOHO"              # AES-128-CBC passphrase used by stock firmware packages
WORK_DIR="$SCRIPT_DIR/work"
SRC_DIR="$WORK_DIR/extracted"
OUT_DIR="$SCRIPT_DIR/out"

# Optional build flags (all off by default).
BUILD_USB=0
NOREINSTALL=0
NOEXTRACTION=0

for arg in "$@"; do
    case "$arg" in
        --usb) BUILD_USB=1 ;;
        --noreinstall) NOREINSTALL=1 ;;
        --noextraction) NOEXTRACTION=1 ;;
        -h|--help)
            echo "Usage: $0 [--usb] [--noreinstall] [--noextraction]"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 1
            ;;
    esac
done

echo "==> Checking host dependencies..."
missing=""
for cmd in openssl tar bzip2 gzip md5sum awk du mksquashfs mkimage python3; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        missing="$missing $cmd"
    fi
done

# mkfs.ext2 often lives in /usr/sbin and may not be on a non-root user's PATH.
MKFS_EXT2_BIN=""
if command -v mkfs.ext2 >/dev/null 2>&1; then
    MKFS_EXT2_BIN="$(command -v mkfs.ext2)"
elif test -x /usr/sbin/mkfs.ext2; then
    MKFS_EXT2_BIN="/usr/sbin/mkfs.ext2"
else
    missing="$missing mkfs.ext2"
fi

if test "$BUILD_USB" -eq 1 && ! command -v zip >/dev/null 2>&1; then
    missing="$missing zip"
fi
if test -n "$missing"; then
    echo "Error: Missing required host tool(s):$missing" >&2
    echo "Install on Debian/Ubuntu: sudo apt update && sudo apt install -y openssl e2fsprogs squashfs-tools u-boot-tools bzip2 gzip tar coreutils gawk python3 zip" >&2
    exit 1
fi

if test ! -d "$SRC_DIR/firmware"; then
    echo "Error: $SRC_DIR/firmware not found. Run ./extract.sh first." >&2
    exit 1
fi

# Start from a fresh staging area so leftover artifacts from prior runs cannot leak in.
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR/staging"
cp -a "$SRC_DIR/firmware"/. "$OUT_DIR/staging/"
rm -f "$OUT_DIR/staging/initrd.ext2"

# Rebuild apps as ext2 rev 0 (minimum size floor matches stock partition expectations).
if test -d "$SRC_DIR/apps"; then
    echo "==> Building apps (ext2 rev 0)..."
    rm -f "$OUT_DIR/staging/apps"
    apps_kb="$(du -sk "$SRC_DIR/apps" | awk '{print $1}')"
    apps_blocks=$((apps_kb + 32768))
    if test "$apps_blocks" -lt 773051; then
        apps_blocks=773051
    fi
    "$MKFS_EXT2_BIN" -q -E revision=0,root_owner=0:0 -b 1024 -N 37240 -m 1 \
        -d "$SRC_DIR/apps" "$OUT_DIR/staging/apps" "$apps_blocks"
fi

# Rebuild oem as Squashfs 4.0 with gzip compression and root-owned metadata.
if test -d "$SRC_DIR/oem"; then
    echo "==> Building oem (Squashfs 4.0)..."
    rm -f "$OUT_DIR/staging/oem"
    mksquashfs "$SRC_DIR/oem" "$OUT_DIR/staging/oem" \
        -comp gzip -b 131072 -all-root -noappend -no-progress >/dev/null
fi

# Rebuild initrd: ext2 (128-byte inodes + fixed UUID for legacy U-Boot/LifeLine) -> bzip2 -> U-Boot uImage.
# Note: mkfs.ext2's 2038/deprecation warning on 128-byte inodes is expected here.
if test -d "$SRC_DIR/initrd"; then
    echo "==> Building initrd (ext2 + bzip2 + uImage)..."
    rm -f "$OUT_DIR/staging/initrd" "$OUT_DIR/initrd.ext2" "$OUT_DIR/initrd.ext2.bz2"
    initrd_kb="$(du -sk "$SRC_DIR/initrd" | awk '{print $1}')"
    initrd_blocks=$((initrd_kb + 2048))
    if test "$initrd_blocks" -lt 11716; then
        initrd_blocks=11716
    fi
    "$MKFS_EXT2_BIN" -q -E revision=1,root_owner=0:0 -b 1024 -I 128 -N 2944 -m 0 \
        -U a6bdb5af-3ea8-46a7-8dfd-a930de46a68a \
        -d "$SRC_DIR/initrd" "$OUT_DIR/initrd.ext2" "$initrd_blocks"
    bzip2 -9 -c "$OUT_DIR/initrd.ext2" > "$OUT_DIR/initrd.ext2.bz2"
    mkimage -A arm -O linux -T ramdisk -C bzip2 -a 0x0 -e 0x0 -n "" \
        -d "$OUT_DIR/initrd.ext2.bz2" "$OUT_DIR/staging/initrd" >/dev/null
    rm -f "$OUT_DIR/initrd.ext2" "$OUT_DIR/initrd.ext2.bz2"
fi

# Regenerate sidecar .md5 files and sync upgrade.xml hashes/sizes.
# Note: rebuilt container MD5s will differ from stock due to timestamps/headers; zImage stays raw.
echo "==> Updating MD5 checksums and upgrade.xml..."
for target in zImage initrd apps oem; do
    if test -f "$OUT_DIR/staging/$target"; then
        sum="$(md5sum "$OUT_DIR/staging/$target" | awk '{print $1}')"
        printf '%s\n' "$sum" > "$OUT_DIR/staging/$target.md5"
        echo "    $target: $sum"
    fi
done

if test -f "$OUT_DIR/staging/upgrade.xml"; then
    python3 - "$OUT_DIR/staging" << 'PY'
import hashlib, os, re, sys

staging = sys.argv.pop(1)
xml_path = os.path.join(staging, "upgrade.xml")
with open(xml_path, "r", encoding="utf-8") as f:
    xml = f.read()

for name in ("zImage", "initrd", "apps", "oem"):
    p = os.path.join(staging, name)
    if os.path.isfile(p):
        with open(p, "rb") as fp:
            md5 = hashlib.md5(fp.read()).hexdigest()
        size = str(os.path.getsize(p))
        pattern = r'(<Image\s+MD5=")[^"]*("\s+Name="' + name + r'"\s+Size=")[^"]*(")'
        xml = re.sub(pattern, r'\g<1>' + md5 + r'\g<2>' + size + r'\g<3>', xml)

with open(xml_path, "w", encoding="utf-8") as f:
    f.write(xml)
PY
fi

# Derive output filename and firmware code from upgrade.xml when available.
FW_NAME="h4c-4.1.414.34909-custom.tgz"
FW_CODE="h4c"
if test -f "$OUT_DIR/staging/upgrade.xml"; then
    orig_name="$(grep -o 'Name="[^"]*\.tgz"' "$OUT_DIR/staging/upgrade.xml" | head -n 1 | awk -F '"' '{print $2}')"
    if test -n "$orig_name"; then
        FW_NAME="${orig_name%.tgz}-custom.tgz"
        FW_CODE="$(echo "$orig_name" | awk -F '-' '{print $1}')"
    fi
fi

# Pack with "*" (not ".") so tar entries use bare names with no "./" directory record.
echo "==> Packing and encrypting $OUT_DIR/$FW_NAME..."
(
    cd "$OUT_DIR/staging"
    tar -czf - * | openssl enc -e -md md5 -aes-128-cbc -k "$FW_KEY" -out "$OUT_DIR/$FW_NAME" 2>/dev/null
)

# Optional FAT32 USB recovery bundle (uncompressed zip for legacy imager compatibility).
if test "$BUILD_USB" -eq 1; then
    echo "==> Building FAT32 USB recovery zip..."
    USB_DIR="$OUT_DIR/usb"
    mkdir -p "$USB_DIR/images" "$USB_DIR/emctools/${FW_CODE}_images"
    cp "$OUT_DIR/staging/initrd" "$USB_DIR/images/"
    cp "$OUT_DIR/staging/zImage" "$USB_DIR/images/"

    if test -f "$SRC_DIR/apps/usr/local/cfg/config.gz"; then
        gzip -dc "$SRC_DIR/apps/usr/local/cfg/config.gz" > "$USB_DIR/images/config"
        md5sum "$USB_DIR/images/config" | awk '{print $1}' > "$USB_DIR/images/config.md5"
    fi

    test "$NOREINSTALL" -eq 1 && touch "$USB_DIR/emctools/${FW_CODE}_images/noreinstall"
    test "$NOEXTRACTION" -eq 1 && touch "$USB_DIR/emctools/${FW_CODE}_images/noextraction"

    IMAGER_TGZ="${FW_NAME%-custom.tgz}_imager.tgz"
    (
        cd "$OUT_DIR/staging"
        tar -czf "$USB_DIR/emctools/${FW_CODE}_images/$IMAGER_TGZ" *
    )
    USB_ZIP="${FW_NAME%-custom.tgz}-usb-recovery.zip"
    (
        cd "$USB_DIR"
        zip -r -0 "$OUT_DIR/$USB_ZIP" . >/dev/null
    )
    rm -rf "$USB_DIR"
    echo "    USB recovery zip: $OUT_DIR/$USB_ZIP"
fi

rm -rf "$OUT_DIR/staging"
echo "==> Repack complete: $OUT_DIR/$FW_NAME"