#!/bin/bash
# Touchscreen, battery, charger, backlight and sound for the Yoga Book YB1-X90F/L on Debian 13.
# Builds the drivers with DKMS, so they are rebuilt after kernel updates. Reboot afterwards.
set -e
[ "$(id -u)" = 0 ] || { echo "run as root: sudo $0"; exit 1; }
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
cd "$(dirname "$0")"
if [ "$(cat /sys/class/dmi/id/product_version 2>/dev/null)" != YETI-11 ] && [ "$1" != --force ]; then
	echo "This is not a YB1-X90 (DMI product version YETI-11). Use --force to install anyway."
	exit 1
fi
apt-get install -y dkms linux-headers-amd64 alsa-ucm-conf firmware-intel-sound firmware-brcm80211
for p in yogabook-x90 yogabook-x90-audio; do
	dkms remove $p/1.0 --all >/dev/null 2>&1 || true
	rm -rf /usr/src/$p-1.0
	cp -r dkms/$p /usr/src/$p-1.0
	dkms add $p/1.0
	dkms install $p/1.0 -k "$(uname -r)"
done
cp -r ucm2/cht-yogabook ucm2/conf.d /usr/share/alsa/ucm2/
echo "softdep snd_intel_sst_acpi pre: yb1_x90_audio" > /etc/modprobe.d/yogabook-x90-audio.conf
echo "Done, reboot now."
