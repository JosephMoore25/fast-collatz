#!/bin/bash
# GPU-checker variant of bug_trials.sh (COLLATZ_CERT_GPU=1): the per-start layer is checked
# on the GPU by tools/cert_gpu.cuh, the structural stream by cert_check.
# Builds the program with one deliberate rule bug at a time, runs it with ARU_CERTIFY=1 and
# checks the certificate. The bugs are consistent (the CPU mirror shares them unless noted),
# so the program's own GPU-versus-CPU spot checks cannot see them.
#   tools/bug_trials.sh OUTDIR N [B]
set -u
out=${1:?outdir}; n=${2:?N}; b=${3:-24}
here=$(cd "$(dirname "$0")/.." && pwd)
export PATH=/usr/local/cuda/bin:$PATH
flags="-std=c++17 -O3 -arch=${ARCH:-sm_120} -diag-suppress 177,63 -DARU_PRUNED=1 -DARU_LOOKAHEAD_BITS=$b
       -DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=4 -DARU_CUTOFF_BITS=123
       -DARU_MAXBITS=$n -DARU_CERTIFY=1"
declare -A bug
bug[clean]=""
# The preimage sieve also drops n = 0 mod 9 (unsound: those have no smaller preimage).
bug[preimage]='s/const bool kept9 = r9 == 0 || r9 == 1/const bool kept9 = r9 == 1/'
# The lookahead keeps 30/306 of a bit less margin than the dip needs.
bug[lookahead]='s/+ i32(group \* DENOMINATOR);/+ i32(group * DENOMINATOR) - 30;/'
# One wrong value in the jump table (GPU and CPU mirror read the same table).
bug[jumptable]='s/table\[r\] = u32(v) | (f << 24) | flags;/table[r] = u32(v + (r == 4321 ? 2 : 0)) | (f << 24) | flags;/'
# The J2 merge exit accepts n + 1 <= 10 floor(s/4) instead of 9 floor(s/4), on GPU and CPU.
bug[j2limit]='s/9 \* (prefix.base >> 2)/10 * (prefix.base >> 2)/; s/(merge.j2, 9 \* high)/(merge.j2, 10 * high)/; s/merge ? 9 \* (base >> 2) : descent/merge ? 10 * (base >> 2) : descent/'
# The same J2 bug on the GPU only (as a kernel bug would be).
bug[j2gpu]='s/9 \* (prefix.base >> 2)/10 * (prefix.base >> 2)/; s/(merge.j2, 9 \* high)/(merge.j2, 10 * high)/'
# The J2 limit at 36 floor(s/4), four times too generous, on GPU and CPU.
bug[j2x16]='s/9 \* (prefix.base >> 2)/36 * (prefix.base >> 2)/; s/(merge.j2, 9 \* high)/(merge.j2, 36 * high)/; s/merge ? 9 \* (base >> 2) : descent/merge ? 36 * (base >> 2) : descent/'
# The tree's odd-even-even rule starts one level too early.
bug[treeoee]='s/if (NUMERATOR \* (sigfig + 1) >= DENOMINATOR \* threepower) { doubleinplay = 1; }/if (NUMERATOR * (sigfig + 2) >= DENOMINATOR * threepower) { doubleinplay = 1; }/'
order=${ORDER:-"clean preimage lookahead jumptable j2limit j2gpu treeoee"}
mkdir -p "$out"
for name in $order; do
    dir="$out/$name"; rm -rf "$dir"; mkdir -p "$dir"
    cp "$here"/*.cu "$here"/*.cuh "$here"/*.hpp "$dir"/
    mkdir -p "$dir/tools" && cp "$here/tools/cert_gpu.cuh" "$here/tools/cert_gpu_fast.inc" "$dir/tools/" # the checker is not patched
    if [ -n "${bug[$name]}" ]; then
        sed -i "${bug[$name]}" "$dir"/*.cu "$dir"/*.cuh "$dir"/*.hpp
        changed=$(cd "$dir" && for f in *.cu *.cuh *.hpp; do diff -q "$f" "$here/$f" >/dev/null || echo "$f"; done | tr '\n' ' ')
        [ -z "$changed" ] && { echo "$name: the patch did not apply"; continue; }
    fi
    nvcc $flags -o "$dir/c" "$dir/collatz_cudav7.cu" > "$dir/build.log" 2>&1 || { echo "$name: build failed"; continue; }
    echo "3 2 2 9 1 0" | COLLATZ_THREADS=4 COLLATZ_CERT_GPU=1 COLLATZ_CERT="$dir/run.cert" "$dir/c" > "$dir/run.hex" 2> "$dir/run.err"
    rc=$?
    hash=$(grep -o 'Complete hash = [0-9A-F]*' "$dir/run.err" | awk '{print $4}')
    "$here/build/cert_check" --threads 8 --quiet "$dir/run.cert" > "$dir/check.log" 2>&1
    gpu=$(grep -o "GPU certificate check:.*" "$dir/run.err" | grep -oE "(ACCEPTED|REJECTED), [0-9]+ failures")
    verdict=$(tail -1 "$dir/check.log")
    first=$(grep -m1 '^  ' "$dir/check.log" | sed 's/^  //')
    echo "$name: program rc=$rc hash=${hash:-none} | GPU check: ${gpu:-none} | CPU check of structural stream: $verdict | $(grep -m1 "^  " "$dir/run.err" | sed "s/^  //")"
    [ -n "${KEEP:-}" ] || rm -f "$dir/run.cert"
done
