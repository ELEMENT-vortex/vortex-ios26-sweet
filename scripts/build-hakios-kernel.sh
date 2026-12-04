#!/bin/bash
# Build HakiOS xnu-12377.121.6 on Linux (no root) with LLVM 20 Mach-O tools + iPhoneOS16.5 SDK headers.
# The reference checkout (refs/hakios-xnu-kernel) is not modified: the assembled tree and deps go to $VX/build.
# Extra boards (e.g. our sweet package) come in through HAKIOS_DEVICES.
#   scripts/build-hakios-kernel.sh [LOGNAME]
set -o pipefail
VX=$HOME/VORTEX-IOS26
source "$VX/toolchain/env.sh"
export TOOLCHAIN=llvm
export DARWIN_SDK=$VX/toolchain/sdks/iPhoneOS16.5.sdk
export XNU_SRC=${XNU_SRC:-$VX/build/xnu-12377-hakios}
export XNUDEPS=${XNUDEPS:-$XNU_SRC-deps}
export JOBS=${JOBS:-8}
export XNU_WARNINGS=${XNU_WARNINGS:-0}
LOG=$(dirname "$0")/../logs/${1:-hakios-kernel-build}-$(date +%Y%m%d-%H%M%S).log
echo "HAKIOS_DEVICES=${HAKIOS_DEVICES:-} XNU_SRC=$XNU_SRC JOBS=$JOBS" | tee "$LOG"
"${HAKIOS_TREE:-$VX/refs/hakios-xnu-kernel}/kernel/build.sh" -j"$JOBS" 2>&1 | tee -a "$LOG"
rc=${PIPESTATUS[0]}
echo "EXIT CODE: $rc" | tee -a "$LOG"
exit $rc
