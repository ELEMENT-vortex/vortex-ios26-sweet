#!/bin/bash
# Copy sweet's own firmware (GPU, haptics, Bluetooth, ADSP, Wi-Fi, modem) from OrangeFox, READ-ONLY.
# Same file list as DC28088 tools/pull-sweet-firmware.py (+ the bluetooth partition for adt-add-bluetooth.py).
# vendor (super, dm), modem and bluetooth are mounted -o ro under the recovery's /tmp (tmpfs), the files are
# tar'ed into /tmp, pulled with `adb pull` (binary-safe; Windows adb 1.0.32 corrupts exec-out), checked with
# sha256 against the files on the phone, then everything is unmounted and removed. Nothing is written to a partition.
#   ADB=/mnt/c/adb/adb.exe scripts/pull-sweet-firmware.sh [OUTDIR]
# Output = proprietary Qualcomm/Xiaomi firmware: private, never in git, never redistributed.
set -u -o pipefail
ADB=${ADB:-adb}
adb() { "$ADB" "$@"; }
rsh() { adb shell "$1" </dev/null | tr -d '\r'; }
OUT=${1:-$HOME/VORTEX-IOS26/private/sweet-firmware-$(date -u +%Y%m%d)}
die() { echo "FATAL: $*"; rsh 'cd /; for m in /tmp/vxfw/*; do umount $m 2>/dev/null; done; rm -rf /tmp/vxfw /tmp/vxfw.tar /tmp/vxfw.list /tmp/vxfw.l2'; echo "EXIT CODE: 1"; exit 1; }
[ -e "$OUT" ] && { echo "FATAL: $OUT exists (refusing to overwrite)"; echo "EXIT CODE: 1"; exit 1; }
n=$(adb devices | tr -d '\r' | awk 'NR>1 && $2=="recovery"' | wc -l); [ "$n" = 1 ] || die "need one device in recovery"
[ "$(rsh 'id -u')" = 0 ] || die "adb shell is not root"
case "$(rsh 'getprop ro.product.device')" in sweet|sweetin) ;; *) die "not a sweet";; esac
rsh 'mount' | grep -q ' /tmp type tmpfs ' || die "/tmp is not tmpfs"
rsh 'mkdir -p /tmp/vxfw/vendor /tmp/vxfw/modem /tmp/vxfw/bt'
rsh 'mount -o ro /dev/block/mapper/vendor /tmp/vxfw/vendor' ; rsh 'mount | grep -q " /tmp/vxfw/vendor " && echo ok' | grep -q ok || die "mount vendor ro"
rsh 'mount -t vfat -o ro /dev/block/by-name/modem /tmp/vxfw/modem'; rsh 'mount | grep -q " /tmp/vxfw/modem " && echo ok' | grep -q ok || die "mount modem ro"
rsh 'mount -t vfat -o ro /dev/block/by-name/bluetooth /tmp/vxfw/bt'; rsh 'mount | grep -q " /tmp/vxfw/bt " && echo ok' | grep -q ok || die "mount bluetooth ro"
rsh 'mount | grep /tmp/vxfw'
# group:dir:patterns (shell globs, as in pull-sweet-firmware.py)
SEL='gpu:vendor/firmware:a618_gmu.bin a630_sqe.fw a615_zap.mdt a615_zap.b[0-9][0-9] a615_zap.elf
haptic:vendor/firmware:aw8624_haptic.bin aw8624_rtp.bin
audio:modem/image:adsp.mdt adsp.b[0-9][0-9] adsp*.jsn
wifi:modem/image:wlanmdsp.mbn bdwlan.*
modem:modem/image:modem.mdt modem.b[0-9][0-9]
bt:bt/image:crbtfw21.tlv crnv21.bin'
# selection is written to /tmp/vxfw.list ON the phone (adb 1.0.32 refuses commands over ~4 KiB)
rsh ': > /tmp/vxfw.list'
echo "$SEL" | while IFS=: read -r g d pats; do
	rsh "cd /tmp/vxfw && for p in $(for q in $pats; do printf '%s/%s ' "$d" "$q"; done); do [ -f \"\$p\" ] && echo \"\$p\" >> /tmp/vxfw.list; done"
done
files=$(rsh 'sort -u /tmp/vxfw.list')
[ -n "$files" ] || die "no firmware files found"
for need in vendor/firmware/a618_gmu.bin vendor/firmware/a630_sqe.fw vendor/firmware/a615_zap.mdt bt/image/crbtfw21.tlv bt/image/crnv21.bin; do
	echo "$files" | grep -qx "$need" || die "missing $need"
done
echo "$(echo "$files" | wc -l) files"
rsh 'cd /tmp/vxfw && sort -u /tmp/vxfw.list > /tmp/vxfw.l2 && xargs sha256sum < /tmp/vxfw.l2 > /tmp/vxfw/SHA256SUMS.phone && echo SHA256SUMS.phone >> /tmp/vxfw.l2 && tar -c -f /tmp/vxfw.tar -T /tmp/vxfw.l2 && ls -l /tmp/vxfw.tar'
case "$ADB" in *.exe) WIN=/mnt/c/vx-fw-tmp; mkdir -p "$WIN"; (cd /mnt/c && adb pull /tmp/vxfw.tar "$(wslpath -w "$WIN/vxfw.tar")" >/dev/null 2>&1); SRC=$WIN/vxfw.tar ;;
*) SRC=$(mktemp -d)/vxfw.tar; adb pull /tmp/vxfw.tar "$SRC" >/dev/null ;; esac
remote_tar=$(rsh 'sha256sum /tmp/vxfw.tar' | cut -d' ' -f1)
[ "$(sha256sum "$SRC" | cut -d' ' -f1)" = "$remote_tar" ] || die "tar checksum mismatch after pull"
rsh 'cd /; umount /tmp/vxfw/vendor /tmp/vxfw/modem /tmp/vxfw/bt; rm -rf /tmp/vxfw /tmp/vxfw.tar /tmp/vxfw.list /tmp/vxfw.l2'
mkdir -p "$OUT" && chmod 700 "$OUT" && tar -x -f "$SRC" -C "$OUT" && rm -f "$SRC" && { [ -n "${WIN:-}" ] && rmdir "$WIN" 2>/dev/null; true; }
(cd "$OUT" && sha256sum -c --quiet SHA256SUMS.phone) || die "local files do not match the phone's sha256"
echo "verified: every file matches its sha256 on the phone"
find "$OUT" -type f ! -name 'SHA256SUMS*' -printf '%P %s\n' | sort
echo "EXIT CODE: 0"
