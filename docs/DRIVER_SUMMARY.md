# Lenovo ix4-300d Hardware Driver Summary

## System Overview
The Lenovo ix4-300d is a 4-bay network attached storage device based on the Marvell Armada XP MV78230 SoC (dual-core ARMv7 @ 1.3 GHz) with 512 MB DDR3 RAM and 1024 MiB SLC NAND flash.

## USB Controllers
- **USB 2.0 Host Controllers**: 2× Ports (Internal SoC EHCI)
  - Hardware: Marvell Armada XP internal USB 2.0 controller
  - Linux Driver: ehci-platform
  - Physical Ports: 2× USB 2.0 Type-A ports

- **USB 3.0 Host Controller**: 1× Port (PCIe xHCI)
  - Hardware: Fresco Logic FL1009 PCIe-to-USB 3.0 SuperSpeed host controller 
  - Linux Driver: xhci_hcd (xhci-pci)
  - Physical Port: 1× USB 3.0 Type-A port
  - Connection: PCIe lane connected to Armada XP's PCIe controller

## Fan Control Hardware
- **Temperature Sensor**: ADT7473ARQZ (Remote Thermal Monitor and Fan Controller) 
  - Controls PWM fan speeds based on CPU diode, local sensor, and drive bay temperatures
  - Supports up to 2 remote temperature sensors plus internal temperature monitoring
  - Interface: I²C bus connected to Marvell SoC

## LCD Display Hardware
- **Display**: ST7565R SPI Graphic LCD (128x64 pixels)
- **SPI Bus**: spidev0.0 on SPI0 controller
- **GPIO Connections**:
  - MOSI: MPP37
  - SCLK: MPP38  
  - CS0: MPP39
- **Control Signals**:
  - DC (A0): gpiochip0 line 18 (MPP18)
  - RESET: gpiochip1 line 23 (MPP55)
- **Backlight**: Hardwired always-on

## LED Controllers
- **LED Driver**: 74HC595 shift register via spi-gpio driver
- **LEDs**:
  - `ix4-300d:power:white` 
  - `ix4-300d:sys:blue/red` (bi-color)
  - `ix4-300d:hdd:amber/red` (bi-color)  
  - `ix4-300d:sysfail:red`
  - `ix4-300d:hddfail:red`

## Physical Hardware Configuration
- **Storage**: 4x SATA II drives with Marvell 88SX7042 controller
- **Network**: 2x Gigabit Ethernet ports (10/100/1000 Mbps)
- **Buttons**: 4 physical buttons for power, reset, select, and scroll functions

## Custom Debian Packages Built
1. `ix4-fancontrol` - Fan control daemon using ADT7473 sensor driver  
2. `ix4-lcd` - LCD display controller with ST7565R SPI driver
3. `ix4-leds` - LED controller using 74HC595 shift register

## Root Filesystem Details
- Built using mmdebstrap for Debian 13 (Trixie) armhf architecture
- Read-only SquashFS `/rom` overlay with writable UBIFS `/overlay`
- Custom daemon integration via systemd services