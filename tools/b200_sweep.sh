#!/bin/bash
# Tuning sweep for the pruned build (ARU_PRUNED=1), meant for the B200: builds each variant,
# runs it on a 72-bit case file, and prints the compute time (wall minus setup), the setup
# time and the hash. Variants that share a rules tag (lookahead widths and jump size) must
# give the same hash and the same cutoff starts; the script checks that and says MISMATCH
# otherwise. Rules tags differ in hash by design.
#
#   tools/b200_sweep.sh OUTDIR [CASES]          CASES defaults to benchmark-data/shards72-timing.txt
#
# Environment:
#   ARCH      nvcc arch (sm_100)
#   THREADS   COLLATZ_THREADS per run (8)
#   REPEATS   timed runs per variant; the fastest counts (2)
#   GPUS      device ids to spread variants over, one run per GPU at a time ("0").
#             On an 8-GPU node, GPUS="0 1 2 3 4 5 6 7" runs 8 variants at once.
#   ONLY      space-separated variant names to run (default: all)
#   GUARD     optional wrapper command for each run (e.g. a GPU-idle guard)
#
# Memory: B=36 takes 128 GiB of HBM and the same again of host RAM per run (the CPU
# mirror keeps a copy); B=34 takes 32 GiB. Build setup grows with 2^B (minutes at B=36).
# Before trusting a new K or B, run tools/validate_small.sh with it (see the README).
set -u
out=${1:?usage: b200_sweep.sh OUTDIR [CASES]}
here=$(cd "$(dirname "$0")/.." && pwd)
cases=${2:-$here/benchmark-data/shards72-timing.txt}
arch=${ARCH:-sm_100}; threads=${THREADS:-8}; repeats=${REPEATS:-2}
read -r -a gpus <<< "${GPUS:-0}"
export PATH=/usr/local/cuda/bin:$PATH
mkdir -p "$out"

# name | rules tag | extra flags on top of -DARU_PRUNED=1 (B=32, K=13, unroll 3, 1024 threads)
variants=(
  "base|B32K13|"
  "u2|B32K13|-DARU_SHARD_UNROLL=2"
  "u4|B32K13|-DARU_SHARD_UNROLL=4"
  "t512|B32K13|-DARU_THREADS=512"
  "t256|B32K13|-DARU_THREADS=256"
  # 8-byte jump slots {entry, 3^f}: one shared load per jump. -5.4% step-3 time at K=12 on
  # the 5070 Ti; K=13 needs 64 KB of table, which only the B200 fits at 1024 threads.
  "slots|B32K13|-DARU_JUMP_WIDE=1"
  "slotsu4|B32K13|-DARU_JUMP_WIDE=1 -DARU_SHARD_UNROLL=4"
  "slotst512|B32K13|-DARU_JUMP_WIDE=1 -DARU_THREADS=512"
  "k14slots|B32K14|-DARU_JUMP_BITS=14 -DARU_JUMP_WIDE=1"
  "ctz|B32K13|-DARU_SHARD_CTZ=1"
  "pow3const|B32K13|-DARU_SHARD_POW3=0"
  "k14|B32K14|-DARU_JUMP_BITS=14"
  "k14u4|B32K14|-DARU_JUMP_BITS=14 -DARU_SHARD_UNROLL=4"
  "k14t512|B32K14|-DARU_JUMP_BITS=14 -DARU_THREADS=512"
  "k15|B32K15|-DARU_JUMP_BITS=15"
  "k15u4|B32K15|-DARU_JUMP_BITS=15 -DARU_SHARD_UNROLL=4"
  "k15t512|B32K15|-DARU_JUMP_BITS=15 -DARU_THREADS=512"
  # 96-bit jumps below 2^88 (2^87 at K=14-15): one shift, multiply and borrow fewer per
  # jump, same hash. -5.8% step-3 busy time at K=13 on the 5070 Ti.
  "narrow|B32K13|-DARU_JUMP_NARROW=1"
  "slotsnarrow|B32K13|-DARU_JUMP_WIDE=1 -DARU_JUMP_NARROW=1"
  "k14narrow|B32K14|-DARU_JUMP_BITS=14 -DARU_JUMP_NARROW=1"
  "k15narrow|B32K15|-DARU_JUMP_BITS=15 -DARU_JUMP_NARROW=1"
  # All three hash-preserving kernel changes (96-bit jumps, no per-prefix warp drain, jump
  # table base in a register) with unroll 4: -24% step-3 busy time at K=13 on the 5070 Ti.
  "fast|B32K13|-DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=4"
  "fastu3|B32K13|-DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=3"
  "fastslots|B32K13|-DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=4 -DARU_JUMP_WIDE=1"
  "fastt512|B32K13|-DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=4 -DARU_THREADS=512"
  "fastk14|B32K14|-DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=4 -DARU_JUMP_BITS=14"
  "fastk15|B32K15|-DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=4 -DARU_JUMP_BITS=15"
  "fastk15u3|B32K15|-DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=3 -DARU_JUMP_BITS=15"
  # The last 10 levels of the CPU tree search on the GPU (same hash). About 6% more GPU time
  # on the 5070 Ti, but one host thread feeds a GPU: only worth it if host cores run short.
  "fastexp|B32K13|-DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=4 -DARU_GPU_EXPAND=10"
  "fastk15exp|B32K15|-DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=4 -DARU_JUMP_BITS=15 -DARU_GPU_EXPAND=10"
  "b34|B34K13|-DARU_LOOKAHEAD_BITS=34"
  "b36|B36K13|-DARU_LOOKAHEAD_BITS=36"
  # Groups 0-7 hold 99.8% of the candidates (pruning-study), so B=37 there and 32 elsewhere
  # (132 GiB) removes more work than B=36 everywhere (128 GiB).
  "b37w8|B37w8n32K13|-DARU_LOOKAHEAD_BITS=37 -DARU_LOOKAHEAD_WIDE_GROUPS=8 -DARU_LOOKAHEAD_NARROW_BITS=32"
)
selected() { [ -z "${ONLY:-}" ] && return 0; for o in $ONLY; do [ "$o" = "$1" ] && return 0; done; return 1; }

# Build in parallel.
for v in "${variants[@]}"; do
    IFS='|' read -r name rules flags <<< "$v"; selected "$name" || continue
    nvcc -std=c++17 -O3 -arch=$arch -diag-suppress 177 -DARU_MAXBITS=72 -DARU_PRUNED=1 $flags \
         -o "$out/$name" "$here/collatz_cudav7.cu" > "$out/$name.build" 2>&1 &
    while [ "$(jobs -r | wc -l)" -ge 8 ]; do wait -n; done
done
wait

run_variant() { # name rules gpu
    local name=$1 rules=$2 gpu=$3 best="" setup="" hash="" rc=0
    if [ ! -x "$out/$name" ]; then echo "$name|$rules|BUILD-FAILED|||" > "$out/$name.result"; return; fi
    for r in $(seq "$repeats"); do
        local s e wall su
        s=$(date +%s.%N)
        ${GUARD:-} bash -c "CUDA_VISIBLE_DEVICES=$gpu COLLATZ_THREADS=$threads '$out/$name' < '$cases' \
            > '$out/$name.hex' 2> '$out/$name.err'" || rc=$?
        e=$(date +%s.%N)
        wall=$(echo "$e - $s" | bc)
        su=$(grep -o 'Setup seconds = [0-9.]*' "$out/$name.err" | awk '{print $4}')
        hash=$(grep -o 'Complete hash = [0-9A-F]*' "$out/$name.err" | awk '{print $4}')
        local compute; compute=$(echo "$wall - ${su:-0}" | bc)
        if [ -z "$best" ] || [ "$(echo "$compute < $best" | bc)" = 1 ]; then best=$compute; setup=$su; fi
    done
    sort "$out/$name.hex" > "$out/$name.sorted"
    echo "$name|$rules|$best|$setup|$hash|$rc|$(wc -l < "$out/$name.hex")" > "$out/$name.result"
}

# Run, one variant per GPU at a time.
i=0
for v in "${variants[@]}"; do
    IFS='|' read -r name rules flags <<< "$v"; selected "$name" || continue
    gpu=${gpus[$((i % ${#gpus[@]}))]}; i=$((i + 1))
    run_variant "$name" "$rules" "$gpu" &
    while [ "$(jobs -r | wc -l)" -ge "${#gpus[@]}" ]; do wait -n; done
done
wait

printf "%-10s %-14s %9s %8s %-9s %3s %8s  %s\n" variant rules compute_s setup_s hash rc cutoffs check
declare -A ref_hash ref_name
for v in "${variants[@]}"; do
    IFS='|' read -r name rules flags <<< "$v"; selected "$name" || continue
    IFS='|' read -r n r compute setup hash rc cut < "$out/$name.result"
    check=""
    if [ -n "$hash" ]; then
        if [ -z "${ref_hash[$rules]:-}" ]; then ref_hash[$rules]=$hash; ref_name[$rules]=$name
        elif [ "${ref_hash[$rules]}" != "$hash" ] || ! cmp -s "$out/$name.sorted" "$out/${ref_name[$rules]}.sorted"; then
            check="MISMATCH vs ${ref_name[$rules]}"
        else check="= ${ref_name[$rules]}"; fi
    fi
    printf "%-10s %-14s %9s %8s %-9s %3s %8s  %s\n" "$n" "$r" "$compute" "$setup" "$hash" "$rc" "$cut" "$check"
done
