#!/bin/bash
# End to end for tools/receipt_archive.py on real runs: certify the windows [k 2^32, (k+1) 2^32),
# k = 0..15, with the GPU check (COLLATZ_CERT_GPU=1), turn each into a receipt and a leaf, fold
# windows 0-7 and 8-15 into two archive entries and those into a group. Then:
#  - rerun each sampled unit with a different thread count (so the stream digest changes) and
#    check it against the stored entry;
#  - rerun one unit that was not sampled;
#  - verify a whole entry from regenerated leaves, and from a leaf with one changed field.
#   tools/archive_demo.sh OUTDIR BINARY   (BINARY: a certify build with ARU_MAXBITS=32)
set -u
out=${1:?outdir}; bin=${2:?binary}
here=$(cd "$(dirname "$0")/.." && pwd)
A="python3 $here/tools/receipt_archive.py"
mkdir -p "$out"
unit() { # unit K THREADS TAG: certify window K, check it, write its leaf
    local k=$1 t=$2 tag=$3
    echo "3 2 2 9 1 0" | COLLATZ_START=$(($k << 32)) COLLATZ_THREADS=$t COLLATZ_CERT_GPU=1 \
        COLLATZ_CERT="$out/$tag$k.cert" "$bin" > /dev/null 2> "$out/$tag$k.err"
    "$here/build/cert_check" --threads 8 --quiet --receipt "$out/$tag$k.receipt" "$out/$tag$k.cert" > "$out/$tag$k.check"
    $A leaf "$out/$tag$k.receipt" --log "$out/$tag$k.err" -o "$out/$tag$k.leaf" > /dev/null
    rm -f "$out/$tag$k.cert"
}
for k in $(seq 0 15); do unit $k 4 w; done
echo "== stream digests and verdicts of the 16 units"
for k in 0 1 15; do
    echo "window $k: $(grep -o 'Certificate SHA-256 = [0-9a-f]*' "$out/w$k.err" | cut -c23-38)..., $(grep -o 'GPU certificate check:.*' "$out/w$k.err" | grep -oE '(ACCEPTED|REJECTED), [0-9]+ failures'), CPU $(tail -1 "$out/w$k.check")"
done
echo "== fold"
$A fold $(for k in $(seq 0 7); do echo "$out/w$k.leaf"; done) --samples 3 -o "$out/entry0.json"
$A fold $(for k in $(seq 8 15); do echo "$out/w$k.leaf"; done) --samples 3 -o "$out/entry1.json"
$A fold-entries "$out/entry0.json" "$out/entry1.json" -o "$out/group.json"
sampled=$(python3 -c "import json; print(' '.join(str(int(s['leaf']['start'], 0) >> 32) for s in json.load(open('$out/entry0.json'))['samples']))")
echo "sampled windows in entry 0: $sampled"
echo "== rerun the sampled units with 2 threads instead of 4"
for k in $sampled; do
    unit $k 2 r
    a=$(grep -o 'Certificate SHA-256 = [0-9a-f]*' "$out/w$k.err" | cut -c23-38)
    b=$(grep -o 'Certificate SHA-256 = [0-9a-f]*' "$out/r$k.err" | cut -c23-38)
    echo "window $k: stream digest $a... -> $b... ($( [ "$a" = "$b" ] && echo same || echo differs))"
    $A verify-sample "$out/entry0.json" "$out/r$k.leaf"
done
echo "== rerun a unit that was not sampled"
for k in $(seq 0 7); do case " $sampled " in *" $k "*) ;; *) other=$k; break;; esac; done
unit $other 2 r
$A verify-sample "$out/entry0.json" "$out/r$other.leaf"
echo "== verify entry 0 from all its leaves (the sampled ones regenerated)"
leaves=$(for k in $(seq 0 7); do [ -e "$out/r$k.leaf" ] && echo "$out/r$k.leaf" || echo "$out/w$k.leaf"; done)
$A verify-window "$out/entry0.json" $leaves
echo "== the same with one leaf's GPU listed count changed by one"
python3 - "$out/w$other.leaf" "$out/bad.leaf" <<'EOF'
import json, sys
l = json.load(open(sys.argv[1])); l["program"]["gpu_check"]["listed"] += 1
json.dump(l, open(sys.argv[2], "w"))
EOF
$A verify-window "$out/entry0.json" $(echo $leaves | sed "s#$out/[wr]$other.leaf#$out/bad.leaf#")
echo "== sizes"
wc -c "$out/w0.leaf" "$out/entry0.json" "$out/group.json" | head -3
