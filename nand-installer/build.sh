#!/usr/bin/env bash
set -euo pipefail

BASE="$(cd "$(dirname "$0")" && pwd)"
SRC="$BASE/src"
WORK="$BASE/work"
OUT="$BASE/out"

echo "[0/5] Checking host build dependencies ..."
for cmd in mmdebstrap qemu-arm-static mkimage mksquashfs mkfs.ubifs ubinize arm-linux-gnueabihf-gcc curl dtc fdtget fdtput dpkg-deb python3; do
  command -v "$cmd" >/dev/null || { echo "Missing required tool: $cmd"; exit 1; }
done

echo "[1/5] Cleaning src/, work/, and out/ ..."
sudo rm -rf "$SRC" "$WORK" "$OUT"
mkdir -p "$SRC" "$WORK" "$OUT"

echo "[2/5] Downloading latest Bodhi MVEBU kernel ..."
KURL=$(curl -s https://forum.doozan.com/read.php?2,32146|grep "dropbox.com"|grep "linux"|cut -d'"' -f2|head -n1|sed 's|\&amp;|\&|g'|sed 's|dl=0|dl=1|')
#KNAME=$(echo $KURL|sed -e's|.*\/||' -e's|?.*||')
KNAME="bodhi-kernel.tar.bz2"
wget -q --show-progress --progress=bar:force -O "$SRC/$KNAME" "$KURL" 2>&1

echo "[3/5] Downloading & patching Debian Trixie armada-xp-lenovo-ix4-300d.dtb ..."
DTB_SRC="$SRC/armada-xp-lenovo-ix4-300d.dtb"
curl -fsSL "https://deb.""debian.""org/debian/dists/trixie/main/installer-armhf/current/images/device-tree/armada-xp-lenovo-ix4-300d.dtb" -o "$DTB_SRC"
dtc -q -I dtb -O dts "$DTB_SRC" -o "$WORK/armada-xp-lenovo-ix4-300d.dts"
patch -s -d "$WORK" -p0 < "$BASE/source/ix4-300d-dtb.patch"
dtc -q -I dts -O dtb "$WORK/armada-xp-lenovo-ix4-300d.dts" -o "$DTB_SRC"
echo "[OK] Patched armada-xp-lenovo-ix4-300d.dtb"

# Build all custom hardware .deb packages into $SRC before mmdebstrap
"$BASE/scripts/build_ix4-fancontrol.sh" "$SRC"
"$BASE/scripts/build_ix4-lcd.sh" "$SRC"
"$BASE/scripts/build_ix4-leds.sh" "$SRC"

# Cross-compile out-of-tree spi-gpio.ko against Bodhi kernel headers
mkdir -p "$WORK/spi-gpio" "$WORK/hdr"
tar --wildcards -xjf "$SRC/bodhi-kernel.tar.bz2" -C "$WORK" "linux-headers-*_armhf.deb"
dpkg-deb -x "$WORK"/linux-headers-*_armhf.deb "$WORK/hdr"
HDIR=$(echo "$WORK"/hdr/usr/src/linux-headers-*)
gcc -O2 -I"$HDIR/scripts/include" "$HDIR/scripts/basic/fixdep.c" -o "$HDIR/scripts/basic/fixdep"
gcc -O2 -I"$HDIR/scripts/include" -I"$HDIR/scripts/mod" "$HDIR/scripts/mod/"{modpost,file2alias,sumversion,symsearch}.c -o "$HDIR/scripts/mod/modpost"
KVER_MOD=$(basename "$HDIR" | sed 's/^linux-headers-//')
KMAJ_MIN=$(printf '%s' "$KVER_MOD" | grep -oE '^[0-9]+\.[0-9]+')
KORG="https://git.""kernel.""org/pub/scm/linux/kernel/git/stable/linux.git/plain/drivers/spi"
for f in spi-gpio.c spi-bitbang.c spi-bitbang-txrx.h; do
  curl -fsSL "$KORG/$f?h=v$KMAJ_MIN" -o "$WORK/spi-gpio/$f" || curl -fsSL "$KORG/$f" -o "$WORK/spi-gpio/$f"
done
printf 'obj-m += spi-gpio.o\nccflags-y += -DCONFIG_SPI_GPIO_MODULE\n' > "$WORK/spi-gpio/Makefile"
make -C "$HDIR" M="$WORK/spi-gpio" KBUILD_IGNORE_COMPILER_MISMATCH=1 PAHOLE=false ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- modules >/dev/null 2>&1
PKG_SPI="$WORK/pkg-spi-gpio"
mkdir -p "$PKG_SPI/DEBIAN" "$PKG_SPI/lib/modules/$KVER_MOD/kernel/drivers/spi"
cp -f "$WORK/spi-gpio/spi-gpio.ko" "$PKG_SPI/lib/modules/$KVER_MOD/kernel/drivers/spi/"
printf 'Package: ix4-spi-gpio\nVersion: %s\nArchitecture: armhf\nMaintainer: ix4-300d\nDescription: Out-of-tree spi-gpio kernel module for Lenovo ix4-300d LEDs\n' "$KVER_MOD" > "$PKG_SPI/DEBIAN/control"
printf '#!/bin/sh\ndepmod -a %s || true\n' "$KVER_MOD" > "$PKG_SPI/DEBIAN/postinst"
chmod 755 "$PKG_SPI/DEBIAN/postinst"
dpkg-deb --root-owner-group --build "$PKG_SPI" "$SRC/ix4-spi-gpio_${KVER_MOD}_armhf.deb" >/dev/null
echo "[OK] Built ix4-spi-gpio_${KVER_MOD}_armhf.deb ($(du -h "$SRC/ix4-spi-gpio_${KVER_MOD}_armhf.deb" | cut -f1))"

echo "[4/5] Building Debian 13 (Trixie) armhf rootfs via mmdebstrap ..."
sudo mmdebstrap --architectures=armhf --variant=minbase --aptopt='APT::Sandbox::User "root";' \
  --include=systemd-sysv,udev,kmod,zstd,ifupdown,bridge-utils,openssh-server,isc-dhcp-client,iproute2,iputils-ping,ca-certificates,curl,wget,nano,mtd-utils,u-boot-tools,libubootenv-tool,busybox,locales,xz-utils,openssl,zram-tools,lm-sensors,i2c-tools,parted,fdisk,gdisk,e2fsprogs,mdadm,lvm2,cockpit,cockpit-storaged,gpiod,bzip2,util-linux-extra,systemd-timesyncd,gpg,file,samba \
  --customize-hook="$BASE/scripts/customize_rootfs.sh" \
  trixie "$WORK/rootfs"

echo "[5/5] Packing uImage, uInitrd, rootfs.squashfs, and UBI image ..."
KVER=$(ls "$WORK/rootfs/boot/vmlinuz-"* | sed 's|.*/vmlinuz-||' | sort -V | tail -1)
tar -xjf "$SRC/bodhi-kernel.tar.bz2" -C "$WORK" "zImage-$KVER"
cat "$WORK/zImage-$KVER" "$DTB_SRC" > "$WORK/zImage.fdt"
mkimage -A arm -O linux -T kernel -C none -a 0x00008000 -e 0x00008000 -n "Linux-$KVER" -d "$WORK/zImage.fdt" "$OUT/uImage" >/dev/null
mkimage -A arm -O linux -T ramdisk -C none -a 0x00000000 -e 0x00000000 -n "initramfs-$KVER" -d "$WORK/rootfs/boot/initrd.img-$KVER" "$OUT/uInitrd" >/dev/null
cp -f "$DTB_SRC" "$OUT/ix4-300d.dtb"
cp -f "$SRC"/ix4-*_armhf.deb "$OUT/"
cp -f "$WORK/zImage-$KVER" "$OUT/zImage"
cp -f "$WORK/rootfs/boot/initrd.img-$KVER" "$OUT/initrd.img"
sudo mksquashfs "$WORK/rootfs" "$OUT/rootfs.squashfs" -no-xattrs -comp zstd -Xcompression-level 19 -b 262144 -noappend | python3 -c 'import sys; d=sys.stdin.buffer; buf=b""; 
while (c:=d.read(64)): 
 buf+=c; i=buf.find(b"Exportable Squashfs"); 
 if i!=-1: sys.stdout.buffer.write(buf[:i]+b"\n"); sys.stdout.buffer.flush(); break
 sys.stdout.buffer.write(c); sys.stdout.buffer.flush()'
sudo chown -R "$USER:$USER" "$OUT"
rm -f "$SRC/bodhi-kernel.tar.bz2"
cat << EOINI > "$WORK/ubinize.cfg"
[rootfs]
mode=ubi
image=$OUT/rootfs.squashfs
vol_id=0
vol_type=static
vol_name=rootfs
[rootfs_data]
mode=ubi
image=$WORK/rootfs_data.ubifs
vol_id=1
vol_type=dynamic
vol_name=rootfs_data
vol_flags=autoresize
EOINI
mkdir -p "$WORK/empty_data"
mkfs.ubifs -r "$WORK/empty_data" -m 2048 -e 126976 -c 7800 -o "$WORK/rootfs_data.ubifs"
ubinize -o "$OUT/debian-trixie-ix4-300d-ubi.img" -m 2048 -p 128KiB -s 2048 "$WORK/ubinize.cfg" >/dev/null
ls -lh "$OUT/"
