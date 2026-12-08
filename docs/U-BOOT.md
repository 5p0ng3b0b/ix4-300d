# U-Boot Guide (`ix4-300d`)

Images in `u-boot/`:

| Image | Version | Size | Format | Use |
| --- | --- | --- | --- | --- |
| `u-boot-2011.12.kwb` | Stock `2011.12` | `814 KiB` | NAND `.kwb` | Booting Debian directly from HDD / SSD |
| `u-boot-2011.12.bin` | Stock `2011.12` | `735 KiB` | Headerless `.bin` | RAM payload only (do not flash to `mtd0`) |
| `u-boot-2026.10-with-spl.kwb` | Custom `2026.10` | `705 KiB` | NAND `.kwb` | Installing and booting Debian on NAND, or UART0 `kwboot` |
| `u-boot-2026.10.bin` | Custom `2026.10` | `641 KiB` | Headerless `.bin` | RAM payload only (do not flash to `mtd0`) |

## Which one to use
* **HDD / SSD (`hdd-netinstaller/`):** Requires `u-boot-2011.12.kwb` for direct SATA boot.
* **NAND (`nand-installer/`):** Requires `u-boot-2026.10-with-spl.kwb` with the `16 MiB` `kernel` (`mtd3`) and `ubi` (`mtd4`) layout.
* **`u-boot-2026.10-with-spl.kwb` and SATA:** PCIe stays disabled in NAND to avoid intermittent `MV78230-A0` MBus stalls, so it does not probe the Marvell `88SX7042` SATA controller directly.

## Image format
* `.kwb` files carry a Marvell `kwbimage` header for NAND (`mtd0`) and `kwboot`. Do not run U-Boot `go` on a `.kwb`.
* `.bin` files are headerless payloads. Never write a `.bin` to `mtd0` — the Armada XP BootROM will not boot it.

## NAND bootloader and env offsets
* `mtd0` (`0x00000000`, `896 KiB`): `u-boot`
* `mtd1` (`0x000e0000`, `128 KiB`): `u-boot-env`
* `mtd2` (`0x00100000`, `128 KiB`): `u-boot-env2`

## Upgrade / downgrade via TFTP
1. Connect `3.3V` TTL UART0 on `J6` (`115200 8N1`). Do not do this blind over SSH.
2. Keep an untouched `mtd0` backup and a `printenv` dump (`ethaddr`, `eth1addr`, IP settings) off the NAS.
3. Put the target `.kwb` in your TFTP server root and run in U-Boot:

setenv ipaddr <nas-ip>
setenv serverip <tftp-server-ip>

# Upgrade to 2026.10 (NAND):
tftpboot 0x02000000 u-boot-2026.10-with-spl.kwb

# Or downgrade to 2011.12 (direct HDD / SSD):
# tftpboot 0x02000000 u-boot-2011.12.kwb

nand erase 0x0 0xe0000
nand write 0x02000000 0x0 $filesize
reset

## Checks and caveats
* Verify `Bytes transferred` completed and `$filesize <= 0xe0000` (`833536` bytes / `0xcb800` for `u-boot-2011.12.kwb`; `~705 KiB` range for `u-boot-2026.10-with-spl.kwb`).
* Do not `reset` if `nand erase` or `nand write` reports an error — re-run while U-Boot is still running in RAM.
* Switching between `2011.12` and `2026.10` commonly triggers a bad-CRC fallback to default env. Inspect `printenv`, restore `ethaddr` / `eth1addr` and network settings if needed, then run `saveenv`.
* `2011.12` and `2026.10` do not assume the same `mtd3` / `mtd4` partition layout, so changing U-Boot alone does not make the other OS target boot.

## Recovery
* If `mtd0` is bad, boot `u-boot-2026.10-with-spl.kwb` over UART0 with `kwboot` and re-flash `mtd0`.
