#!/bin/bash
# Flash the Renegade iOS 26.6.2 root (Android sparse image) into sweet's userdata, as DC28088 did on 2026-11-14
# (NOTES: partition-size:userdata 0x1AC4BFB000, max-download 768 MiB, 23 sparse pieces, ~10 min, no error).
#   scripts/flash-ios26-root.sh                 CHECK ONLY (default): reads fastboot variables, writes nothing
#   VX_CONFIRM=borrar-userdata scripts/flash-ios26-root.sh --flash
#                                               DESTRUCTIVE: erases Android userdata and writes the iOS root.
#                                               Only after the user's explicit OK in chat, right before.
# Only `userdata` is written. boot, recovery (OrangeFox), dtbo, vbmeta, persist, modem, bootloader: never touched.
# Afterwards (RAM only, nothing flashed): fastboot boot private/boot-images/shim-boot-vx26-26r8.img
# Uses the Xiaomi package's fastboot 28.0.1 (platform-tools 2019; the C:\adb 1.0.32 one is 2015 and 32-bit off_t).
set -u -o pipefail
VX=$HOME/VORTEX-IOS26
FB=${FB:-"/mnt/c/Program Files (x86)/Redmi Note 10 Pro (Sweet) 19-07-2022/ADB/fastboot.exe"}
SIMG=$VX/private/ios26-root/ios26-root-full.simg
SIMG_SHA=98606f9a3040ceaa31024c4b493550af43afa74b3a2d9c3dfeea411139321aee
STAGE=/mnt/c/vx-flash            # Windows-side copy: fastboot.exe reads a local NTFS file, not a \\wsl$ path
LOG=$VX/VORTEX-IOS26-SWEET/logs/flash-ios26-root-$(date -u +%Y%m%dT%H%M%SZ).log
MODE=check; [ "${1:-}" = --flash ] && MODE=flash
exec > >(tee "$LOG") 2>&1
die() { echo "FATAL: $*"; echo "EXIT CODE: 1"; exit 1; }
fb() { (cd /mnt/c && "$FB" "$@" 2>&1) | tr -d '\r'; }
var() { fb getvar "$1" | sed -n "s/^$1: *//p" | head -1; }
echo "mode: $MODE  $(date -u)"
echo "fastboot: $(fb --version | head -1)"
# 1. image: sparse magic, logical size, hash
[ -s "$SIMG" ] || die "no $SIMG"
read -r magic blksz nblk < <(python3 -I -c "
import struct,sys; h=open(sys.argv[1],'rb').read(28)
m,maj,mi,fh,ch,bs,tb,tc,cs=struct.unpack('<IHHHHIIII',h); print(hex(m),bs,tb)" "$SIMG")
[ "$magic" = 0xed26ff3a ] || die "not an Android sparse image ($magic)"
need=$((blksz*nblk)); echo "image: $(stat -c %s "$SIMG") B sparse, logical $need B ($((need>>30)) GiB)"
# 2. device: exactly one, in the bootloader, a sweet, unlocked
n=$(fb devices | grep -c 'fastboot$'); [ "$n" = 1 ] || { fb devices; die "need exactly one device in fastboot, found $n"; }
prod=$(var product); echo "product: $prod"
case "$prod" in sweet|sweetin) ;; *) die "not a sweet ($prod)";; esac
unl=$(var unlocked); echo "unlocked: $unl"; [ "$unl" = yes ] || die "bootloader not unlocked"
us=$(var is-userspace); echo "is-userspace: ${us:-n/a}"
psize=$(var partition-size:userdata); ptype=$(var partition-type:userdata); mdl=$(var max-download-size)
echo "userdata: size ${psize:-?} type ${ptype:-?}; max-download-size ${mdl:-?}"
[ -n "$psize" ] || die "cannot read partition-size:userdata"
[ $((psize)) -ge "$need" ] || die "userdata ($((psize)) B) smaller than the image ($need B)"
echo "userdata $((psize>>30)) GiB >= image $((need>>30)) GiB: OK"
if [ "$MODE" = check ]; then echo "check only: nothing written"; echo "EXIT CODE: 0"; exit 0; fi
# 3. flash (destructive)
[ "${VX_CONFIRM:-}" = borrar-userdata ] || die "VX_CONFIRM=borrar-userdata not set: refusing to erase userdata"
mkdir -p "$STAGE"; W=$STAGE/ios26-root-full.simg
if [ "$(stat -c %s "$W" 2>/dev/null)" != "$(stat -c %s "$SIMG")" ]; then echo "copying image to $STAGE"; cp "$SIMG" "$W" || die copy; fi
got=$(sha256sum "$W" | cut -d' ' -f1); echo "staged sha256 $got"; [ "$got" = "$SIMG_SHA" ] || die "staged image hash mismatch"
echo "flash start $(date -u +%T)"
FO=$(mktemp); fb flash userdata "$(wslpath -w "$W")" | tee "$FO"
echo "flash end $(date -u +%T)"
# judge by the flash output only (fastboot's exit code is lost in fb's pipe; getvar FAILED lines above don't count)
grep -q 'FAILED' "$FO" && die "fastboot reported FAILED (staged copy kept in $STAGE)"
grep -qE '^(Finished|finished)' "$FO" || die "fastboot did not finish (staged copy kept in $STAGE)"
rm -f "$FO"
rm -f "$W"; rmdir "$STAGE" 2>/dev/null
echo "userdata flashed. Next (RAM only): fastboot boot shim-boot-vx26-26r8.img"
echo "EXIT CODE: 0"
