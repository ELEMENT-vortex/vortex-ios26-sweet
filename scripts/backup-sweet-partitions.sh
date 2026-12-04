#!/bin/bash
# READ-ONLY backup of sweet's per-device partitions from a recovery with an adb root shell (OrangeFox).
# Partitions are only read (dd if=/dev/block/by-name/X). Each one is staged in the recovery's /tmp, which
# must be tmpfs (RAM, checked), pulled with `adb pull` (binary-safe sync protocol), and the staged copy is
# removed. Every image is checked: sha256 of the block device ON the phone == sha256 of the local copy.
# (adb exec-out is NOT used: Windows platform-tools 1.0.32 turns LF into CRLF there.)
#   scripts/backup-sweet-partitions.sh [OUTDIR]     default ~/VORTEX-IOS26/private/backup-sweet-<UTC date>
#   ADB=/mnt/c/adb/adb.exe scripts/backup-sweet-partitions.sh     (Windows adb from WSL, without usbipd)
# Output contains IMEI/calibration data: keep it private, never in git.
set -u -o pipefail
ADB=${ADB:-adb}
adb() { "$ADB" "$@"; }
rsh() { adb shell "$1" | tr -d '\r'; }
OUT=${1:-$HOME/VORTEX-IOS26/private/backup-sweet-$(date -u +%Y%m%dT%H%M%SZ)}
# critical (per-device, not in any firmware package) first, then boot-chain images
PARTS="persist persistbak modemst1 modemst2 fsg fsc devinfo vbmeta vbmeta_system dtbo boot recovery misc"
die() { echo "FATAL: $*"; echo "EXIT CODE: 1"; exit 1; }
n=$(adb devices | tr -d '\r' | awk 'NR>1 && $2=="recovery"' | wc -l)
[ "$n" = 1 ] || { adb devices; die "need exactly one device in recovery mode (OrangeFox), found $n"; }
[ "$(rsh 'id -u')" = 0 ] || die "adb shell is not root"
prod=$(rsh 'getprop ro.product.device'); echo "device: $prod"
case "$prod" in sweet|sweetin) ;; *) die "not a sweet ($prod)";; esac
rsh 'mount' | grep -q ' /tmp type tmpfs ' || die "/tmp on the phone is not tmpfs (RAM): refusing to stage there"
STAGE=/tmp/vx-backup
# Windows adb needs a Windows destination path; files are then moved into OUT
case "$ADB" in
*.exe) WIN=/mnt/c/vx-backup-tmp; mkdir -p "$WIN"; pulldst() { wslpath -w "$WIN/$1"; }; pulled() { echo "$WIN/$1"; } ;;
*) WIN=; pulldst() { echo "$OUT/$1"; }; pulled() { echo "$OUT/$1"; } ;;
esac
mkdir -p "$OUT" && chmod 700 "$OUT"
rsh 'ls -l /dev/block/by-name/' > "$OUT/by-name.txt"
rsh "mkdir -p $STAGE"
fail=0; got=0
for p in $PARTS; do
	dev=/dev/block/by-name/$p
	[ "$(rsh "[ -e $dev ] && echo y")" = y ] || { echo "skip $p (not present)"; continue; }
	size=$(rsh "blockdev --getsize64 $dev")
	remote=$(rsh "sha256sum $dev" | awk '{print $1}')
	rsh "dd if=$dev of=$STAGE/$p.img bs=1048576 2>/dev/null"
	staged=$(rsh "sha256sum $STAGE/$p.img" | awk '{print $1}')
	(cd /mnt/c 2>/dev/null || true; adb pull "$STAGE/$p.img" "$(pulldst "$p.img")" > /dev/null 2>&1)
	rsh "rm -f $STAGE/$p.img"
	src=$(pulled "$p.img"); [ "$src" = "$OUT/$p.img" ] || mv -f "$src" "$OUT/$p.img" 2>/dev/null
	local_sum=$(sha256sum "$OUT/$p.img" 2>/dev/null | awk '{print $1}')
	lsize=$(stat -c %s "$OUT/$p.img" 2>/dev/null || echo 0)
	if [ -n "$remote" ] && [ "$remote" = "$staged" ] && [ "$remote" = "$local_sum" ] && [ "$size" = "$lsize" ]; then
		echo "ok   $p  $lsize B  $local_sum"; got=$((got+1))
	else
		echo "FAIL $p  size phone=$size local=$lsize  sha phone=$remote staged=$staged local=$local_sum"; fail=1
	fi
done
rsh "rmdir $STAGE 2>/dev/null"
[ -n "$WIN" ] && rmdir "$WIN" 2>/dev/null
(cd "$OUT" && sha256sum ./*.img > SHA256SUMS)
chmod 600 "$OUT"/*
echo "backup: $OUT ($got images)"
echo "EXIT CODE: $fail"; exit $fail
