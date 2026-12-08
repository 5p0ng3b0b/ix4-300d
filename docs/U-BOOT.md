# U-Boot Guide (`ix4-300d`)

Images in `u-boot/prebuilt/` (`u-boot/build.sh` writes fresh `2026.10` builds to `u-boot/out/`):

| Image | Version | Size | Format | Use |
| --- | --- | --- | --- | --- |
| `u-boot-2009.08.kwb` | Stock `2009.08` | `814 KiB` | NAND `.kwb` | Booting Debian directly from HDD / SSD |
| `u-boot-2009.08.bin` | Stock `2009.08` | `735 KiB` | Headerless `.bin` | RAM payload only (do not flash to `mtd0`) |
| `u-boot-2026.10-with-spl.kwb` | Custom `2026.10` | `707 KiB` | NAND `.kwb` | Installing and booting Debian on NAND, or UART0 `kwboot` |
| `u-boot-2026.10.bin` | Custom `2026.10` | `643 KiB` | Headerless `.bin` | RAM payload only (do not flash to `mtd0`) |

## Which one to use
* **HDD / SSD (`hdd-netinstaller/`):** Requires `u-boot-2009.08.kwb` for direct SATA boot.
* **NAND (`nand-installer/`):** Requires `u-boot-2026.10-with-spl.kwb` with the `16 MiB` `kernel` (`mtd3`) and `ubi` (`mtd4`) layout.
* **`u-boot-2026.10-with-spl.kwb` and SATA:** PCIe stays disabled in NAND to avoid intermittent `MV78230-A0` MBus stalls, so it does not probe the Marvell `88SX7042` SATA controller directly.

## Image format
* `.kwb` files carry a Marvell `kwbimage` header for NAND (`mtd0`) and `kwboot`. Do not run U-Boot `go` on a `.kwb`.
* `.bin` files are headerless payloads. Never write a `.bin` to `mtd0` — the Armada XP BootROM will not boot it.

## Upgrade / downgrade via TFTP
1. Connect `3.3V` TTL UART0 on `CN9` (facing the front: right-hand mainboard, middle of the top edge; left to right: pin 1 `VCC` — leave disconnected, pin 2 `TX`, pin 3 `GND`, pin 4 `RX`; 3.3V TTL at `115200 8N1` — the adjacent jumper only changes pin 1 `VCC`, not `TX`/`RX`) (`115200 8N1`). Do not do this blind over SSH.
2. Keep an untouched `mtd0` backup and a `printenv` dump (`ethaddr`, `eth1addr`, IP settings) off the NAS.
3. Copy the target `.kwb` to your TFTP server root — rename `u-boot-2026.10-with-spl.kwb` to `u-boot-with-spl.kwb` or `u-boot-2009.08.kwb` to `u-boot.kwb` — and run in U-Boot:

```text
setenv ipaddr <nas-ip>
setenv serverip <tftp-server-ip>

# Upgrade
tftpboot 0x02000000 u-boot-with-spl.kwb
nand erase 0x0 0xe0000
nand write 0x02000000 0x0 $filesize
reset

# Downgrade
tftpboot 0x02000000 u-boot.kwb
nand erase 0x0 0xe0000
nand write 0x02000000 0x0 $filesize
reset
```

## Upgrade / downgrade via USB

Use one of the **rear USB 2.0** ports (SoC `EHCI`). The front **USB 3.0** port (`NEC / Renesas uPD720200`) cannot be used in U-Boot, regardless of U-Boot version.

1. Connect `3.3V` TTL UART0 on `CN9` (facing the front: right-hand mainboard, middle of the top edge; left to right: pin 1 `VCC` — leave disconnected, pin 2 `TX`, pin 3 `GND`, pin 4 `RX`; 3.3V TTL at `115200 8N1` — the adjacent jumper only changes pin 1 `VCC`, not `TX`/`RX`) (`115200 8N1`) and keep an off-box `mtd0` backup plus `printenv`.
2. Copy the target `.kwb` to partition `1` of a `FAT32` USB stick — rename `u-boot-2026.10-with-spl.kwb` to `u-boot-with-spl.kwb` or `u-boot-2009.08.kwb` to `u-boot.kwb`.
3. Plug into a rear USB 2.0 port and run in U-Boot:

```text
usb reset
fatls usb 0:1

# Upgrade
fatload usb 0:1 0x02000000 u-boot-with-spl.kwb
nand erase 0x0 0xe0000
nand write 0x02000000 0x0 $filesize
reset

# Downgrade
fatload usb 0:1 0x02000000 u-boot.kwb
nand erase 0x0 0xe0000
nand write 0x02000000 0x0 $filesize
reset
```

* Using `ext2` instead of `FAT32`? Swap `fatls` / `fatload` for `ext2ls` / `ext2load` (same arguments).
* `usb reset` initializes USB if needed and rescans (unlike `usb start`, which is a no-op once USB is up), so it handles plugging in or swapping a stick.
* If `usb 0:1` misses, check `usb storage` and `fatls usb 0:1` before erasing `mtd0`.
* USB only replaces TFTP as the transport — Armada XP BootROM still boots U-Boot from NAND (`mtd0`), not off a USB stick.

## Checks and caveats
* Verify `Bytes transferred` (TFTP) or load output (USB) completed and `$filesize <= 0xe0000` (`833536` bytes / `0xcb800` for `u-boot-2009.08.kwb`; `~707 KiB` range for `u-boot-2026.10-with-spl.kwb`).
* Do not `reset` if `nand erase` or `nand write` reports an error — re-run while U-Boot is still running in RAM.
* Switching between `2009.08` and `2026.10` commonly triggers a bad-CRC fallback to default env. Inspect `printenv`, restore `ethaddr` / `eth1addr` and network settings if needed, then run `saveenv`.
* Because `mtd3` onward differs between the two tables, switching U-Boot alone does not make the other OS target boot.

## Building from source (`2026.10`)
`u-boot/build.sh` builds `2026.10` from the upstream tarball:
* Caches the tarball and unpacks `u-boot-v2026.10/` under `u-boot/work/`.
* Applies the patches in `u-boot/patches/` in order.
* Compiles `lenovo_ix4_300d_defconfig` with `arm-linux-gnueabihf-` and writes `u-boot-2026.10-with-spl.kwb` and `u-boot-2026.10.bin` to `u-boot/out/`.
* Test fresh builds in RAM with `rubt` before copying into `u-boot/prebuilt/` or flashing `mtd0` (`rubt` skips BootROM and SPL).

## Recovery
* If `mtd0` is bad, boot `u-boot-2026.10-with-spl.kwb` over UART0 with `kwboot` and re-flash `mtd0`.

## NAND partition layouts

Both layouts share `mtd0`–`mtd2` (`128 KiB` / `0x00020000` eraseblock), so switching U-Boot does not move the bootloader or environment slots.

### Stock firmware layout (`2009.08` / Linux `3.2.40`)

| Device | Offset | Size | Human size | Name |
| --- | --- | --- | --- | --- |
| `mtd0` | `0x00000000` | `0x000e0000` | `896 KiB` | `uboot` |
| `mtd1` | `0x000e0000` | `0x00020000` | `128 KiB` | `env` |
| `mtd2` | `0x00100000` | `0x00020000` | `128 KiB` | `env2` |
| `mtd3` | `0x00120000` | `0x00400000` | `4 MiB` | `zImage` |
| `mtd4` | `0x00520000` | `0x00400000` | `4 MiB` | `initrd` |
| `mtd5` | `0x00920000` | `0x3f200000` | `1010 MiB` | `boot` |
| `mtd6` | `0x00000000` | `0x40000000` | `1024 MiB` | `flash` (whole-chip alias) |

* `0x00920000 + 0x3f200000 = 0x3fb20000`, leaving `0x004e0000` (`4.875 MiB`) at the top of the `1 GiB` NAND for the bad-block table.
* Mainline `armada-xp-lenovo-ix4-300d.dts` keeps the `mtd0`–`mtd5` boundaries (`u-boot` / `u-boot-env` labels) without the `mtd6` whole-chip alias.

### Custom NAND layout (`2026.10` / `nand-installer/`)

| Device | Offset | Size | Human size | Name |
| --- | --- | --- | --- | --- |
| `mtd0` | `0x00000000` | `0x000e0000` | `896 KiB` | `u-boot` |
| `mtd1` | `0x000e0000` | `0x00020000` | `128 KiB` | `u-boot-env` |
| `mtd2` | `0x00100000` | `0x00020000` | `128 KiB` | `u-boot-env2` |
| `mtd3` | `0x00120000` | `0x01000000` | `16 MiB` | `kernel` |
| `mtd4` | `0x01120000` | `0x3eee0000` | `~1006 MiB` | `ubi` |

* Replaces stock `mtd3`–`mtd5` because modern kernels outgrow the `4 MiB` `zImage` partition.

## `ix4_patch_fdt`

Patches a Linux device tree in RAM before U-Boot `2026.10` hands control to the Linux kernel:

* **Why it exists:** Stock U-Boot `2009.08` leaves Armada XP internal registers at `0xd0000000`, and many prebuilt/appended DTBs expect that mapping. U-Boot `2026.10` leaves them at `0xf1000000`. Without rewriting `/soc/ranges`, the kernel faults or misses on-chip peripherals (including serial) early in boot.
* **What it patches:** Rewrites `/soc/ranges` from `0xd0000000` to `0xf1000000` and populates the Ethernet MACs from the SoC eFuse.
* **Why `CONFIG_OF_BOARD_SETUP` is not enough:** `ft_board_setup()` only runs when a standalone `.dtb` is passed to `bootm`/`bootz`. Appended-DTB (`zImage`+`dtb`) files and multi-part `uImage` bundles bypass it.
* **Standalone `.dtb`:** `tftpboot 0x01000000 zImage && tftpboot 0x02800000 ix4-300d.dtb && ix4_patch_fdt 0x02800000 && bootz 0x01000000 - 0x02800000`
* **Multi-part `uImage` (`mkimage -T multi`, kernel+dtb+initrd):** `tftpboot 0x06000000 image.uImage && ix4_patch_fdt 0x06000000 && bootm 0x06000000`
* **Appended-DTB (`zImage`+`dtb`):** `tftpboot 0x04000000 zImage && ix4_patch_fdt 0x04000000 $filesize && bootz 0x04000000`
* **When it is safe to skip:** Only if the kernel uses a standalone `.dtb` that already maps `/soc/ranges` to `0xf1000000` and you do not rely on it for eFuse MAC fixups.
