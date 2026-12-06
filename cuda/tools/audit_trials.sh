#!/bin/bash
# Sampled checking (an audit) of a faulty certificate: how often --sample P catches it.
#   tools/audit_trials.sh CERT "P1 P2 ..." SEEDS
# For each P, runs cert_check --sample P with seeds 1..SEEDS and counts rejections; also
# prints the time of one sampled check.
set -u
cert=${1:?certificate}; ps=${2:?fractions}; seeds=${3:-10}
here=$(cd "$(dirname "$0")/.." && pwd)
check=$here/build/cert_check
for p in $ps; do
    caught=0; secs=""
    for s in $(seq 1 "$seeds"); do
        t0=$(date +%s.%N)
        "$check" --threads 8 --quiet --sample "$p" --seed "$s" "$cert" > /tmp/audit.log 2>&1 && ok=1 || ok=0
        t1=$(date +%s.%N)
        [ -z "$secs" ] && secs=$(echo "$t1 - $t0" | bc)
        [ $ok -eq 0 ] && caught=$((caught + 1))
    done
    checked=$(grep -o 'checked [0-9]*' /tmp/audit.log | awk '{print $2}')
    echo "sample=$p caught $caught of $seeds (prefixes checked per run ~$checked, ${secs}s per run)"
done
