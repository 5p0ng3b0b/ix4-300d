#!/bin/bash
# IX4-300D installer script
# This is called from the preseed.cfg file
# Note: script is executed within a chroot environment.

[ "$(id -u)" -eq 0 ] && [ "$(uname -m)" = "armv7l" ] || { echo "Error: configure.sh must run as root inside the armv7l ix4-300d target chroot."; exit 1; }

# Suppress chroot apt warnings.
echo 'debconf debconf/frontend select Noninteractive' | debconf-set-selections
echo "Apt::Cmd::Disable-Script-Warning true;" > /etc/apt/apt.conf.d/90disablescriptwarning
export DEBIAN_FRONTEND=noninteractive

# Define global variables
KERNEL='linux-image-armmp'
DTB='armada-xp-lenovo-ix4-300d.dtb'

# Define functions
cls() {
    echo -e "\033[2J\033[1;1H"
}

busybox_cfg() {
    local opwd="$PWD"
    cd "$(dirname "$(which busybox)")" || return
    for c in $(busybox --list); do [ ! -f "$c" ] && ln -s busybox "$c"; done
    cd "$opwd" || return
}

addline() {
    grep -qF -- "$1" "$2" || echo "$1" >> "$2"
}

fix_cpu() {
    printf "#!/bin/sh\n" > /etc/rc.local
    addline "echo 3 > /proc/cpu/alignment" /etc/rc.local
    chmod +x /etc/rc.local
}

choice() {
    local response
    read -r -p "${1:-Are you sure?} [y/N] " response
    case "$response" in [yY][eE][sS]|[yY]) true ;; *) false ;; esac
}

silent_apt() {
    DEBIAN_FRONTEND=noninteractive apt-get "$1" -qq -y "$2" < /dev/null > /dev/null
}

check_pkg() {
    case "$1" in
      "+") echo -n "Checking $2 is installed..... "; [ ! "$(apt --installed list 2>/dev/null | grep "$2")" ] && silent_apt install "$2"; echo "OK" ;;
      "-") echo -n "Checking $2 is not installed..... "; [ "$(apt --installed list 2>/dev/null | grep "$2")" ] && silent_apt remove "$2"; echo "OK" ;;
    esac
}

wget2() {
    local fn
    fn=$(echo "$1" | rev | cut -d'/' -f1 | rev)
    wget -q --show-progress --progress=bar:force -O "${2}/${fn}" "$1"
}

urldecode() {
    echo "$1" | sed -E -e 's/\+/ /g' -e 's/%([0-9a-fA-F]{2})/\\x\1/g' -e 's/\&amp;/\&/g'
}

dbdl() {
    local dl fn
    dl=$(echo "$1" | sed -e 's|=0|=1|')
    fn=$(echo "$1" | sed -e 's|\?.*||' -e 's|.*/||')
    wget -q --show-progress --progress=bar:force -O "${2}${fn}" "$dl" 2>&1
}

no_indent() {
    sed -i -e 's/^[[:space:]]*//g' "$1"
}

patch_dtb() {
    local dtb_file="$1" patch_file="/tmp/ix4-hw/source/ix4-300d-dtb.patch"
    if [ -f "$dtb_file" ] && [ -f "$patch_file" ]; then
        check_pkg + device-tree-compiler
        local dts_file="${dtb_file%.dtb}.dts"
        dtc -q -I dtb -O dts "$dtb_file" -o "$dts_file"
        patch -s -p0 < "$patch_file"
        dtc -q -I dts -O dtb "$dts_file" -o "$dtb_file"
        rm -f "$dts_file"
    fi
}

cleanup_kernel() {
    check_pkg + u-boot-tools; check_pkg + initramfs-tools
    local armmp_ver lpae_pkgs armmp_pkgs
    armmp_ver=$(find /boot/ -name 'vmlinuz-*' | cut -d'-' -f2-4 | sort | tail -1)
    lpae_pkgs=$(apt --installed list 2>/dev/null | grep linux-image | grep '\[inst' | cut -d'/' -f1 | grep lpae | sort -r)
    for p in $lpae_pkgs; do silent_apt remove "$p"; done
    armmp_pkgs=$(apt --installed list 2>/dev/null | grep linux-image | grep -v "$armmp_ver" | grep -v 'd\]' | cut -d'/' -f1)
    for p in $armmp_pkgs; do silent_apt remove "$p"; done
    apt-get -y purge '~c'
    update-initramfs -c -k "$armmp_ver"
}

fix_firmware() {
    mkdir -p /lib/firmware/imx/sdma
    local url_src='https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/imx/sdma'
    wget2 "${url_src}/sdma-imx6q.bin" '/lib/firmware/imx/sdma'
    wget2 "${url_src}/sdma-imx7d.bin" '/lib/firmware/imx/sdma'
}

flash_kernel() {
    check_pkg + u-boot-tools; check_pkg + initramfs-tools; check_pkg + zstd
    mkdir -p /etc/flash-kernel
    cat << 'EOFK' > /etc/flash-kernel/db
Machine: Lenovo Iomega ix4-300d
Kernel-Flavors: armmp armmp-lpae mvebu-tld-1
DTB-Id: armada-xp-lenovo-ix4-300d.dtb
DTB-Append: yes
U-Boot-Kernel-Address: 0x00008000
U-Boot-Initrd-Address: 0x0
Boot-Kernel-Path: /boot/uImage
Boot-Initrd-Path: /boot/uInitrd
Boot-DTB-Path: /boot/dtb
Required-Packages: u-boot-tools
Bootloader-Sets-Incorrect-Root: no
EOFK
    [ ! "$(apt --installed list 2>/dev/null | grep flash-kernel)" ]       && apt-get install -qq -o Dpkg::Options::="--force-confold" -y flash-kernel
}

config_mtd() {
    check_pkg + mtd-utils
    cat << 'EOMTD' > /etc/fw_env.config
/dev/mtd1 0x0 0x20000 0x20000
/dev/mtd2 0x0 0x20000 0x20000
EOMTD
}

config_net() {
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
    chmod 755 /usr/local/sbin/net-br0-up.sh
}

config_ssh() {
    sed -i '/^s.*motd.so/s/^/#/' /etc/pam.d/sshd
    sed -i '/^s.*motd.so/s/^/#/' /etc/pam.d/login
    sed -i '/^s.*lastlog.so/s/^/#/' /etc/pam.d/login
    local cfg=/etc/ssh/sshd_config
    sed -i '/^PrintLastLog/s/yes/no/' "$cfg"
    sed -i '/^PrintMotd/s/yes/no/' "$cfg"
    sed -i -e 's/^#\(PermitRootLogin\)/\1/' -e 's/\(^PermitRootLogin\).*/\1 yes/' "$cfg"
    sed -i -e 's/^#\(PermitEmptyPasswords\)/\1/' -e '/^PermitEmptyPasswords/s/yes/no/' "$cfg"
    cfg=/etc/ssh/ssh_config
    addline "HashKnownHosts" "$cfg"
    sed -i -e 's/^#\(HashKnownHosts\)/\1/' -e 's/\(^HashKnownHosts\).*/\1 yes/' "$cfg"
    addline "StrictHostKeyChecking" "$cfg"
    sed -i -e 's/^#\(StrictHostKeyChecking\)/\1/' -e 's/\(^StrictHostKeyChecking\).*/\1 accept-new/' "$cfg"
    ssh-keygen -A
    mkdir -p /run/sshd
    /usr/sbin/sshd || true
}

config_zram() {
    check_pkg + zram-tools
    sed -i 's/^PERCENT.*/PERCENT=60/' /etc/default/zramswap
    sed -i 's/^ALGO.*/ALGO=zstd/' /etc/default/zramswap
}

config_hw_daemons() {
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

trim_apt() {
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
    rm -rf /var/cache/apt/archives/*
    rm -rf /usr/share/doc/*
    rm -rf /usr/share/man/*
    rm -rf /usr/share/locale/*
}

add_bohdi_kernel() {
    check_pkg + curl; check_pkg + u-boot-tools; check_pkg + initramfs-tools; check_pkg + zstd
    local kernel_url opwd fname kver
    kernel_url=$(urldecode "$(curl -s https://forum.doozan.com/read.php?2,32146 | grep "dropbox.com" | cut -d'"' -f2 | head -n1)")
    opwd="$PWD"; cd /boot || return
    dbdl "$kernel_url" /boot/
    fname=$(ls linux-*.tar.bz2 | tail -1)
    kver=$(echo "$fname" | sed -e 's/^linux-//' -e 's/-bodhi\.tar\.bz2$//')
    tar -xjf "$fname"; tar -xf "linux-dtb-$kver.tar"
    find dts -type f ! -name "$DTB" -delete
    patch_dtb "dts/$DTB"
    dpkg -i linux-image-*_armhf.deb linux-headers-*_armhf.deb
    # Build out-of-tree spi-gpio.ko for 74HC595 front-panel LEDs
    local kmaj_min hdir
    kmaj_min=$(printf '%s' "$kver" | grep -oE '^[0-9]+\.[0-9]+')
    hdir="/usr/src/linux-headers-$kver"
    if [ -d "$hdir" ]; then
        mkdir -p /tmp/spi-gpio
        for f in spi-gpio.c spi-bitbang.c spi-bitbang-txrx.h; do
            curl -fsSL "https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git/plain/drivers/spi/$f?h=v$kmaj_min" -o "/tmp/spi-gpio/$f"               || curl -fsSL "https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git/plain/drivers/spi/$f" -o "/tmp/spi-gpio/$f"
        done
        printf 'obj-m += spi-gpio.o\nccflags-y += -DCONFIG_SPI_GPIO_MODULE\n' > /tmp/spi-gpio/Makefile
        make -C "$hdir" M=/tmp/spi-gpio KBUILD_IGNORE_COMPILER_MISMATCH=1 PAHOLE=false modules >/dev/null 2>&1 || true
        if [ -f /tmp/spi-gpio/spi-gpio.ko ]; then
            mkdir -p "/lib/modules/$kver/kernel/drivers/spi"
            cp -f /tmp/spi-gpio/spi-gpio.ko "/lib/modules/$kver/kernel/drivers/spi/"
            depmod -a "$kver"
            update-initramfs -u -k "$kver"
        fi
        rm -rf /tmp/spi-gpio
    fi
    cp -a "zImage-$kver" zImage.fdt; cat "dts/$DTB" >> zImage.fdt
    mkimage -q -A arm -O linux -T kernel -C none -a 0x00008000 -e 0x00008000 -n "Linux-$kver" -d zImage.fdt uImage
    mkimage -q -A arm -O linux -T ramdisk -C gzip -a 0x00000000 -e 0x00000000 -n "initramfs-$kver" -d "initrd.img-$kver" uInitrd
    rm -f zImage.fdt ./*.tar ./*.bz2 ./*.deb
    ln -sf "vmlinuz-$kver" vmlinuz; ln -sf "zImage-$kver" zImage; ln -sf "initrd.img-$kver" initrd.img
    cd "$opwd" || return
}

install_webmin() {
    curl -o webmin-setup-repo.sh https://raw.githubusercontent.com/webmin/webmin/master/webmin-setup-repo.sh
    bash webmin-setup-repo.sh --stable -f
    apt-get install -y --install-recommends webmin usermin
}

install_ajenti() {
    curl https://raw.githubusercontent.com/ajenti/ajenti/master/scripts/install-venv.sh | bash -s -
}

install_cockpit() {
    add_45drives
    apt-get install -y --no-install-recommends cockpit cockpit-storaged cockpit-files
    apt-get install -y --no-install-recommends cockpit-file-sharing || true
    sed -i 's/root/#root/' /etc/cockpit/disallowed-users
    systemctl restart cockpit || true
}

add_backports() {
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
    apt-get update; apt-get upgrade -y; apt-get autoremove -y
}

add_45drives() {
    curl -sSL https://repo.45drives.com/setup -o /tmp/setup-45drives.sh
    bash /tmp/setup-45drives.sh
    rm -f /tmp/setup-45drives.sh
}

make_boot() {
    opwd="$PWD"; cd /boot || return
    local kver
    kver=$(ls config* | cut -d'-' -f2-9)
    cp "/usr/lib/modules/$kver/dtb/$DTB" ./
    patch_dtb "$DTB"
    rm -f uImage uInitrd; cp -a "vmlinuz-$kver" vmlinuz.fdt; cat "$DTB" >> vmlinuz.fdt
    mkimage -q -A arm -O linux -T kernel -C none -a 0x00008000 -e 0x00008000 -n "Linux-$kver" -d vmlinuz.fdt uImage
    mkimage -q -A arm -O linux -T ramdisk -C gzip -a 0x00000000 -e 0x00000000 -n "initramfs-$kver" -d "initrd.img-$kver" uInitrd
    rm -f vmlinuz.fdt vmlinuz initrd.img; find . -name '*.bak' -print0 | xargs -0 rm -f
    ln -sf "vmlinuz-$kver" vmlinuz; ln -sf "initrd.img-$kver" initrd.img
    cd "$opwd" || return
}

update_kernel() {
    check_pkg + "$KERNEL"; make_boot
}

### Begin configuration ###
busybox_cfg
add_backports
fix_cpu
fix_firmware
config_mtd
config_net
config_ssh
config_zram
config_hw_daemons
trim_apt
add_bohdi_kernel
install_cockpit
rm -rf /tmp/ix4-hw
