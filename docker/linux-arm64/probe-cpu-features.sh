#!/usr/bin/env bash
# Run this ON the target device (Toradex / XM200G), then paste the full output.
# Usage: bash probe-cpu-features.sh
set -euo pipefail

section() { printf '\n===== %s =====\n' "$1"; }

section "system"
uname -a
command -v lscpu >/dev/null && lscpu || echo "lscpu not installed"

section "cpuinfo"
if [[ -r /proc/cpuinfo ]]; then
    grep -E '^(processor|model name|Hardware|CPU implementer|CPU architecture|CPU variant|CPU part|Features|BogoMIPS)' /proc/cpuinfo
else
    echo "/proc/cpuinfo not readable"
fi

section "feature summary (unique Features lines)"
awk -F: '/^Features/ {gsub(/^ +/,"",$2); print $2}' /proc/cpuinfo 2>/dev/null | sort -u

section "hwcaps (from getconf if available)"
for name in AUXV_HWCAP AUXV_HWCAP2; do
    val=$(getconf "$name" 2>/dev/null || true)
    if [[ -n "$val" ]]; then
        printf '%s=0x%x (%d)\n' "$name" "$val" "$val"
    fi
done

section "hwcap decode (best-effort)"
PY=
command -v python3 >/dev/null && PY=python3
command -v python >/dev/null && [[ -z "$PY" ]] && PY=python
if [[ -n "$PY" ]]; then
"$PY" <<'PY'
import ctypes, ctypes.util

def read_auxv():
    # AT_HWCAP=16, AT_HWCAP2=26 on aarch64
    libc = ctypes.CDLL(ctypes.util.find_library("c"), use_errno=True)
    getauxval = libc.getauxval
    getauxval.argtypes = [ctypes.c_ulong]
    getauxval.restype = ctypes.c_ulong
    return getauxval(16), getauxval(26)

HWCAP = {
    0: "FP", 1: "ASIMD", 2: "EVTSTRM", 3: "AES", 4: "PMULL", 5: "SHA1",
    6: "SHA2", 7: "CRC32", 8: "ATOMICS", 9: "FPHP", 10: "ASIMDHP",
    11: "CPUID", 12: "ASIMDRDM", 13: "JSCVT", 14: "FCMA", 15: "LRCPC",
    16: "DCPOP", 17: "SHA3", 18: "SM3", 19: "SM4", 20: "ASIMDDP",
    21: "SHA512", 22: "SVE", 23: "ASIMDFHM", 24: "DIT", 25: "USCAT",
    26: "ILRCPC", 27: "FLAGM", 28: "SSBS", 29: "SB", 30: "PACA",
    31: "PACG",
}
HWCAP2 = {
    0: "DCPODP", 1: "SVE2", 2: "SVEAES", 3: "SVEPMULL", 4: "SVEBITPERM",
    5: "SVEBF16", 6: "I8MM", 7: "BF16", 8: "DGH", 9: "RNG", 10: "BTLB",
    11: "MTE", 12: "ECV", 13: "AFP", 14: "RPRES",
}

def decode(val, table):
  return [name for bit, name in table.items() if val & (1 << bit)]

hwcap, hwcap2 = read_auxv()
print(f"AT_HWCAP  = 0x{hwcap:x}")
print("  " + ", ".join(decode(hwcap, HWCAP)) or "(none)")
print(f"AT_HWCAP2 = 0x{hwcap2:x}")
print("  " + ", ".join(decode(hwcap2, HWCAP2)) or "(none)")
PY
else
    echo "python not available for hwcap decode"
fi

section "compiler probes (if gcc exists on device)"
if command -v gcc >/dev/null; then
    gcc --version | head -1
    for march in armv8-a armv8.2-a armv8.2-a+dotprod armv8.2-a+fp16 armv8.2-a+fp16+dotprod armv8.2-a+fp16+bf16+dotprod; do
        if gcc -march="$march" -c -x c /dev/null -o /dev/null 2>/dev/null; then
            echo "gcc accepts: -march=$march"
        else
            echo "gcc rejects: -march=$march"
        fi
    done
else
    echo "gcc not on device (ok for embedded images)"
fi

section "opencv mapping (inferred)"
features=$(awk -F: '/^Features/ {print $2}' /proc/cpuinfo | head -1)
echo "Raw Features: ${features:-unknown}"
echo ""
echo "OpenCV 4.13 aarch64 (typical mapping):"
echo "  NEON         -> always ON for armv8-a (ASIMD is baseline)"
if grep -q 'asimddp\|dotprod' <<<"${features:-}"; then
    echo "  NEON_DOTPROD -> YES (asimddp/dotprod in cpuinfo)"
else
    echo "  NEON_DOTPROD -> likely NO"
fi
if grep -q 'asimdhp\|fp16' <<<"${features:-}"; then
    echo "  NEON_FP16    -> YES"
else
    echo "  NEON_FP16    -> likely NO"
fi
if grep -q 'bf16' <<<"${features:-}"; then
    echo "  NEON_BF16    -> YES"
else
    echo "  NEON_BF16    -> likely NO"
fi
echo ""
echo "Suggested -march for cross-build (starting point):"
if grep -q 'asimddp\|dotprod' <<<"${features:-}"; then
    echo "  -march=armv8.2-a+dotprod"
elif grep -q 'asimdhp\|fp16' <<<"${features:-}"; then
    echo "  -march=armv8.2-a+fp16"
else
    echo "  -march=armv8-a"
fi

section "done"
echo "Paste everything above when reporting CPU features."
