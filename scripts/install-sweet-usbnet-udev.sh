#!/bin/bash
# One-time (sudo): make WSL configure the sweet iOS USB link by itself whenever usbipd attaches the phone.
#   - /etc/modules-load.d/sweet-usbnet.conf: load usbnet + cdc_ether at boot
#   - /etc/udev/rules.d/90-sweet-usbnet.rules: on a net device from USB 1209:0001 ("Sweet iOS"), add 192.168.7.1/24
# Touches nothing else. Undo: sudo rm both files.  RUN WITH: sudo bash THIS_SCRIPT
set -eu
[ "$(id -u)" = 0 ] || { echo "run with: sudo bash $0"; exit 1; }
printf 'usbnet\ncdc_ether\n' > /etc/modules-load.d/sweet-usbnet.conf
cat > /etc/udev/rules.d/90-sweet-usbnet.rules <<'R'
# VORTEX iOS 26 sweet: USB CDC-ECM link (phone 192.168.7.2)
ACTION=="add", SUBSYSTEM=="net", ATTRS{idVendor}=="1209", ATTRS{idProduct}=="0001", RUN+="/usr/sbin/ip addr replace 192.168.7.1/24 dev %k", RUN+="/usr/sbin/ip link set %k up"
R
modprobe usbnet; modprobe cdc_ether
udevadm control --reload-rules
echo "installed: /etc/modules-load.d/sweet-usbnet.conf /etc/udev/rules.d/90-sweet-usbnet.rules"
