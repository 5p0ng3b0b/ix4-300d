# NAND Image Build Process (`nand-installer/build.sh`)

`nand-installer/build.sh` builds a complete, reproducible Debian 13 (`trixie`, `armhf`) SquashFS + OverlayFS UBI firmware image for the Lenovo / Iomega `ix4-300d` from an `x86_64` Debian/Ubuntu host (including WSL2).

## Host Prerequisites

Required host tools checked at step `[0/5]`:
* `mmdebstrap`, `qemu-arm-static` (`qemu-user-static` + `binfmt-support`)
* `arm-linux-gnueabihf-gcc`, `dtc`, `fdtget`, `fdtput`, `dpkg-deb`, `python3`
* `u-boot-tools` (`mkimage`), `squashfs-tools` (`mksquashfs`), `mtd-utils` (`mkfs.ubifs`, `ubinize`)
* `curl`, `wget`

## Build Pipeline Stages

### `[0/5]`–`[1/5]` Dependency Check & Workspace Reset
* Verifies all required cross-build and UBI/SquashFS utilities are present in `$PATH`.
* Cleans and recreates `src/`, `work/`, and `out/`.

### `[2/5]` Kernel & Device Tree Preparation
* Downloads the latest Bodhi `mvebu-tld` Linux kernel tarball (`bodhi-kernel.tar.bz2`) into `src/`.
* Downloads Debian `trixie` `armada-xp-lenovo-ix4-300d.dtb`, decompiles it via `dtc`, applies `source/ix4-300d-dtb.patch` (MTD partitions, parallel LCD GPIOs `mpp28`–`mpp40`, `spi-3` `74HC595` GPIOs `mpp25`/`mpp27`/`mpp47`, and `ix4-300d:hdd:amber`), and recompiles the DTB.

### `[3/5]` Custom Hardware Packages & Out-of-Tree `spi-gpio.ko`
Builds four `armhf` `.deb` packages into `src/` before `mmdebstrap` runs:
1. **`ix4-fancontrol`**: Compiles `source/ix4-fancontrol.c` and packages `/usr/sbin/ix4-fancontrol`, `/etc/ix4-fancontrol.conf`, and `ix4-fancontrol.service`.
2. **`ix4-lcd`**: Compiles `source/ix4-lcd.c` and packages `/usr/sbin/ix4-lcd`, `ix4-lcd.service`, and the Cockpit UI module under `/usr/share/cockpit/ix4-lcd/`.
3. **`ix4-leds`**: Compiles `source/ix4-ledd.c` and packages `/usr/sbin/ix4-ledd`, `/etc/ix4-led.conf`, and `ix4-ledd.service`.
4. **`ix4-spi-gpio`**: Extracts `linux-headers-*_armhf.deb` from Bodhi's kernel archive, builds host `fixdep`/`modpost`, and cross-compiles out-of-tree `spi-gpio.ko` (`CONFIG_SPI_GPIO_MODULE`) so the `74HC595` shift-register LEDs work on Bodhi's kernel.

### `[4/5]` RootFS Assembly (`mmdebstrap` + `scripts/customize_rootfs.sh`)
* Bootstraps a minimal Debian 13 (`trixie`, `armhf`) rootfs into `work/rootfs` using `mmdebstrap --variant=minbase`.
* Executes `scripts/customize_rootfs.sh` as a customize hook to:
  * Configure U-Boot environment access (`/etc/fw_env.config` for `mtd1`/`mtd2` at `0x0`, size `0x20000`).
  * Install initramfs hooks for SquashFS + OverlayFS NAND root (`overlayroot` on UBI `rootfs_data`) and HTTP RAM netboot (`netroot=` with a `320M` `/run/netroot` `tmpfs`).
  * Configure `br0` (`eth0` + `eth1` bridge) via `/usr/local/sbin/net-br0-up.sh` (DHCP first with U-Boot `ethaddr` MAC, falling back to U-Boot `ipaddr`/`netmask`/`gatewayip` if DHCP fails).
  * Configure flash-wear mitigations: volatile `journald` (`16M`), `tmpfs` mounts (`/tmp` `256M`, `/var/tmp` `32M`, `/var/log` `32M`), `zram-tools` (`60%`, `zstd`), `02_nocache` APT cache in `/tmp`, and `01_nodoc` `dpkg` exclusions.
  * Configure `trixie-backports` (`/etc/apt/sources.list.d/trixie-backports.sources`) pinned at `Pin-Priority: 100` so backported packages are never pulled automatically, only via explicit `apt-get install -t trixie-backports <pkg>`.
  * Add `/etc/udev/rules.d/80-auto-swap.rules` to automatically enable (`swapon -p 10`) any Linux swap partition detected on attached drives.
  * Install Bodhi's `linux-image-*_armhf.deb`, all four `ix4-*_armhf.deb` packages, Cockpit (`cockpit`, `cockpit-storaged`, `cockpit-files`, `cockpit-file-sharing`), and generate `initrd.img-$KVER` (`COMPRESS=xz`).

### `[5/5]` Image Packing (`out/`)
* Appends the patched `armada-xp-lenovo-ix4-300d.dtb` to `zImage-$KVER` and wraps it with `mkimage` into `out/uImage`.
* Wraps `initrd.img-$KVER` with `mkimage` into `out/uInitrd`.
* Compresses `work/rootfs` into `out/rootfs.squashfs` (`zstd` level 19, `256 KiB` block size).
* Packs `out/rootfs.squashfs` (static volume `rootfs`) + empty `rootfs_data` (`autoresize` dynamic UBIFS volume) into `out/debian-trixie-ix4-300d-ubi.img` (`2048` min I/O, `128 KiB` PEB).
