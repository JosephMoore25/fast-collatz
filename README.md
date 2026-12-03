# Fast Collatz on B200

This branch keeps the six-field stdin format, hexadecimal cutoff output,
aggregate XOR hash on stderr, and `run_parallel.sh` interface from
`fast-collatz/main`. It uses the exact sieves and trajectory checkpoints from
[Angeltveit's CUDA verifier](https://github.com/vigleik0/collatz).

## Build and run

Set `ARU_MAXBITS` to the exponent `N` for the range `2^N`. The supported
range is **12–72**. The example uses `N=60` and a single B200 shared by six
worker processes.

```bash
N=60
nvcc -std=c++17 -O3 -arch=sm_100 -DARU_MAXBITS=$N -o collatz_cudav7 collatz_cudav7.cu
./run_parallel.sh 6 cases_tiny ./collatz_cudav7 > cutoffs.hex &&
  python3 verify_cutoffs.py --bits "$N" cutoffs.hex
```

For a single process, send `3 2 2 9 1 0` to the same executable on stdin.
The 55 disjoint cases in `cases_tiny` cover that same search. The solver
and shell launcher can run long jobs. CUDA's `sm_120` target builds for the
RTX 5070 Ti.

## Optimizations

- Batches up to 1,048,576 prefixes per odd-count group, with partial batches
  shared across input cases as on team main.
- Exact 20-byte prefix records for all supported input widths. The shard
  benchmark can use aligned 16-byte records when the shard fixes enough low bits.
- Consecutive lookahead words are read cooperatively by a warp. Each warp
  compacts its survivors in shared memory and refills completed lanes at a
  convergent checkpoint.
- Three pinned staging slots overlap transfers, computation, and host prefix
  generation. Independently benchmarkable serial and cooperative variants
  remain available.
- The cutoff buffer counts all events and retries any saturated batch.
  Small CPU spot checks and the existing occasional whole-batch replay
  fail the run on a mismatch.
- The benchmark can give each shard to the next free worker. It compares
  per-shard results in canonical input order.

## Short benchmark

```bash
python3 benchmark.py --bits 72 --arch sm_100 --case-file benchmark-data/shards72-quick.txt \
  --workers 4 --repeats 1 --variants batch-1m shard-combined20 shard-combined
```

Each timed run is capped at 56 seconds, including cutoff replay. Builds and
waiting for an idle GPU happen before timing. The samples use the full
72-bit width and a small set of disjoint shards.

![Wall time versus the number of GPU prefixes on 72-bit shards](scaling.svg)

Both builds used four workers and the same launcher on the RTX 5070 Ti.
On the 1.40-billion-prefix sample the branch took **18.52 s** and team main
took **28.64 s**. Both reported hash **AE68CF5A** and the same **121,290**
cutoff starts, all replayed exactly on CPU. The measured data and exact
sample inputs are in [benchmark-data](benchmark-data). B200 runtime
remains to be measured. The default 72-bit kernel cross-compiles for
SM100 with 33 registers per thread and zero spills.
