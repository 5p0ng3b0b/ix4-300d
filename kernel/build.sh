#!/usr/bin/env bash
# Kernel build script for ix4-300d

set -euo pipefail
command -v pv >/dev/null || { echo "Missing required tool: pv"; exit 1; }

DTB="armada-xp-lenovo-ix4-300d.dtb"
BASEURL="https://www.kernel.org/pub/linux/kernel"

# Automatically get latest linux version
MAJOR=$(wget -qO- "$BASEURL"|grep '>v'|sed 's|.*>v\(.*\)\/<.*|\1|'|tail -n1)
VER=$(wget -qO- "$BASEURL/v$MAJOR/"|grep -E 'linux.*xz'|sed -e's|.*">linux-\(.*\).tar.xz*<.*|\1|'|tail -n1)

# Or to specify a version, uncomment line below and change VER
#VER="7.3.8"; MAJOR="${VER%%.*}.x"

echo "+------------------------------------------+"
echo "| Building linux kernel $VER for ix4-300d |"
echo "+------------------------------------------+"
TARBALL="linux-${VER}.tar.xz"
URL="https://www.kernel.org/pub/linux/kernel/v${MAJOR}/${TARBALL}"
BASE="$(cd "$(dirname "$0")" && pwd)"
WORK="$BASE/work"; SRC="$WORK/linux-${VER}"; OUT="$BASE/out"
rm -rf "$OUT"; mkdir -p "$WORK" "$OUT"

# Download kernel source archive if not present in work folder
if test ! -f "$WORK/$TARBALL"; then
    echo "Downloading $TARBALL..."
    wget -q --show-progress --progress=bar:force -O "$WORK/$TARBALL" "$URL"
else
    echo "Found cached $TARBALL. No download required."
fi
# Extract archive if not already done
if test ! -d "$SRC"; then
    echo "Extracting $TARBALL..."
    pv "$WORK/$TARBALL" | tar -xJf- -C "$WORK"
    for p in "$BASE"/files/*.patch; do
        test -e "$p" || continue
        echo "Applying $(basename "$p")..."
        patch -d "$SRC" -p1 < "$p"
    done
else
    echo "Found cached ${TARBALL/.tar.xz/} folder. Reusing."
fi
# Build kernel and modules
export ARCH=arm
export CROSS_COMPILE="${CROSS_COMPILE:-arm-linux-gnueabihf-}"

cp -f "$BASE/files/config" "$SRC/.config"
make -s -C "$SRC" olddefconfig
run_pv() {
  local total="$1"; shift
  "$@" | awk -v t="$total" '{ print ""; fflush() } END { for (i = NR; i < t; i++) print "" }' | pv -l -p -t -e -s "$total" >/dev/null
}

echo "Building kernel..."
CFG_Y=$(grep -cE '^CONFIG_[A-Za-z0-9_]+=y$' "$SRC/.config" || true)
K_STEPS=$(expr "$CFG_Y" \* 3)
test "$K_STEPS" -gt 0 || K_STEPS=1
run_pv "$K_STEPS" make -C "$SRC" -j"$(nproc)" zImage "marvell/$DTB"

MOD_CACHE="$WORK/modules-${VER}"
if test "${BUILD_MODULES:-0}" = "1" || test ! -d "$MOD_CACHE/lib/modules"; then
  echo "Building modules..."
  CFG_M=$(grep -cE '^CONFIG_[A-Za-z0-9_]+=m$' "$SRC/.config" || true)
  M_STEPS=$(expr "$CFG_M" \* 9 / 2)
  test "$M_STEPS" -gt 0 || M_STEPS=1
  run_pv "$M_STEPS" make -C "$SRC" -j"$(nproc)" modules
  rm -rf "$MOD_CACHE"
  mkdir -p "$MOD_CACHE"
  echo "Installing kernel modules..."
  MOD_STEPS=$(expr "$(find "$SRC" -name "*.ko" | wc -l)" \* 2)
  test "$MOD_STEPS" -gt 0 || MOD_STEPS=1
  make -C "$SRC" -j"$(nproc)" INSTALL_MOD_PATH="$MOD_CACHE" modules_install | pv -l -p -t -e -s "$MOD_STEPS" >/dev/null
else
  echo "Skipping modules build (reusing $MOD_CACHE; set BUILD_MODULES=1 to rebuild)"
fi
cp -a "$MOD_CACHE" "$OUT/modules"


cp -f "$SRC/arch/arm/boot/zImage" "$OUT/zImage"
cp -f "$SRC/arch/arm/boot/dts/marvell/$DTB" "$OUT/$DTB"
if test -f "$BASE/files/ix4-300d-dtb.patch"; then
  echo "Patching $DTB..."
  dtc -q -I dtb -O dts "$OUT/$DTB" -o "$OUT/armada-xp-lenovo-ix4-300d.dts"
  patch -s -d "$OUT" -p0 < "$BASE/files/ix4-300d-dtb.patch"
  dtc -q -I dts -O dtb "$OUT/armada-xp-lenovo-ix4-300d.dts" -o "$OUT/$DTB"
  rm -f "$OUT/armada-xp-lenovo-ix4-300d.dts"
fi
cat "$OUT/zImage" "$OUT/$DTB" > "$OUT/zImage-dtb"
mkimage -A arm -O linux -T kernel -C none \
  -a 0x00008000 -e 0x00008000 \
  -n "Linux-${VER}-ix4-300d" \
  -d "$OUT/zImage-dtb" "$OUT/uImage" >/dev/null
rm -f "$OUT/zImage-dtb"
cp -f "$SRC/.config" "$OUT/config-${VER}"
ls -lh "$OUT/zImage" "$OUT/$DTB" "$OUT/config-${VER}"
