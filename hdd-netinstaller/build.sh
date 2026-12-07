#!/usr/bin/env bash
# Create a netboot installer for booting from a TFTP server
set -euo pipefail

BASE="$(cd "$(dirname "$0")" && pwd)"
OUT="$BASE/out"
FILES="$BASE/files"
DIST="trixie"
DTB="armada-xp-lenovo-ix4-300d.dtb"
OPTS="-q --show-progress --progress=bar:force"
DEB_MIRROR="https://deb.debian.org/debian"
URL="$DEB_MIRROR/dists/$DIST/main/installer-armhf/current/images"
NAND_DIR="$(cd "$BASE/../nand-installer" NAND_DIR="$(cd "$BASE/../nand-installer" NAND_DIR="$(cd ../nand-installer && pwd)"NAND_DIR="$(cd ../nand-installer && pwd)" pwd)"NAND_DIR="$(cd ../nand-installer && pwd)" pwd)"

# Download kernel files from Debian to out folder
rm -rf "$OUT"; mkdir -p "$OUT"; cd "$OUT"
echo "Downloading kernel files..."
wget $OPTS "$URL/netboot/vmlinuz" 2>&1
wget $OPTS "$URL/device-tree/$DTB" 2>&1
wget $OPTS "$URL/netboot/initrd.gz" 2>&1

# Patch Device Tree with ix4-300d-dtb.patch (HDD amber LED, LCD/SPI3 pinmux, MTD layout)
echo "Patching $DTB..."
dtc -q -I dtb -O dts "$DTB" -o "${DTB%.dtb}.dts"
patch -s -p0 < "$NAND_DIR/source/ix4-300d-dtb.patch"
dtc -q -I dts -O dtb "${DTB%.dtb}.dts" -o "$DTB"
rm -f "${DTB%.dtb}.dts"

# Extract initrd, bundle hwmon-modules (adt7475) + preseed + ix4 hardware sources, and repackage initrd-new.gz
echo "Extracting rootfs..."
mkdir -p initrd-rootfs
fakeroot sh -c '
  cd initrd-rootfs
  zcat ../initrd.gz | cpio -i -d --no-absolute-filenames
  KVER=$(basename lib/modules/*)
  echo "Bundling adt7475.ko ($KVER) for early thermal fan control..."
  KIMG_DEB=$(wget -qO- "$2/dists/$3/main/binary-armhf/Packages.xz" | xz -dc | grep -A 25 "^Package: linux-image-$KVER$" | grep "^Filename:" | head -n1 | cut -d" " -f2)
  test -n "$KIMG_DEB"
  wget -qO ../kimg.deb "$2/$KIMG_DEB"
  dpkg-deb --fsys-tarfile ../kimg.deb | tar -xf - --wildcards "*adt7475.ko*" "*hwmon-vid.ko*"
  rm -f ../kimg.deb
  depmod -b . "$KVER" 2>/dev/null || true

  mkdir -p lib/debian-installer-startup.d
  cat << "EOFAN" > lib/debian-installer-startup.d/S99fan
#!/bin/sh
modprobe adt7475 2>/dev/null || true
for h in /sys/class/hwmon/hwmon*; do
    test "$(cat "$h/name" 2>/dev/null)" = "adt7473" && echo 2 > "$h/pwm1_enable" || true
done
exit 0
EOFAN
  chmod +x lib/debian-installer-startup.d/S99fan
  echo "Injecting preseed files and ix4 hardware sources..."
  cp ../../files/preseed.cfg ../../files/configure.sh ../../files/go_chroot ./
  mkdir -p bin && cp ../../files/go_chroot bin/go_chroot
  mkdir -p ix4-hw/source ix4-hw/scripts
  cp -r "$1/source/"* ix4-hw/source/
  cp "$1/scripts/build_ix4-"*.sh ix4-hw/scripts/
  find . | cpio -o -H newc | gzip -9 > ../initrd-new.gz
' sh "$NAND_DIR" "$DEB_MIRROR" "$DIST"

# Create multi-image netboot installer uImage with patched DTB appended
echo "Creating netboot installer..."
cat vmlinuz "$DTB" > vmlinuz+dtb
mkimage -q -A arm -O linux -T multi -C none -a 0x04000000 -e 0x04000000 \
  -n "Debian $DIST armhf installer" -d vmlinuz+dtb:initrd-new.gz "uImage_di_ix4_300d_$DIST" 2>/dev/null

echo "[OK] Created out/uImage_di_ix4_300d_$DIST (with patched $DTB)"
echo "Copy out/uImage_di_ix4_300d_$DIST to your TFTP server and run in U-Boot:"
echo "  tftpboot 0x02000000 uImage_di_ix4_300d_$DIST && ix4_patch_fdt 0x02000000 && bootm 0x02000000"
