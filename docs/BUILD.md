# Build & Installation Guide (Debian 13 Trixie)

This guide covers building and installing Debian 13 (`trixie`, `armhf`) onto the Lenovo Iomega ix4-300d either via the TFTP HDD/SSD netboot installer (`hdd-netinstaller/`) or as a self-contained NAND SquashFS + UBI firmware image (`nand-installer/`).

## Host Prerequisites (`x86_64` Debian / Ubuntu / WSL2)
Install the required cross-build and image tools:
* `mmdebstrap`, `qemu-user-static`, `binfmt-support`
* `gcc-arm-linux-gnueabihf`, `device-tree-compiler`, `u-boot-tools`
* `squashfs-tools`, `mtd-utils`, `fakeroot`, `cpio`, `wget`, `curl`, `python3`

## Option A: HDD / SSD Installation (`hdd-netinstaller/`)
**Bootloader requirement:** Booting directly from HDD/SSD requires **stock U-Boot** (`2009.08`). The new U-Boot (`2026.10`) leaves PCIe disabled in NAND to avoid intermittent `MV78230-A0` MBus stalls, so it does not probe the `88SX7042` SATA controller directly.

1. **Build the TFTP netboot image:**
   * `cd hdd-netinstaller && ./build.sh`
   * Outputs `hdd-netinstaller/out/uImage_di_ix4_300d_trixie` (Debian Trixie netboot kernel + patched DTB + `adt7475.ko` fan module + preseed & hardware build scripts).
2. **Boot in U-Boot (`115200 8N1` UART0):**
   * Copy `uImage_di_ix4_300d_trixie` to your TFTP server root.
   * Run: `tftpboot 0x02000000 uImage_di_ix4_300d_trixie && ix4_patch_fdt 0x02000000 && bootm 0x02000000`
3. **Automated Install & Post-Config:**
   * Preseed automatically partitions `/dev/sda` (`sda1` `/boot` ext2, `sda2` `/` ext4 `rootssd`, `sda3` swap) and runs `files/configure.sh` inside the target chroot to install Bodhi's MVEBU kernel, `spi-gpio.ko`, `ix4-fancontrol`, `ix4-lcd`, `ix4-leds`, and Cockpit.

## Option B: NAND Flash Installation (`nand-installer/`)
**Bootloader requirement:** Installing and booting to NAND requires the **new U-Boot** (`2026.10`) with the `16 MiB` `kernel` (`mtd3`) and `ubi` (`mtd4`) partition layout.

1. **Build the NAND UBI firmware image:**
   * `cd nand-installer && ./build.sh`
   * Outputs `nand-installer/out/uImage`, `out/uInitrd`, `out/rootfs.squashfs`, and `out/debian-trixie-ix4-300d-ubi.img`.
2. **RAM Netboot Test (Non-Destructive):**
   * Serve `uImage`, `uInitrd`, and `rootfs.squashfs` via TFTP/HTTP and boot in RAM before writing to NAND.
3. **Flash to NAND (`mtd3` + `mtd4`):**
   * From U-Boot or Linux (`mtd-utils`), write `uImage` to `mtd3` (`0x00120000`) and flash `debian-trixie-ix4-300d-ubi.img` to `mtd4` (`0x01120000`) via `ubiformat /dev/mtd4 -f debian-trixie-ix4-300d-ubi.img`.
