# Lenovo Iomega ix4-300d Hardware Reference

## System Architecture
- **SoC**: Marvell Armada XP MV78230 (dual-core ARMv7 Cortex-A9 @ 1.33 GHz)
- **RAM**: 512 MB DDR3 (2x Nanya `NT5CB128M16FP-DI`)
- **Serial Console (`J6`)**: 4-pin 3.3V TTL UART0 (`115200 8N1`)

## Storage & Network
- **NAND Flash**: 1 GiB SLC NAND (Micron `MT29F8G08ABABAWP` or Samsung `K9K8G08U0A`)
- **SATA**: Marvell `88SX7042` 4-port PCIe SATA II `3 Gb/s` controller (`11ab:7042`, rev `02`)
- **USB**: 2x Rear USB 2.0 (SoC EHCI) + 1x Front USB 3.0 (NEC / Renesas `uPD720200`, `1033:0194`, rev `03`)
- **Ethernet**: Dual Gigabit Ethernet (`eth0`, `eth1`) via Marvell `88E1318-NNB2` RGMII PHYs

## I2C Bus & Front Panel
- **I2C Devices**: `ADT7473ARQZ` thermal/fan sensor (`0x2e`), Atmel `24C64` EEPROM (`0x50`), NXP `PCF8563` RTC (`0x51`)
- **LCD & Controls**: `ST7565R` 128x64 monochrome LCD and front panel buttons (Select, Scroll, Power, Reset)
- **LEDs**: Controlled via `74HC595` shift register (Power, Sys, Sysfail, HDD, HDDFail)

## NAND Partition Layout (`mtdparts`)
- `mtd0` (896 KiB): `u-boot`
- `mtd1` (128 KiB): `u-boot-env`
- `mtd2` (128 KiB): `u-boot-env2`
- `mtd3` (16 MiB): `kernel`
- `mtd4` (~1006 MiB): `ubi` (RootFS)
