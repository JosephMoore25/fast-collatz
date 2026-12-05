#!/bin/bash
# Compare collatz_cudav7.cu with the independent reference tools/ref_check.cpp over the
# whole range n < 2^N, for several N and pruning settings. Every build also forces
# whole-batch GPU-versus-CPU spot checks. Prints one PASS/FAIL line per run.
#
#   tools/validate_small.sh OUTDIR "N1 N2 ..." "B:K:MERGE:MOD[:WIDE:NARROW] ..."
# e.g. tools/validate_small.sh /tmp/v "28 32 36" "24:0:0:9 24:13:1:9 28:13:1:81 36:13:1:81:1:24"
# WIDE:NARROW (default 16:B) gives groups >= WIDE a lookahead of NARROW bits instead of B.
# Memory is about 2^(B-3) bytes per wide group on the GPU and again on the host.
# EXTRA adds nvcc flags to every build (e.g. EXTRA=-DARU_JUMP_NARROW=1).
# CUTOFF (default 100) sets ARU_CUTOFF_BITS in the program and the reference alike.
# COLLATZ_START (e.g. 2^73), if set, checks the window [S, S + 2^N) in both instead of [0, 2^N).
# GPU runs go through GUARD (default: sibling profiling-n49/scripts/guarded.sh) when it exists.
set -u
out=${1:?outdir}; ns=${2:?N list}; cfgs=${3:?config list}
here=$(cd "$(dirname "$0")/.." && pwd)
guard=${GUARD:-$here/../../profiling-n49/scripts/guarded.sh}
[ -x "$guard" ] || guard=""
export PATH=/usr/local/cuda/bin:$PATH
arch=${ARCH:-sm_120}
mkdir -p "$out"
cutoff=${CUTOFF:-100}
ref_flags=("-DREF_CUTOFF_BITS=$cutoff")
for flag in ${EXTRA:-}; do
    case "$flag" in
        -DARU_WINDOW_SHIFT|-DARU_WINDOW_SHIFT=*) ref_flags+=("$flag") ;;
    esac
done
g++ -O2 -std=c++17 -pthread "${ref_flags[@]}" -o "$out/ref_check" "$here/tools/ref_check.cpp" || exit 1

# Build every variant in parallel.
for n in $ns; do for c in $cfgs; do
    IFS=: read b k m mod wide narrow <<< "$c"; wide=${wide:-16}; narrow=${narrow:-$b}
    bin="$out/c${n}_B${b}_K${k}_M${m}_mod${mod}_W${wide}_${narrow}"
    threads=256; [ "$k" -gt 0 ] && [ "$k" -le 13 ] && threads=1024
    "${NVCC:-nvcc}" -std=c++17 -O3 -arch=$arch -diag-suppress 177 -DARU_MAXBITS=$n -DARU_LOOKAHEAD_BITS=$b \
         -DARU_JUMP_BITS=$k -DARU_MERGE_EXITS=$m -DARU_PREIMAGE_MOD=$mod -DARU_THREADS=$threads \
         -DARU_LOOKAHEAD_WIDE_GROUPS=$wide -DARU_LOOKAHEAD_NARROW_BITS=$narrow \
         -DARU_FORCE_SPOTCHECK=1 -DARU_CUTOFF_BITS=$cutoff ${EXTRA:-} -o "$bin" "$here/collatz_cudav7.cu" > "$bin.build" 2>&1 &
    while [ "$(jobs -r | wc -l)" -ge 6 ]; do wait -n; done
done; done
wait

status=0
for n in $ns; do for c in $cfgs; do
    IFS=: read b k m mod wide narrow <<< "$c"; wide=${wide:-16}; narrow=${narrow:-$b}
    bin="$out/c${n}_B${b}_K${k}_M${m}_mod${mod}_W${wide}_${narrow}"
    tag="N=$n B=$b K=$k merge=$m mod=$mod wide=$wide:$narrow"
    if [ ! -x "$bin" ]; then echo "FAIL $tag: build failed ($bin.build)"; status=1; continue; fi
    "$out/ref_check" "$n" "$b" "$k" "$m" "$mod" 8 "$wide" "$narrow" > "$bin.ref.hex" 2> "$bin.ref.err"
    ref=$(grep -o 'Complete hash = [0-9A-F]*' "$bin.ref.err" | awk '{print $4}')
    $guard bash -c "echo '3 2 2 9 1 0' | COLLATZ_THREADS=4 COLLATZ_CHECK_PRECOMPUTE=\$([ $b -le 28 ] && echo 1) \
        '$bin' > '$bin.hex' 2> '$bin.err'"
    rc=$?
    gpu=$(grep -o 'Complete hash = [0-9A-F]*' "$bin.err" | awk '{print $4}')
    spots=$(grep -o 'Spot checks = [0-9]*' "$bin.err" | awk '{print $4}')
    sort "$bin.hex" | cmp -s - <(sort "$bin.ref.hex"); same_cutoffs=$?
    contaminated=$(grep -c CONTAMINATED "$bin.err")
    if [ $rc -eq 0 ] && [ -n "$ref" ] && [ "$ref" = "$gpu" ] && [ $same_cutoffs -eq 0 ]; then
        echo "PASS $tag: hash $gpu, $(wc -l < "$bin.hex") cutoffs, $spots whole-batch spot checks$([ "$contaminated" -gt 0 ] && echo ' (timing contaminated)')"
    else
        echo "FAIL $tag: rc=$rc reference=$ref program=$gpu cutoffs-equal=$((1 - same_cutoffs))"; status=1
    fi
done; done
exit $status
