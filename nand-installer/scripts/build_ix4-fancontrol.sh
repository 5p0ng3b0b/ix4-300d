#!/usr/bin/env bash
set -e

PKG_NAME="ix4-fancontrol"
PKG_VER="1.0.0"
PKG_ARCH="armhf"
WORK_DIR="$(cd "$(dirname "$0")/.." && pwd)"
STAGE_DIR="$WORK_DIR/pkg-root"

# Resolve armhf cross-compiler
if test -z "$CC"; then
    if command -v arm-linux-gnueabihf-gcc >/dev/null 2>&1; then
        CC="arm-linux-gnueabihf-gcc"
        STRIP="arm-linux-gnueabihf-strip"
    elif test "$(uname -m)" = "armv7l" && command -v gcc >/dev/null 2>&1; then
        CC="gcc"
        STRIP="strip"
    else
        echo "Error: arm-linux-gnueabihf-gcc not found. Install gcc-arm-linux-gnueabihf." >&2
        exit 1
    fi
fi
STRIP="${STRIP:-strip}"

# Stage package & compile stripped binary
# Compile stripped armhf binary
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/DEBIAN"
mkdir -p "$STAGE_DIR/usr/sbin"
mkdir -p "$STAGE_DIR/etc"
mkdir -p "$STAGE_DIR/lib/systemd/system"
mkdir -p "$STAGE_DIR/etc/modules-load.d"
printf "adt7475\ndrivetemp\n" > "$STAGE_DIR/etc/modules-load.d/ix4-fancontrol.conf"

"$CC" -Os -Wall -Wextra -Wpedantic -o "$STAGE_DIR/usr/sbin/$PKG_NAME" "$WORK_DIR/source/ix4-fancontrol.c"
"$STRIP" --strip-all "$STAGE_DIR/usr/sbin/$PKG_NAME"

# Default thermal curve config
cat << 'CONFEOF' > "$STAGE_DIR/etc/ix4-fancontrol.conf"
# Iomega ix4-300d Fan Controller Configuration
# mode: N = Normal (60C max), F = Fast/Cool (55C max), Q = Quiet (65C max)
mode = N
t_min = 20.0
s_min = 60
s_max = 180
interval = 4
CONFEOF

# Systemd service with hardware-auto PWM1 failsafe on stop
cat << 'SVCEOF' > "$STAGE_DIR/lib/systemd/system/ix4-fancontrol.service"
[Unit]
Description=Iomega ix4-300d Fan Controller
After=basic.target

[Service]
Type=simple
ExecStart=/usr/sbin/ix4-fancontrol -c /etc/ix4-fancontrol.conf
ExecReload=/bin/kill -HUP $MAINPID
Restart=always
RestartSec=3
ExecStopPost=/bin/sh -c 'for h in /sys/class/hwmon/hwmon*; do if test -f "$h/name" && test "$(cat "$h/name")" = "adt7473"; then echo 1 > "$h/pwm1_auto_channels_temp" 2>/dev/null || true; echo 2 > "$h/pwm1_enable" 2>/dev/null || true; fi; done'

[Install]
WantedBy=multi-user.target
SVCEOF

# Debian control & maintainer scripts
cat << 'CTRL' > "$STAGE_DIR/DEBIAN/control"
Package: ix4-fancontrol
Version: 1.0.0
Section: admin
Priority: optional
Architecture: armhf
Depends: libc6
Conflicts: fancontrol
Maintainer: chief <chief@IG-88>
Description: Lightweight fan controller daemon for Lenovo/Iomega ix4-300d
 Monitors SATA drivetemp and adt7473 sensors to scale PWM fan speed
 according to /etc/ix4-fancontrol.conf, restoring automatic hardware PWM on exit.
CTRL

cat << 'CONF' > "$STAGE_DIR/DEBIAN/conffiles"
/etc/ix4-fancontrol.conf
CONF

cat << 'POST' > "$STAGE_DIR/DEBIAN/postinst"
#!/bin/sh
set -e
if test "$1" = "configure"; then
    modprobe adt7475 drivetemp >/dev/null 2>&1 || true
    systemctl enable ix4-fancontrol.service >/dev/null 2>&1 || true
    if test -d /run/systemd/system; then
        systemctl daemon-reload >/dev/null 2>&1 || true
        systemctl restart ix4-fancontrol.service >/dev/null 2>&1 || true
    fi
fi
exit 0
POST

cat << 'PRE' > "$STAGE_DIR/DEBIAN/prerm"
#!/bin/sh
set -e
if test "$1" = "remove" && test -d /run/systemd/system; then
    systemctl stop ix4-fancontrol.service >/dev/null 2>&1 || true
    systemctl disable ix4-fancontrol.service >/dev/null 2>&1 || true
fi
exit 0
PRE

chmod 0755 "$STAGE_DIR/DEBIAN/postinst" "$STAGE_DIR/DEBIAN/prerm"

OUT_DIR="${1:-$WORK_DIR/src}"
mkdir -p "$OUT_DIR"
OUT_DEB="$OUT_DIR/${PKG_NAME}_${PKG_VER}_${PKG_ARCH}.deb"
dpkg-deb --root-owner-group --build "$STAGE_DIR" "$OUT_DEB" >/dev/null
rm -rf "$STAGE_DIR"
echo "[OK] Built $(basename "$OUT_DEB") ($(du -h "$OUT_DEB" | cut -f1))"
