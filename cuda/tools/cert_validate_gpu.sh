#!/bin/bash
# Validation matrix for the on-device checker (tools/cert_gpu.cuh). For each configuration:
# build the program with and without ARU_CERTIFY=1 and run
#   plain                      the reference hash and cutoffs;
#   COLLATZ_CERT_GPU=2         GPU check, and the full stream, which cert_check checks on the CPU;
#   COLLATZ_CERT_GPU=1         GPU check, and only the structural stream, which cert_check checks.
# Every run must give the same hash and cutoffs, both GPU checks and both CPU checks must
# accept, and the GPU's per-start counts (preimage, lookahead, listed, and starts handed to
# the host) plus cert_check's counts for the CPU-fallback prefixes (the only per-start records
# left in the structural stream) must equal cert_check's counts for the full stream. C sets
# the cutoff bits (default 123; lower values exercise the host hand-off of cutoff starts).
#   tools/cert_validate_gpu.sh OUTDIR [CONFIG...]
# CONFIG = N:B:THREADS:START:WINDOWSHIFT:CASES as in cert_validate.sh. EXTRA adds build flags.
set -u
out=${1:?outdir}; shift
here=$(cd "$(dirname "$0")/.." && pwd)
export PATH=/usr/local/cuda/bin:$PATH
configs=${*:-"32:24:4:0:0:whole"}
mkdir -p "$out"
status=0
num() { grep -oE "$1 [0-9]+" "$2" | head -1 | awk '{print $NF}'; }
for c in $configs; do
    IFS=: read n b threads start wshift cases <<< "$c"
    tag="N${n}_B${b}_T${threads}_S${start//[^0-9a-zA-Z]/_}_W${wshift}_$(basename "$cases")${TAG:-}"
    d="$out/$tag"; mkdir -p "$d"
    flags="-std=c++17 -O3 -arch=${ARCH:-sm_120} -diag-suppress 177,63 -DARU_PRUNED=1 -DARU_LOOKAHEAD_BITS=$b
           -DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=4
           -DARU_CUTOFF_BITS=${C:-123} -DARU_MAXBITS=$n -DARU_WINDOW_SHIFT=$wshift ${EXTRA:-}"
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
    rc0=$?
    rcs=()
    for mode in 2 1; do
        # Mode 2 keeps full per-start buffers for every batch in flight; one slot keeps that
        # within a 16 GB card (it only compares, so its speed does not matter).
        slots=(); [ $mode = 2 ] && slots=(COLLATZ_SLOTS=${SLOTS2:-1})
        [ $mode = 1 ] && [ -n "${SLOTS1:-}" ] && slots=(COLLATZ_SLOTS=$SLOTS1) # 72-bit: 1 on a 16 GB card
        env "${env_start[@]}" "${slots[@]}" COLLATZ_THREADS=$threads COLLATZ_CERT_ROOT=$root COLLATZ_CERT_GPU=$mode \
            COLLATZ_CERT="$d/m$mode.cert" "$d/cert" < "$d/cases" > "$d/m$mode.hex" 2> "$d/m$mode.err"
        rcs+=($?)
        "$here/build/cert_check" --threads 8 --quiet "${claim_args[@]}" "$d/m$mode.cert" > "$d/m$mode.check" 2>&1
        rcs+=($?)
    done
    h0=$(grep -o 'Complete hash64 = [0-9A-F]*' "$d/plain.err" | awk '{print $4}')
    h2=$(grep -o 'Complete hash64 = [0-9A-F]*' "$d/m2.err" | awk '{print $4}')
    h1=$(grep -o 'Complete hash64 = [0-9A-F]*' "$d/m1.err" | awk '{print $4}')
    sort "$d/plain.hex" > "$d/plain.sorted"
    sort "$d/m2.hex" | cmp -s - "$d/plain.sorted"; same2=$?
    sort "$d/m1.hex" | cmp -s - "$d/plain.sorted"; same1=$?
    g2=$(grep -oE 'GPU certificate check:.*' "$d/m2.err"); g1=$(grep -oE 'GPU certificate check:.*' "$d/m1.err")
    gpre=$(echo "$g2" | grep -oE 'preimage [0-9]+' | awk '{print $2}')
    glook=$(echo "$g2" | grep -oE 'lookahead [0-9]+' | awk '{print $2}')
    glisted=$(echo "$g2" | grep -oE 'listed [0-9]+' | awk '{print $2}')
    ghost=$(echo "$g2" | grep -oE '[0-9]+ handed to the host' | awk '{print $1}')
    cpre=$(num 'unlisted starts: preimage' "$d/m2.check")
    clook=$(num 'lookahead' "$d/m2.check")
    clisted=$(num 'listed' "$d/m2.check")
    spre=$(num 'unlisted starts: preimage' "$d/m1.check"); slook=$(num 'lookahead' "$d/m1.check")
    slisted=$(num 'listed' "$d/m1.check")
    ccut=$(num 'cutoffs resolved' "$d/m2.check"); scut=$(num 'cutoffs resolved' "$d/m1.check")
    cpu_prefix_starts=$(grep -oE '[0-9]+ prefixes \([0-9]+ CPU\)' "$d/m2.err" | grep -oE '\([0-9]+' | tr -d '(')
    size2=$(stat -c %s "$d/m2.cert"); size1=$(stat -c %s "$d/m1.cert")
    ok=1
    [ "$rc0" -eq 0 ] || ok=0
    for r in "${rcs[@]}"; do [ "$r" -eq 0 ] || ok=0; done
    [ -n "$h0" ] && [ "$h0" = "$h1" ] && [ "$h0" = "$h2" ] || ok=0
    [ $same1 -eq 0 ] && [ $same2 -eq 0 ] || ok=0
    echo "$g2" | grep -q ACCEPTED && echo "$g1" | grep -q ACCEPTED || ok=0
    [ -n "$gpre" ] && [ $((gpre + spre)) = "$cpre" ] && [ $((glook + slook)) = "$clook" ] &&
        [ $((glisted + slisted)) = "$clisted" ] && [ $((ghost + scut)) = "$ccut" ] || ok=0
    line="hash $h0, $(wc -l < "$d/plain.hex") cutoffs | GPU: preimage $gpre lookahead $glook listed $glisted host $ghost | CPU: preimage $cpre lookahead $clook listed $clisted cutoffs $ccut (CPU-fallback prefixes $cpu_prefix_starts: $spre/$slook/$slisted/$scut) | full $((size2 / 1024)) KiB, structural $((size1 / 1024)) KiB"
    if [ $ok -eq 1 ]; then echo "PASS $tag: $line"
    else
        echo "FAIL $tag: rc=$rc0/${rcs[*]} hash=$h0/$h2/$h1 cutoffs-equal=$((1 - same2))/$((1 - same1)) | $line"
        grep -h -m3 '^  ' "$d/m2.err" "$d/m2.check" "$d/m1.check" | head -5
        status=1
    fi
    [ -n "${KEEP:-}" ] || rm -f "$d/m1.cert" "$d/m2.cert"
done
exit $status
