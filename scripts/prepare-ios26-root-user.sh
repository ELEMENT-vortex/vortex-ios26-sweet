#!/bin/bash
# User side (no root) of the iOS 26 root build: decrypt the AEA dmgs with ipsw (blacktop 3.1.758, release checksum
# verified; the AEA key comes from Apple's key service named in each file's auth data), then check all three dmgs
# against the SHA-384 digests in Apple's BuildManifest (23G90, iPhone12,1). For AEA entries the manifest digest is
# that of the DECRYPTED dmg (verified on 094-97202-092). Then: sudo -E bash build-ios26-root-sudo.sh
set -u -o pipefail
VX=$HOME/VORTEX-IOS26
source "$VX/toolchain/env.sh"
P=$VX/private/ios26-root
D=$P/ipsw/23G90__iPhone12,1
MF=$P/ipsw/BuildManifest.plist
die() { echo "FATAL: $*"; echo "EXIT CODE: 1"; exit 1; }
[ -f "$MF" ] || die "no BuildManifest"
for a in "$D"/*.aea; do
	[ -e "$a" ] || continue
	out=${a%.aea}
	if [ -s "$out" ]; then echo "$(basename "$out"): already decrypted"; continue; fi
	echo "decrypting $(basename "$a")"
	ipsw fw aea "$a" -o "$D" || die "ipsw fw aea $(basename "$a")"
	[ -s "$out" ] || die "no output for $(basename "$a")"
done
python3 -I - "$MF" "$D" <<'EOF' || die "digest check failed"
import hashlib, os, plistlib, sys
m = plistlib.load(open(sys.argv[1], 'rb')); d = sys.argv[2]
assert m['ProductBuildVersion'] == '23G90' and m['SupportedProductTypes'] == ['iPhone12,1']
bi = m['BuildIdentities'][0]['Manifest']; bad = 0
for k in ('OS', 'Cryptex1,SystemOS', 'Cryptex1,AppOS'):
    name = bi[k]['Info']['Path']; want = bi[k]['Digest'].hex()
    p = os.path.join(d, name[:-4] if name.endswith('.aea') else name)
    if not os.path.exists(p):
        print(f'{os.path.basename(p)}: MISSING'); bad = 1; continue
    h = hashlib.sha384()
    with open(p, 'rb') as f:
        while c := f.read(64 << 20): h.update(c)
    ok = h.hexdigest() == want; bad |= not ok
    print(f'{os.path.basename(p)} ({k}): SHA-384 {"matches" if ok else "DOES NOT MATCH"} BuildManifest ({want[:16]}...)')
sys.exit(bad)
EOF
# a decrypted dmg must be a raw APFS container (NXSB at offset 32)
for f in "$D"/*.dmg; do
	magic=$(dd if="$f" bs=1 skip=32 count=4 2>/dev/null)
	echo "$(basename "$f"): $(stat -c %s "$f") B, magic '$magic'"
	[ "$magic" = NXSB ] || die "$(basename "$f") is not an APFS container"
done
echo "EXIT CODE: 0"
