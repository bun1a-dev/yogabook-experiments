#!/bin/bash
exec >/dev/ttyS1 2>&1
set -x; T=/mnt/t; F=/mnt/f
fail(){ echo "@@FAIL $*"; sync; poweroff -f; }
trap 'fail line $LINENO' ERR
mkfs.ext4 -q -F -L YOGAROOT -O ^metadata_csum_seed,^orphan_file /dev/vdb
mkdir -p $T; mount /dev/vdb $T
echo "@@COPY"; cp -a /run/live/rootfs/filesystem.squashfs/. $T/
for d in dev dev/pts proc sys run; do mkdir -p $T/$d; mount --bind /$d $T/$d; done
rm -f $T/etc/resolv.conf; echo "nameserver 10.0.2.3" > $T/etc/resolv.conf
cat > $T/etc/apt/sources.list <<'S'
deb http://deb.debian.org/debian trixie main contrib non-free non-free-firmware
deb http://deb.debian.org/debian trixie-updates main contrib non-free non-free-firmware
deb http://security.debian.org/debian-security trixie-security main contrib non-free non-free-firmware
S
rm -f $T/etc/apt/sources.list.d/*
C="chroot $T env DEBIAN_FRONTEND=noninteractive LC_ALL=C PATH=/usr/sbin:/usr/bin:/sbin:/bin"
echo "@@APT"; $C apt-get -q update
$C dpkg-query -W -f '${Package}\n' | grep -E '^(live-|calamares|debian-installer-launcher|task-.*-desktop$)' | grep -vE '^task-(gnome|polish)' > /tmp/rm.txt || true; cat /tmp/rm.txt
$C apt-get -qy purge $(cat /tmp/rm.txt)
$C apt-get -qy install dkms linux-image-amd64 linux-headers-amd64 systemd-zram-generator gnome-initial-setup firmware-brcm80211 locales
echo "@@LANG"; sed -i 's/^# *\(en_US.UTF-8\)/\1/' $T/etc/locale.gen; $C locale-gen; echo 'LANG=en_US.UTF-8' > $T/etc/locale.conf; ln -sfn ../locale.conf $T/etc/default/locale
ln -sf /usr/share/zoneinfo/Etc/UTC $T/etc/localtime; echo Etc/UTC > $T/etc/timezone
printf 'XKBMODEL="pc105"\nXKBLAYOUT="us"\nXKBVARIANT=""\nXKBOPTIONS=""\nBACKSPACE="guess"\n' > $T/etc/default/keyboard
echo yogabook > $T/etc/hostname; printf '127.0.0.1 localhost\n127.0.1.1 yogabook\n::1 localhost ip6-localhost ip6-loopback\n' > $T/etc/hosts
echo 'LABEL=YOGAROOT / ext4 noatime,errors=remount-ro,x-systemd.growfs 0 1' > $T/etc/fstab
printf '[zram0]\nzram-size = min(ram / 2, 2048)\ncompression-algorithm = zstd\n' > $T/etc/systemd/zram-generator.conf
echo "@@DKMS"; mkdir -p $T/usr/src/yogabook-x90-1.0; cp $F/dkms/* $T/usr/src/yogabook-x90-1.0/
K=$(ls $T/lib/modules | sort -V | tail -1); $C dkms add yogabook-x90/1.0; for k in $(ls $T/lib/modules); do [ -d $T/lib/modules/$k/build/ ] || [ -L $T/lib/modules/$k/build ] || continue; $C dkms install yogabook-x90/1.0 -k $k; done; $C dkms status
$C update-initramfs -u -k all
ln -sfn boot/vmlinuz-$K $T/vmlinuz; ln -sfn boot/initrd.img-$K $T/initrd.img; printf 'do_symlinks = yes\nlink_in_boot = no\n' > $T/etc/kernel-img.conf
$C systemctl set-default graphical.target; $C apt-get -qy autoremove; $C apt-get clean
: > $T/etc/machine-id; rm -f $T/var/lib/dbus/machine-id $T/etc/ssh/ssh_host_*; rm -rf $T/var/lib/apt/lists/* $T/tmp/* $T/var/log/journal/*
rm -f $T/etc/resolv.conf; [ -e $T/usr/lib/systemd/system/systemd-resolved.service ] && ln -s ../run/systemd/resolve/stub-resolv.conf $T/etc/resolv.conf || true
echo "@@INFO"; ls -l $T/vmlinuz $T/initrd.img $T/boot; ls $T/lib/modules/*/updates/dkms; awk -F: '$3>=1000&&$3<60000' $T/etc/passwd; cat $T/etc/gdm3/daemon.conf | grep -vE '^#|^$'; df -h $T
for d in run sys proc dev/pts dev; do umount -l $T/$d; done; sync; fstrim -v $T || true; umount $T; e2fsck -fy /dev/vdb || true
echo "@@OK"; sync; poweroff -f
