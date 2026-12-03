# fast-collatz

A GPU program that verifies the Collatz conjecture for every n < 2^N. It shows
that each starting number eventually falls below itself, which proves the
conjecture for the whole range by induction. It implements the algorithm of
[Angeltveit's CUDA verifier](https://github.com/vigleik0/collatz) and its
paper, with additional sieves and a much faster GPU kernel. It is tuned for the
NVIDIA B200 (sm_100) and has also been run on an RTX 5070 Ti (sm_120). It
should build for other recent NVIDIA GPUs.

It comes with `hero_run.py`, a launcher for runs that take days. It spreads one
verification over any number of GPUs and nodes, and checkpoints it.

- One B200 checks every n < 2^60 in 1.33 hours. Each further bit costs about 1.87×.
- A run to 2^72 is estimated at 2–3 days on 32 B200s.

## Contents

- [Quick start](#quick-start)
- [How it works](#how-it-works)
- [Large runs with `hero_run.py`](#large-runs-with-hero_runpy)
- [Build options](#build-options)
- [Reference hashes](#reference-hashes)
- [Performance](#performance)
- [Checking correctness](#checking-correctness)
- [Repository layout](#repository-layout)

## Quick start

**Requirements:**
- An NVIDIA GPU and a CUDA toolkit that supports it (CUDA 12.8 or later for sm_100 and sm_120).
- A C++17 host compiler.
- Python 3.8 or later, for the tools. They use the standard library only.
- About 8.5 GB of GPU memory, and as much host RAM, for the default lookahead tables (B=32).

Verify 2^52 on one GPU:

```bash
N=52
nvcc -std=c++17 -O3 -arch=sm_100 -DARU_MAXBITS=$N -DARU_PRUNED=1 \
     -DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=4 \
     -o collatz collatz_cudav7.cu
echo "3 2 2 9 1 0" | COLLATZ_THREADS=8 ./collatz > cutoffs.hex
python3 verify_cutoffs.py --bits $N cutoffs.hex
```

- **Architecture:** use `-arch=sm_120` for an RTX 50-series card. Other GPUs take their own `sm_XX`; only sm_100 and sm_120 have been tested.
- **Input:** each stdin line is one subtree of the search (a "case"). `3 2 2 9 1 0` is the whole range.
- **Output:** the program prints `Complete hash = 4471B1B3.` on stderr, the hash for N=52. A different hash means something is wrong; see [Reference hashes](#reference-hashes).
- **Cutoff starts:** a few starting numbers climb too high for the 128-bit arithmetic. They go to stdout in hex, and `verify_cutoffs.py` checks them with exact integers. At N=52 there are two.
- **Spot checks:** the program checks the GPU against a CPU implementation as it runs. It exits with code 1 if they ever disagree.

For anything longer than an hour, use [`hero_run.py`](#large-runs-with-hero_runpy).

## How it works

Every n < 2^N is covered by one of three stages. Stage 1 runs on the CPU; stages 2 and 3 run on the GPU.

1. **Tree search (CPU).** `search1` fixes the low bits of n one at a time, down
   to depth N−10. Along the way it applies the parity sequence that those bits
   determine. A branch is dropped as soon as a sieve proves that every number
   in it is already covered. The sieves are:
   - descent: 2^k > 3^f after k steps with f odd steps;
   - mod-3 path merging;
   - odd-even-even.

   Each surviving node is a **prefix**. It is sent to the GPU with its 1024
   possible last-10-bit suffixes.
2. **Lookahead (GPU).** For each prefix, one warp ANDs precomputed bitvectors
   into a 1024-bit mask of the suffixes that still need work:
   - the step-2 lookahead table, which applies the same sieves B steps further;
   - a mod-9 (or mod-81) preimage sieve.
3. **Trajectories (GPU).** Each surviving start is iterated until it drops
   below itself. The kernel steps in K-step table jumps, and above 2^(C−10) in
   runs of odd and even steps. At each checkpoint it mixes the value into a
   32-bit hash. It also stops early where a merge rule shows that the path
   joins that of a smaller, already-verified number.

**The hash.** It is the XOR of every checkpoint value, so it depends only on the
rules used, not on how the work was split or ordered.

**Cutoffs.** A start whose trajectory passes 2^C (C = `ARU_CUTOFF_BITS`) is
recorded and checked separately with exact integers.

**The CPU mirror.** `search2` and `search3` implement stages 2 and 3 again on
the CPU, which serves two purposes:
- it runs the rare prefixes that the GPU tables don't cover;
- it replays sampled GPU batches in the background as spot checks.

Host threads (`COLLATZ_THREADS`) each run their own tree search. Each feeds the
GPU through its own pinned buffers and CUDA streams.

## Large runs with `hero_run.py`

`hero_run.py` runs one verification across many GPUs and nodes. It uses no
MPI and no shared locking.
- **Coordinator:** a central process holds a queue of work units and a
  checkpoint journal.
- **Agents:** one per node. Each starts one binary per GPU and connects every
  GPU to the coordinator separately.
- **Pulling work:** each GPU pulls units as it needs them. Faster GPUs take
  more, and GPUs can join or leave at any time.
- **Checkpoint:** the journal records every finished unit, so a run can stop
  and resume on any number of GPUs.

### Configuration

Each system gets one config file, and every command reads it with
`--config FILE`. Two examples come with the repository:
- [`configs/b200.ini`](configs/b200.ini): nodes of 8 B200s;
- [`configs/local.ini`](configs/local.ini): a single workstation GPU.

Copy one and edit it. To change a key for one command, add
`--set SECTION.KEY=VALUE`.

| Key | Sets |
|---|---|
| `run.dir` | The run directory: plan, journal, cutoffs, binaries and logs. Every node must be able to read and write it. |
| `run.bits` | The end point: verify every n < 2^bits. |
| `run.unit_minutes`, `run.rate` | Work unit size (the checkpoint step), in minutes of one GPU at `rate` prefixes/s. Fixed when the run is planned. |
| `build.arch`, `build.nvcc` | GPU architecture (`auto` reads nvidia-smi) and compiler (`auto` searches PATH, `$CUDA_HOME` and `/usr/local/cuda`). |
| `build.lookahead`, `build.jump`, `build.cutoff` | B, K and C (see [Build options](#build-options)). These change the hash. |
| `build.fast`, `build.unroll`, `build.jump_wide`, `build.block_threads`, `build.gpu_expand`, `build.extra` | Kernel options that keep the hash. `extra` passes any other nvcc flags. |
| `node.gpus`, `node.threads`, `node.cpus`, `node.bind` | GPUs to use, host threads per GPU (default: the GPU's share of its local physical cores), allowed CPUs, and CPU pinning. |
| `node.hours` | Stop cleanly after this many hours (0: run to the end). |
| `coordinator.port`, `coordinator.advertise` | Where nodes connect. |
| `sweep.*`, `check.*` | What `sweep` and `check` run. |

Unknown keys are refused. The binary is built on demand into `run.dir/bin`. Its
name records the flags, the architecture and a hash of the sources, so a code
or flag change always gives a new binary.

### Running

```bash
H=./hero_run.py; C=my.ini                       # a copy of configs/b200.ini

$H sweep --config $C   # time build variants on a sample, one GPU each; prints the fastest
                       # settings and their prefixes/s: copy them into $C
$H check --config $C   # validate the build: an exhaustive reference at 2^32 and 2^36, and
                       # forced GPU-against-CPU checks on the sample. `run` requires this.
$H run --config $C     # on each node: plan, build, start or join the coordinator, work

$H status --config $C  # progress, from anywhere
$H ctl --config $C drain                  # finish held units everywhere, then stop
$H finalize --config $C --hex cutoffs.hex # check every unit is done; print the run's hash
python3 verify_cutoffs.py --bits 72 cutoffs.hex
```

**`run`** is everything one node does.
1. The first node plans the run (if `run.dir` has no plan), builds the binary
   and starts the coordinator.
2. Other nodes give `run --join` and wait for it.
3. Each node then runs one agent over its GPUs.
4. When every unit is done, `run` prints the final hash.

Running the same command again continues the run. A test run usually needs
only `--set`, for example
`--set run.bits=60 --set run.dir=/shared/test60 --set node.gpus=0`.

**With Slurm**, submit `CONFIG=my.ini sbatch --nodes=4 tools/hero_slurm.sh` from
the repository.
- It starts `run` on every node, and the first node leads.
- `--signal=INT@300` makes every agent finish its held units 5 minutes before
  the time limit.
- Submit it again, with any node count, to continue.

**Single workstation:** `hero_run.py check --config configs/local.ini`, then
`hero_run.py run --config configs/local.ini`, verifies 2^56 in about 8 minutes
on an RTX 5070 Ti.

**Separate commands.** The steps of `run` are also commands of their own:
`build`, `plan`, `serve` and `work`. See `hero_run.py CMD --help`. `plan`
saves the effective config as `RUN_DIR/hero.ini`, and any command given only
`RUN_DIR` reads it.

### Monitoring and stopping

The coordinator prints a status line every minute. It also goes to
`RUN_DIR/coordinator.out` and `RUN_DIR/status.json`.

```
16:05:09  2^61.83/s  done 2^68.31/2^72.00 (7.7310%)  units 14554/188246 (96 running)  32 GPUs  ETA 2d03h12m
```

- **Speed** is how fast the 2^N range is being covered, averaged over 10
  minutes. One more bit per second halves the time.
- **Done** is the checkpointed share of the work.
- **ETA** assumes the current speed.

How a run stops:
- **Ctrl-C (SIGINT) on a node** finishes that node's held units, then stops it.
  A second Ctrl-C stops it at once.
- **SIGTERM** stops a node at once.
- **`ctl drain`** finishes held units on every node, then stops them all.
- **`node.hours`** sets a deadline for the drain.

Units that are not finished are simply run again later.

### What the launcher guarantees

- **Exact work accounting.** The plan counts each unit's prefixes exactly, and
  the binary reports how many it ran. The coordinator refuses any result whose
  count differs.
- **Per-unit results.** Each unit's hash and cutoff starts are attributed to
  that unit alone. The XOR of all unit hashes equals the hash of one
  uninterrupted run.
- **Matching builds.** The first binary to connect fixes the run's rules (B, K,
  merge exits, preimage modulus, C) in `RUN_DIR/rules.txt`. Binaries with other
  rules or another N are refused. Kernel-only options may differ between nodes.
- **Durable checkpoint.**
  - `journal.jsonl` is fsynced after every unit, and `cutoffs.bin` holds 12
    bytes per cutoff start.
  - Workers keep computing while the coordinator is away and send their
    results when it returns.
  - Crashed binaries are restarted, and their units are requeued.
- **Duplicate checks.** Near the end, idle GPUs run backup copies of the last
  units. Any duplicate result must agree with the first; a disagreement is
  logged as a CONFLICT and blocks `finalize`.
- **Spot checks.** In stream mode, a unit is reported only after every spot
  check queued so far has passed. A failed check (exit code 1) requeues the
  binary's units.

## Build options

Every option is a `-D` flag to nvcc; `hero_run.py` sets them from the
`[build]` section. **Rules** options change what is computed, and so the hash.
**Kernel** options change only speed.

| Flag | Default | Kind | What it does |
|---|---|---|---|
| `ARU_MAXBITS` | 45 | rules | N: verify n < 2^N (tested for 12–72). |
| `ARU_PRUNED` | 0 | rules | 1 selects the pruned rule set: the next four rows, at B=32, K=13 and mod 81. 0 keeps the original rules and hashes. |
| `ARU_LOOKAHEAD_BITS` | 24, or 32 pruned | rules | B, the stage-2 lookahead (16–40). The tables take 2^(B+1) bytes on the GPU and the same in host RAM: 8 GiB at 32, 128 GiB at 36. Setup takes about 7 s at B=32. |
| `ARU_LOOKAHEAD_WIDE_GROUPS`, `ARU_LOOKAHEAD_NARROW_BITS` | 16, B | rules | Odd-count groups at or above WIDE use NARROW bits instead of B. Groups 0–7 hold 99.8% of candidates, so B=37 with WIDE=8 and NARROW=32 (132 GiB) suits a B200. |
| `ARU_JUMP_BITS` | 0, or 13 pruned | rules | K: stage 3 advances K steps per lookup in a 2^K-entry shared-memory table (8–15). K=15 needs 128 KiB of shared memory per block (B200: yes; RTX 50-series: no). |
| `ARU_MERGE_EXITS` | 1 with jumps | rules | Stop where a trajectory provably merges with a smaller start: m ≡ 8 mod 9, or odd-even-even. |
| `ARU_PREIMAGE_MOD` | 9, or 81 pruned | rules | 81 also skips n ≡ 10 mod 81. |
| `ARU_CUTOFF_BITS` | 100 | rules | C: record starts whose trajectory passes 2^C (97–123). Each extra bit roughly halves the count. At 2^72, C=100 would record about 10^12 starts (15 TB), and C=123 about 10^5 (2 MB). The configs use 123, the largest value the 128-bit arithmetic allows. |
| `ARU_JUMP_NARROW`, `ARU_SHARD_CARRY`, `ARU_SHARD_SMEM_REG`, `ARU_SHARD_UNROLL=4` | 0, 0, 0, 3 | kernel | The fast kernel (`build.fast`), about 1.3× faster: 96-bit jumps where they fit, no per-prefix warp drain, and the jump table's base kept in a register. |
| `ARU_JUMP_WIDE` | 0 | kernel | 8-byte jump-table slots: one shared load per jump instead of two. |
| `ARU_THREADS` | 256, or 1024 pruned | kernel | Threads per block. |
| `ARU_GPU_EXPAND` | 0 | kernel | 10 moves the last 10 levels of the tree search to the GPU. One host thread can then feed a GPU, at about 6% more GPU time. Use it only if host cores run short. |
| `ARU_FORCE_SPOTCHECK` | 0 | check | Spot-check the first batch of every thread, for validation runs. |
| `ARU_HOST_ONLY` | 0 | measure | Run only the host's share of the work, to measure host capacity. The hash is meaningless. |

Environment variables:

| Variable | What it does |
|---|---|
| `COLLATZ_THREADS` | Host threads (default 1). The host has to keep up with the GPU. An RTX 5070 Ti needs about 4 threads. A B200 needs about 12; with 4 it ran at about 70% utilisation. |
| `COLLATZ_SPLITDEPTH` | Depth at which input cases are split into tasks (default: 8 levels below the case). |
| `COLLATZ_STREAM` | 1 selects stream mode, the launcher's interface: units on stdin, per-unit results on stdout. |
| `COLLATZ_SLOTS` | Pipeline slots per host thread (default 3; 19 in stream mode). |
| `COLLATZ_CHECK_PRECOMPUTE` | 1 compares the GPU-built lookahead tables with a CPU build (B ≤ 28). |

## Reference hashes

The hash depends only on the rules: N, B (with WIDE/NARROW), K, merge exits,
the preimage modulus and C. Thread counts, kernel options and work splits
don't change it.

All whole-range hashes below use the default C=100:

| N | Original rules (`ARU_PRUNED=0`) | Pruned (`ARU_PRUNED=1`) | Cutoff starts |
|---|---|---|---:|
| 45 | 67ADD238 | 514C342E | 0 |
| 46 | 3351AA47 | 1BAC25C4 | 0 |
| 47 | 8B8E4CD6 | 1B63FBDD | 0 |
| 48 | DA4CEAAF | 7BC63FA5 | 0 |
| 49 | F1C5814E | B53548AB | 0 |
| 50 | 9B4A1985 | 4DE73A37 | 0 |
| 51 | 2AB7C94B | 9F9E47A5 | 1 |
| 52 | D3DDFAE9 | 4471B1B3 | 2 |
| 53–60 | | F74E083D, 4FA9555A, 66EBDE69, 5591EB4D, 9885B8D8, A323BEB7, D4E6A616, 7EB3EF4E (one B200 run each) | |
| 72-bit sample | AE68CF5A (121,290 cutoffs) | C6BDAF91 (118,596 cutoffs) | |

The 72-bit sample is `benchmark-data/shards72-timing.txt`: 12 cases, 1.4·10^9 prefixes.

`configs/local.ini` (pruned at B=28 and C=123) gives the following hashes:

| Range | Hash |
|---|---|
| N=52 | 4777B5DC |
| N=54 | 1FEFFD71 |
| N=56 | 7798ED27 |
| 72-bit sample | 26B121E9 |

None of these has any cutoff starts. For any other rule set, `hero_run.py check` validates the build and prints its sample hash, which serves as that build's reference.

## Performance

![Wall time against N on one B200](benchmark-data/b200.svg)

On one B200, pruned build, whole range, wall time including setup. The data is
in [sweep-b200.txt](benchmark-data/sweep-b200.txt).

| N | 52 | 54 | 56 | 58 | 60 |
|---|---:|---:|---:|---:|---:|
| Pruned build | 33.5 s | 1.8 min | 6.3 min | 22.6 min | 1.33 h |
| Step kernel, original rules | 60.4 s | 3.5 min | 12.4 min | 44.6 min | 2.66 h |

- **Pruning halves the time** from N=53 up (1.93–2.06×).
- **Below N=49, setup dominates:** about 4 s for the B=32 tables.
- **Growth is about 1.87× per bit** over N=53–60.
- **Not yet in this table:** these runs predate the fast kernel options (1.3×
  on an RTX 5070 Ti) and K=15 (+7.9% on the B200).
- **Projection:** extending N=60 at 1.87× per bit puts 2^72 at about 100
  B200-days for this build. That is 2–3 days on 32 B200s once the fast kernel
  is included.

![Relative cost per number checked against N on an RTX 5070 Ti](scaling.svg)

On an RTX 5070 Ti, whole range, 4 host threads, wall time minus the fixed 6.6 s
setup. The data is in [sweep-fast.txt](benchmark-data/sweep-fast.txt).

| N | 45 | 46 | 47 | 48 | 49 | 50 | 51 | 52 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Pruned | 0.98 s | 1.38 s | 2.23 s | 3.67 s | 6.54 s | 12.07 s | 21.57 s | 40.89 s |
| Pruned + fast kernel | 0.89 s | 1.20 s | 1.81 s | 2.94 s | 5.06 s | 9.17 s | 16.57 s | 31.28 s |

- **The fast kernel** is 1.29–1.32× faster from N=49 up.
- **Overall gain:** at N=52 the whole range takes 38 s including setup,
  against 446 s for the original single-process program (12×).
- **Host threads:** 8 threads are no faster than 4, because 4 already keep this GPU busy.
- **Launcher overhead:** splitting the run into units (stream mode) costs under
  1% at one-minute units.

To choose settings for a new GPU, run `hero_run.py sweep`. It times the build
variants on the 72-bit sample (K 13–15, B 32–37, unroll, block size, host
threads, GPU expansion). It checks that variants with the same rules agree, and
prints the fastest variant with its prefixes/s rate.

## Checking correctness

The pruned rules can't be checked against an old hash, because they change it by design. Five independent checks cover them:

- **Exhaustive reference.**
  - [`tools/ref_check.cpp`](tools/ref_check.cpp) shares no code with the
    program. It runs every start below 2^N one step at a time on 128-bit
    integers, and verifies each merge exit by following the smaller number's
    path. It prints the same hash and cutoff starts as the program.
  - `hero_run.py check` compares the configured build with it at 2^32 and 2^36.
  - [`tools/validate_small.sh`](tools/validate_small.sh) does the same for a
    list of N values and rule sets. Use `CUTOFF=` for C and `EXTRA=` for other
    flags.
- **GPU against CPU.** Spot checks replay whole GPU batches with the independent
  CPU implementation. `ARU_FORCE_SPOTCHECK=1` forces them; `check` runs the
  72-bit sample this way.
- **Cutoff starts.** [`verify_cutoffs.py`](verify_cutoffs.py) replays every
  recorded start with Python integers until it falls below itself.
  [`tools/audit_cutoffs.py`](tools/audit_cutoffs.py) explains, start by start,
  any difference between the cutoff lists of two rule sets.
- **Kernel options.** The fast kernel, slot layouts and GPU expansion give
  identical hashes and cutoff lists to the plain build.
- **Launcher.** A run's final hash equals that of one uninterrupted run. This
  holds when units, nodes and the coordinator are killed and restarted, and when
  nodes join mid-run.

## Repository layout

| Path | What it is |
|---|---|
| [`collatz_cudav7.cu`](collatz_cudav7.cu) | The program: options, stage 1 (`search1`), the CPU mirror (`search2`, `search3`), table setup, and the host pipeline. |
| [`shard72_gpu.cuh`](shard72_gpu.cuh), [`shard72_batch.hpp`](shard72_batch.hpp), [`shard72_expand.cuh`](shard72_expand.cuh), [`prune_tables.cuh`](prune_tables.cuh) | GPU stages 2 and 3, batching and spot checks, GPU tree expansion, and the pruning tables. |
| [`stream_mode.hpp`](stream_mode.hpp) | Stream mode (`COLLATZ_STREAM=1`): the launcher's interface to the program. |
| [`hero_run.py`](hero_run.py), [`configs/`](configs/), [`tools/hero_slurm.sh`](tools/hero_slurm.sh) | The launcher, per-system configs, and the Slurm job script. |
| [`verify_cutoffs.py`](verify_cutoffs.py), [`tools/`](tools/) | Correctness tools: exact cutoff replay, the reference checker, small-N validation, and the cutoff audit. |
| [`run_parallel.sh`](run_parallel.sh), [`cases_tiny`](cases_tiny), [`shard_cases.py`](shard_cases.py) | Split a range into cases and run them as several processes on one GPU. |
| [`benchmark.py`](benchmark.py), [`benchmark-data/`](benchmark-data/) | Benchmark driver, case samples (including `shards72-timing.txt`), raw timings, and the chart scripts (`plot_scaling.py`, `plot_b200.py`). |

## Credits and licence

The algorithm, its sieves and the hash follow Angeltveit's verifier and paper.
This repository adds:
- the pruning extensions (K-step jumps, merge exits in stage 3, wider lookahead, the mod-81 sieve, the configurable cutoff);
- the GPU kernels and host pipeline;
- the multi-GPU launcher.

Licensed under the GNU GPL v3 (see [LICENSE](LICENSE)).
