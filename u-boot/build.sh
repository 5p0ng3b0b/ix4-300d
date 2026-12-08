#!/usr/bin/env bash
set -euo pipefail

BASE="$(cd "$(dirname "$0")" && pwd)"
VER="2026.10"
TARBALL="u-boot-${VER}.tar.bz2"
URL="https://denx.de{TARBALL}"
WORK="$BASE/work"
SRC="$WORK/u-boot-${VER}"
OUT="$BASE/out"
CROSS="${CROSS_COMPILE:-arm-linux-gnueabihf-}"

missing_cmds=()
for cmd in curl tar bzip2 patch make bison flex bc swig python3 "${CROSS}gcc"; do
  command -v "$cmd" >/dev/null 2>&1 || missing_cmds+=("$cmd")
done

missing_pkgs=()
if command -v dpkg-query >/dev/null 2>&1; then
  for pkg in libssl-dev libgnutls28-dev python3-dev; do
    dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q "install ok installed" || missing_pkgs+=("$pkg")
  done
fi

if [ "${#missing_cmds[@]}" -gt 0 ] || [ "${#missing_pkgs[@]}" -gt 0 ]; then
  [ "${#missing_cmds[@]}" -gt 0 ] && echo "Missing commands: ${missing_cmds[*]}" >&2
  [ "${#missing_pkgs[@]}" -gt 0 ] && echo "Missing dev packages: ${missing_pkgs[*]}" >&2
  echo "Install on Debian/Ubuntu: sudo apt update && sudo apt install -y curl tar bzip2 patch make bison flex bc swig python3-dev libssl-dev libgnutls28-dev gcc-arm-linux-gnueabihf" >&2
  exit 1
fi

mkdir -p "$WORK" "$OUT"
if [ ! -f "$WORK/$TARBALL" ]; then
  curl -fL --progress-bar "$URL" -o "$WORK/$TARBALL"
fi

rm -rf "$SRC"
tar -xjf "$WORK/$TARBALL" -C "$WORK"

for p in "$BASE"/patches/*.patch; do
  [ -e "$p" ] || continue
  echo "Applying $(basename "$p")..."
  patch -d "$SRC" -p1 < "$p"
done

export ARCH=arm
export CROSS_COMPILE="$CROSS"

make -C "$SRC" lenovo_ix4_300d_defconfig
make -C "$SRC" -j"$(nproc)" u-boot-with-spl.kwb u-boot.bin

cp -f "$SRC/u-boot-with-spl.kwb" "$OUT/u-boot-${VER}-with-spl.kwb"
cp -f "$SRC/u-boot.bin" "$OUT/u-boot-${VER}.bin"

ls -lh "$OUT/u-boot-${VER}-with-spl.kwb" "$OUT/u-boot-${VER}.bin"
