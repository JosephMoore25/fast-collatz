#!/bin/bash
# Fault injection on a certificate: for each mode, TRIALS random single-record changes, each
# checked by cert_check. Prints one line per trial and a summary per mode.
#   tools/tamper_trials.sh CERT OUTDIR [TRIALS] [MODES...]
set -u
cert=${1:?certificate}; out=${2:?outdir}; trials=${3:-10}; shift 3 2>/dev/null || shift $#
modes=${*:-"drop-class dup-class drop-prefix sibling move-pair rule unlist fewer-steps more-steps exit swap-suffix"}
here=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$out"
g++ -O2 -std=c++17 -o "$out/cert_tamper" "$here/tools/cert_tamper.cpp" || exit 2
check=${CHECK:-$here/build/cert_check}
for mode in $modes; do
    rejected=0; accepted=0; skipped=0
    for seed in $(seq 1 "$trials"); do
        what=$("$out/cert_tamper" "$cert" "$out/t.cert" "$mode" "$seed")
        rc=$?
        if [ $rc -ne 0 ]; then skipped=$((skipped + 1)); continue; fi
        "$check" --threads 8 --quiet "$out/t.cert" > "$out/t.log" 2>&1
        verdict=$?
        reason=$(grep -m1 '^  ' "$out/t.log" | sed 's/^  //')
        if [ $verdict -eq 1 ]; then rejected=$((rejected + 1)); echo "REJECTED  $what | $reason"
        else accepted=$((accepted + 1)); echo "ACCEPTED  $what"; fi
    done
    echo "== $mode: rejected $rejected, accepted $accepted, skipped $skipped"
done
rm -f "$out/t.cert"
