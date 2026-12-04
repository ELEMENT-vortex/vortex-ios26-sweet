#!/bin/bash
# Static ISA audit of an arm64 kernel Mach-O for Snapdragon 732G (SM7150: Cortex-A76 + Cortex-A55 = ARMv8.2-A with
# RCPC (LDAPR), dotprod, fp16, crypto; NO pointer authentication, NO LRCPC2, NO FlagM, NO MTE, NO BTI enforcement,
# NO SVE/SME, NO v8.5+ FRINTnn/SB, NO JSCVT (FJCVTZS is ARMv8.3)).
# Hint-space instructions (PACIBSP, AUTIBSP, XPACLRI = hint #7, BTI) are NOPs on these cores and are allowed.
#   scripts/isa-audit.sh KERNEL      exit 0 = none found, 1 = unsupported instructions present, 2 = usage/tool error
set -u -o pipefail
K=${1:?usage: isa-audit.sh KERNEL}
source "$HOME/VORTEX-IOS26/toolchain/env.sh"
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
cp "$K" "$W/k"   # (a copy: llvm-objdump otherwise looks for a .dSYM beside it)
llvm-objdump -d --no-show-raw-insn "$W/k" > "$W/dis" 2>/dev/null || { echo "objdump failed"; exit 2; }
total=$(grep -cE '^\s*[0-9a-f]+:' "$W/dis")
echo "kernel: $K"
echo "instructions disassembled: $total"
declare -A CLASS=(
	[PAC-nonhint]='\b(pacia|pacib|pacda|pacdb|paciza|pacizb|pacdza|pacdzb|autia|autib|autda|autdb|autiza|autizb|autdza|autdzb|xpaci|xpacd|pacga|retaa|retab|braa|brab|braaz|brabz|blraa|blrab|blraaz|blrabz|eretaa|eretab|ldraa|ldrab)\b'
	[LRCPC2]='\b(ldapur|ldapurb|ldapurh|ldapursb|ldapursh|ldapursw|stlur|stlurb|stlurh)\b'
	[FlagM]='\b(cfinv|rmif|setf8|setf16|axflag|xaflag)\b'
	[MTE]='\b(irg|gmi|subp|subps|addg|subg|stg|stzg|st2g|stz2g|ldg|stgp|ldgm|stgm|stzgm)\b'
	[JSCVT]='\bfjcvtzs\b'
	[v8.5-FRINT-SB]='\b(frint32x|frint32z|frint64x|frint64z|sb)\b'
	[SVE-SME]='\b(smstart|smstop|zero|ptrue|whilelo|ld1w|st1w)\b'
	[MOPS-WFxT-LS64]='\b(cpyfp|cpyfm|cpyfe|cpyp|cpym|cpye|setp|setm|sete|wfet|wfit|ld64b|st64b)\b'
	[BF16-I8MM]='\b(bfcvt|bfdot|bfmmla|smmla|ummla|usmmla|usdot|sudot)\b'
)
bad=0
for c in "${!CLASS[@]}"; do
	# each hit is symbolized; words inside known constant tables (data in __TEXT_EXEC that objdump decodes as code,
	# e.g. the SHA-256 round constants K256) are counted apart and do not fail the audit
	grep -E "	${CLASS[$c]}[ 	]" "$W/dis" > "$W/hits" || true
	n=0; d=0
	while read -r line; do
		a=0x${line%%:*}; a=${a// /}
		sym=$(llvm-symbolizer --obj="$W/k" "$a" 2>/dev/null | head -1)
		case "$sym" in K256|K512|K384|_K256|_K512|*_table|*Table*) d=$((d+1)); echo "    data ($sym): $line" >> "$W/data";;
		*) n=$((n+1)); [ $n -le 3 ] && echo "    $sym: $line" >> "$W/show.$c";; esac
	done < "$W/hits"
	printf '%-16s %s%s\n' "$c" "$n" "$([ $d -gt 0 ] && echo " (+$d in constant tables, not code)")"
	[ -f "$W/show.$c" ] && cat "$W/show.$c"
	[ "$n" -gt 0 ] && bad=1
done
echo "allowed hint-space PAC/BTI (NOP on SM7150): $(grep -cE '	(pacibsp|autibsp|paciasp|autiasp|xpaclri|bti|hint	#7)\b' "$W/dis" || true)"
echo "RESULT: $([ $bad = 0 ] && echo 'no instruction outside ARMv8.2+RCPC found' || echo 'UNSUPPORTED instructions present')"
exit $bad
