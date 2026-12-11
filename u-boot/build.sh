#!/usr/bin/env bash
# Script to build u-boot 2026.10 for ix4-300d

set -euo pipefail
BASE="$(cd "$(dirname "$0")" && pwd)"
VER="2026.10" TARBALL="u-boot-${VER}.tar.bz2"
URL="https://ftp.osuosl.org/pub/u-boot/$TARBALL"
WORK="$BASE/work" SRC="$WORK/u-boot-v${VER}" OUT="$BASE/out"

# Create build folders & download source archive if missing then extract
rm -rf "$OUT"; mkdir -p "$WORK" "$OUT"
if test ! -f "$WORK/$TARBALL"; then
  echo "Downloading source code archive $URL"
  wget -q --show-progress --progress=bar:force -O "$WORK/$TARBALL" "$URL"
  else echo "Found existing file $TARBALL"
fi
echo "Decompressing $TARBALL"
rm -rf "$SRC"; # tar -xjf "$WORK/$TARBALL" -C "$WORK"
pv "$WORK/$TARBALL" | tar xjf - -C "$WORK"

# Apply custom patches for ix-300d config
for p in "$BASE"/patches/*.patch; do
  test -e "$p" || continue
  echo "Applying $(basename "$p")..."
  patch -d "$SRC" -p1 < "$p"
done
# Use motd.txt in docs folder to inject custom bootsplash to u-boot
python3 - "$BASE/../docs/motd.txt" "$SRC/board/lenovo/ix4-300d/ix4_motd.h" << 'MOTD_EOF'
import sys
from pathlib import Path

motd_path, hdr_path = Path(sys.argv[1]), Path(sys.argv[2])
text = motd_path.read_text(encoding="utf-8") if motd_path.is_file() else ""
text = text.replace("\r\n", "\n").replace("\r", "\n")
if text and not text.endswith("\n"):
    text += "\n"
escaped = text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
hdr_path.parent.mkdir(parents=True, exist_ok=True)
hdr_path.write_text(f'#define IX4_MOTD "{escaped}"\n', encoding="utf-8")
MOTD_EOF

# Build u-boot binaries to out folder
export ARCH=arm
export CROSS="${CROSS_COMPILE:-arm-linux-gnueabihf-}"
export CROSS_COMPILE="$CROSS"
#LOG="$WORK/build.log"
#: > "$LOG"
#make -C "$SRC" lenovo_ix4_300d_defconfig >>"$LOG" 2>&1
#echo "Building u-boot (log: $LOG)"
#make -C "$SRC" -j"$(nproc)" u-boot-with-spl.kwb u-boot.bin 2>&1 \
#  | tee -a "$LOG" | pv -l -N make -s 861 >/dev/null
make -C "$SRC" lenovo_ix4_300d_defconfig
make -C "$SRC" -j"$(nproc)" u-boot-with-spl.kwb u-boot.bin


cp -f "$SRC/u-boot-with-spl.kwb" "$OUT/u-boot-${VER}-with-spl.kwb"
cp -f "$SRC/u-boot.bin" "$OUT/u-boot-${VER}.bin"
ls -lh "$OUT/u-boot-${VER}-with-spl.kwb" "$OUT/u-boot-${VER}.bin"
#cp "$OUT/u-boot-${VER}-with-spl.kwb" /mnt/e/tftp/u-boot-with-spl.kwb
#ls -lh "$OUT/u-boot-${VER}-with-spl.kwb"; ls -lh /mnt/e/tftp/u-boot-with-spl.kwb
