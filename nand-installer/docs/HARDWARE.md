# Lenovo ix4-300d Hardware Components

## System Architecture
- **SoC**: Marvell Armada XP MV78230 (dual-core ARMv7 Cortex A9 @ 1.3 GHz)
- **RAM**: 512 MB DDR3 (2x Nanya NT5CB128M16FP-DI)

## Storage
- **NAND Flash**: Micron MT29F8G08ABABAWP or Samsung K9K8G08U0A (1 GiB SLC NAND)
- **SATA**: Marvell 88E1318-NNB2 4x SATA II 3Gb/s
- **USB**: 2× Rear USB 2.0 (EHCI) on SOC, 1× Front USB 3.0 (xHCI) Fresco Logic FL1009 PCIe-to-USB 3.0

## Network
- **Ethernet**: Marvell 88E1318-NNB2 2x RJ45 Gigabit Ethernet (10/100/1000 Mbps)

## I²C
- **Sensors**: ADT7473ARQZ temp sensor with PWM fan control
- **RTC**: PCF8563

## SPI
- **LCD display**: ST7565R 128x64 pixels
- GPIO lines for LCD display control:
- MOSI: MPP37 (SPI0)
- SCLK: MPP38 (SPI0) 
- CS0: MPP39 (SPI0)
- DC (A0): gpiochip0 line 18 (MPP18)
- RESET: gpiochip1 line 23 (MPP55)

## GPIO
- **LEDs**: 74HC595 shift register for LED control

## NAND Layout
- mtd0 (`0x00000000`): U-Boot (896 KiB)
- mtd1 (`0x000e0000`): U-Boot env (128 KiB)
- mtd2 (`0x00100000`): U-Boot env2 (128 KiB)
- mtd3 (`0x00120000`): Kernel (16 MiB)
- mtd4 (`0x00520000`): Rootfs (remaining ~1009 MiB SquashFS + UBIFS)

