#!/bin/bash
# Times the program with and without certificates, whole range, B and threads as given.
#   tools/cert_timing.sh OUTDIR B THREADS REPEATS "N:MODES ..."
# MODES (comma list): plain, off (ARU_CERTIFY=1 with COLLATZ_CERT_OFF=1: kernel changes only),
# null (certificate produced and digested, not stored), file (stored in OUTDIR, then deleted),
# off0 and null0 (the same as off and null, built with ARU_CERTIFY_STEPS=0).
# Prints one line per run: N mode seconds hash words; the minimum is what to quote.
set -u
out=${1:?outdir}; b=${2:?B}; threads=${3:?threads}; repeats=${4:?repeats}; plan=${5:?plan}
here=$(cd "$(dirname "$0")/.." && pwd)
export PATH=/usr/local/cuda/bin:$PATH
mkdir -p "$out"
for item in $plan; do
    n=${item%%:*}; modes=${item#*:}
    flags="-std=c++17 -O3 -arch=${ARCH:-sm_120} -diag-suppress 177,63 -DARU_PRUNED=1 -DARU_LOOKAHEAD_BITS=$b
           -DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=4
           -DARU_CUTOFF_BITS=123 -DARU_MAXBITS=$n"
    [ -x "$out/plain$n" ] || nvcc $flags -o "$out/plain$n" "$here/collatz_cudav7.cu" > /dev/null 2>&1
    [ -x "$out/cert$n" ] || nvcc $flags -DARU_CERTIFY=1 -o "$out/cert$n" "$here/collatz_cudav7.cu" > /dev/null 2>&1
    [ -x "$out/certnosteps$n" ] || nvcc $flags -DARU_CERTIFY=1 -DARU_CERTIFY_STEPS=0 -o "$out/certnosteps$n" \
        "$here/collatz_cudav7.cu" > /dev/null 2>&1
    for r in $(seq 1 "$repeats"); do
        for mode in ${modes//,/ }; do
            used=$(nvidia-smi --query-compute-apps=pid --format=csv,noheader | wc -l)
            case $mode in
                plain) bin=$out/plain$n; envs=() ;;
                off) bin=$out/cert$n; envs=(COLLATZ_CERT_OFF=1) ;;
                off0) bin=$out/certnosteps$n; envs=(COLLATZ_CERT_OFF=1) ;;
                discard) bin=$out/cert$n; envs=(COLLATZ_CERT_DISCARD=1 COLLATZ_CERT_WORDS=${WORDS:-150000000}) ;;
                discard0) bin=$out/certnosteps$n; envs=(COLLATZ_CERT_DISCARD=1 COLLATZ_CERT_WORDS=${WORDS:-150000000}) ;;
                plainbig) bin=$out/plain$n; envs=() ;;
                null0) bin=$out/certnosteps$n; envs=() ;;
                null) bin=$out/cert$n; envs=() ;;
                file) bin=$out/cert$n; envs=(COLLATZ_CERT=$out/t.cert) ;;
            esac
            t0=$(date +%s.%N)
            echo "3 2 2 9 1 0" | env "${envs[@]}" COLLATZ_THREADS=$threads "$bin" > "$out/run.hex" 2> "$out/run.err"
            t1=$(date +%s.%N)
            hash=$(grep -o 'Complete hash = [0-9A-F]*' "$out/run.err" | awk '{print $4}')
            words=$(grep -o 'Certificate: [0-9]* words' "$out/run.err" | awk '{print $2}')
            setup=$(grep -o 'Setup seconds = [0-9.]*' "$out/run.err" | awk '{print $4}')
            printf "N=%s mode=%s seconds=%.3f setup=%s hash=%s words=%s other_gpu_procs=%s\n" \
                "$n" "$mode" "$(echo "$t1 - $t0" | bc)" "$setup" "$hash" "${words:-0}" "$used"
            rm -f "$out/t.cert"
        done
    done
done
