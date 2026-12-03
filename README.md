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

## Pruned build (`ARU_PRUNED=1`)

```bash
nvcc -std=c++17 -O3 -arch=sm_120 -DARU_MAXBITS=72 -DARU_PRUNED=1 -o c72p collatz_cudav7.cu
```

Without `ARU_PRUNED` the program uses the original rules and reproduces every
hash in the benchmark table below. `ARU_PRUNED=1` turns on four changes, each
behind its own switch:

| Switch | Pruned value | What it does |
|---|---|---|
| `ARU_JUMP_BITS` | 13 | Step 3 jumps K steps at a time with a 2^K-entry table in shared memory (paper Lemma 2.3): T^K(2^K h + r) = 3^f h + T^K(r). 0 runs odd/even pairs as before. |
| `ARU_MERGE_EXITS` | 1 | At each jump boundary, also stop when m = 8 mod 9 and 4(m+1)/9 − 1 < s (paper 2.3), or when an odd run and two even steps follow m and (m−1)/2 < s (Lemma 2.9). |
| `ARU_LOOKAHEAD_BITS` | 32 | Step 2 lookahead width B (was 24). Bitvectors take 2^(B+1) bytes: 8 GiB at B=32. They are now built on the GPU. |
| `ARU_PREIMAGE_MOD` | 81 | Also skips starts n = 10 mod 81, since n = T^6((64n−73)/81). |

In jump mode, a trajectory at n ≥ 2^90 runs two odd/even pairs per round, as
before, so the 2^100 cutoff test is unchanged. From n < 2^90, 13 steps cannot
reach 2^100. `search3` states the full step-3 rules, and the GPU's
`shard_step` follows them. `ARU_SHARD_UNROLL` now defaults to 3 rounds per
refill with jumps, and `ARU_PRUNED` sets `ARU_THREADS=1024`. Larger blocks
share one copy of the table.

On the 72-bit sample (RTX 5070 Ti, 4 threads), GPU busy time falls from
9.52 s to 4.54 s (2.10×). The jumps alone give 1.65× (5.77 s). Setup takes
about 9 s at B=32 and 0.3 s at B=24.

### Validating a pruned build

The pruned rules change the hash by design, so three independent checks
replace the old gates:

1. **Exhaustive reference at small N.** `tools/ref_check.cpp` shares no code
   with the program. It takes every start n < 2^N one at a time and applies
   the same rules directly: no search tree, no bitvectors or magic indices, no
   jump table, plain step-by-step T on 128-bit integers. It verifies each
   merge exit exactly, by computing the smaller number and following its path.
   `tools/validate_small.sh OUTDIR "28 32 36" "24:0:0:9 24:13:1:9 32:13:1:81"`
   builds the program for each N and `B:K:MERGE:MOD`, forces GPU-against-CPU
   whole-batch spot checks, and compares the hash and cutoff list with the
   reference. With `COLLATZ_CHECK_PRECOMPUTE=1` the program also compares its
   GPU bitvectors with the original CPU construction; the script sets it for
   B ≤ 28.
2. **GPU against the CPU mirror.** `search2`/`search3` implement the same
   rules. Build with `-DARU_FORCE_SPOTCHECK=1` to compare whole batches.
3. **Cutoff audit.** Small N never reaches 2^90, so the cutoff path is
   checked on the 72-bit sample:
   `python3 tools/audit_cutoffs.py --jump 13 --lookahead 32 --mod 81 OLD.hex NEW.hex`.
   It replays every start in only one of the two lists with exact integers
   and explains each one. A start can leave the list only with a verified
   certificate: a step-2 descent or merge inside the lookahead window, the
   mod 81 preimage, or a step-3 exit before 2^100. A start can join only when
   the new rules really reach 2^100 after the old rules exited at a brief dip
   below the start.

Results on 3 Dec 2026:

- All small-N comparisons pass. N = 24, 28, 30, 32 and 36 were run with the
  old rules, K = 12, 13 and 14 with and without merges, B = 28 and 32, and
  mod 81: 24 runs in all.
- The 72-bit audits leave nothing unexplained. With B=32 and mod 81: 2,742
  starts leave the list (2,670 by mod 81, 38 by step-2 certificates, 34 by
  step-3 exits), 48 join, and 118,548 are in both.

Gate hashes, old rules against `ARU_PRUNED=1` (RTX 5070 Ti). Both builds give
the same hash at 1 and 4 threads. The old-rules hashes stay the reference until
Joseph decides otherwise; a build without `ARU_PRUNED` still reproduces them
(N=45 re-checked on the committed tree).

| Run | Old rules hash | Pruned hash | Cutoff starts, old → pruned |
|---|---|---|---|
| N=45 | 67ADD238 | 514C342E | 0 → 0 |
| N=49 | F1C5814E | B53548AB | 0 → 0 |
| N=52 | D3DDFAE9 | 4471B1B3 | 2 → 2 (the same starts) |
| 72-bit sample `benchmark-data/shards72-timing.txt` | AE68CF5A | C6BDAF91 | 121,290 → 118,596 (audited above) |

Times, whole range or 72-bit sample, one run each on an idle GPU, in seconds.
"Old" is the step-kernel build (default rules). Setup is 8.9 s for the pruned
build at B=32 (bitvector build and an 8 GiB host copy) and 0.3 s for the old
build. It is fixed per process, so the speedup column subtracts it from both;
on a long run it vanishes.

| Run | Threads | Old wall | Pruned wall | Pruned wall − setup | Speedup, excluding setup |
|---|---:|---:|---:|---:|---:|
| N=45 | 4 | 1.83 | 9.95 | 0.99 | 1.57× |
| N=45 | 1 | 2.05 | 10.37 | 1.47 | 1.20× |
| N=49 | 4 | 13.67 | 15.48 | 6.57 | 2.04× |
| N=49 | 1 | 15.60 | 22.46 | 13.55 | 1.13× |
| N=52 | 4 | 86.48 | **50.10** | 41.19 | **2.09×** |
| N=52 | 1 | — | 97.20 | 88.28 | — |
| 72-bit sample | 4 | 10.46 | 13.90 | 5.02 | 2.03× |
| 72-bit sample | 1 | 11.62 | 18.63 | 9.77 | 1.16× |

- **At 4 threads the pruned build is about 2× faster** once setup is excluded,
  matching the GPU busy time on the 72-bit sample (9.52 s → 4.54 s).
- **At 1 thread the CPU tree search is the limit,** so the gain is only
  1.1–1.2×. N=52 takes 97.2 s at 1 thread against 50.1 s at 4. The old build
  was not run at N=52 with 1 thread; the host pipeline before the step kernel
  took 110.5 s.
- **Not yet measured with the pruned build:** N=46–48, 50 and 51, and an nsys
  busy time at N=52.
- Raw results: [benchmark-data/sweep-pruned.txt](benchmark-data/sweep-pruned.txt).

## Benchmarks (RTX 5070 Ti, N=45–52)

These are the old (default) rules. The `ARU_PRUNED=1` times and hashes are
compared with them under [Pruned build](#pruned-build-aru_pruned1).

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
