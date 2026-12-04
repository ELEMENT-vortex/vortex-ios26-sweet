#!/bin/bash
# Bring up the USB CDC-ECM link to iOS on sweet inside WSL2 (phone 192.168.7.2, this side 192.168.7.1/24).
# The phone's USB device (VID 1209 PID 0001, "Sweet iOS (USB Ethernet)") must first be attached to WSL from Windows:
#   usbipd list                      (find the BUSID of VID:PID 1209:0001)
#   usbipd bind --busid BUSID        (administrator, once)
#   usbipd attach --wsl --busid BUSID --auto-attach   (re-attaches after every phone reboot)
# RUN WITH: sudo bash THIS_SCRIPT     Only touches the new USB network interface; nothing else on the machine.
set -u
[ "$(id -u)" = 0 ] || { echo "run with: sudo bash $0"; exit 1; }
modprobe usbnet && modprobe cdc_ether || { echo "FATAL: modprobe cdc_ether"; exit 1; }
for i in $(seq 1 20); do
	IF=$(for d in /sys/class/net/*; do [ "$(basename "$(readlink -f "$d/device/driver" 2>/dev/null)")" = cdc_ether ] && basename "$d"; done | head -1)
	[ -n "$IF" ] && break; sleep 1
done
[ -n "${IF:-}" ] || { echo "FATAL: no cdc_ether interface (is the phone attached with usbipd? lsusb:)"; lsusb 2>/dev/null | grep -i 1209; exit 1; }
echo "interface: $IF"
ip addr flush dev "$IF"; ip addr add 192.168.7.1/24 dev "$IF"; ip link set "$IF" up
ip -br addr show "$IF"
for i in $(seq 1 30); do ping -c1 -W1 192.168.7.2 >/dev/null 2>&1 && { echo "phone 192.168.7.2 answers ping"; echo "EXIT CODE: 0"; exit 0; }; sleep 1; done
echo "no ping reply from 192.168.7.2 yet (iOS sets the address after launchd starts; retry in a minute)"; echo "EXIT CODE: 1"; exit 1
