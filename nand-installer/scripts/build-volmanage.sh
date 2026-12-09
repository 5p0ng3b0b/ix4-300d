#!/bin/sh
set -e

BASE="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$BASE/source/volume-manager"
OUT="${1:-$BASE/out}"
PKG="cockpit-volume-manager"
VER="1.0.0"
ARCH="armhf"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT

test -f "$SRC/backend/volmgr-jshn.c"
test -f "$SRC/backend/volmgr-backend"
test -f "$SRC/backend/volume-manager-jshn.sh"

CC_BIN="arm-linux-gnueabihf-gcc"
case "$(uname -m)" in
    arm*|aarch64) CC_BIN="gcc" ;;
esac

"$CC_BIN" -O2 -Wall -Wextra \
    "$SRC/backend/volmgr-jshn.c" -o "$SRC/backend/volmgr-jshn"
sh -n "$SRC/backend/volmgr-backend"
sh -n "$SRC/backend/volume-manager-jshn.sh"

mkdir -p \
    "$STAGE/DEBIAN" \
    "$STAGE/usr/share/cockpit/volume-manager" \
    "$STAGE/usr/libexec" \
    "$OUT"

install -m 0644 "$SRC/manifest.json" "$STAGE/usr/share/cockpit/volume-manager/"
install -m 0644 "$SRC/index.html" "$STAGE/usr/share/cockpit/volume-manager/"
install -m 0644 "$SRC/style.css" "$STAGE/usr/share/cockpit/volume-manager/"
install -m 0644 "$SRC/luci-shim.js" "$STAGE/usr/share/cockpit/volume-manager/"
install -m 0644 "$SRC/volume-manager.js" "$STAGE/usr/share/cockpit/volume-manager/"

install -m 0755 "$SRC/backend/volmgr-jshn" "$STAGE/usr/libexec/volmgr-jshn"
install -m 0755 "$SRC/backend/volume-manager-jshn.sh" "$STAGE/usr/libexec/volume-manager-jshn.sh"
install -m 0755 "$SRC/backend/volmgr-backend" "$STAGE/usr/libexec/volume-manager-backend"

cat << 'CTL' > "$STAGE/DEBIAN/control"
Package: cockpit-volume-manager
Version: 1.0.0
Section: admin
Priority: optional
Architecture: armhf
Maintainer: chief
Depends: cockpit, fdisk, util-linux, python3
Description: Cockpit Volume Manager module ported from LuCI
 Partitioning, /etc/fstab mounts, Samba shares, S.M.A.R.T. info, rsync backups, and storage tools.
CTL

DEB="$OUT/${PKG}_${VER}_${ARCH}.deb"
dpkg-deb --build --root-owner-group "$STAGE" "$DEB"
ls -lh "$DEB"
