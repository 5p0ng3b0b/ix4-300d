# Lenovo ix4-300d LED Configuration

## Overview
The Lenovo ix4-300d NAS implements 5 logical LEDs in software that map to only 3 physical hardware components. This sophisticated abstraction provides maximum flexibility while maintaining backward compatibility with existing software.

## Physical Hardware Components

1. **White Power LED** - Single color LED  
2. **Yellow/Red Bi-color HDD LED** - Can display off, red, yellow, or amber  
3. **Blue/Red Bi-color System LED** - Blue/red bi-color

## Software Implementation Details

The system implements 5 logical LEDs through sophisticated abstraction:

- `ix4-300d:power:white` (Power LED) - White
- `ix4-300d:hdd:amber` (HDD bi-color LED) - Yellow
- `ix4-300d:hddfail:red` (HDD bi-color LED) - Red
- `ix4-300d:sys:blue` (System bi-color LED) - Blue
- `ix4-300d:sysfail:red` (System bi-color LED) - Red

## Implementation Components

1. **Device Tree Patch** (`source/ix4-300d-dtb.patch`) - Correctly configures GPIOs with accurate color mappings for all LEDs, including proper bi-color LED configurations
2. **Driver Source Code** (`source/ix4-ledd.c`) - Implements complex LED state management through sysfs interface
3. **Configuration File** (`/etc/ix4-led.conf`) - Controls behavior of all 5 logical LEDs

## Design Rationale

This sophisticated approach provides maximum flexibility:
- Each color state can be independently controlled (off, red, yellow, amber for HDD LED)
- Maintains backward compatibility with existing software expecting 5 LEDs
- Efficient hardware use - only 3 physical components needed for full functionality
- Supports complex LED behaviors like blink and heartbeat

## Implementation Details

The device tree defines 5 separate LED entries (`power`, `sys`, `sysfail`, `hdd`, `hddfail`)
LEDs are controlled through the Linux gpio-leds framework using sysfs interface
The ix4-ledd daemon implements complex state logic and trigger modes for each LED
The HDD LED cannot be controlled by software. It is linked to sthe SATA controller chip

## Key Features

- **Bi-color LED Support**: The system treats bi-color LEDs as separate logical LEDs, allowing independent control of each color state
- **Hardware Efficiency**: Only 3 physical components are needed for full functionality 
- **Software Flexibility**: Complex LED behaviors (blink, heartbeat, etc.) are supported through the configuration file

## LED Sysfs Interface

All LEDs can be controlled via the standard Linux sysfs interface:
- `/sys/class/leds/ix4-300d:power:white`
- `/sys/class/leds/ix4-300d:hdd:amber` 
- `/sys/class/leds/ix4-300d:hddfail:red`
- `/sys/class/leds/ix4-300d:sys:blue`
- `/sys/class/leds/ix4-300d:sysfail:red`

The system provides both individual LED control and complex abstraction through the ix4-ledd daemon.