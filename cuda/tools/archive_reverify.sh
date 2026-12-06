#!/bin/bash
# Rebuilds the leaves of an archive_demo.sh run from its receipts and program logs (no GPU),
# then repeats the fold and every verification. w* are the original units, r* the reruns.
#   tools/archive_reverify.sh OUTDIR
set -u
out=${1:?outdir}
here=$(cd "$(dirname "$0")/.." && pwd)
A="python3 $here/tools/receipt_archive.py"
for f in "$out"/[wr]*.receipt; do
    b=${f%.receipt}
    $A leaf "$f" --log "$b.err" -o "$b.leaf" > /dev/null
done
echo "== fold"
$A fold $(for k in $(seq 0 7); do echo "$out/w$k.leaf"; done) --samples 3 -o "$out/entry0.json"
$A fold $(for k in $(seq 8 15); do echo "$out/w$k.leaf"; done) --samples 3 -o "$out/entry1.json"
$A fold-entries "$out/entry0.json" "$out/entry1.json" -o "$out/group.json"
sampled=$(python3 -c "import json; print(' '.join(str(int(s['leaf']['start'], 0) >> 32) for s in json.load(open('$out/entry0.json'))['samples']))")
echo "sampled windows in entry 0: $sampled"
echo "== reruns (2 threads instead of 4) against the stored entry"
for f in "$out"/r*.leaf; do
    k=$(basename "$f" .leaf); k=${k#r}
    a=$(grep -o 'Certificate SHA-256 = [0-9a-f]*' "$out/w$k.err" | cut -c23-34)
    b=$(grep -o 'Certificate SHA-256 = [0-9a-f]*' "$out/r$k.err" | cut -c23-34)
    printf "window %s (stream digest %s... -> %s...): " "$k" "$a" "$b"
    $A verify-sample "$out/entry0.json" "$f"
done
echo "== a rerun of a unit whose leaf was not kept is still byte-identical to the original"
for f in "$out"/r*.leaf; do
    k=$(basename "$f" .leaf); k=${k#r}
    cmp -s <(python3 -c "import json,sys; print(json.dumps(json.load(open(sys.argv[1])), sort_keys=True))" "$f") \
           <(python3 -c "import json,sys; print(json.dumps(json.load(open(sys.argv[1])), sort_keys=True))" "$out/w$k.leaf") \
        && echo "window $k: rerun leaf == original leaf" || echo "window $k: rerun leaf DIFFERS from original leaf"
done
echo "== verify entry 0 from all its leaves, using the reruns where there are any"
leaves=$(for k in $(seq 0 7); do [ -e "$out/r$k.leaf" ] && echo "$out/r$k.leaf" || echo "$out/w$k.leaf"; done)
$A verify-window "$out/entry0.json" $leaves
echo "== the same with one leaf's GPU listed count changed by one"
other=$(for k in $(seq 0 7); do case " $sampled " in *" $k "*) ;; *) echo $k; break;; esac; done)
python3 - "$out/w$other.leaf" "$out/bad.leaf" <<'EOF'
import json, sys
l = json.load(open(sys.argv[1])); l["program"]["gpu_check"]["listed"] += 1
json.dump(l, open(sys.argv[2], "w"))
EOF
$A verify-window "$out/entry0.json" $(for k in $(seq 0 7); do [ $k = $other ] && echo "$out/bad.leaf" || echo "$out/w$k.leaf"; done)
echo "== a sampled leaf with its canonical digest changed"
first=${sampled%% *}
python3 - "$out/w$first.leaf" "$out/bad2.leaf" <<'EOF'
import json, sys
l = json.load(open(sys.argv[1])); l["canonical"] = l["canonical"][:-1] + ("0" if l["canonical"][-1] != "0" else "1")
json.dump(l, open(sys.argv[2], "w"))
EOF
$A verify-sample "$out/entry0.json" "$out/bad2.leaf"
echo "== sizes"
wc -c "$out/w0.leaf" "$out/entry0.json" "$out/group.json" | head -3
