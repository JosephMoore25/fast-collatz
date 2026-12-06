#!/bin/bash
# The second round of measurements, in order (one GPU job at a time). Output in out/m2/.
set -u
cd "$(dirname "$0")/.."
export PATH=/usr/local/cuda/bin:$PATH
o=out/m2; mkdir -p $o
while pgrep -f cert_timing.sh > /dev/null; do sleep 10; done
g++ -O2 -std=c++17 -pthread -Wall -o build/cert_check tools/cert_check.cpp
echo "== revalidate (current kernel, both step modes)"
tools/cert_validate.sh $o/val 32:24:4:0:0:whole 36:28:4:0:0:whole "36:24:4:2^53:0:whole" 36:24:4:0:7:whole 2>&1
EXTRA="-DARU_CERTIFY_STEPS=0" tools/cert_validate.sh $o/val0 36:28:4:0:0:whole 2>&1
echo "== GPU-side cost with every word written (discard on the host)"
tools/cert_timing.sh $o/timing 28 4 2 "48:plain,discard,discard0 52:plain,discard,discard0" 2>&1
echo "== tamper trials (current checker)"
KEEP=1 tools/cert_validate.sh $o/c32 32:24:4:0:0:whole > /dev/null 2>&1
tools/tamper_trials.sh $o/c32/N32_B24_T4_S0_W0_whole/run.cert $o/tamper 8 2>&1 | grep '^=='
echo "== bug builds at N=36"
KEEP=1 ORDER="clean preimage lookahead jumptable j2gpu j2x16 treeoee" tools/bug_trials.sh $o/bugs36 36 28 2>&1
echo "== audits of the jumptable bug"
tools/audit_trials.sh $o/bugs36/jumptable/run.cert "0.0001 0.001 0.01" 10 2>&1
echo "== audits of a single bad start"
clean=$o/bugs36/clean/run.cert
$o/tamper/cert_tamper $clean $o/single.cert fewer-steps 3
build/cert_check --threads 8 --quiet $o/single.cert | tail -2
tools/audit_trials.sh $o/single.cert "0.01 0.1 0.5" 20 2>&1
echo "== coverage and class records only (--sample 0) on the clean N=36 certificate"
/usr/bin/time -f "%e s wall, %M KB max" build/cert_check --threads 8 --quiet --sample 0 $clean 2>&1 | tail -4
echo "== full check of the same, for comparison"
/usr/bin/time -f "%e s wall, %M KB max" build/cert_check --threads 8 --quiet $clean 2>&1 | tail -3
echo "== compression"
ls -l $clean
for lvl in 3 19; do
    t0=$(date +%s.%N); zstd -q -T8 -$lvl -c $clean > $o/c.zst; t1=$(date +%s.%N)
    echo "zstd -$lvl: $(stat -c %s $o/c.zst) bytes in $(echo "$t1 - $t0" | bc) s"
done
rm -f $o/c.zst
echo "== done"
