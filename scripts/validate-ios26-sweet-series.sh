#!/bin/bash
# Reproduce, on Linux, the patch stage of DC28088/ios-sweet .github/workflows/xnu26.yml (the kernel that boots
# iOS 26.6.2 on sweet), without macOS:
#   xnu-12377.121.6 (apple-oss-distributions, MACOS_VERSION=26.5)
#   + blacktop/darwin-xnu-build@DXB_SHA: its pre-patch seds and patches/26.0 (00_setup_coreentitlements.sh dropped:
#     that is the CI's use_kdk=false path, replaced by Bergamota 0027 stub)
#   + ry-diffusion/Bergamota@BERG_SHA xnu/patches-12377/*  (copied as sweet-*)
#   + DC28088/ios-sweet@DC_SHA xnu/patches-12377/*.patch   (copied as sweet-*)
# in dxb's order (.sh first, then .patch by name), MACHINE_CONFIG=SWEET. Like the CI, a sweet-* patch that does not
# apply is fatal; dxb's own may be skipped with a warning. Result: an applied tree + a log with every step's code.
# It does NOT compile (the SWEET config is built with Xcode 26 + KDK on macOS; see BUILD-REPORT.md).
#   scripts/validate-ios26-sweet-series.sh [OUTDIR]
set -u -o pipefail
VX=$HOME/VORTEX-IOS26
DXB_SHA=${DXB_SHA:-663906528d1cd5ea8fde7de6f16de73db9511549}
BERG_SHA=${BERG_SHA:-37a7a7a917fc09945ed2f7d1ae68b84d4525b4cb}
DC_SHA=${DC_SHA:-a669078fdea4f036e28a888ecb1eb9a035cc79c8}
XNU_TAG=xnu-12377.121.6
OUT=${1:-$VX/build/ios26-sweet-series}
LOG=$(cd "$(dirname "$0")/.." && pwd)/logs/ios26-sweet-series-$(date +%Y%m%d-%H%M%S).log
exec > >(tee "$LOG") 2>&1
echo "DXB_SHA=$DXB_SHA BERG_SHA=$BERG_SHA DC_SHA=$DC_SHA XNU_TAG=$XNU_TAG OUT=$OUT"
die() { echo "FATAL: $*"; echo "EXIT CODE: 1"; exit 1; }
rm -rf "$OUT" && mkdir -p "$OUT/patches" "$OUT/bin" || die mkdir
# xnu source
git clone -q --depth 1 --branch "$XNU_TAG" https://github.com/apple-oss-distributions/xnu.git "$OUT/xnu" || die "clone xnu"
echo "xnu HEAD $(git -C "$OUT/xnu" rev-parse HEAD)"
# patch sources (the local reference clones, pinned commits)
git -C "$VX/build/series/dxb" rev-parse HEAD | grep -q "^$DXB_SHA" || die "dxb clone not at $DXB_SHA"
cp "$VX/build/series/dxb/patches/26.0/"* "$OUT/patches/" && rm "$OUT/patches/00_setup_coreentitlements.sh"
n=0; for f in $(git -C "$VX/refs/Bergamota" ls-tree --name-only "$BERG_SHA" xnu/patches-12377/ | grep -E '\.(patch|sh)$'); do
	git -C "$VX/refs/Bergamota" show "$BERG_SHA:$f" > "$OUT/patches/sweet-$(basename "$f")"; n=$((n+1)); done
echo "Bergamota files: $n"
m=0; for f in $(git -C "$VX/refs/dc-ios-sweet" ls-tree --name-only "$DC_SHA" xnu/patches-12377/ | grep -E '\.patch$'); do
	git -C "$VX/refs/dc-ios-sweet" show "$DC_SHA:$f" > "$OUT/patches/sweet-$(basename "$f")"; m=$((m+1)); done
echo "DC28088 files: $m"
(cd "$OUT/patches" && sha256sum ./* > ../series-SHA256SUMS)
# xcrun stand-in for 0026-stage-hfs.sh (it only asks for an SDK path to copy TargetConditionals.h)
cat > "$OUT/bin/xcrun" <<EOF
#!/bin/sh
echo "$VX/toolchain/sdks/iPhoneOS16.5.sdk"
EOF
chmod +x "$OUT/bin/xcrun"; export PATH="$OUT/bin:$PATH"
cd "$OUT/xnu" || die cd
git config user.email vortex@localhost; git config user.name vortex
# dxb pre-patch seds (GNU sed form of dxb build.sh patches())
sed -i 's|^AVAILABILITY_PL="${SDKROOT}/${DRIVERKITROOT}|AVAILABILITY_PL="${FAKEROOT_DIR}|g' bsd/sys/make_symbol_aliasing.sh
sed -i 's|^#include.*BSD.xcconfig.*||g' libsyscall/Libsyscall.xcconfig
sed -i 's|^LDFLAGS_KERNEL_SDK	= -L$(SDKROOT).*|LDFLAGS_KERNEL_SDK	= -L$(FAKEROOT_DIR)/usr/local/lib/kernel -lfirehose_kernel|g' makedefs/MakeInc.def
sed -i 's|^\(INCFLAGS_SDK[[:space:]]*=\) -I$(SDKROOT)/usr/local/include/\(kernel\)\{0,1\}|\1 -I$(FAKEROOT_DIR)/usr/local/include/kernel|' makedefs/MakeInc.def
sed -i 's|export MIG := $(shell $(XCRUN) -sdk $(SDKROOT) -find mig)|export MIG := $(shell find $(FAKEROOT_DIR) -name "mig")|g' makedefs/MakeInc.cmd
sed -i 's|export MIGCOM := $(shell $(XCRUN) -sdk $(SDKROOT) -find migcom)|export MIGCOM := $(shell find $(FAKEROOT_DIR) -name "migcom")|g' makedefs/MakeInc.cmd
export MACHINE_CONFIG=SWEET MACOS_VERSION=26.5 KDKROOT=/nonexistent
export LC_ALL=C
ok=0; skipped=0; fatal=0
for s in "$OUT/patches"/*.sh; do
	echo "RUN $(basename "$s")"; bash "$s"; rc=$?; echo "  rc=$rc"; [ $rc = 0 ] || die "script $(basename "$s") rc=$rc"
done
for p in "$OUT/patches"/*.patch; do
	b=$(basename "$p")
	if chk=$(git apply --check "$p" 2>&1); then
		git apply "$p" && { echo "APPLIED $b"; ok=$((ok+1)); } || { echo "APPLY-FAILED-AFTER-CHECK $b"; fatal=$((fatal+1)); }
	else
		case "$b" in
		sweet-*) echo "FATAL-NOT-APPLYING $b: $chk"; fatal=$((fatal+1));;
		*) echo "SKIPPED(dxb) $b: $(echo "$chk" | head -1)"; skipped=$((skipped+1));;
		esac
	fi
done
git add -A >/dev/null && git commit -qm "xnu-12377.121.6 + dxb 26.0 + Bergamota $BERG_SHA + DC28088 $DC_SHA (SWEET)"
echo "SUMMARY applied=$ok dxb_skipped=$skipped fatal=$fatal"
echo "tree: $OUT/xnu ($(git rev-parse HEAD))"
grep -c 'SWEET' makedefs/MakeInc.def | sed 's/^/MakeInc.def SWEET mentions: /'
ls -d osfmk/arm/*SWEET* pexpert/pexpert/arm64/SWEET.h 2>/dev/null
rc=0; [ $fatal = 0 ] || rc=1
echo "EXIT CODE: $rc"; exit $rc
