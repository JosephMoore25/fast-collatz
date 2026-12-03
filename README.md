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

Add `-DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=4`
for the [fast kernel](#fast-kernel-flags): the same hash, about 1.3× faster.
Drop `-DARU_PRUNED=1` for the original rules (see below). `3 2 2 9 1 0` is the
whole range; the 55 cases in `cases_tiny` split it, and
`./run_parallel.sh 6 cases_tiny ./collatz_cudav7` runs them as six processes.

`COLLATZ_THREADS` (default 1) host threads each run the CPU tree search and
feed the GPU through their own pinned buffers and streams. Each input case is
split into subtrees 8 levels below its depth (depth 22 for the whole range;
`COLLATZ_SPLITDEPTH` overrides it). Per-case reports (`ARU_CASE_REPORT`) and
4-word records need one thread.

**Host threads per GPU.** The host's tree search has to keep up with the GPU.
For the 72-bit sample it takes about 9.4 s of one Ryzen 9800X3D core, against
3.4 s of GPU time on the 5070 Ti with the fast kernel. So a 5070 Ti needs about
3 such cores, and a B200 more. With too few threads the GPU sits partly idle:
with 4 threads per B200, utilisation hovered around 70% and fluctuated. More
threads per process (and so more cores per GPU) brought it back to 100%. To
check whether a machine has enough cores, compare a normal run with a
host-only build ([below](#gpu-tree-expansion-aru_gpu_expand)). If cores run
short, use `ARU_GPU_EXPAND`.

## Pruned build (`ARU_PRUNED=1`)

`ARU_PRUNED=1` turns on four changes, each behind its own switch. Every rule
comes from Angeltveit's paper. Without it the program uses the original
rules and reproduces the original hashes.

| Switch | Pruned | What it does |
|---|---|---|
| `ARU_JUMP_BITS` | 13 | Step 3 advances K steps per lookup in a 2^K-entry shared-memory table (Lemma 2.3: T^K(2^K h + r) = 3^f h + T^K(r)). 0 = odd/even pairs. |
| `ARU_MERGE_EXITS` | 1 | At each jump boundary, also stop when m ≡ 8 mod 9 and (4m−5)/9 < start (section 2.3), or when an odd run and two even steps follow m and (m−1)/2 < start (Lemma 2.9). |
| `ARU_LOOKAHEAD_BITS` | 32 | Step 2 lookahead width B (was 24), up to 40. The bitvectors take 2^(B+1) bytes (8 GiB at 32, 128 GiB at 36) on the GPU and again on the host, and are built on the GPU. |
| `ARU_LOOKAHEAD_WIDE_GROUPS`, `ARU_LOOKAHEAD_NARROW_BITS` | 16, B | Odd-count groups g ≥ WIDE look only NARROW steps ahead. Groups 0–7 hold 99.8% of the candidates, so `-DARU_LOOKAHEAD_BITS=37 -DARU_LOOKAHEAD_WIDE_GROUPS=8 -DARU_LOOKAHEAD_NARROW_BITS=32` (132 GiB) suits a B200. |
| `ARU_JUMP_WIDE` | 0 | 1 stores {entry, 3^f} in 8-byte table slots, so a jump needs one shared load instead of two dependent ones. Same rules and hash; twice the shared memory (64 KB at K=13, too much for 1024-thread blocks on the 5070 Ti). 5.4% faster at K=12 on the 5070 Ti. |
| `ARU_PREIMAGE_MOD` | 81 | Also skips n ≡ 10 mod 81, since n = T^6((64n−73)/81). |

It also sets 1024-thread blocks and 3 jump rounds per refill. From n < 2^90,
13 steps cannot reach 2^100; above that the kernel runs two pairs per round
as before, so the cutoff test is unchanged. `search3` states the full step-3
rules for the CPU mirror. Setup takes about 7 s at B=32 (0.3 s at B=24) and
grows about as B 2^B; each bitvector word recomputes its 32 dips, so the build
needs no memory beyond the bitvectors.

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

## Fast kernel flags

Three step-3 kernel changes make the pruned build about 1.3× faster without
changing what it computes. The hash, the per-prefix spot-check hashes and the
cutoff starts are identical with and without them. They are off by default
until they have been timed on the B200.

| Switch | Fast | What it does |
|---|---|---|
| `ARU_JUMP_NARROW` | 1 | Below 2^88 (2^87 at K=14–15) a K-step jump runs on three words instead of four, since 3^K (2^(G−K) + 1) ≤ 2^96 keeps the result inside 96 bits. Larger values use the four-word jump, and from 2^90 the pairs, as before. |
| `ARU_SHARD_CARRY` | 1 | A warp no longer waits for its slowest trajectory before starting the next prefix. Idle lanes take the next prefix's survivors at once, which removes the drain rounds (39% of rounds, with about 10 of 32 lanes active). The host only XORs the hash buckets together, so each warp XORs its total into one bucket; sampled prefixes are XORed per candidate into their slots. |
| `ARU_SHARD_SMEM_REG` | 1 | Reads the jump table and 3^f through a shared-memory base held in a register. Without it, `ptxas` rebuilds the base from `SR_CgaCtaId` with five uniform instructions before every table load. |
| `ARU_SHARD_UNROLL` | 4 | Jump rounds per refill round (pruned default 3). With carry, 4 is best; 1, 2, 3 and 6 are slower. |

Step-3 GPU busy time (nsys) on the 72-bit sample at 4 threads, adding one
switch at a time:

| Build | GPU busy | Speed-up |
|---|---:|---:|
| Pruned | 4.46 s | 1.00× |
| + `ARU_JUMP_NARROW` | 4.20 s | 1.06× |
| + `ARU_SHARD_CARRY` | 3.72 s | 1.20× |
| + `ARU_SHARD_SMEM_REG` | 3.49 s | 1.28× |
| + `ARU_SHARD_UNROLL=4` | 3.38 s | 1.32× |

**Validation with all four switches:**
- the pruned gate hashes for N=45–52 and the 72-bit sample, with the same
  sorted cutoff starts;
- forced whole-batch spot checks (`ARU_FORCE_SPOTCHECK`) on the 72-bit sample;
- `validate_small.sh` against the exhaustive reference at N=32 and 36 for K=13
  and 14 (pass the flags with `EXTRA="..."`), and for K=0 with `ARU_SHARD_CARRY`
  alone;
- `ARU_JUMP_WIDE=1` with them gives the same hash (512 threads).

K=15 builds for sm_100 (52 registers) but has not run, because the 5070 Ti
lacks the shared memory. `tools/b200_sweep.sh` has `fast*` variants for the
B200.

## GPU tree expansion (`ARU_GPU_EXPAND`)

`-DARU_GPU_EXPAND=10` (with `ARU_SHARD_CARRY=1`) moves the last 10 levels of
the CPU tree search (`search1`) onto the GPU. Off by default.

- **How it works:**
  - The host stops at depth 62 − 10 and sends those nodes to the GPU.
  - `expand_kernel` (in `shard72_expand.cuh`) walks the last 10 levels with the
    same arithmetic and sieves as `search1`. It writes the leaves straight into
    GPU memory, and `shard72_kernel` runs on them there.
  - Leaves outside the 16 GPU groups go back to the host for `search2`, as before.
- **Why:**
  - `search1` is 97% of host time, and the tree still grows about 1.9× per
    level near depth 62.
  - So host work and PCIe traffic fall about 500×, and one host thread can keep
    a GPU busy.
- **Same results:** the leaves are exactly those `search1` would have written,
  so the hash and cutoff starts are unchanged.
- **Cost:** about 6% more GPU time when the host already keeps up. So use it
  only when host cores are short, not as a default.

72-bit sample on the 5070 Ti, fast kernel (span is the time from the first
step-3 kernel to the last, from nsys):

| Build | Host threads | Span | GPU busy |
|---|---:|---:|---:|
| Fast kernel | 1 | 9.30 s | 36% |
| Fast kernel + `ARU_GPU_EXPAND=10` | 1 | 3.66 s | 100% |
| Fast kernel | 4 | 3.46 s | 99% |
| Fast kernel + `ARU_GPU_EXPAND=10` | 4 | 3.66 s | 100% |

**Where the 6% comes from:**
- `shard72_kernel` takes longer on expanded leaves than on host-written ones.
- The expand kernel itself takes about 0.2 s of the 3.66 s.
- Each launch now covers all 16 groups, so each record's group has to be known:
  - The leaves are laid out in one segment per group. A 17th segment catches
    the leaves that don't fit in their group's segment, and holds about 1% of them.
  - `shard72_kernel<true>` reloads a group's constants only when the segment
    changes.
  - Mixing groups at random within a launch was 4.4% slower. Reloading the
    constants for every prefix added another 3%.
- Host-written batches use `shard72_kernel<false>`, which is the code as before.

**Validated with the fast flags and `ARU_GPU_EXPAND=10`:**
- the pruned gate hashes for N=45 (514C342E) and N=49 (B53548AB) at 1 and 4
  threads;
- the 72-bit sample (C6BDAF91), with the same sorted cutoff starts and with
  forced whole-batch spot checks;
- `validate_small.sh` at N=32 and 36 for B=24/K=13, B=32/K=13 and B=32/K=14, all
  mod 81.
  - Run it with `COLLATZ_SPLITDEPTH=10`. At the default split depth (22) the
    tasks start below the expand depth and take the host path, so the expand
    kernel never runs.

**Untested:**
- The rerun path, used if even the overflow segment fills up, has never run.
- K=15 compiles for sm_100 (56 registers in `shard72_kernel<true>`) but has not run.

**Tuning switches:**
- `ARU_EXPAND_TAIL` (default 3): each thread follows one path down, then visits
  its last 3 levels as an unrolled subtree.
- `ARU_EXPAND_NODES` (default 2048 at L=10): nodes per batch, about 1.1M leaves
  on average.

**Measuring host capacity:** build with `-DARU_HOST_ONLY=1`.
- It runs only the host's share: `search1`, `search2` for the CPU prefixes, and
  record packing. It sends nothing to the GPU, and its hash is meaningless.
- `-DARU_LOOKAHEAD_BITS=24` keeps its GPU setup small.
- The cores needed per GPU are its compute time at T threads, times T, divided
  by a normal run's GPU busy time. Compute time is wall time minus the setup
  time that it prints.

## Benchmarks (RTX 5070 Ti)

Pruned against fast (the pruned build plus the [fast kernel flags](#fast-kernel-flags)),
both built from the same tree. Whole range, one run each on an idle GPU, wall
seconds without the fixed 6.6 s setup. Raw data:
[sweep-fast.txt](benchmark-data/sweep-fast.txt).

| N | Pruned, 4 thr | Fast, 4 thr | Fast, 8 thr | Speed-up | Hash |
|---|---:|---:|---:|---:|---|
| 45 | 0.98 | **0.89** | 1.04 | 1.11× | 514C342E |
| 46 | 1.38 | **1.20** | 1.36 | 1.15× | 1BAC25C4 |
| 47 | 2.23 | **1.81** | 1.98 | 1.23× | 1B63FBDD |
| 48 | 3.67 | **2.94** | 3.11 | 1.25× | 7BC63FA5 |
| 49 | 6.54 | **5.06** | 5.22 | 1.29× | B53548AB |
| 50 | 12.07 | **9.17** | 9.32 | 1.32× | 4DE73A37 |
| 51 | 21.57 | **16.57** | 16.74 | 1.30× | 9F9E47A5 |
| 52 | 40.89 | **31.28** | 31.44 | 1.31× | 4471B1B3 |

![Relative cost per number checked vs N](scaling.svg)

- **The fast kernel is 1.29–1.32× faster from N=49 up.** Below that, fixed
  per-launch and host costs dilute the gain. Including setup, N=52 takes
  37.9 s against 47.5 s.
- **8 threads is no faster than 4.** Even with the faster kernel, 4 host
  threads keep the 5070 Ti busy.
- **Each extra bit costs about 1.84×** for both builds (N=49–52). The kernel
  changes lower the constant, not the growth.
- The cutoff starts (one at N=51, two at N=52) are the same for both builds.

**72-bit sample** (`benchmark-data/shards72-timing.txt`, 4 threads). The
pruned and fast rows come from the fresh sweep:

| Build | Wall | GPU busy (nsys) | Hash | Cutoff starts |
|---|---:|---:|---|---:|
| Step kernel | 10.5 s | 9.52 s | AE68CF5A | 121,290 |
| Pruned | 5.0 s + 6.6 s setup | 4.50 s | C6BDAF91 | 118,596 |
| Fast | 4.0 s + 6.6 s setup | 3.42 s | C6BDAF91 | 118,596 |

The fast kernel cuts GPU time 1.32× on top of pruning. (In the earlier sweep,
jumps alone gave 1.65× of pruning's 2.10× gain over the step kernel.) Raw data:
[sweep-45-52.txt](benchmark-data/sweep-45-52.txt) (host pipeline),
[sweep-step-kernel.txt](benchmark-data/sweep-step-kernel.txt),
[sweep-pruned.txt](benchmark-data/sweep-pruned.txt),
[sweep-fast.txt](benchmark-data/sweep-fast.txt). Regenerate the chart with
`python3 benchmark-data/plot_scaling.py benchmark-data/sweep-step-kernel.txt benchmark-data/sweep-fast.txt > scaling.svg`.

### Earlier builds

An earlier sweep, before the setup was shortened. Whole range, one run each on
an idle GPU, wall seconds. Pruned times exclude the fixed 8.9 s setup, which vanishes on long runs; full walls are in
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

- **Pruned is about 2× faster than the step kernel at 4 threads** (2.04× at
  N=49, 2.09× at N=52, both builds without setup). Including setup, N=52 takes
  50.1 s against 86.5 s, and 208 s for the original six processes.
- **Each extra bit still costs about 1.85×.** Pruning lowers the constant,
  not the growth.
- **One host thread can't keep up with the pruned GPU.** At N=52, 1 thread
  takes 88 s against 41 s with 4, so the CPU tree search is now the limit.
- The cutoff starts (one at N=51, two at N=52) are the same under both rules
  and replay with `verify_cutoffs.py`.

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
- **Fast kernel** ([flags](#fast-kernel-flags)): 96-bit jumps below 2^88, no
  per-prefix warp drain, and the jump table's shared base kept in a register.

## Short benchmark

```bash
python3 benchmark.py --bits 72 --arch sm_100 --case-file benchmark-data/shards72-quick.txt \
  --workers 4 --repeats 1 --variants batch-1m shard-combined20 shard-combined
```

Each timed run is capped at 56 s; builds and waiting for an idle GPU are not
timed. On the 1.40-billion-prefix sample with four workers, this branch before the step kernel
took 18.52 s against 28.64 s for team main, with the same hash (AE68CF5A) and
cutoff starts ([chart](benchmark-data/shards72.svg), before the step kernel).
