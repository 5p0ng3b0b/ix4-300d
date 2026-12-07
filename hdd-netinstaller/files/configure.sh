#!/bin/bash
# IX4-300D debian configuration script
# This is called from the preseed.cfg file
# Note: script is designed to be executed within a chroot environment.

[ "$(id -u)" -eq 0 ] && [ "$(uname -m)" = "armv7l" ] || { echo "Error: configure.sh must run as root inside the armv7l ix4-300d target chroot."; exit 1; }

# Suppress chroot apt warnings.
echo 'debconf debconf/frontend select Noninteractive'|debconf-set-selections
echo "Apt::Cmd::Disable-Script-Warning true;">/etc/apt/apt.conf.d/90disablescriptwarning
export DEBIAN_FRONTEND=noninteractive

# Define global variables
DTB='armada-xp-lenovo-ix4-300d.dtb'

# Define functions
config_busybox() { # Setup symlinks for busybox commands
    local OPWD="$PWD" CMD
    cd "$(dirname "$(which busybox)")" || return
    for CMD in $(busybox --list); do [ ! -f "$CMD" ] && ln -s busybox "$CMD"; done
    cd "$OPWD" || return; }

addline() { # Add specified text to line end of file if the text line is not already present
    grep -qF -- "$1" "$2" || echo "$1" >> "$2"; }

fix_cpu() { # Trap unaligned memory access
    printf "#!/bin/sh\n" > /etc/rc.local
    addline "echo 3 > /proc/cpu/alignment" /etc/rc.local
    chmod +x /etc/rc.local; }

silent_apt() { # Install a package silently
    DEBIAN_FRONTEND=noninteractive apt-get "$1" -qq -y "$2" < /dev/null > /dev/null; }

check_pkg() { # Check a package and add/remove if necessary by preceeding with + or -
    case "$1" in
      "+") echo -n "Checking $2 is installed..... "; [ ! "$(apt --installed list 2>/dev/null | grep "$2")" ] && silent_apt install "$2"; echo "OK" ;;
      "-") echo -n "Checking $2 is not installed..... "; [ "$(apt --installed list 2>/dev/null | grep "$2")" ] && silent_apt remove "$2"; echo "OK" ;;
    esac; }

patch_dtb() { # Patch kernel dtb file using patch file from installer initramfs
    local DTB_FILE="$1" BOOT_DIR="/boot" PATCH_FILE="/tmp/ix4-hw/source/ix4-300d-dtb.patch"
    if [ -f "$DTB_FILE" ] && [ -f "$PATCH_FILE" ]; then
        check_pkg + device-tree-compiler
        local DTS_FILE="${DTB_FILE%.dtb}.dts"
        dtc -q -I dtb -O dts "$DTB_FILE" -o "$DTS_FILE"
        patch -s -p0 < "$PATCH_FILE"
        dtc -q -I dts -O dtb "$DTS_FILE" -o "$DTB_FILE"
        rm -f "$DTS_FILE"; cp "$PATCH_FILE" "$BOOT_DIR/"
    fi; }

fix_firmware() { # Install missing proprietary firmware files to remove annoying warnings
    mkdir -p /lib/firmware/imx/sdma
    local URL_SRC='https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/imx/sdma'
    wget -q --show-progress --progress=bar:force -O /lib/firmware/imx/sdma/sdma-imx6q.bin "${URL_SRC}/sdma-imx6q.bin"
    wget -q --show-progress --progress=bar:force -O /lib/firmware/imx/sdma/sdma-imx7d.bin "${URL_SRC}/sdma-imx7d.bin"; }

config_mtd() { # Create /etc/fw_env.config file to enable rw access to u-boot env
    check_pkg + mtd-utils
    cat << 'EOMTD' > /etc/fw_env.config
/dev/mtd1 0x0 0x20000 0x20000
/dev/mtd2 0x0 0x20000 0x20000
EOMTD
}

config_net() { # Configure default ethernet settings as dhcp client
               # Fallback to u-boot environment static defaults if dhcp server not found
    check_pkg + bridge-utils
    cp /etc/network/interfaces /etc/network/interfaces.bak
    cat << 'EONET' > /etc/network/interfaces
# This file describes the network interfaces available on your system
# and how to activate them. For more information, see interfaces(5).
source /etc/network/interfaces.d/*
# The loopback network interface
auto lo
iface lo inet loopback
# The primary network interfaces
iface eth0 inet manual
iface eth1 inet manual
# Bridge setup
auto br0
iface br0 inet manual
    pre-up ip addr flush dev eth0 || true
    pre-up ip addr flush dev eth1 || true
    bridge_ports eth0 eth1
    up /usr/local/sbin/net-br0-up.sh
    down dhclient -r br0 2>/dev/null || true; ip addr flush dev br0 || true
EONET
    mkdir -p /usr/local/sbin
    cat << 'EONETUP' > /usr/local/sbin/net-br0-up.sh
#!/bin/sh
MAC=$(fw_printenv -n ethaddr 2>/dev/null || cat /sys/class/net/eth0/address)
[ -n "$MAC" ] && ip link set dev br0 address "$MAC" 2>/dev/null || true
ip link set dev br0 up

if dhclient -1 -timeout 10 br0 2>/dev/null && ip -4 addr show br0 | grep -q 'inet '; then
    exit 0
fi

# Fallback to U-Boot environment IP settings if DHCP fails
IP=$(fw_printenv -n ipaddr 2>/dev/null)
MASK=$(fw_printenv -n netmask 2>/dev/null)
GW=$(fw_printenv -n gatewayip 2>/dev/null || fw_printenv -n serverip 2>/dev/null)
[ -z "$MASK" ] && MASK="255.255.255.0"

if [ -n "$IP" ]; then
    ip addr add "$IP/$MASK" dev br0 2>/dev/null || true
    [ -n "$GW" ] && ip route replace default via "$GW" dev br0 2>/dev/null || true
fi
EONETUP
    chmod 755 /usr/local/sbin/net-br0-up.sh; }

config_ssh() { # Configure ssh access to allow root and generate key pair
    sed -i '/^s.*motd.so/s/^/#/' /etc/pam.d/sshd
    sed -i -e '/^s.*motd.so/s/^/#/' -e '/^s.*lastlog.so/s/^/#/' '/etc/pam.d/login'
    local CFG='/etc/ssh/sshd_config'
    sed -i -e '/^PrintLastLog/s/yes/no/' -e '/^PrintMotd/s/yes/no/' "$CFG"
    sed -i -e 's/^#\(PermitRootLogin\)/\1/' -e 's/\(^PermitRootLogin\).*/\1 yes/' "$CFG"
    sed -i -e 's/^#\(PermitEmptyPasswords\)/\1/' -e '/^PermitEmptyPasswords/s/yes/no/' "$CFG"
    local CFG='/etc/ssh/ssh_config'
    addline "HashKnownHosts" "$CFG"
    sed -i -e 's/^#\(HashKnownHosts\)/\1/' -e 's/\(^HashKnownHosts\).*/\1 yes/' "$CFG"
    addline "StrictHostKeyChecking" "$CFG"
    sed -i -e 's/^#\(StrictHostKeyChecking\)/\1/' -e 's/\(^StrictHostKeyChecking\).*/\1 accept-new/' "$CFG"
    ssh-keygen -A; mkdir -p /run/sshd; /usr/sbin/sshd || true; }

config_zram() { # Configue and enable zram
    check_pkg + zram-tools
    sed -i 's/^PERCENT.*/PERCENT=60/' /etc/default/zramswap
    sed -i 's/^ALGO.*/ALGO=zstd/' /etc/default/zramswap; }

config_hw() { # Build and install packages for custom hardware access/control (fan/leds/lcd/temp sensors)
    check_pkg + gcc; check_pkg + libc6-dev; check_pkg + i2c-tools; check_pkg + gpiod
    cat << 'EOMOD' > /etc/modules
# Adapter drivers
i2c_mv64xxx
# Chip drivers
adt7475
# Hard disk temperature
drivetemp
EOMOD
    if [ -d /tmp/ix4-hw/scripts ]; then
        mkdir -p /tmp/ix4-debs
        chmod +x /tmp/ix4-hw/scripts/build_ix4-*.sh
        /tmp/ix4-hw/scripts/build_ix4-fancontrol.sh /tmp/ix4-debs
        /tmp/ix4-hw/scripts/build_ix4-lcd.sh /tmp/ix4-debs
        /tmp/ix4-hw/scripts/build_ix4-leds.sh /tmp/ix4-debs
        check_pkg - fancontrol
        dpkg -i /tmp/ix4-debs/ix4-*.deb || apt-get -f install -y
        rm -rf /tmp/ix4-debs
    fi
}

config_journald() { # Limit journal size to 32Mb
    mkdir -p /etc/systemd/journald.conf.d
    printf '%s\n' '[Journal]' 'SystemMaxUse=32M' > /etc/systemd/journald.conf.d/size.conf
}

add_bohdi_kernel() { # Download and install latest kernel from https://forum.doozan.com/read.php?2,32146
    check_pkg + curl; check_pkg + wget; check_pkg + u-boot-tools; check_pkg + initramfs-tools; check_pkg + zstd
    local KURL KNAME OPWD KVER KMAJ_MIN HDIR FILE DEB_BASE BOOT_DIR
    BOOT_DIR="/boot"; OPWD="$PWD"; cd "$BOOT_DIR" || return
    KURL=$(curl -s 'https://forum.doozan.com/read.php?2,32146'|grep "dropbox.com"|grep "linux"|cut -d'"' -f2|head -n1|sed 's|\&amp;|\&|g'|sed 's|dl=0|dl=1|')
    KNAME=$(echo "$KURL"|sed -e's|.*\/||' -e's|?.*||')
    KVER=$(echo "$KNAME" | sed -e 's/^linux-//' -e 's/-bodhi\.tar\.bz2$//')
    DEB_BASE='https://deb.debian.org/debian/dists/trixie/main/installer-armhf/current/images'
    # Download and unpack bodhi kernel package bundle
    wget -q --show-progress --progress=bar:force -O "$BOOT_DIR/$KNAME" "$KURL" 2>&1; tar -xjf "$KNAME"
    # Install bodhi kernel packages
    dpkg -i linux-image-*_armhf.deb linux-headers-*_armhf.deb
    # Patch bodhi dtb with ix4-300d hardware io
    #tar -xf "linux-dtb-$KVER.tar"; find dts -type f ! -name "$DTB" -delete; patch_dtb "$BOOT_DIR/dtb/$DTB"
    # We will download & patch dtb from debian instead of bodhi version above
    curl -fsSL "$DEB_BASE/device-tree/$DTB" -o "$BOOT_DIR/$DTB"; patch_dtb "$BOOT_DIR/$DTB"
    # Build out-of-tree spi-gpio.ko for 74HC595 front-panel LEDs
    KMAJ_MIN=$(printf '%s' "$KVER" | grep -oE '^[0-9]+\.[0-9]+')
    HDIR="/usr/src/linux-headers-$KVER"
    if [ -d "$HDIR" ]; then
        mkdir -p /tmp/spi-gpio
        for FILE in spi-gpio.c spi-bitbang.c spi-bitbang-txrx.h; do
            curl -fsSL "https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git/plain/drivers/spi/$FILE?h=v$KMAJ_MIN" -o "/tmp/spi-gpio/$FILE" \
              || curl -fsSL "https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git/plain/drivers/spi/$FILE" -o "/tmp/spi-gpio/$FILE"
        done
        printf 'obj-m += spi-gpio.o\nccflags-y += -DCONFIG_SPI_GPIO_MODULE\n' > /tmp/spi-gpio/Makefile
        make -C "$HDIR" M=/tmp/spi-gpio KBUILD_IGNORE_COMPILER_MISMATCH=1 PAHOLE=false modules >/dev/null 2>&1 || true
        if [ -f /tmp/spi-gpio/spi-gpio.ko ]; then
            mkdir -p "/lib/modules/$KVER/kernel/drivers/spi"
            cp -f "/tmp/spi-gpio/spi-gpio.ko" "/lib/modules/$KVER/kernel/drivers/spi/"
            depmod -a "$KVER"
            update-initramfs -u -k "$KVER"
        fi
        rm -rf /tmp/spi-gpio
    fi
    # Make symlinks & create u-boot kernel & initramfs
    ln -sf "vmlinuz-$KVER" vmlinuz; ln -sf "zImage-$KVER" zImage; ln -sf "initrd.img-$KVER" initrd.img
    cp -a "$BOOT_DIR/zImage-$KVER" "$BOOT_DIR/zImage.fdt"; cat "$BOOT_DIR/$DTB" >> "$BOOT_DIR/zImage.fdt"
    mkimage -q -A arm -O linux -T kernel -C none -a 0x00008000 -e 0x00008000 \
    -n "Linux-$KVER" -d "$BOOT_DIR/zImage.fdt" "uImage"
    mkimage -q -A arm -O linux -T ramdisk -C gzip -a 0x00000000 -e 0x00000000 \
    -n "initramfs-$KVER" -d "$BOOT_DIR/initrd.img-$KVER" "$BOOT_DIR/uInitrd"
    # Cleanup
    rm -rf "$BOOT_DIR/dts" "$BOOT_DIR/zImage.fdt" "$BOOT_DIR/"*.tar "$BOOT_DIR/"*.bz2 "$BOOT_DIR/"*.deb
    cd "$OPWD" || return
}

add_backports() { # Add backport repo and prioritise
    cat << 'EOBP' > /etc/apt/sources.list.d/trixie-backports.sources
Types: deb
URIs: https://deb.debian.org/debian
Suites: trixie-backports
Components: main contrib non-free-firmware
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
Enabled: yes
EOBP
    cat << 'EOPIN' > /etc/apt/preferences.d/99debian-backports
Package: *
Pin: release a=stable-backports
Pin-Priority: 900
EOPIN
    apt-get update; apt-get upgrade -y; apt-get autoremove -y; }

add_45drives() { # Add 45Drives repo for cockpit module installation
    curl -sSL https://repo.45drives.com/setup -o /tmp/setup-45drives.sh
    bash /tmp/setup-45drives.sh
    rm -f /tmp/setup-45drives.sh; }

install_cockpit() { # Install cockpit server web admin and modules (uses port 9090)
    add_45drives
    DEBIAN_FRONTEND=noninteractive apt-get install -qq -y --no-install-recommends cockpit cockpit-storaged cockpit-files < /dev/null
    DEBIAN_FRONTEND=noninteractive apt-get install -qq -y --no-install-recommends cockpit-file-sharing < /dev/null || true
    sed -i 's/root/#root/' /etc/cockpit/disallowed-users
    systemctl restart cockpit || true; }

trim_apt() { # Remove and disable apt cache. man pages and docs.
    cat << 'EOCACHE' > /etc/apt/apt.conf.d/02_nocache
Dir::Cache "var/cache/apt";
Dir::Cache::archives "archives/";
EOCACHE
    cat << 'EODOC' > /etc/dpkg/dpkg.cfg.d/01_nodoc
path-exclude=/usr/share/locale/*;
path-exclude=/usr/share/man/*;
path-exclude=/usr/share/doc/*;
path-include=/usr/share/doc/*/copyright;
EODOC
    rm -rf /var/cache/apt/archives/* /usr/share/doc/*
    rm -rf /usr/share/man/* /usr/share/locale/*; }

### Begin configuration ###
config_busybox; add_backports; fix_cpu; fix_firmware
config_mtd; config_net; config_ssh; config_zram
config_hw; config_journald
add_bohdi_kernel; install_cockpit
trim_apt
rm -rf /tmp/ix4-hw; touch /tmp/CONFIGURE_COMPLETED
