#!/bin/bash
# EXPERIMENT: compile the SWEET (iOS 26 on sweet) xnu-12377 tree that validate-ios26-sweet-series.sh applied, on Linux,
# with HakiOS's Linux cross-build infrastructure (host mig/tcsh/unifdef, xnu-clang wrapper, LLVM Mach-O tools,
# iPhoneOS16.5 SDK headers, stand-in TrustCache/CoreEntitlements headers). The sweet series itself is built
# upstream with Xcode 26 + KDK 26.5 on macOS; this checks how far a Linux-only build gets and records every error.
# The deps directory is a private copy (the HakiOS baseline build's deps are not touched).
#   scripts/build-sweet-ios26-linux.sh [make args]     default: -k -j6 (keep going, collect all errors)
set -u -o pipefail
VX=$HOME/VORTEX-IOS26
H=$VX/refs/hakios-xnu-kernel
source "$VX/toolchain/env.sh"
export XNU_SRC=$VX/build/ios26-sweet-series/xnu
BASE_DEPS=$VX/build/xnu-12377-hakios-deps
export XNUDEPS=$VX/build/ios26-sweet-deps
LOGDIR=$(cd "$(dirname "$0")/.." && pwd)/logs
STAMP=$(date +%Y%m%d-%H%M%S)
LOG=$LOGDIR/sweet-ios26-linux-build-$STAMP.log
exec > >(tee "$LOG") 2>&1
die() { echo "FATAL: $*"; echo "EXIT CODE: 1"; exit 1; }
[ -d "$XNU_SRC/pexpert/pexpert/arm64" ] && [ -f "$XNU_SRC/pexpert/pexpert/arm64/SWEET.h" ] || die "run validate-ios26-sweet-series.sh first"
[ -x "$BASE_DEPS/host/bin/migcom" ] || die "run build-hakios-kernel.sh first (it makes the host tools)"
if [ ! -d "$XNUDEPS" ]; then cp -a "$BASE_DEPS" "$XNUDEPS" || die "copy deps"; rm -f "$XNUDEPS"/sdk/iPhoneOS16.5.xnu.sdk/usr/local/lib/kernel/.for; fi
export PATH=$XNUDEPS/host/bin:$PATH
# Linux-build port for the SWEET tree (patches/linux-build: HakiOS 0001-build/0002 hunks that apply to SWEET,
# macOS TargetConditionals for staged HFS, TestDextRematch left out, upstream-LLVM crypto asm syntax)
LB=$(cd "$(dirname "$0")/.." && pwd)/patches/linux-build/0001-sweet-linux-build-from-hakios.patch
if git -C "$XNU_SRC" apply --check "$LB" 2>/dev/null; then git -C "$XNU_SRC" apply "$LB" && echo "applied $(basename "$LB")";
elif git -C "$XNU_SRC" apply --check -R "$LB" 2>/dev/null; then echo "$(basename "$LB") already applied";
else die "$(basename "$LB") neither applies nor is applied"; fi
# linker wrapper: HakiOS's, with platform macOS (1) as SWEET objects are XNU_TARGET_OS_OSX
ln -sfn "$(cd "$(dirname "$0")" && pwd)/host/ld-sweet" "$XNUDEPS/host/bin/ld64"
mkdir -p "$XNUDEPS/sdk/Platforms/MacOSX.platform"
# SWEET is built for PLATFORM=MacOSX (XNU_TARGET_OS_OSX), as dxb does; headers still from the iPhoneOS16.5 SDK copy
export XNU_SDK_PATH=$XNUDEPS/sdk/iPhoneOS16.5.xnu.sdk XNU_PLATFORM_PATH=$XNUDEPS/sdk/Platforms/MacOSX.platform
export XNU_SDK_VERSION=26.5 XNU_ARCH=arm64 XNU_CPU_FLAGS="-mcpu=cortex-a55 -D__ARM_ARCH_8_2__=1"  # NOT the macOS default CPU (apple-m1, v8.5 + PAuth): it emits xpaci etc. that SM7150 lacks
export XNU_KERNEL_BUILD=1 KERNEL_BUILD_DATE="$(LC_ALL=C date -u)"
SL=$XNU_SDK_PATH/usr/local
# dxb's seds make the tree look for mig/migcom and firehose under FAKEROOT_DIR
mkdir -p "$SL/bin"; ln -sfn "$XNUDEPS/host/bin/mig" "$SL/bin/mig"; ln -sfn "$XNUDEPS/host/bin/migcom" "$SL/bin/migcom"
# HakiOS's stand-ins for Apple's closed headers (TrustCache, CodeSignature, CoreEntitlements): only files the tree lacks
added=0
while IFS= read -r f; do
	rel=${f#"$H/include/external/"}
	[ -e "$XNU_SRC/EXTERNAL_HEADERS/$rel" ] && continue
	mkdir -p "$(dirname "$XNU_SRC/EXTERNAL_HEADERS/$rel")" && cp "$f" "$XNU_SRC/EXTERNAL_HEADERS/$rel" && added=$((added+1))
done < <(find "$H/include/external" -type f)
echo "stand-in external headers added: $added"
HOST_CC="clang -include $XNUDEPS/hostinc/hostcompat.h -I$XNUDEPS/hostinc -Wno-unused-command-line-argument -Wno-error=implicit-function-declaration"
xnumake() {
	(cd "$XNU_SRC" && make DEFAULT_TARGET=build SDKROOT=macosx ARCH_CONFIGS=ARM64 MACHINE_CONFIGS=SWEET KERNEL_CONFIGS=DEVELOPMENT \
		ARCH_STRING_FOR_CURRENT_MACHINE_CONFIG=arm64 RC_DARWIN_KERNEL_VERSION=12377.121.6 FAKEROOT_DIR="$XNU_SDK_PATH" \
		BUILD_WERROR=0 BUILD_LTO=0 DO_CTFMERGE=0 BUILD_DSYM=0 PLUTIL=plutil HOST_CC="$HOST_CC" \
		HOST_FLEX=flex HOST_BISON=bison HOST_GM4=m4 CC=xnu-clang CXX=xnu-clang++ LOGCOLORS=n "$@")
}
echo "== exporthdrs"
xnumake -j6 exporthdrs > "$LOGDIR/sweet-ios26-exporthdrs-$STAMP.log" 2>&1; rc=$?
echo "exporthdrs rc=$rc (log sweet-ios26-exporthdrs-$STAMP.log)"
[ $rc = 0 ] || { grep -m20 -E 'error:|Error [0-9]' "$LOGDIR/sweet-ios26-exporthdrs-$STAMP.log"; die "exporthdrs failed"; }
E=$XNU_SRC/BUILD/obj/EXPORT_HDRS
echo "== libfirehose_kernel.a for SWEET"
mkdir -p "$XNUDEPS/build/firehose-sweet"
xnu-clang -arch arm64 -mcpu=cortex-a55 -mmacosx-version-min=26.5 -c -Os -mkernel -nostdinc -fno-builtin -DKERNEL=1 -DKERNEL_PRIVATE=1 -DPRIVATE=1 -D__DARWIN_64_BIT_INO_T=1 \
	-DDISPATCH_USE_DTRACE=0 -DOS_ATOMIC_CONFIG_MEMORY_ORDER_DEPENDENCY=1 -DOS_ATOMIC_CONFIG_STARVATION_FREE_ONLY=0 -DOS_FIREHOSE_SPI=1 \
	-DARM64_BOARD_CONFIG_SWEET -I"$XNUDEPS/libdispatch" -I"$XNUDEPS/libdispatch/src" -I"$XNUDEPS/libdispatch/src/firehose" \
	-I$E/osfmk -I$E/bsd -I$E/libkern -I$E/pexpert -I$E/iokit -I$E/security -I"$XNU_SRC/libkern/firehose" -I$E/libkern/os \
	-I"$XNU_SRC/EXTERNAL_HEADERS" -I"$SL/include/kernel" -I"$H/kernel/deps/build/pthread/inc" \
	-o "$XNUDEPS/build/firehose-sweet/firehose_buffer.o" "$XNUDEPS/libdispatch/src/firehose/firehose_buffer.c" || die "firehose"
libtool -static -o "$SL/lib/kernel/libfirehose_kernel.a" "$XNUDEPS/build/firehose-sweet/firehose_buffer.o" || die "libtool"
echo "== link-check stubs (scripts/host/linux_link_stubs.c)"
STUB=$XNUDEPS/build/linux_link_stubs.o
xnu-clang -arch arm64 -mcpu=cortex-a55 -mmacosx-version-min=26.5 -c -Os -mkernel -nostdinc -fno-builtin -o "$STUB" "$(dirname "$0")/host/linux_link_stubs.c" || die "stubs"
echo "== kernel (SWEET DEVELOPMENT arm64)"
[ $# -gt 0 ] || set -- -k -j6
set -- "$@" LD_KERNEL_ARCHIVES="-L$SL/lib/kernel -lfirehose_kernel $STUB"
xnumake "$@" > "$LOGDIR/sweet-ios26-make-$STAMP.log" 2>&1; rc=$?
echo "make rc=$rc (log sweet-ios26-make-$STAMP.log)"
grep -aoE "[A-Za-z0-9_./+-]+\.(c|cpp|h|s|exports)(:[0-9]+){1,2}: (fatal )?error: .*" "$LOGDIR/sweet-ios26-make-$STAMP.log" \
	| sed "s|$XNU_SRC/||" | sort | uniq -c | sort -rn > "$LOGDIR/sweet-ios26-errors-$STAMP.txt"
echo "distinct error lines: $(wc -l < "$LOGDIR/sweet-ios26-errors-$STAMP.txt") (sweet-ios26-errors-$STAMP.txt)"
head -40 "$LOGDIR/sweet-ios26-errors-$STAMP.txt"
K=$XNU_SRC/BUILD/obj/DEVELOPMENT_ARM64_SWEET/kernel.development.sweet
[ -f "$K" ] || K=$(ls "$XNU_SRC"/BUILD/obj/DEVELOPMENT_ARM64_SWEET/*.development.sweet 2>/dev/null | head -1)
if [ -n "$K" ] && [ -f "$K" ]; then
	echo "KERNEL: $K $(stat -c %s "$K") bytes"; sha256sum "$K"; strings -a "$K" | grep -m1 'Darwin Kernel Version'
	for s in 'SWEET CPUFREQ: not an SM7150 sweet board' 'SWEET GPU: GPUCC audit v2 at' 'SWEET RENDER: Metal plugin %s selected'; do
		grep -aFq "$s" "$K" && echo "string present: $s" || echo "string MISSING: $s"; done
else
	echo "KERNEL: not produced"
fi
echo "EXIT CODE: $rc"; exit $rc
