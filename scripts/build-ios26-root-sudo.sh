#!/bin/bash
# Build the iOS 26.6.2 (23G90, iPhone12,1) HFSX root for sweet with Renegade (Bergamota 11bca72), as DC28088 did
# (NOTES 2026-11-13: mkroot-full.py --size 24g --no-jb, berga-tools-v3). RUN WITH: sudo -E bash THIS_SCRIPT
#
# What runs as root (RENEGADE_DRY_RUN=1 of the same command lists it, see BUILD-REPORT §10):
#   - insmod of the hfsplus.ko built from linux-msft-wsl-6.18.58.1 (the WSL kernel has no HFS+), only if vermagic matches
#   - truncate + mkfs.hfsplus of an IMAGE FILE, losetup of that file, mount -t hfsplus, apfs-fuse of the IPSW dmgs,
#     bind mounts, umount, fsck.hfsplus -n; all under ~/VORTEX-IOS26/private/ios26-root. No real disk is touched.
# Resume after a failure in a later stage: sudo -E env STAGES=tweaks,seal,verify,simg bash THIS_SCRIPT
# Nothing is downloaded as root: dmgs (Apple CDN, decrypted with ipsw), ldid (pinned SHA-256) and berga-tools-v3
# (manifest verified) were fetched beforehand as the normal user.
set -u -o pipefail
[ "$(id -u)" = 0 ] || { echo "run with: sudo -E bash $0"; exit 1; }
U=${SUDO_USER:?run through sudo}
UH=$(getent passwd "$U" | cut -d: -f6)
VX=$UH/VORTEX-IOS26
T=$VX/toolchain
W=$VX/work/bergamota-root
P=$VX/private/ios26-root
KO=$T/src/wsl-kernel-6.18.58.1/fs/hfsplus/hfsplus.ko
LOG=$VX/VORTEX-IOS26-SWEET/logs/ios26-root-build-$(date +%Y%m%d-%H%M%S).log
exec > >(tee "$LOG") 2>&1
die() { echo "FATAL: $*"; echo "EXIT CODE: 1"; chown "$U:" "$LOG"; exit 1; }
echo "== checks"
for d in 094-95954-090.dmg 094-97202-092.dmg 094-96441-094.dmg; do
	[ -s "$P/ipsw/23G90__iPhone12,1/$d" ] || die "missing decrypted dmg $d (run the user-side preparation first)"
done
[ -x "$W/research/jb/ldid-host-v2.1.5-procursus7/ldid_linux_x86_64" ] || die "ldid not prefetched"
[ -d "$VX/private/berga-tools-cache/berga-tools-v3" ] || die "berga-tools-v3 not prefetched"
free_gb=$(df --output=avail -BG "$P" | tail -1 | tr -dc 0-9); echo "free: ${free_gb} GB"
[ "$free_gb" -ge 60 ] || die "need >= 60 GB free"
echo "== hfsplus"
if grep -qw hfsplus /proc/filesystems; then echo "hfsplus already available"
else
	[ -f "$KO" ] || die "hfsplus.ko not built"
	vm=$(modinfo -F vermagic "$KO"); echo "module vermagic: $vm"
	case "$vm" in "$(uname -r) "*) ;; *) die "vermagic does not match running kernel $(uname -r)";; esac
	insmod "$KO" || die "insmod hfsplus.ko failed (dmesg: $(dmesg | tail -3))"
	grep -qw hfsplus /proc/filesystems || die "hfsplus not registered after insmod"
	echo "hfsplus loaded"
fi
echo "== renegade root"
export PATH=$T/rootbin:$T/src/apfs-fuse/build:$T/rootdev/sbin:$T/rootdev/usr/sbin:$T/rootdev/usr/bin:$T/hostbin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export RENEGADE_TARGET=ios26 RENEGADE_TOOLS_CACHE=$VX/private/berga-tools-cache RENEGADE_MIN_FREE_GB=10
for b in apfs-fuse mkfs.hfsplus fsck.hfsplus dropbearkey losetup mount; do command -v $b >/dev/null || die "$b not on PATH"; done
cd "$W" || die "no $W"
start=$(date +%s)
# STAGES=tweaks,seal,verify,simg resumes on an image whose copy/macho/cache stages are done (as DC28088 finish-root.sh)
STAGES=${STAGES:-copy,macho,cache,tweaks,seal,verify,simg}; echo "stages: $STAGES"
python3 -I tools/renegade/mkroot-full.py --size 24g --no-jb --stages "$STAGES"; rc=$?
echo "renegade rc=$rc after $(( ($(date +%s) - start) / 60 )) min"
# leave nothing mounted, give the files back to the user
for m in $(findmnt -rn -o TARGET | grep "^$P/" | sort -r); do umount "$m" 2>/dev/null || fusermount3 -u "$m" 2>/dev/null; done
for l in $(losetup -j "$P/ios26-root-full.img" -O NAME -n 2>/dev/null); do losetup -d "$l"; done
chown -R "$U:" "$P" "$W/research" "$LOG"
ls -l "$P"/*.simg "$P"/*.img 2>/dev/null
echo "EXIT CODE: $rc"; exit $rc
