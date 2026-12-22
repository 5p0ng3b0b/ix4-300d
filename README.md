# Lenovo Iomega ix4-300d — Debian Installer & Hardware Support

Tools, kernel configurations, and custom hardware daemons for building and installing **Debian 13 (`trixie`, `armhf`)** onto the **Lenovo Iomega ix4-300d** 4-bay NAS (`Marvell Armada XP MV78230`), supporting both **HDD / SSD** and **NAND flash** installations.

### Please note that this is still a work in progress and any documentation might be outdated!

This repo is actively being modified. Whilst the kernel, u-boot, and debian build scripts work, you should study the code/build processes. Original stock firmware and related files are available in releases.

## Installers

### `hdd-netinstaller/` — HDD / SSD TFTP Netboot Installer
Builds a self-contained TFTP netboot installer image (`out/uImage_di_ix4_300d_trixie`) using the Debian `armhf` netboot installer, automated preseed partitioning (`files/preseed.cfg`), and post-install configuration (`files/configure.sh`) to deploy Debian onto an internal SATA drive (`/dev/sda`):
* **Kernel & Hardware**: Installs Bodhi's `mvebu-tld` Linux kernel, patched Device Tree (`ix4-300d-dtb.patch`), out-of-tree `spi-gpio.ko` (`74HC595` LEDs), `ix4-fancontrol`, `ix4-lcd`, and `ix4-leds`.
* **Networking & Management**: Configures bridged `br0` (`eth0` + `eth1`) with U-Boot `ethaddr` MAC and DHCP/static fallback, `trixie-backports` priority (`900`), `zram` swap (`60%`, `zstd`), bounded `journald` (`32M`), and Cockpit (`cockpit-storaged`, `cockpit-files`, `cockpit-file-sharing`).

### `nand-installer/` — NAND Flash SquashFS + UBI Firmware
Builds a complete SquashFS + UBI NAND firmware image (`out/debian-trixie-ix4-300d-ubi.img`) along with standalone `uImage` and `uInitrd` artifacts for booting Debian directly from the onboard 1 GiB SLC NAND flash (`mtd3` / `mtd4`):
* **Kernel & Hardware**: Bundles Bodhi's `mvebu-tld` kernel, patched Device Tree (`ix4-300d-dtb.patch`), out-of-tree `spi-gpio.ko`, `ix4-fancontrol`, `ix4-lcd` (with Cockpit plugin), `ix4-leds`, bridged `br0` networking, and Cockpit.
* **NAND Flash-Wear Reduction**: Minimizes write cycles on the onboard SLC NAND using a compressed read-only `SquashFS` root filesystem with a `UBIFS` overlay (`rootfs_data`), RAM-backed `tmpfs` mounts (`/tmp`, `/var/tmp`, `/var/log`), volatile `systemd-journald` (`16M` cap), `zstd`-compressed `zram` swap (`60%`), RAM-only APT package caching (`02_nocache`), and `noatime` / `nodoc` settings (see [docs/BUILD_PROCESS.md](docs/BUILD_PROCESS.md)).

## U-Boot

### `u-boot/` — Custom U-Boot `2026.10` & Prebuilt Binaries
Builds custom U-Boot `2026.10` (`u-boot/build.sh`) for the Lenovo Iomega ix4-300d (`Marvell Armada XP MV78230`) with custom board patches (`patches/110`–`119`) and a custom serial bootsplash (`docs/motd.txt` -> `ix4_motd.h`):
* **Features**: Dual Gigabit Ethernet, USB storage (`fatload`/`ext2load`/`ext4load`), TFTP/DHCP netboot, `ix4_patch_fdt` DTB MAC/memory fixups, `ix4_usb_upgrade` recovery, redundant NAND environment (`mtd1`/`mtd2`), and `bubt`/`rubt` NAND flashing helpers.
* **Prebuilt Binaries (`u-boot/prebuilt/`)**: Includes ready-to-use `u-boot-2026.10-with-spl.kwb` (NAND image) and `u-boot-2026.10.bin` (RAM test / `kwboot` image), plus original `u-boot-2009.08.kwb` and `u-boot-2009.08.bin` backups (see [docs/U-BOOT.md](docs/U-BOOT.md)).

## Kernel

### `kernel/` — Mainline Linux Kernel Builder & Prebuilt Artifacts
Builds an `armhf` mainline Linux kernel (`kernel/build.sh`) configured for the Lenovo Iomega ix4-300d (`files/config`) with board Device Tree adjustments (`files/ix4-300d-dtb.patch`):
* **Build Pipeline**: Automatically fetches the latest stable Linux release from kernel.org (or a pinned version), compiles `zImage` and loadable kernel modules (`modules/`), patches `armada-xp-lenovo-ix4-300d.dtb` (NAND BCH-4 ECC, `74HC595` `spi-3` LEDs with `hdd:amber`, `ST7565R` LCD pins, and `BTN_0`/`BTN_1` front-panel keys), and packages an appended-DTB `uImage` (`loadaddr 0x00008000`).
* **Prebuilt Artifacts (`kernel/prebuilt/`)**: Ships precompiled Linux `7.3.8` `uImage`, `zImage`, `armada-xp-lenovo-ix4-300d.dtb`, `config-7.3.8`, and `modules/`.

## Documentation (`docs/`)

* **[Hardware Reference (`docs/HARDWARE.md`)](docs/HARDWARE.md)** — SoC, memory, NAND/SATA/USB storage, Ethernet, I2C sensors, RTC, front-panel LCD/LED GPIO mappings, and MTD partition layout.
* **[Build & Installation Guide (`docs/BUILD.md`)](docs/BUILD.md)** — Host prerequisites, building the HDD/SSD netboot installer and NAND UBI image, and U-Boot flashing/booting instructions.
* **[U-Boot Guide (`docs/U-BOOT.md`)](docs/U-BOOT.md)** — `2009.08` vs `2026.10` image selection, `mtd0`–`mtd2` offsets, TFTP upgrade/downgrade, and `kwboot` recovery.
* **[Driver & Kernel Summary (`docs/DRIVER_SUMMARY.md`)](docs/DRIVER_SUMMARY.md)** — Kernel configuration requirements, `74HC595` SPI-GPIO LED driver notes, and hardware subsystem drivers.
* **[LED Configuration (`docs/LED_CONFIGURATION.md`)](docs/LED_CONFIGURATION.md)** — Sysfs LED paths, triggers, active polarities, and `ix4-leds` behavior.
* **[First-Boot & Post-Install Guide (`docs/FIRST_BOOT.md`)](docs/FIRST_BOOT.md)** — Default credentials, Cockpit web UI access, network bridge setup, and storage initialization.
