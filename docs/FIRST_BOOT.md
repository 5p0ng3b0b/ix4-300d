# First Boot & Runtime Behavior (`ix4-300d`)

This document describes what happens when the `ix4-300d` boots the NAND SquashFS + OverlayFS image (or RAM HTTP `netroot` test image).

## 1. Bootloader & Initramfs Stage
1. **Kernel & DTB (`uImage`)**: U-Boot loads `uImage` (`zImage` with appended patched `armada-xp-lenovo-ix4-300d.dtb`) and `uInitrd` into RAM and jumps to the kernel.
2. **Root Filesystem Mount**:
   * **Normal NAND UBI Boot**: Initramfs attaches `mtd4` (`ubi`), mounts the read-only `ubi0:rootfs` SquashFS lower layer and the read-write `ubi0:rootfs_data` UBIFS upper layer, and merges them at `/` via `overlayfs`.
   * **HTTP RAM Netboot (`netroot=`)**: `/scripts/local-top/netrootfs` brings up networking, mounts a `320M` `tmpfs` at `/run/netroot`, downloads `rootfs.squashfs`, attaches `/dev/loop0`, and pairs it with a `128M` `tmpfs` `/overlay` upper layer (all changes stay in RAM).

## 2. Network Initialization (`br0`)
When `systemd` brings up networking (`/etc/network/interfaces` -> `/usr/local/sbin/net-br0-up.sh`):
1. **MAC Address Assignment**: Reads the unit's factory MAC from U-Boot (`fw_printenv -n ethaddr`), falling back to `/sys/class/net/eth0/address`, and applies it to `br0` (`eth0` + `eth1` bridge) so the bridge MAC stays constant across reboots.
2. **DHCP Primary**: Runs `dhclient -1 -timeout 10 br0` to obtain a lease automatically.
3. **U-Boot `ipaddr` Fallback**: If no DHCP lease is received within 10 seconds, reads `ipaddr`, `netmask` (defaulting to `255.255.255.0`), and `gatewayip` (falling back to `serverip`) from U-Boot via `fw_printenv` and assigns that static IP to `br0`.

## 3. Storage & Swap Auto-Detection
* **Automatic Swap**: `/etc/udev/rules.d/80-auto-swap.rules` listens for block devices with `ID_FS_TYPE=="swap"` and automatically runs `swapon -p 10` on any detected swap partition (with zero delay or failure when no drives are present).
* **ZRAM**: `zramswap` initializes a `zstd`-compressed RAM swap device (`60%` of RAM) at lower priority than disk swap.

## 4. Hardware Daemons & Web UI Services
On boot, `systemd` starts the `ix4-300d` userspace hardware stack:
* **`ix4-ledd.service`**: Reads `/etc/ix4-led.conf` and sets front-panel LED states (`ix4-300d:power:white`, `ix4-300d:sys:blue`, `ix4-300d:sysfail:red`, `ix4-300d:hdd:amber`, `ix4-300d:hddfail:red`).
* **`ix4-fancontrol.service`**: Reads `/etc/ix4-fancontrol.conf` and regulates the chassis PWM fan (`adt7473` `pwm1`) from SoC, board, and SATA drive temperatures.
* **`ix4-lcd.service`**: Initializes the front-panel ST7565R 128×64 LCD (`mpp28`–`mpp40`), polls `Select`/`Scroll` buttons, and exports live telemetry JSON for the Cockpit UI.
* **`cockpit.socket` (port `9090`)**: Generates a self-signed TLS certificate on first boot (`/usr/local/sbin/gen-cockpit-cert.sh`) and serves Cockpit (`Storage`, `Files`, `File Sharing`, and `ix4-300d LCD`).

## 5. Default Credentials & Package Management
* **Default Login**: `root` / `root` (SSH root login enabled; change the password on first login via `passwd`).
* **Hostname**: `ix4-300d` (serial console active on `ttyS0` at `115200 8N1`).
* **Backports Usage**: `trixie-backports` is configured at `Pin-Priority: 100`. Standard `apt-get upgrade` stays on `trixie` stable; install individual backported packages manually with:
  ```bash
  apt-get update && apt-get install -t trixie-backports <package>
  ```
