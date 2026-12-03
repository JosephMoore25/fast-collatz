# Fast Collatz on B200

This branch keeps the six-field stdin format, hexadecimal cutoff output,
aggregate XOR hash on stderr, and `run_parallel.sh` interface from
`fast-collatz/main`. It uses the exact sieves and trajectory checkpoints from
[Angeltveit's CUDA verifier](https://github.com/vigleik0/collatz).

## Build and run

Set `ARU_MAXBITS` to `N` to verify up to 2^N (supported: 12–72). Use
`-arch=sm_100` for B200 and `-arch=sm_120` for the RTX 5070 Ti. One process per
GPU with several host threads is the fastest setup:

```bash
N=60
nvcc -std=c++17 -O3 -arch=sm_100 -DARU_MAXBITS=$N -DARU_PRUNED=1 -o collatz_cudav7 collatz_cudav7.cu
echo "3 2 2 9 1 0" | COLLATZ_THREADS=4 ./collatz_cudav7 > cutoffs.hex
python3 verify_cutoffs.py --bits "$N" cutoffs.hex
```

Drop `-DARU_PRUNED=1` for the original rules (see below). `3 2 2 9 1 0` is the
whole range; the 55 cases in `cases_tiny` split it, and
`./run_parallel.sh 6 cases_tiny ./collatz_cudav7` runs them as six processes.

`COLLATZ_THREADS` (default 1) host threads each run the CPU tree search and
feed the GPU through their own pinned buffers and streams. Each input case is
split into subtrees 8 levels below its depth (depth 22 for the whole range;
`COLLATZ_SPLITDEPTH` overrides it). Per-case reports (`ARU_CASE_REPORT`) and
4-word records need one thread.

## Pruned build (`ARU_PRUNED=1`)

`ARU_PRUNED=1` turns on four changes, each behind its own switch. Every rule
comes from Angeltveit's paper. Without it the program uses the original
rules and reproduces the original hashes.

| Switch | Pruned | What it does |
|---|---|---|
| `ARU_JUMP_BITS` | 13 | Step 3 advances K steps per lookup in a 2^K-entry shared-memory table (Lemma 2.3: T^K(2^K h + r) = 3^f h + T^K(r)). 0 = odd/even pairs. |
| `ARU_MERGE_EXITS` | 1 | At each jump boundary, also stop when m ≡ 8 mod 9 and (4m−5)/9 < start (section 2.3), or when an odd run and two even steps follow m and (m−1)/2 < start (Lemma 2.9). |
| `ARU_LOOKAHEAD_BITS` | 32 | Step 2 lookahead width B (was 24). The bitvectors take 2^(B+1) bytes (8 GiB) and are built on the GPU. |
| `ARU_PREIMAGE_MOD` | 81 | Also skips n ≡ 10 mod 81, since n = T^6((64n−73)/81). |

It also sets 1024-thread blocks and 3 jump rounds per refill. From n < 2^90,
13 steps cannot reach 2^100; above that the kernel runs two pairs per round
as before, so the cutoff test is unchanged. `search3` states the full step-3
rules for the CPU mirror. Setup takes about 9 s at B=32 (0.3 s at B=24).

The pruned rules change the hash by design, so three independent checks
replace the old gates:

1. **Exhaustive reference.** `tools/ref_check.cpp` shares no code with the
   program. It walks every start below 2^N step by step on 128-bit integers and
   verifies each merge exit by following the smaller number's path.
   `tools/validate_small.sh OUTDIR "28 32 36" "24:0:0:9 24:13:1:9 32:13:1:81"`
   builds each N and `B:K:MERGE:MOD`, forces whole-batch GPU-against-CPU spot
   checks and compares hash and cutoffs with the reference. All 24 runs pass
   (N = 24–36: old rules, K = 12–14 with and without merges, B = 28 and 32,
   mod 81).
   `COLLATZ_CHECK_PRECOMPUTE=1` also compares the GPU bitvectors with the CPU
   construction (B ≤ 28 only).
2. **GPU against CPU mirror.** `-DARU_FORCE_SPOTCHECK=1` replays whole batches
   with `search2`/`search3`.
3. **Cutoff audit.** `python3 tools/audit_cutoffs.py --jump 13 --lookahead 32 --mod 81 OLD.hex NEW.hex`
   replays, with exact integers, every 72-bit start in only one list and
   certifies why. On the 72-bit sample, 2,742 starts leave (2,670 mod 81,
   38 step-2 certificates, 34 step-3 exits) and 48 join (a dip below the start
   between jump boundaries); none is unexplained.

## Benchmarks (RTX 5070 Ti)

Whole range, one run each on an idle GPU, wall seconds. Pruned times exclude
the fixed 8.9 s setup, which vanishes on long runs; full walls are in
[sweep-pruned.txt](benchmark-data/sweep-pruned.txt). "Original" is team main
before the GPU and host work (8da6e56). Each build gives the same hash at 1 and
4 threads.

| N | Pruned, 4 thr | Pruned, 1 thr | Step kernel, 4 thr | Host pipeline, 4 thr | Original, 6 proc | Original, 1 proc | Original-rules hash | Pruned hash |
|---|---:|---:|---:|---:|---:|---:|---|---|
| 45 | **1.0** | 1.5 | 1.8 | 2.1 | 6.0 | 7.8 | 67ADD238 | 514C342E |
| 46 | **1.4** | 2.4 | — | 3.2 | 7.9 | 12.1 | 3351AA47 | 1BAC25C4 |
| 47 | **2.3** | 4.1 | — | 5.2 | 11.7 | 20.8 | 8B8E4CD6 | 1B63FBDD |
| 48 | **3.7** | 7.4 | — | 8.8 | 19.1 | 37.2 | DA4CEAAF | 7BC63FA5 |
| 49 | **6.6** | 13.6 | 13.7 | 16.1 | 32.9 | 68.8 | F1C5814E | B53548AB |
| 50 | **12.1** | 25.2 | — | 29.7 | 61.1 | 126 | 9B4A1985 | 4DE73A37 |
| 51 | **21.7** | 47.3 | — | 54.5 | — | — | 2AB7C94B | 9F9E47A5 |
| 52 | **41.2** | 88.3 | 86.5 | 103.1 | 208 | 446 | D3DDFAE9 | 4471B1B3 |

![Relative cost per number checked vs N](scaling.svg)

- **Pruned is about 2× faster than the step kernel at 4 threads** (2.04× at
  N=49, 2.09× at N=52, both builds without setup). Including setup, N=52 takes
  50.1 s against 86.5 s, and 208 s for the original six processes.
- **Each extra bit still costs about 1.85×.** Pruning lowers the constant,
  not the growth.
- **One host thread can't keep up with the pruned GPU.** At N=52, 1 thread
  takes 88 s against 41 s with 4, so the CPU tree search is now the limit.
- The cutoff starts (one at N=51, two at N=52) are the same under both rules
  and replay with `verify_cutoffs.py`.

**72-bit sample** (`benchmark-data/shards72-timing.txt`, 4 threads):

| Build | Wall | GPU busy (nsys) | Hash | Cutoff starts |
|---|---:|---:|---|---:|
| Step kernel | 10.5 s | 9.52 s | AE68CF5A | 121,290 |
| Pruned | 5.0 s + 8.9 s setup | 4.54 s | C6BDAF91 | 118,596 |

Jumps alone give 1.65× of the 2.10× GPU-time gain. Raw data:
[sweep-45-52.txt](benchmark-data/sweep-45-52.txt) (host pipeline),
[sweep-step-kernel.txt](benchmark-data/sweep-step-kernel.txt),
[sweep-pruned.txt](benchmark-data/sweep-pruned.txt). Regenerate the chart with
`python3 benchmark-data/plot_scaling.py benchmark-data/sweep-45-52.txt benchmark-data/sweep-step-kernel.txt benchmark-data/sweep-pruned.txt > scaling.svg`.

## Optimizations

- **Batching and pipeline.** Up to 1,048,576 prefixes per odd-count group in
  exact 20-byte records. `search1` writes straight into pinned buffers, and
  three staging slots overlap transfer, compute and host prefix generation.
  Several host threads each run their own pipeline on one GPU.
- **Background spot checks.** Whole batches are replayed on the CPU off the
  critical path; a mismatch exits with code 1, and the hash is printed only
  after every check passes. A saturated cutoff buffer retries its batch.
- **Warp-cooperative step 2.** A warp reads its prefix's lookahead words
  together, compacts survivors in shared memory and refills finished lanes.
  Each refill round runs several steps (`ARU_SHARD_UNROLL`); this was the
  largest gain of the step-kernel work.
- **State is n, not n + 1.** An odd run is 3^a (n >> a) + 3^a − 1 in one
  multiply-add, so even steps need no carry. The descent test is a
  branch-free four-word borrow, and 3^a comes from shared memory.
- **Cutoff test only above 2^90**, where the next round could reach 2^100.

## Short benchmark

```bash
python3 benchmark.py --bits 72 --arch sm_100 --case-file benchmark-data/shards72-quick.txt \
  --workers 4 --repeats 1 --variants batch-1m shard-combined20 shard-combined
```

Each timed run is capped at 56 s; builds and waiting for an idle GPU are not
timed. On the 1.40-billion-prefix sample with four workers, this branch before the step kernel
took 18.52 s against 28.64 s for team main, with the same hash (AE68CF5A) and
cutoff starts ([chart](benchmark-data/shards72.svg), before the step kernel).
