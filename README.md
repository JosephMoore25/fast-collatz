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

One process per GPU with several host threads is now the fastest setup:

```bash
nvcc -std=c++17 -O3 -arch=sm_120 -DARU_MAXBITS=$N -o collatz_cudav7 collatz_cudav7.cu
echo "3 2 2 9 1 0" | COLLATZ_THREADS=4 ./collatz_cudav7 > cutoffs.hex
```

`COLLATZ_THREADS` (default 1) host threads each run the CPU tree search and
feed the GPU through their own pinned buffers and streams. With more than one,
each input case is split into subtrees 8 levels below its own depth (at
depth 22 for the whole range; `COLLATZ_SPLITDEPTH` sets an absolute depth),
which the threads take from a shared queue. Per-case reports
(`ARU_CASE_REPORT`) and 4-word records need one thread.

## Benchmarks (RTX 5070 Ti, N=45–52)

Whole range (`3 2 2 9 1 0`), one run each on an idle GPU, default build
(1M-prefix batches). Times are wall-clock seconds. The step-kernel columns are
the current tree, with the step changes listed under Optimizations; so far they
have been measured at N=45, 49 and 52 only (— = not run). The host-pipeline
columns are the same pipeline before those changes. The original columns are
team main before the GPU kernel and host changes (commit 8da6e56).

| N  | Step kernel, 4 threads | Step kernel, 1 thread | Host pipeline, 4 threads | Host pipeline, 1 thread | Original, 6 processes | Original, 1 process | Hash     |
|----|-----------------------:|----------------------:|-------------------------:|------------------------:|----------------------:|--------------------:|----------|
| 45 | 1.8                    | 2.0                   | 2.1                      | 2.1                     | 6.0                   | 7.8                 | 67ADD238 |
| 46 | —                      | —                     | 3.2                      | 3.2                     | 7.9                   | 12.1                | 3351AA47 |
| 47 | —                      | —                     | 5.2                      | 5.3                     | 11.7                  | 20.8                | 8B8E4CD6 |
| 48 | —                      | —                     | 8.8                      | 9.3                     | 19.1                  | 37.2                | DA4CEAAF |
| 49 | **13.7**               | 15.6                  | 16.1                     | 17.0                    | 32.9                  | 68.8                | F1C5814E |
| 50 | —                      | —                     | 29.7                     | 31.2                    | 61.1                  | 126                 | 9B4A1985 |
| 51 | —                      | —                     | 54.5                     | 57.9                    | —                     | —                   | 2AB7C94B |
| 52 | **86.5**               | —                     | 103.1                    | 110.5                   | 208                   | 446                 | D3DDFAE9 |

![Relative cost per number checked vs N](scaling.svg)

At N=52 the step kernel with four threads takes 86.5 s: 1.19× faster than the
host pipeline, 5.2× faster than the original single process and 2.4× faster
than the original six processes. Each extra bit still costs about 1.85× the
time (N=49–52 for the step kernel, N=48–52 for the host pipeline). Every run
matched the reference hash. The cutoff starts (one at N=51, two at N=52) were
replayed exactly with `verify_cutoffs.py`. The raw results are in
[benchmark-data/sweep-45-52.txt](benchmark-data/sweep-45-52.txt) (host pipeline)
and [benchmark-data/sweep-step-kernel.txt](benchmark-data/sweep-step-kernel.txt);
regenerate the chart with
`python3 benchmark-data/plot_scaling.py benchmark-data/sweep-45-52.txt benchmark-data/sweep-step-kernel.txt > scaling.svg`.

Runs are GPU-bound from four threads on: on the 72-bit sample below, the GPU
is busy for 9.58 s of the step kernel's 9.60 s, and at N=49 the host pipeline
kept it busy for 15.2 s of 16.1 s. With one thread the CPU tree search now
limits the run sooner, as the gap between the two step-kernel columns shows.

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
- search1 writes records straight into pinned per-group buffers, which are
  handed to a slot on submit, so there is no extra host copy.
- Several host threads, each with its own pipeline, share one GPU.
- Whole-batch CPU spot checks run on a background thread, so the GPU keeps
  working during the replay (about 2 s per 1M-prefix batch). A mismatch still
  stops the run with exit code 1, and the hash is reported only after every
  queued check has passed.
- The lookahead bitvectors are precomputed in parallel, and the CUDA context
  is created at the same time.
- The cutoff buffer counts all events and retries any saturated batch.
  Small CPU spot checks and the existing occasional whole-batch replay
  fail the run on a mismatch.
- The benchmark can give each shard to the next free worker. It compares
  per-shard results in canonical input order.
- The step kernel works on n rather than n + 1. A run of a odd steps is then
  3^a (n >> a) + 3^a − 1, and the + 3^a − 1 rides in the multiply-add, so the
  even steps need no −1, +1 or carry branch. The hash and the descent test still
  use n + 1, so neither changes; the n + 1 and start − 1 adjustments are made
  once per prefix.
- The cutoff is tested inside each step only when n ≥ 2^90 at a checkpoint.
  Below that, the two steps to the next checkpoint grow n + 1 by at most 657×,
  so it cannot reach 2^100. A candidate's cutoff is recorded once, when it
  finishes, instead of through a call inside the step.
- 3^a is read from shared memory, because constant memory serialises when the
  lanes of a warp read different entries (`ARU_SHARD_POW3=0` uses constant
  memory). The descent test is a branch-free four-word borrow.
- Each refill round of the cooperative kernel runs two checkpoints
  (`ARU_SHARD_UNROLL`, default 2). Candidates last about six checkpoints, so
  refilling lanes took about 30% of the instructions; a lane that finishes
  after the first checkpoint waits through the second. This was the largest
  single gain; three or four checkpoints per round were no faster.
- `ARU_SHARD_CTZ=1` counts trailing zeros without a bit reverse. It is slightly
  slower on the RTX 5070 Ti and has not been measured on SM100.
  `ARU_SHARD_POWER_LUT` no longer has any effect.

## Short benchmark

```bash
python3 benchmark.py --bits 72 --arch sm_100 --case-file benchmark-data/shards72-quick.txt \
  --workers 4 --repeats 1 --variants batch-1m shard-combined20 shard-combined
```

Each timed run is capped at 56 seconds, including cutoff replay. Builds and
waiting for an idle GPU happen before timing. The samples use the full
72-bit width and a small set of disjoint shards.

![Wall time versus the number of GPU prefixes on 72-bit shards](benchmark-data/shards72.svg)

Both builds used four workers and the same launcher on the RTX 5070 Ti.
On the 1.40-billion-prefix sample the branch took **18.52 s** and team main
took **28.64 s**. Both reported hash **AE68CF5A** and the same **121,290**
cutoff starts, all replayed exactly on CPU. The measured data and exact
sample inputs are in [benchmark-data](benchmark-data).

With one process and four threads (`COLLATZ_THREADS=4`), the step kernel runs
the same sample in **10.5 s**, against 12.5 s for the host pipeline before the
step changes. Kernel time (nsys) falls from 11.57 s to 9.61 s, 17% less. With
one thread it takes 11.6 s, against 12.75 s. The hash and the 121,290 cutoff
starts are unchanged. The shard chart above predates the step changes. B200 runtime
remains to be measured. The default 72-bit kernel cross-compiles for SM100
with 38 registers per thread and zero spills.
