# Stock LenovoEMC LifeLine Firmware Tools (`ix4-300d` / `h4c`)

Userspace tools for decrypting, unpacking, modifying, and repacking stock LenovoEMC LifeLine firmware images (such as `h4c-4.1.414.34909.tgz`) without requiring `sudo` or loop mounts.

## Firmware Archive Structure

Stock `.tgz` firmware updates are gzipped tar archives encrypted with OpenSSL AES-128-CBC (`-md md5`, passphrase `EMCNTGSOHO`). Inside the outer archive:

| File | Format | Description |
| :--- | :--- | :--- |
| `zImage` | U-Boot legacy `uImage` (`Linux-3.2.40`) | Stock Marvell MV78230 ARM kernel (`Load Address: 0x00008000`) |
| `initrd` | U-Boot legacy `uImage` (`bzip2` + `ext2` rev 1) | Early userspace ramdisk (`linuxrc`, `mount_images.sh`, recovery imager scripts) |
| `apps` | `ext2` rev 0 filesystem (`1024`-byte blocks) | Main LifeLine OS root/application filesystem (`/usr/local/cfg/Firmware.xml`, `config.gz`, web UI, services) |
| `oem` | Squashfs 4.0 (`gzip`, `131072`-byte blocks) | OEM branding and model-specific overrides |
| `upgrade.xml` | XML manifest | Image sizes, MD5 checksums, RSA signatures (`upg_private.key`), and upgrade phase hooks |
| `*.md5` | ASCII MD5 digest | Companion checksums (`zImage.md5`, `initrd.md5`, `apps.md5`, `oem.md5`) checked by the USB recovery imager |

## Required Host Packages

Install standard userspace filesystem and archive utilities on Debian/Ubuntu:

```sh
sudo apt update && sudo apt install -y openssl e2fsprogs squashfs-tools u-boot-tools zip unzip
```

## Extracting Firmware (`extract.sh`)

> **Download Stock Firmware:** You can download the original `h4c-4.1.414.34909.tgz` archive and its `.sha256` checksum from the **Releases** section of this repository (tag `stock-4.1.414.34909`).

Place the encrypted `.tgz` archive (e.g., `h4c-4.1.414.34909.tgz`) in `stock/` and run:

```sh
./stock/extract.sh
```

You can also pass an explicit archive path:

```sh
./stock/extract.sh /path/to/h4c-4.1.414.34909.tgz
```

`extract.sh` performs the following steps into `stock/extracted/`:
1. Decrypts and unpacks the outer `.tgz` into `stock/extracted/firmware/`.
2. Verifies `apps.md5`, `initrd.md5`, `oem.md5`, and `zImage.md5`.
3. Unpacks `apps` (`ext2`) into `stock/extracted/apps/` via `debugfs`.
4. Unpacks `oem` (Squashfs 4.0) into `stock/extracted/oem/` via `unsquashfs`.
5. Strips the 64-byte U-Boot header from `initrd`, decompresses the `bzip2` stream to `stock/extracted/firmware/initrd.ext2`, and unpacks it into `stock/extracted/initrd/` via `debugfs`.

## Repacking Firmware (`repack.sh`)

After modifying files under `stock/extracted/apps/`, `stock/extracted/oem/`, `stock/extracted/initrd/`, or replacing `stock/extracted/firmware/zImage`, rebuild the firmware archive with:

```sh
./stock/repack.sh
```

This outputs `stock/out/h4c-4.1.414.34909-custom.tgz` with updated `.md5` companion files and `upgrade.xml` MD5/size fields.

## Validating Firmware (`validate_fw.sh`)

Validate any stock or repacked LifeLine firmware archive:

```sh
./stock/validate_fw.sh
```

Or pass an explicit archive:

```sh
./stock/validate_fw.sh stock/out/h4c-4.1.414.34909-custom.tgz
```

`validate_fw.sh` verifies decryption, core component presence, `.md5` sidecar checksums, `upgrade.xml` image hashes and sizes, and U-Boot/Squashfs/ext2 magic headers.

### Building a FAT32 USB Recovery Image

To also generate a bootable USB recovery zip (`stock/out/h4c-4.1.414.34909-usb-recovery.zip`) compatible with the stock U-Boot USB recovery mode:

```sh
./stock/repack.sh --usb
```

Optional flags for `--usb`:
- `--noreinstall`: Adds `emctools/h4c_images/noreinstall` to preserve existing device configuration.
- `--noextraction`: Adds `emctools/h4c_images/noextraction` to retain temporary extraction directories during recovery.

### Using the USB Recovery Stick

1. Format a USB flash drive as **FAT32** (MBR partition table) and extract the contents of `stock/out/h4c-4.1.414.34909-usb-recovery.zip` to the root of the drive (`images/` and `emctools/`).
2. Remove internal SATA drives if you want to preserve existing array data.
3. With the NAS powered off, insert the USB drive into a rear USB port, hold the rear **Reset** button, press **Power**, and release **Reset** once the recovery boot begins.
4. Wait ~10 minutes until the recovery completes and the unit powers down automatically, then remove the USB drive before booting normally.
