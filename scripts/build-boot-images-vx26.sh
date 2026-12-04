#!/bin/bash
# VORTEX images after 26r8 (iOS 26 home screen, 2026-12-04), following DC28088's 26cF (RECETA-26cF.md) with
# ONLY what works without DC's macOS-built userspace:
#   vx26a = 26r8 + serial=1 (no 100 % poller) + display path of 26cF (sweetfb_*) + sweetamp=2 sweetcharge=2
#           sweetjetsamlimits=0 sweetfiles=1                                   ADT: sweet-n104-2x.adt (as 26r8)
#   vx26b = vx26a + Adreno 618 (sweetgpu=9 sweetwptrkick=1, /sweet-adreno with the phone's own GMU/SQE/ZAP)
#           + Bluetooth (sweetbt* + /arm-io/bluetooth with the phone's crbtfw21/crnv21)   ADT: sweet-n104-2x-bg.adt
# Left out on purpose (need userspace we do not have, or are blocked): sweetmtl/sweetgles (Metal bundle),
# sweetvaudio/sweethaptic (SweetAudio.driver), sweetbb + /baseband (wland), sweetsmmu* + /arm-io/wlan (Wi-Fi blocked),
# sweetpmem, sweeticr/sweetsbmps (dylibs). Dangerous ones from NOTES are never used (RECETA-26cF.md).
#   scripts/build-boot-images-vx26.sh [KERNEL]
set -u -o pipefail
VX=$HOME/VORTEX-IOS26
source "$VX/toolchain/env.sh"
HERE=$(cd "$(dirname "$0")" && pwd)
KERNEL=${1:-$VX/ARTIFACTS/kernel/kernel.development.sweet.ci-47244606501}
OUT=$VX/private/boot-images
FW=$VX/private/sweet-firmware-20261204
DCT=$VX/refs/dc-ios-sweet/tools          # DC28088 a669078: sweet-* node names, same as this kernel
W=$VX/work/adt
SHIM=$HERE/../shim-test/shim
die() { echo "FATAL: $*"; echo "EXIT CODE: 1"; exit 1; }
[ -f "$OUT/sweet-n104-2x.adt" ] || die "run build-boot-images.sh first (base ADT)"
(cd "$FW" && sha256sum -c --quiet SHA256SUMS.phone) || die "firmware does not match the phone's sha256"
sha() { sha256sum "$1" | cut -d' ' -f1; }
G=$FW/vendor/firmware
# 1. ADT: base (Bergamota 37a7a7a mkadt) + /arm-io/bluetooth + /sweet-adreno
python3 -E -s "$DCT/adt-add-bluetooth.py" "$OUT/sweet-n104-2x.adt" "$W/out/sweet-n104-2x-b.adt" "$FW/bt/image" || die bluetooth
python3 -E -s "$DCT/sweet-adreno-firmware.py" "$W/out/sweet-n104-2x-b.adt" "$G/a618_gmu.bin" "$OUT/sweet-n104-2x-bg.adt" \
	--sha256 "$(sha "$G/a618_gmu.bin")" --sqe-firmware "$G/a630_sqe.fw" --sqe-sha256 "$(sha "$G/a630_sqe.fw")" \
	--zap-metadata "$G/a615_zap.mdt" --zap-metadata-sha256 "$(sha "$G/a615_zap.mdt")" \
	--zap-code "$G/a615_zap.b02" --zap-code-sha256 "$(sha "$G/a615_zap.b02")" || die adreno
for n in sweet-ufs sweet-fbcon sweet-adreno bluetooth; do grep -aq "$n" "$OUT/sweet-n104-2x-bg.adt" || die "bg ADT lacks $n"; done
grep -aq 'bergamota-' "$OUT/sweet-n104-2x-bg.adt" && die "bg ADT has bergamota-* nodes"
ls -l "$OUT/sweet-n104-2x-bg.adt"
# 2. cmdlines (26r8 base; serial=1 instead of 3; -noprogress dropped as in 26bU)
BASE="debug=0xc serial=1 keepsyms=1 rd=ufsroot0 ufsrw=1 rootrw=1 unentitled_ios_sim_launch=1 ignition_level=1 wdt_test=no_user_checkin launchd_unsecure_cache=1 wdt=-1 sweetusb=2 sweetarm64e=1 launchd_disable_all_timeouts=1 -v sweetearlyfb=1 cpus=8"
A="$BASE sweetfb_scale=2 sweetamp=2 sweetcharge=2 sweetfiles=1 sweetfb_hz=60 sweetfb_mdp=1 sweetfb_flip=1 sweetjetsamlimits=0 sweetfb_hw=1 sweetfb_ec=3"
B="$A sweetbt=1 sweetbtfast=1 sweetbtibs=1 sweetbtsk=1 sweetgpu=9 sweetwptrkick=1"
for v in vx26a vx26b; do
	[ $v = vx26a ] && { c=$A; adt=$OUT/sweet-n104-2x.adt; } || { c=$B; adt=$OUT/sweet-n104-2x-bg.adt; }
	[ ${#c} -lt 607 ] || die "$v cmdline too long (${#c})"
	python3 -I "$W/tools/mkpayload.py" "$KERNEL" "$adt" "$OUT/payload-$v.bin" --cmdline "$c" > /dev/null || die "mkpayload $v"
	rm -rf "$SHIM/out"; bash "$SHIM/build.sh" "$OUT/payload-$v.bin" > /dev/null || die "shim $v"
	cp "$SHIM/out/shim-boot.img" "$OUT/shim-boot-$v.img"
	T=$(mktemp -d); unpack_bootimg --boot_img "$OUT/shim-boot-$v.img" --out "$T" > "$T/info" || die unpack
	grep -q 'boot image header version: 2' "$T/info" || die "$v: not v2"
	cmp -s "$T/ramdisk" "$OUT/payload-$v.bin" || die "$v: ramdisk != payload"
	grep -aq 'serial=3' "$OUT/payload-$v.bin" && die "$v: serial=3 present"
	rm -rf "$T"
	echo "$v: $(sha256sum "$OUT/shim-boot-$v.img")"
	echo "  ADT $(basename "$adt"), cmdline (${#c}): $c"
done
echo "EXIT CODE: 0"
