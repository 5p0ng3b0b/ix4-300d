#!/usr/bin/env bash
set -euo pipefail

BASE="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${1:-$(pwd)}"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

PKG="$TMP/pkg"
mkdir -p "$PKG/DEBIAN" "$PKG/usr/sbin" "$PKG/lib/systemd/system" "$PKG/etc"
arm-linux-gnueabihf-gcc -O2 -Wall -s "$BASE/source/ix4-ledd.c" -o "$PKG/usr/sbin/ix4-ledd"

cat << 'EOCF' > "$PKG/etc/ix4-led.conf"
# /etc/ix4-led.conf - Lenovo Iomega ix4-300d Front-Panel LED Configuration
# Modes: off, on, blink, heartbeat, cpu, sata-usb, sata1..sata4, mtd, netdev:<if>, raw:<trigger>
POWER_LED=on
SYS_LED=sata-usb
SYSFAIL_LED=off
HDD_LED=off
HDDFAIL_LED=off
SATA_USB_POLL_MS=80
SATA_USB_PULSE_MS=40
BLINK_ON_MS=500
BLINK_OFF_MS=500
NIGHT_OFF_START=
NIGHT_OFF_END=
EOCF

cat << 'EOU' > "$PKG/lib/systemd/system/ix4-leds.service"
[Unit]
Description=Lenovo ix4-300d Front-Panel LED Daemon (/etc/ix4-led.conf)
After=multi-user.target systemd-modules-load.service

[Service]
Type=simple
ExecStart=/usr/sbin/ix4-ledd
ExecReload=/bin/kill -HUP $MAINPID
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
EOU

printf '/etc/ix4-led.conf\n' > "$PKG/DEBIAN/conffiles"
printf 'Package: ix4-leds\nVersion: 1.0.0\nArchitecture: armhf\nMaintainer: ix4-300d\nDepends: libc6\nDescription: Configurable front-panel LED daemon for Lenovo ix4-300d\n' > "$PKG/DEBIAN/control"

cat << 'EOPI' > "$PKG/DEBIAN/postinst"
#!/bin/sh
set -e
if [ -d /run/systemd/system ]; then
    systemctl daemon-reload || true
    systemctl enable ix4-leds.service || true
    systemctl restart ix4-leds.service || true
else
    mkdir -p /etc/systemd/system/multi-user.target.wants
    ln -sf /lib/systemd/system/ix4-leds.service /etc/systemd/system/multi-user.target.wants/ix4-leds.service
fi
EOPI

chmod 0755 "$PKG/DEBIAN/postinst"
DEB="$OUT_DIR/ix4-leds_1.0.0_armhf.deb"
dpkg-deb --root-owner-group --build "$PKG" "$DEB" >/dev/null
echo "[OK] Built $(basename "$DEB") ($(du -h "$DEB" | cut -f1))"
