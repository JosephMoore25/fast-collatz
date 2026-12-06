#!/bin/bash
# End to end: certify windows [k 2^32, (k+1) 2^32) out of order, check each into a receipt,
# and fold the receipts into the ledger. Window 4's certificate is tampered with, so the
# checker rejects it and the ledger refuses its receipt.
#   tools/ledger_demo.sh OUTDIR BINARY   (BINARY: a certify build with ARU_MAXBITS=32)
set -u
out=${1:?outdir}; bin=${2:?binary}
here=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$out"
g++ -O2 -std=c++17 -o "$out/cert_tamper" "$here/tools/cert_tamper.cpp"
python3 "$here/tools/cert_ledger.py" init "$out/ledger.json" --start 0 --bits 32 --limit 8
for k in 2 0 3 1 4; do
    start=$((k << 32))
    # The whole-range case line, so the root classes (n even, n = 1 mod 4) are included.
    echo "3 2 2 9 1 0" | COLLATZ_START=$start COLLATZ_THREADS=4 COLLATZ_CERT="$out/w$k.cert" \
        "$bin" > /dev/null 2> "$out/w$k.err"
    grep -o 'Certificate SHA-256 = [0-9a-f]*' "$out/w$k.err"
    cert=$out/w$k.cert
    if [ $k -eq 4 ]; then "$out/cert_tamper" "$cert" "$out/w4bad.cert" drop-prefix 1; cert=$out/w4bad.cert; fi
    "$here/build/cert_check" --threads 8 --quiet --receipt "$out/w$k.receipt" "$cert" | grep -E '^(sha256|ACCEPTED|REJECTED)'
    python3 "$here/tools/cert_ledger.py" add "$out/ledger.json" "$out/w$k.receipt" | grep -E 'added|REJECTED|frontier'
    rm -f "$out/w$k.cert" "$out/w4bad.cert"
done
python3 "$here/tools/cert_ledger.py" status "$out/ledger.json"
wc -c "$out/ledger.json"
