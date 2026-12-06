#!/bin/bash
# Certificate validation matrix: for each configuration, build the program with and without
# ARU_CERTIFY=1, run both on the same input, require the same hash and cutoffs, and require
# cert_check to accept the certificate.
#   tools/cert_validate.sh OUTDIR [CONFIG...]
# CONFIG = N:B:THREADS:START:WINDOWSHIFT:CASES (CASES = "whole" or a case file; START "0" or
# a COLLATZ_START value). With a case file, each case line becomes a --claim of its class.
set -u
out=${1:?outdir}; shift
here=$(cd "$(dirname "$0")/.." && pwd)
export PATH=/usr/local/cuda/bin:$PATH
configs=${*:-"32:24:4:0:0:whole"}
mkdir -p "$out"
status=0
for c in $configs; do
    IFS=: read n b threads start wshift cases <<< "$c"
    tag="N${n}_B${b}_T${threads}_S${start//[^0-9a-zA-Z]/_}_W${wshift}_$(basename "$cases")"
    d="$out/$tag"; mkdir -p "$d"
    flags="-std=c++17 -O3 -arch=${ARCH:-sm_120} -diag-suppress 177,63 -DARU_PRUNED=1 -DARU_LOOKAHEAD_BITS=$b
           -DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=4
           -DARU_CUTOFF_BITS=123 -DARU_MAXBITS=$n -DARU_WINDOW_SHIFT=$wshift ${EXTRA:-}"
    nvcc $flags -o "$d/plain" "$here/collatz_cudav7.cu" > "$d/build.log" 2>&1 &&
    nvcc $flags -DARU_CERTIFY=1 -o "$d/cert" "$here/collatz_cudav7.cu" >> "$d/build.log" 2>&1 ||
        { echo "FAIL $tag: build"; status=1; continue; }
    claim_args=()
    if [ "$cases" = whole ]; then
        echo "3 2 2 9 1 0" > "$d/cases"; root=1
    else
        cp "$cases" "$d/cases"; root=0
        while read -r base k rest; do claim_args+=(--claim "$k:$base"); done < "$d/cases"
    fi
    env_start=(); [ "$start" != 0 ] && env_start=(COLLATZ_START="$start")
    env "${env_start[@]}" COLLATZ_THREADS=$threads "$d/plain" < "$d/cases" > "$d/plain.hex" 2> "$d/plain.err"
    rc1=$?
    env "${env_start[@]}" COLLATZ_THREADS=$threads COLLATZ_CERT_ROOT=$root COLLATZ_CERT="$d/run.cert" \
        "$d/cert" < "$d/cases" > "$d/cert.hex" 2> "$d/cert.err"
    rc2=$?
    h1=$(grep -o 'Complete hash = [0-9A-F]*' "$d/plain.err" | awk '{print $4}')
    h2=$(grep -o 'Complete hash = [0-9A-F]*' "$d/cert.err" | awk '{print $4}')
    sort "$d/plain.hex" | cmp -s - <(sort "$d/cert.hex"); same=$?
    "$here/build/cert_check" --threads 8 --quiet "${claim_args[@]}" "$d/run.cert" > "$d/check.log" 2>&1
    verdict=$?
    size=$(stat -c %s "$d/run.cert")
    summary=$(grep -E '^(coverage|unlisted)' "$d/check.log" | tr '\n' ' ' | cut -c1-260)
    if [ $rc1 -eq 0 ] && [ $rc2 -eq 0 ] && [ -n "$h1" ] && [ "$h1" = "$h2" ] && [ $same -eq 0 ] && [ $verdict -eq 0 ]; then
        echo "PASS $tag: hash $h1, $(wc -l < "$d/cert.hex") cutoffs, certificate $((size / 1048576)) MiB accepted | $summary"
    else
        echo "FAIL $tag: rc=$rc1/$rc2 hash=$h1/$h2 cutoffs-equal=$((1 - same)) checker=$verdict | $(grep -m3 '^  ' "$d/check.log" | tr '\n' ' ')"
        status=1
    fi
    [ -n "${KEEP:-}" ] || rm -f "$d/run.cert"
done
exit $status
