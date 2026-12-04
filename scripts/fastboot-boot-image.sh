#!/bin/bash
# fastboot boot (RAM only, nothing flashed) of one of our shim images, with a log.  scripts/fastboot-boot-image.sh NAME
#   NAME = vx26a | vx26b | 26r8 | diag-ro ...  -> ~/VORTEX-IOS26/private/boot-images/shim-boot-vx26-NAME.img or shim-boot-NAME.img
set -u -o pipefail
VX=$HOME/VORTEX-IOS26; B=$VX/private/boot-images
FB=${FB:-"/mnt/c/Program Files (x86)/Redmi Note 10 Pro (Sweet) 19-07-2022/ADB/fastboot.exe"}
I=$B/shim-boot-$1.img; [ -f "$I" ] || I=$B/shim-boot-vx26-$1.img; [ -f "$I" ] || { echo "no image $1"; exit 1; }
L=$VX/VORTEX-IOS26-SWEET/logs/fastboot-boot-$1-$(date -u +%Y%m%dT%H%M%SZ).log
mkdir -p /mnt/c/vx-flash && cp "$I" /mnt/c/vx-flash/b.img
{ date -u; echo "image $(basename "$I") sha256 $(sha256sum < "$I" | cut -c1-64)"; echo "staged sha256 $(sha256sum < /mnt/c/vx-flash/b.img | cut -c1-64)"
  cd /mnt/c; n=$("$FB" devices | tr -d '\r' | grep -c 'fastboot$'); [ "$n" = 1 ] || { echo "need one fastboot device, found $n"; echo "EXIT CODE: 1"; exit 1; }
  p=$("$FB" getvar product 2>&1 | tr -d '\r' | sed -n 's/^product: *//p'); echo "product: $p"; case "$p" in sweet|sweetin) ;; *) echo "not a sweet"; echo "EXIT CODE: 1"; exit 1;; esac
  "$FB" boot 'C:\vx-flash\b.img' 2>&1; echo "EXIT CODE: $?"; } 2>&1 | tr -d '\r' | tee "$L"
rm -f /mnt/c/vx-flash/b.img; rmdir /mnt/c/vx-flash 2>/dev/null; true
