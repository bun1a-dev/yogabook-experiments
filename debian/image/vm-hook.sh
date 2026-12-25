#!/bin/sh
[ "$1" = prereqs ] && { echo; exit 0; }
cat > /root/etc/systemd/system/yb.service <<'S'
[Unit]
After=multi-user.target network-online.target
Wants=network-online.target
[Service]
Type=simple
ExecStart=/bin/bash -c 'mkdir -p /mnt/f; mount -o ro /dev/vdc /mnt/f; exec bash /mnt/f/build.sh'
[Install]
WantedBy=multi-user.target
S
mkdir -p /root/etc/systemd/system/multi-user.target.wants; ln -sf ../yb.service /root/etc/systemd/system/multi-user.target.wants/yb.service
exit 0
