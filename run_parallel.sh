#!/bin/bash
# Split a case file across several processes sharing one GPU, and combine the results.
# Usage: ./run_parallel.sh [workers=6] [casefile=cases_tiny] [binary=./collatz_cudav7]
# The combined hash (XOR of all processes) equals the hash of a full "3 2 2 9 1 0" run.
W=${1:-6}; C=${2:-cases_tiny}; B=${3:-./collatz_cudav7}
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
split -n r/"$W" "$C" "$tmp/part."
pids=()
for f in "$tmp"/part.*; do "$B" < "$f" > "$f.out" 2> "$f.err" & pids+=($!); done
status=0
for p in "${pids[@]}"; do wait "$p" || status=1; done
hash=0; launches=0; checks=0
for e in "$tmp"/part.*.err; do
    grep -q 'Complete hash' "$e" || { cat "$e" >&2; status=1; continue; }
    h=$(sed -n 's/.*Complete hash = \([0-9A-F]*\)\..*/\1/p' "$e"); hash=$((hash ^ 16#$h))
    launches=$((launches + $(sed -n 's/.*launches = \([0-9]*\)\..*/\1/p' "$e")))
    checks=$((checks + $(sed -n 's/.*Spot checks = \([0-9]*\)\..*/\1/p' "$e")))
done
cat "$tmp"/part.*.out   # starting numbers that went above 2^CUTOFFPOWER, if any
printf 'Workers = %d. Number of kernel launches = %d. Spot checks = %d. Complete hash = %X.\n' \
    "$W" "$launches" "$checks" "$hash" >&2
[ $status -eq 0 ] || echo "One or more processes failed" >&2
exit $status
