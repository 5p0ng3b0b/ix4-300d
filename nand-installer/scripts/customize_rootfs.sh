#!/bin/bash
set -e
ROOT="$1"
BASE="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$ROOT/tmp/kpkg" "$ROOT/etc/initramfs-tools/scripts/local-bottom" "$ROOT/etc/initramfs-tools/scripts/local-top" "$ROOT/etc/initramfs-tools/hooks" "$ROOT/etc/systemd/system/getty.target.wants" "$ROOT/etc/cockpit/ws-certs.d"

tar -xjf "$BASE/src/bodhi-kernel.tar.bz2" -C "$ROOT/tmp/kpkg"
cp -f "$BASE/src/armada-xp-lenovo-ix4-300d.dtb" "$ROOT/tmp/kpkg/armada-xp-lenovo-ix4-300d.dtb"
# Initramfs hook: mount SquashFS read-only + writable overlayfs
cat << 'EOOVR' > "$ROOT/etc/initramfs-tools/scripts/local-bottom/overlayroot"
#!/bin/sh
PREREQ=""
prereqs() { echo "$PREREQ"; }
case "$1" in prereqs) prereqs; exit 0 ;; esac

. /scripts/functions

modprobe overlay 2>/dev/null || true
modprobe squashfs 2>/dev/null || true
modprobe ubifs 2>/dev/null || true

mkdir -p /rom /overlay
umount "${rootmnt}" 2>/dev/null || true
mount -t squashfs -o ro "${ROOT}" /rom

OVERLAY_DEV=""
for x in $(cat /proc/cmdline); do
  case "$x" in
    overlay=*) OVERLAY_DEV="${x#overlay=}" ;;
    firstboot=1) DO_FIRSTBOOT=1 ;;
  esac
done

OVERLAY_OK=0
RAM_OVERLAY=0
if test -n "$OVERLAY_DEV"; then
  case "$OVERLAY_DEV" in
    ubi*) mount -t ubifs "$OVERLAY_DEV" /overlay && OVERLAY_OK=1 ;;
    LABEL=*)
      wait_for_udev 5
      DEV_PATH=$(blkid -L "${OVERLAY_DEV#LABEL=}" || true)
      test -n "$DEV_PATH" && mount -o noatime "$DEV_PATH" /overlay && OVERLAY_OK=1
      ;;
    *) mount -o noatime "$OVERLAY_DEV" /overlay && OVERLAY_OK=1 ;;
  esac
fi

if test "$OVERLAY_OK" = "0"; then
  mount -t tmpfs -o size=128M tmpfs /overlay
  RAM_OVERLAY=1
fi

test "${DO_FIRSTBOOT:-0}" = "1" && rm -rf /overlay/upper /overlay/work
mkdir -p /overlay/upper /overlay/work
mount -t overlay overlay -o lowerdir=/rom,upperdir=/overlay/upper,workdir=/overlay/work "${rootmnt}"
mkdir -p "${rootmnt}/rom" "${rootmnt}/overlay" "${rootmnt}/var/lib/systemd" "${rootmnt}/var/lib/cockpit"
if test "$RAM_OVERLAY" = "1"; then
  mount -t tmpfs tmpfs "${rootmnt}/var/lib/systemd"
  mount -t tmpfs tmpfs "${rootmnt}/var/lib/cockpit"
fi
EOOVR
chmod +x "$ROOT/etc/initramfs-tools/scripts/local-bottom/overlayroot"

# Initramfs hook: download rootfs.squashfs over HTTP when netroot= is set
cat << 'EONET' > "$ROOT/etc/initramfs-tools/scripts/local-top/netrootfs"
#!/bin/sh
PREREQ=""
prereqs() { echo "$PREREQ"; }
case "$1" in prereqs) prereqs; exit 0 ;; esac
. /scripts/functions
NETROOT=""
for x in $(cat /proc/cmdline); do
  case "$x" in netroot=*) NETROOT="${x#netroot=}" ;; esac
done
test -z "$NETROOT" && exit 0
configure_networking
modprobe loop 2>/dev/null || true
mkdir -p /run/netroot
mount -t tmpfs -o size=320M tmpfs /run/netroot
wget -O /run/netroot/rootfs.squashfs "$NETROOT"
losetup /dev/loop0 /run/netroot/rootfs.squashfs
EONET
chmod +x "$ROOT/etc/initramfs-tools/scripts/local-top/netrootfs"

# Bundle network/loop/overlay modules and tools into initramfs
cat << 'EOHOOK' > "$ROOT/etc/initramfs-tools/hooks/netrootfs"
#!/bin/sh
PREREQ=""
prereqs() { echo "$PREREQ"; }
case "$1" in prereqs) prereqs; exit 0 ;; esac
. /usr/share/initramfs-tools/hook-functions
copy_exec /usr/bin/wget /bin
copy_exec /sbin/losetup /sbin
manual_add_modules mvneta marvell phylink loop squashfs overlay ubifs
EOHOOK
chmod +x "$ROOT/etc/initramfs-tools/hooks/netrootfs"

# Base system, U-Boot fw_env, serial console & br0 bridge network
printf "INITRDSTART='none'\n" > "$ROOT/etc/default/mdadm"
printf 'echo 3 > /proc/cpu/alignment\n' > "$ROOT/etc/rc.local"
sed -i '1i #!/bin/sh' "$ROOT/etc/rc.local"
chmod +x "$ROOT/etc/rc.local"
printf '/dev/mtd1 0x0 0x20000 0x20000\n' > "$ROOT/etc/fw_env.config"
printf 'bridge\ni2c_mv64xxx\n' > "$ROOT/etc/modules-load.d/ix4-300d.conf"
ln -sf /usr/lib/systemd/system/serial-getty@.service "$ROOT/etc/systemd/system/getty.target.wants/serial-getty@ttyS0.service"
cat << 'EOIF' > "$ROOT/etc/network/interfaces"
auto lo
iface lo inet loopback
iface eth0 inet manual
iface eth1 inet manual
auto br0
iface br0 inet manual
    pre-up ip addr flush dev eth0 || true
    pre-up ip addr flush dev eth1 || true
    bridge_ports eth0 eth1
    up /usr/local/sbin/net-br0-up.sh
    down dhclient -r br0 2>/dev/null || true; ip addr flush dev br0 || true
EOIF

mkdir -p "$ROOT/usr/local/sbin"
cat << 'EONETUP' > "$ROOT/usr/local/sbin/net-br0-up.sh"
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
chmod 755 "$ROOT/usr/local/sbin/net-br0-up.sh" 

# Reduce flash writes & enable Debian Trixie backports
mkdir -p "$ROOT/etc/apt/apt.conf.d" "$ROOT/etc/dpkg/dpkg.cfg.d" "$ROOT/etc/apt/sources.list.d" "$ROOT/etc/apt/preferences.d"
printf 'Dir::Cache "/tmp/apt-cache";
Dir::Cache::archives "archives/";
' > "$ROOT/etc/apt/apt.conf.d/02_nocache"
printf 'path-exclude=/usr/share/locale/*;
path-exclude=/usr/share/man/*;
path-exclude=/usr/share/doc/*;
path-include=/usr/share/doc/*/copyright;
' > "$ROOT/etc/dpkg/dpkg.cfg.d/01_nodoc"
deb_host="deb.debian.org"
printf 'Types: deb
URIs: https://%s/debian
Suites: trixie-backports
Components: main contrib non-free-firmware
Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
Enabled: yes
' "$deb_host" > "$ROOT/etc/apt/sources.list.d/trixie-backports.sources"
printf 'Package: *
Pin: release a=stable-backports
Pin-Priority: 100
' > "$ROOT/etc/apt/preferences.d/99debian-backports"

# Enter target chroot to configure system, packages & initramfs
cp -f "$BASE/src"/ix4-*_armhf.deb "$ROOT/tmp/kpkg/"
cp -f "$BASE/out"/cockpit-volume-manager_*_armhf.deb "$ROOT/tmp/kpkg/" 2>/dev/null || true
chroot "$ROOT" /bin/bash -e << 'EOCH'
sed -i 's/^# *en_GB.UTF-8 UTF-8/en_GB.UTF-8 UTF-8/; s/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen
locale-gen >/dev/null
update-locale LANG=en_GB.UTF-8
echo "root:root" | chpasswd
echo "ix4-300d" > /etc/hostname
ln -sf /usr/share/zoneinfo/Europe/London /etc/localtime
echo "Europe/London" > /etc/timezone
sed -i 's/^#PermitRootLogin.*/PermitRootLogin yes/' /etc/ssh/sshd_config
sed -i 's/^PERCENT.*/PERCENT=60/; s/^ALGO.*/ALGO=lzo-rle/' /etc/default/zramswap || true
# Install Bodhi kernel & custom ix4-300d hardware packages
dpkg -i /tmp/kpkg/linux-image-*_armhf.deb /tmp/kpkg/ix4-*_armhf.deb >/dev/null
mkdir -p /boot/dts
cp -f /tmp/kpkg/armada-xp-lenovo-ix4-300d.dtb /boot/dts/
# Pre-generate Cockpit TLS certificate on first boot
rm -f /etc/cockpit/ws-certs.d/*
cat << 'EOCERT' > /usr/local/sbin/gen-cockpit-cert.sh
#!/bin/sh
set -e
mkdir -p /etc/cockpit/ws-certs.d
openssl ecparam -genkey -name prime256v1 -out /etc/cockpit/ws-certs.d/0-self-signed.key
openssl req -new -x509 -key /etc/cockpit/ws-certs.d/0-self-signed.key -out /etc/cockpit/ws-certs.d/0-self-signed.cert -days 3650 -subj "/CN=$(hostname)"
chmod 640 /etc/cockpit/ws-certs.d/0-self-signed.key
chown root:cockpit-ws /etc/cockpit/ws-certs.d/0-self-signed.key 2>/dev/null || true
EOCERT
chmod +x /usr/local/sbin/gen-cockpit-cert.sh
printf "[Unit]\nDescription=Generate Cockpit TLS Cert\nDefaultDependencies=no\nAfter=local-fs.target\nBefore=cockpit.socket cockpit.service\nConditionPathExists=!/etc/cockpit/ws-certs.d/0-self-signed.cert\n[Service]\nType=oneshot\nExecStart=/usr/local/sbin/gen-cockpit-cert.sh\n[Install]\nWantedBy=multi-user.target\n" > /etc/systemd/system/cockpit-cert.service
ln -sf /etc/systemd/system/cockpit-cert.service /etc/systemd/system/multi-user.target.wants/cockpit-cert.service
sed -i 's/root/#root/' /etc/cockpit/disallowed-users 2>/dev/null || true
# Keep journald in volatile RAM & configure tmpfs/swap mounts
mkdir -p /etc/systemd/journald.conf.d
printf "[Journal]
Storage=volatile
RuntimeMaxUse=16M
" > /etc/systemd/journald.conf.d/volatile.conf
printf "tmpfs /tmp tmpfs defaults,nosuid,nodev,size=256M 0 0
tmpfs /var/tmp tmpfs defaults,nosuid,nodev,size=32M 0 0
tmpfs /var/log tmpfs defaults,nosuid,nodev,mode=0755,size=32M 0 0
" > /etc/fstab
mkdir -p /etc/udev/rules.d
printf '[Unit]\nDescription=Auto-enable swap on /dev/%%I\nBindsTo=dev-%%i.device\nAfter=dev-%%i.device\n[Service]\nType=oneshot\nRemainAfterExit=yes\nExecStart=-/sbin/swapon -p 10 /dev/%%I\nExecStop=-/sbin/swapoff /dev/%%I\n' > /etc/systemd/system/swap-auto@.service
printf 'SUBSYSTEM=="block", ENV{ID_FS_TYPE}=="swap", ACTION=="add|change", TAG+="systemd", ENV{SYSTEMD_WANTS}="swap-auto@%%k.service"\n' > /etc/udev/rules.d/80-auto-swap.rules
systemctl mask apt-daily.timer apt-daily-upgrade.timer fstrim.timer 2>/dev/null || true
mkdir -p /lib/firmware/imx/sdma /tmp/apt-cache/archives/partial
printf "d /tmp/apt-cache/archives/partial 0755 root root -\n" > /etc/tmpfiles.d/apt-cache.conf
gk="git.kernel.org"
curl -fsSL "https://$gk/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/imx/sdma/sdma-imx6q.bin" -o /lib/firmware/imx/sdma/sdma-imx6q.bin || true
curl -fsSL "https://$gk/pub/scm/linux/kernel/git/firmware/linux-firmware.git/plain/imx/sdma/sdma-imx7d.bin" -o /lib/firmware/imx/sdma/sdma-imx7d.bin || true
# Install 45Drives Cockpit File Sharing/Files & build xz initramfs
mkdir -p /etc/initramfs-tools/conf.d /etc/mdadm
printf 'COMPRESS=xz\nBUSYBOX=y\n' > /etc/initramfs-tools/conf.d/ix4-300d.conf
printf 'spi-bitbang\nspi-gpio\n' >> /etc/initramfs-tools/modules
[ -f /etc/mdadm/mdadm.conf ] && cp -p /etc/mdadm/mdadm.conf /etc/mdadm/mdadm.conf.orig
printf 'ARRAY <ignore> uuid=00000000:00000000:00000000:00000000\n' >> /etc/mdadm/mdadm.conf
apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -q -o Dpkg::Progress-Fancy="1" --no-install-recommends cockpit-files initramfs-tools smartmontools rsync exfatprogs dosfstools btrfs-progs fdisk python3 </dev/null
if ls /tmp/kpkg/cockpit-volume-manager_*_armhf.deb >/dev/null 2>&1; then
  dpkg -i /tmp/kpkg/cockpit-volume-manager_*_armhf.deb >/dev/null
fi
grep -q 'include = registry' /etc/samba/smb.conf || sed -i '/^\[global\]/a\   include = registry' /etc/samba/smb.conf
KVER=$(ls /boot/vmlinuz-* | sed "s|.*/vmlinuz-||" | sort -V | tail -1)
update-initramfs -c -k "$KVER"
if [ -f /etc/mdadm/mdadm.conf.orig ]; then mv -f /etc/mdadm/mdadm.conf.orig /etc/mdadm/mdadm.conf; else rm -f /etc/mdadm/mdadm.conf; fi
# Generate unique SSH host keys on first boot & strip docs/caches
mkdir -p /etc/systemd/system/multi-user.target.wants
printf "[Unit]\nDescription=Generate SSH Host Keys\nBefore=ssh.service\nConditionPathExistsGlob=!/etc/ssh/ssh_host_*_key\n[Service]\nType=oneshot\nExecStart=/usr/bin/ssh-keygen -A\n[Install]\nWantedBy=multi-user.target\n" > /etc/systemd/system/ssh-keygen.service
ln -sf /etc/systemd/system/ssh-keygen.service /etc/systemd/system/multi-user.target.wants/ssh-keygen.service
rm -f /etc/ssh/ssh_host_*
rm -rf /usr/share/doc/* /usr/share/man/* /usr/share/info/*
rm -rf /tmp/kpkg /var/cache/apt/archives/* /var/lib/apt/lists/*
EOCH
