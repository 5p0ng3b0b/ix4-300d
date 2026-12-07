#!/bin/bash
set -euo pipefail

BASE="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${1:-$BASE/src}"
SRC_C="$BASE/source/ix4-lcd.c"
PKG_NAME="ix4-lcd"
PKG_VER="1.0.0"
PKG_ARCH="armhf"

# Verify source & cross-compiler
if [[ ! -f "$SRC_C" ]]; then
  echo "Error: $SRC_C not found" >&2
  exit 1
fi

CC="${CC:-arm-linux-gnueabihf-gcc}"
if ! command -v "$CC" >/dev/null 2>&1; then
  echo "Error: cross-compiler $CC not found (install gcc-arm-linux-gnueabihf)" >&2
  exit 1
fi

TMP_WORK="$(mktemp -d)"
trap 'rm -rf "$TMP_WORK"' EXIT

# Stage package & compile armhf binary
PKG_ROOT="$TMP_WORK/${PKG_NAME}_${PKG_VER}_${PKG_ARCH}"
mkdir -p "$PKG_ROOT/DEBIAN" \
         "$PKG_ROOT/usr/sbin" \
         "$PKG_ROOT/lib/systemd/system" \
         "$PKG_ROOT/etc/modules-load.d" \
         "$PKG_ROOT/usr/share/cockpit/ix4-lcd" \
         "$OUT_DIR"

"$CC" -O2 -Wall -Wextra -Wno-misleading-indentation -Wno-unused-function -o "$PKG_ROOT/usr/sbin/ix4-lcd" "$SRC_C"
chmod 0755 "$PKG_ROOT/usr/sbin/ix4-lcd"

# Systemd unit & adt7475 autoload for PWM3 backlight
cat << 'EOSVC' > "$PKG_ROOT/lib/systemd/system/ix4-lcd.service"
[Unit]
Description=Lenovo ix4-300d Front-Panel LCD Daemon
After=basic.target

[Service]
Type=simple
ExecStart=/usr/sbin/ix4-lcd -c /etc/ix4-lcd/ix4-lcd.conf
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
EOSVC
chmod 0644 "$PKG_ROOT/lib/systemd/system/ix4-lcd.service"

printf 'adt7475\n' > "$PKG_ROOT/etc/modules-load.d/ix4-lcd.conf"
chmod 0644 "$PKG_ROOT/etc/modules-load.d/ix4-lcd.conf"
cp -f "$BASE/source/cockpit-ix4-lcd"/* "$PKG_ROOT/usr/share/cockpit/ix4-lcd/"
chmod 0644 "$PKG_ROOT/usr/share/cockpit/ix4-lcd"/*

# Debian control & maintainer scripts
cat << EOCTRL > "$PKG_ROOT/DEBIAN/control"
Package: $PKG_NAME
Version: $PKG_VER
Section: admin
Priority: optional
Architecture: $PKG_ARCH
Depends: libc6, iproute2, mawk | gawk, coreutils, util-linux
Recommends: kmod, samba
Maintainer: ix4-300d Debian Builder <root@localhost>
Description: Front-panel 128x64 ST7565R LCD daemon for Lenovo/Iomega ix4-300d
 Drives the ST7565R 128x64 dot-matrix LCD and PWM backlight on the
 Lenovo/Iomega ix4-300d NAS via Linux GPIO character device v2 ioctls.
EOCTRL

cat << 'EOPOST' > "$PKG_ROOT/DEBIAN/postinst"
#!/bin/sh
set -e
if [ "$1" = "configure" ]; then
  if command -v systemctl >/dev/null 2>&1; then
    systemctl daemon-reload >/dev/null 2>&1 || true
    systemctl enable ix4-lcd.service >/dev/null 2>&1 || true
    if [ -d /run/systemd/system ]; then
      systemctl restart ix4-lcd.service >/dev/null 2>&1 || true
    fi
  fi
fi
exit 0
EOPOST
chmod 0755 "$PKG_ROOT/DEBIAN/postinst"

cat << 'EOPRERM' > "$PKG_ROOT/DEBIAN/prerm"
#!/bin/sh
set -e
if [ "$1" = "remove" ] && command -v systemctl >/dev/null 2>&1; then
  if [ -d /run/systemd/system ]; then
    systemctl stop ix4-lcd.service >/dev/null 2>&1 || true
  fi
  systemctl disable ix4-lcd.service >/dev/null 2>&1 || true
fi
exit 0
EOPRERM
chmod 0755 "$PKG_ROOT/DEBIAN/prerm"

DEB_FILE="$OUT_DIR/${PKG_NAME}_${PKG_VER}_${PKG_ARCH}.deb"
dpkg-deb --build --root-owner-group "$PKG_ROOT" "$DEB_FILE" >/dev/null
echo "[OK] Built $(basename "$DEB_FILE") ($(du -h "$DEB_FILE" | cut -f1))"
