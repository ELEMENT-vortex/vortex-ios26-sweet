#!/bin/bash
# Build the sweet ADT (N104AP / iPhone12,1 identity) and the two shim boot images from the CI kernel.
# Recipe = DC28088 NOTES 2026-11-13 (image 26r8): Bergamota mkadt --highmem --display-scale 2 --points 414x896
# --identity n104ap, Bergamota mkpayload, DC28088 shim (a669078) with the sweet DTB.
#   diag-ro : 26r8 cmdline WITHOUT ufsrw=1 rootrw=1 -> sweet_ufs refuses every write (sweet_ufs.c:536, :1345):
#             nothing is written to the phone; the kernel waits for a root it cannot find.
#   26r8    : the literal 26r8 cmdline (read-write root in userdata). ONLY after the iOS root is flashed.
# Apple files (IPSW members, N104AP ADT, the generated ADT, the payloads, the images) stay in ~/VORTEX-IOS26/private.
#   scripts/build-boot-images.sh [KERNEL]
set -u -o pipefail
VX=$HOME/VORTEX-IOS26
source "$VX/toolchain/env.sh"
HERE=$(cd "$(dirname "$0")" && pwd)
KERNEL=${1:-$VX/ARTIFACTS/kernel/kernel.development.sweet.ci-47244606501}
URL=https://updates.cdn-apple.com/2026SummerFCS/4054a88c-e206-4849-817b-8a6263d42ddb/iPhone12,1_26.6.2_23G90_Restore.ipsw
IP=$VX/private/ipsw-23G90-iPhone12,1
W=$VX/work/adt
OUT=$VX/private/boot-images
SHIM=$HERE/../shim-test/shim
die() { echo "FATAL: $*"; echo "EXIT CODE: 1"; exit 1; }
mkdir -p "$IP" "$W/tools" "$W/research/ios26" "$W/out" "$OUT"
# Tools from the SAME Bergamota commit as the kernel (37a7a7a). HEAD (after 1e213d6, 2026-11-26, "Rename sweet to
# bergamota everywhere") names the ADT nodes /bergamota-ufs, /bergamota-fbcon, while this kernel looks up /sweet-ufs:
# with a HEAD ADT the UFS driver fails with ENXIO -> "IOFindBSDRoot: SWEET UFS root ufsroot0 unavailable: 6" (seen 2026-12-04).
TOOLS_REF=${TOOLS_REF:-37a7a7a917fc09945ed2f7d1ae68b84d4525b4cb}
for t in adt.py mkadt.py mkpayload.py; do git -C "$VX/refs/Bergamota" show "$TOOLS_REF:tools/$t" > "$W/tools/$t" || die "git show $t"; done
# 1. DeviceTree from Apple's IPSW (range requests), checked against the SHA-384 in its BuildManifest
if [ ! -f "$IP/DeviceTree.n104ap.im4p" ]; then
	python3 -I "$HERE/fetch-ipsw-member.py" "$URL" Firmware/all_flash/DeviceTree.n104ap.im4p "$IP/DeviceTree.n104ap.im4p" || die fetch
	python3 -I "$HERE/fetch-ipsw-member.py" "$URL" BuildManifest.plist "$IP/BuildManifest.plist" || die fetch
fi
python3 -I - "$IP" <<'EOF' || die "DeviceTree digest does not match BuildManifest"
import hashlib, plistlib, sys
P = sys.argv[1]; m = plistlib.load(open(P + '/BuildManifest.plist', 'rb'))
assert m['ProductBuildVersion'] == '23G90' and m['SupportedProductTypes'] == ['iPhone12,1']
dt = hashlib.sha384(open(P + '/DeviceTree.n104ap.im4p', 'rb').read()).digest()
ok = any(bi['Manifest'].get('DeviceTree', {}).get('Digest') == dt for bi in m['BuildIdentities'])
print('DeviceTree.n104ap.im4p SHA-384 matches BuildManifest 23G90:', ok); sys.exit(0 if ok else 1)
EOF
python3 -I "$W/tools/adt.py" unwrap "$IP/DeviceTree.n104ap.im4p" "$IP/n104ap.adt" || die unwrap
ln -sfn "$IP/n104ap.adt" "$W/research/ios26/n104ap.adt"
# 2. ADT (random-seed is new on every run, so the ADT and images are not bit-identical across runs)
python3 -I "$W/tools/mkadt.py" "$OUT/sweet-n104-2x.adt" --highmem --display-scale 2 --points 414x896 --identity n104ap || die mkadt
# every ADT node the kernel looks up by path must exist (kernel strings "/sweet-*" vs ADT node names)
for n in sweet-ufs sweet-fbcon; do grep -aq "$n" "$OUT/sweet-n104-2x.adt" || die "ADT has no /$n node (tools from the wrong Bergamota commit?)"; done
grep -aq 'bergamota-' "$OUT/sweet-n104-2x.adt" && die "ADT has bergamota-* nodes: tools are post-rename, the kernel uses sweet-*"
# 3. payloads + shim images
RW="debug=0xc serial=3 keepsyms=1 -noprogress rd=ufsroot0 ufsrw=1 rootrw=1 unentitled_ios_sim_launch=1 ignition_level=1 wdt_test=no_user_checkin launchd_unsecure_cache=1 wdt=-1 sweetusb=2 sweetarm64e=1 launchd_disable_all_timeouts=1 -v sweetearlyfb=1 cpus=8"
RO=${RW/ ufsrw=1 rootrw=1/}
for v in diag-ro 26r8; do
	[ $v = diag-ro ] && c=$RO || c=$RW
	python3 -I "$W/tools/mkpayload.py" "$KERNEL" "$OUT/sweet-n104-2x.adt" "$OUT/payload-$v.bin" --cmdline "$c" > /dev/null || die "mkpayload $v"
	rm -rf "$SHIM/out"
	bash "$SHIM/build.sh" "$OUT/payload-$v.bin" > /dev/null || die "shim $v"
	cp "$SHIM/out/shim-boot.img" "$OUT/shim-boot-vx26-$v.img"
	# verification: v2 header, ramdisk == payload, read-only really has no ufsrw=1
	T=$(mktemp -d); unpack_bootimg --boot_img "$OUT/shim-boot-vx26-$v.img" --out "$T" > "$T/info" || die unpack
	grep -q 'boot image header version: 2' "$T/info" || die "$v: not a v2 header"
	cmp -s "$T/ramdisk" "$OUT/payload-$v.bin" || die "$v: ramdisk != payload"
	if [ $v = diag-ro ]; then grep -aq 'ufsrw=1' "$OUT/payload-$v.bin" && die "diag-ro contains ufsrw=1"; fi
	rm -rf "$T"
	echo "$v: $(sha256sum "$OUT/shim-boot-vx26-$v.img")"
	echo "  cmdline: $c"
done
echo "EXIT CODE: 0"
