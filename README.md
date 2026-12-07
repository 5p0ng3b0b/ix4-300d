# Lenovo Iomega ix4-300d — Debian Installer & Hardware Support

Tools, kernel configurations, and custom hardware daemons for building and installing **Debian 13 (`trixie`, `armhf`)** onto the **Lenovo Iomega ix4-300d** 4-bay NAS (`Marvell Armada XP MV78230`), supporting both **NAND flash** and **HDD / SSD** installations.

## Repository Structure

* **`hdd-netinstaller/`** — Builds a self-contained TFTP netboot installer image (`out/uImage_di_ix4_300d_trixie`) using the Debian `armhf` netboot installer, preseed automation (`files/preseed.cfg`), and post-install configuration (`files/configure.sh`) to deploy Debian onto an internal SATA drive (`/dev/sda`) with Bodhi's MVEBU kernel, out-of-tree `spi-gpio.ko`, custom hardware daemons, and Cockpit web management.
* **`nand-installer/`** — Builds a complete SquashFS + UBI NAND firmware image (`out/debian-trixie-ix4-300d-ubi.img`) along with standalone `uImage` and `uInitrd` artifacts for booting Debian directly from the onboard 1 GiB SLC NAND flash (`mtd3` / `mtd4`).
* **`docs/`** — Hardware specifications, pinouts, driver notes, and build/installation guides.

## Key Features Included

* **Patched Device Tree (`ix4-300d-dtb.patch`)**: Configures front-panel `74HC595` shift-register LEDs (`ix4-300d:hdd:amber`, `sys`, `sysfail`, `hddfail`, `power`), `ST7565R` 128×64 parallel GPIO LCD pinmux, `ADT7473` thermal/fan controller, and MTD partitions.
* **Custom Hardware Daemons**:
  * `ix4-fancontrol` — Temperature-driven PWM fan control using `ADT7473` and SATA `drivetemp` sensors.
  * `ix4-lcd` — Front-panel 128×64 status display service with `Select` / `Scroll` button menu and Cockpit plugin.
  * `ix4-ledd` — Front-panel status and drive activity/fault LED daemon.
* **Resilient Networking**: Bridged `br0` (`eth0` + `eth1`) using the factory U-Boot MAC (`ethaddr`), DHCP client first with automatic fallback to U-Boot static network variables (`ipaddr`, `netmask`, `gatewayip`).

## Documentation

* **[Hardware Reference (`docs/HARDWARE.md`)](docs/HARDWARE.md)** — SoC, memory, NAND/SATA/USB storage, Ethernet, I²C sensors, RTC, front-panel LCD/LED GPIO mappings, and MTD partition layout.
* **[Build & Installation Guide (`docs/BUILD.md`)](docs/BUILD.md)** — Prerequisites, building the HDD/SSD netboot installer and NAND UBI image, and U-Boot flashing/booting instructions.
