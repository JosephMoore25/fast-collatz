#!/bin/bash
# Times the on-device certificate check (COLLATZ_CERT_GPU=1, nothing stored) against the plain
# build on one input, and records the per-prefix survivor count the full certificate would hold.
#   tools/cert_gpu_timing.sh OUTDIR N B THREADS REPEATS CASES START "MODE ..."
# MODE = plain:SLOTS | off:SLOTS (certify kernel changes, no stream) | gpu:SLOTS (GPU check).
# CASES = whole or a case file; START = 0 or a COLLATZ_START value.
set -u
out=${1:?}; n=${2:?}; b=${3:?}; threads=${4:?}; repeats=${5:?}; cases=${6:?}; start=${7:?}; modes=${8:?}
here=$(cd "$(dirname "$0")/.." && pwd)
export PATH=/usr/local/cuda/bin:$PATH
mkdir -p "$out"
flags="-std=c++17 -O3 -arch=${ARCH:-sm_120} -diag-suppress 177,63 -DARU_PRUNED=1 -DARU_LOOKAHEAD_BITS=$b
       -DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=4
       -DARU_CUTOFF_BITS=123 -DARU_MAXBITS=$n"
[ -x "$out/plain$n" ] || nvcc $flags -o "$out/plain$n" "$here/collatz_cudav7.cu" > /dev/null 2>&1
[ -x "$out/cert$n" ] || nvcc $flags -DARU_CERTIFY=1 -o "$out/cert$n" "$here/collatz_cudav7.cu" > /dev/null 2>&1
if [ "$cases" = whole ]; then echo "3 2 2 9 1 0" > "$out/cases$n"; root=1; else cp "$cases" "$out/cases$n"; root=0; fi
env_start=(); [ "$start" != 0 ] && env_start=(COLLATZ_START="$start")
for r in $(seq 1 "$repeats"); do
    for m in $modes; do
        mode=${m%%:*}; slots=${m#*:}
        case $mode in
            plain) bin=$out/plain$n; envs=() ;;
            off) bin=$out/cert$n; envs=(COLLATZ_CERT_OFF=1) ;;
            gpu) bin=$out/cert$n; envs=(COLLATZ_CERT_GPU=1 COLLATZ_CERT_ROOT=$root) ;;
        esac
        used=$(nvidia-smi --query-compute-apps=pid --format=csv,noheader | wc -l)
        t0=$(date +%s.%N)
        env "${env_start[@]}" "${envs[@]}" COLLATZ_SLOTS=$slots COLLATZ_THREADS=$threads "$bin" \
            < "$out/cases$n" > "$out/run.hex" 2> "$out/run.err"
        rc=$?
        t1=$(date +%s.%N)
        hash=$(grep -o 'Complete hash = [0-9A-F]*' "$out/run.err" | awk '{print $4}')
        setup=$(grep -o 'Setup seconds = [0-9.]*' "$out/run.err" | awk '{print $4}')
        g=$(grep -o 'GPU certificate check:.*' "$out/run.err" | sed 's/GPU certificate check: //')
        words=$(grep -oE 'Certificate: [0-9]+ words' "$out/run.err" | awk '{print $2}')
        printf "N=%s B=%s mode=%s slots=%s rc=%s seconds=%.3f setup=%s hash=%s structural_words=%s other_gpu_procs=%s %s\n" \
            "$n" "$b" "$mode" "$slots" "$rc" "$(echo "$t1 - $t0" | bc)" "$setup" "$hash" "${words:-0}" "$used" "${g:+| $g}"
        [ "$rc" -eq 0 ] || tail -3 "$out/run.err"
    done
done
