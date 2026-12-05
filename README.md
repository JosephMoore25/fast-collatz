# fast-collatz

Verifies the Collatz conjecture for every n < 2^N on NVIDIA GPUs, by showing
that every starting number eventually drops below itself. It follows the
algorithm of [Angeltveit's verifier](https://github.com/vigleik0/collatz),
with extra sieves and a faster kernel, and is tuned for the B200.

One B200 covers 2^60 in 1.33 hours, and each extra bit costs about 1.87×.
`hero_run.py` spreads a run over many GPUs and nodes, with checkpoints.

The CUDA verifier, benchmarks, and Python coordinator live in [`cuda/`](cuda/).
The Go lease API lives in [`server/`](server/). Run `make` from the repository
root to list build and validation targets.

## Standalone CUDA quick start

You need CUDA 12.8 or later, a C++17 compiler, and Python 3.8+. The default
tables use about 8.5 GB of GPU memory and as much host RAM.

```bash
make cuda ARCH=sm_100 BITS=52 \
  CUDA_FLAGS='-DARU_PRUNED=1 -DARU_JUMP_NARROW=1 -DARU_SHARD_CARRY=1 -DARU_SHARD_SMEM_REG=1 -DARU_SHARD_UNROLL=4'
echo "3 2 2 9 1 0" | COLLATZ_THREADS=8 ./build/collatz > build/cutoffs.hex
python3 cuda/verify_cutoffs.py --bits 52 build/cutoffs.hex
```

Use `ARCH=sm_120` for an RTX 50-series card. The run should end with
`Complete hash = 4471B1B3.` on stderr. Each stdin line is one subtree of the
search, and `3 2 2 9 1 0` is the whole range.

A few starts climb past 2^C, beyond what the 128-bit arithmetic follows. They
are written to stdout, and `verify_cutoffs.py` checks them with exact integers.
While it runs, the program replays sample batches on the CPU and exits with
code 1 if the GPU ever disagrees.

## How it works

The CPU fixes the low bits of n one at a time and drops every branch that a
sieve proves is already covered: descent, mod-3 path merging and odd-even-even.
Each node left at depth N−10 goes to the GPU with its 1024 possible suffixes.
There, a lookahead table removes most suffixes, and the survivors are iterated
in K-step jumps until they fall below their start or merge with a smaller
number's path. Every checkpoint value is XORed into a 32-bit hash, so the hash
depends only on the rules, not on how the work was split.

## Large runs with the Python coordinator

`hero_run.py` verifies upward from a start S with no end. It has one
coordinator that holds the work queue and the checkpoint journals, and one agent
per node with one binary per GPU. GPUs pull work units as they need them, so
nodes can join or leave at any time and a run can resume on any number of GPUs.

The run covers windows of 2^`run.bits` numbers: [S, S + 2^bits), then the next
window, and so on. When a window's last unit is in, `RUN_DIR/verified.txt` gets
a line with its range, hash and cutoff count and "every n < X verified". X is
the end of the complete windows from S, so it only moves up. A stop of any kind
(Ctrl-C, the Slurm time limit, a crash, `kill -9`) loses at most the units each
GPU holds (1 running and `node.prefetch` = 2 queued, about a minute each), and
running the same command again continues.

Each system has a config file. [`configs/b200.ini`](cuda/configs/b200.ini) is for
nodes of 8 B200s, and [`configs/local.ini`](cuda/configs/local.ini) for a single
workstation GPU. The keys you will usually change:

- `run.dir`: the run directory. Every node must be able to see it.
- `run.start`: S, e.g. `2^73`, a multiple of 2^(bits-10). Fixed when the run is planned.
- `run.bits`: the window size (70 for the B200 run: about 18 hours per window on 32 B200s).
- `run.unit_minutes`: the size of a work unit, which is also the checkpoint step.
- `build.*`: architecture, lookahead B, jump size K, cutoff C. B sets the table
  size, 2^(B+1) bytes of GPU and of host memory per GPU: choose it to fit the GPU.
- `node.gpus`, `node.threads`: GPUs and host threads per GPU.
- `node.hours`: stop cleanly after this long.

Any key can be overridden with `--set section.key=value`.

```bash
./cuda/hero_run.py sweep --config my.ini     # time build variants; suggests settings for the config
./cuda/hero_run.py check --config my.ini     # validate that build (run refuses an unchecked one)
./cuda/hero_run.py run --config my.ini       # on each node; run it again to resume
./cuda/hero_run.py status --config my.ini    # prints X: every n < X is verified
./cuda/hero_run.py finalize --config my.ini --window W --hex cutoffs.hex   # a window's cutoff starts, if any
```

The first `run` plans the work, builds the binary and starts the coordinator.
Other nodes join with `run --join`. Under Slurm,
`CONFIG=my.ini sbatch --nodes=4 cuda/tools/hero_slurm.sh` does this on every node
and stops cleanly before the time limit. Ctrl-C finishes the units in hand and
stops; `ctl drain` does the same for every node.
Each node prints the run's progress every minute (`--set node.report=SECONDS`),
and `run` ends with X and the session's wall time.

Every binary runs with `COLLATZ_START` set to its window's start, and a GPU
restarts its binary (seconds) when its units move to the next window. A binary
can also be run by hand on one window: `COLLATZ_START=2^73 ./c70 < case-file`
verifies [2^73, 2^73 + 2^70).

On an RTX 5070 Ti, `check` then `run` with `configs/local.ini` covers its first
2^56 window in about 8 minutes.

## Distributed runs with the Go API

The server issues one full `2^N` window per lease. Configure a finite interval
using decimal endpoints. The start must be a multiple of `2^(N-10)`, and the
interval length must be a multiple of `2^N`. The end must be below both `2^86`
and `2^(N+18)`. Choose a start whose lower numbers have already been verified
if you want to count the result toward a contiguous verification from zero.

### PostgreSQL with Podman Compose

Use a generated API token and database password.

```bash
export COLLATZ_TOKEN=$(openssl rand -hex 32)
export POSTGRES_PASSWORD=$(openssl rand -hex 24)
podman compose up --build -d
```

The example publishes the API on `127.0.0.1:8080` and starts a run covering two
`2^28` leases from zero. PostgreSQL data lives in the named volume. Keep the
database credentials when restarting with that volume. For workers on other
hosts, expose the API through an HTTPS reverse proxy workers can reach.

### SQLite quick start

Build the server with Go 1.27.4 and use the same token for the server and workers.

```bash
make server
export COLLATZ_TOKEN=$(openssl rand -hex 32)
COLLATZ_RUN_END=536870912 ./build/collatz-server
```

The default is a local `collatz.db` file with a WAL. Set `COLLATZ_DB_DSN` to use
a different SQLite file. To use an existing PostgreSQL database, set
`COLLATZ_DB_DRIVER=postgres` and `COLLATZ_DB_DSN` to its connection string.
The database user needs permission to create the lease tables in its schema.

### Build and run a worker

The worker build needs CUDA, a C++20 host compiler, libcurl development files,
and the nlohmann JSON headers. On Fedora, the two development packages are
`libcurl-devel` and `json-devel`. The standalone CUDA build does not need
these packages.

```bash
make worker ARCH=sm_120 BITS=28
COLLATZ_THREADS=4 ./build/collatz-worker worker \
  --server http://127.0.0.1:8080 --worker-id "$HOSTNAME"
```

For one worker under Slurm, export the same `COLLATZ_TOKEN` before submitting:

```bash
sbatch --gpus=1 --cpus-per-task=4 --mem=4G --time=00:05:00 \
  --wrap='COLLATZ_THREADS=$SLURM_CPUS_PER_TASK ./build/collatz-worker worker --server http://127.0.0.1:8080 --worker-id "$HOSTNAME-$SLURM_JOB_ID"'
```

The worker uses the first visible GPU. Give each worker a single visible GPU
when launching multiple processes. Worker mode renews the current lease
automatically. Failed, interrupted, or disconnected work can be reassigned
when its lease expires.

Set `COLLATZ_RUN_ID`, `COLLATZ_RUN_START`, `COLLATZ_RUN_END`, `COLLATZ_BITS`,
and `COLLATZ_RULES` to select a different run. The default build uses
`B24/16/24-K13-M1-P81-C100` and `BITS=28`. Match `CUDA_FLAGS` and `BITS` to
the server's expected signature. Reusing a run ID with different bounds or
rules is an error. `COLLATZ_LEASE_TTL` defaults to `5m`.

```bash
curl -fsS -H "Authorization: Bearer $COLLATZ_TOKEN" http://127.0.0.1:8080/v1/status
```

The status response includes the number of completed leases and the exclusive
end of the longest contiguous completed prefix from the configured start.
The API records the worker's hash and replays each submitted cutoff with exact
integers. Use workers you trust to run the full interval with the configured
build.

| Endpoint | Contract |
| --- | --- |
| `POST /v1/leases` | Send `worker_id`, integer `bits`, and `rules`. The reply is `leased` with `token`, decimal `start` and `end`, and `ttl_ms`; `wait` with `retry_ms`; or `finished`. |
| `POST /v1/leases/{token}/renew` | Extend an active lease and return `ttl_ms`. |
| `PUT /v1/leases/{token}/result` | Submit an eight-digit hex `hash` and a `cutoffs` array of hex starts. Retry the same result with the same token if the response is lost. |
| `GET /v1/status` | Read run bounds, rules, frontier, and completion counts. |

`make test` exercises SQLite and the HTTP API. Set
`COLLATZ_TEST_POSTGRES_DSN` to run the same lease lifecycle tests against
PostgreSQL. Use `make verify-gpu` for the small GPU versus CPU reference check.

## Releases

The release workflow runs semantic-release on pushes to `main`. Conventional
Commits determine the version and release notes. Use `fix:` for a patch,
`feat:` for a minor release, or a `BREAKING CHANGE:` footer for a major release.
The workflow creates Git tags and GitHub Releases.

## Build options

Rule options change the hash. The rest only change speed.

| Flag | Default | |
|---|---|---|
| `ARU_MAXBITS` | 45 | N (tested up to 72). |
| `ARU_PRUNED` | 0 | 1 turns on the pruned rules: K=13 jumps with merge exits, B=32 lookahead, and the mod-81 sieve. |
| `ARU_LOOKAHEAD_BITS` | 32 pruned | B. Tables take 2^(B+1) bytes on the GPU and in host RAM. |
| `ARU_JUMP_BITS` | 13 pruned | K, 8–15. K=15 needs the B200's shared memory. |
| `ARU_WINDOW_SHIFT` | 0 | With jumps and merge exits, enable certified stage-3 pruning (1-7). Set `build.window_shift=7` in the launcher. |
| `ARU_CUTOFF_BITS` | 100 | C, 97–123. Each bit halves the number of cutoff starts: about 10^12 at 2^72 with C=100, and about 10^5 with C=123. The configs use 123. |
| `ARU_JUMP_NARROW` `ARU_SHARD_CARRY` `ARU_SHARD_SMEM_REG` `ARU_SHARD_UNROLL=4` | off | The fast kernel, about 1.3× faster. |
| `ARU_GPU_EXPAND` | 0 | 10 moves the end of the tree search to the GPU, for hosts short of cores. It costs about 6% more GPU time. |

`COLLATZ_THREADS` sets the number of host threads. An RTX 5070 Ti needs about
4, and a B200 about 12.

With `ARU_WINDOW_SHIFT=7`, CPU setup records how far every trajectory with the
same low K bits is guaranteed to drop within its next jump. The GPU uses that
bound to finish candidates early. The rule changes the checkpoint hash and can
change which starts reach the cutoff. Use a fresh run directory and run
`hero_run.py check` with the same settings.

## Reference hashes

Whole range, C=100. Thread counts, kernel options and how the run is split
don't change these.

| N | Original rules | Pruned |
|---|---|---|
| 45 | 67ADD238 | 514C342E |
| 49 | F1C5814E | B53548AB |
| 52 | D3DDFAE9 | 4471B1B3 |
| 60 | | 7EB3EF4E |

`configs/local.ini` (B=28, C=123) gives 7798ED27 at N=56. For any other
settings, `hero_run.py check` validates the build and prints its own reference
hash.

## Performance

![Time against N on one B200](cuda/benchmark-data/b200.svg)

On a B200, pruning halves the time from N=53 up. Below N=49, the pruned build's
4 s setup dominates. These runs predate the fast kernel.

![Cost per number checked on an RTX 5070 Ti](cuda/scaling.svg)

On an RTX 5070 Ti, the fast kernel adds 1.3× on top of pruning. N=52 takes
38 s, against 446 s for the original program. Raw timings are in
[`benchmark-data/`](cuda/benchmark-data/).

With `ARU_WINDOW_SHIFT=7`, the same N=52 quick-start workload on an RTX 5070 Ti
took 34.73 s versus 37.99 s with the flag off, including setup (medians of three runs,
four host threads). The window-rule hash was `DE20DA40`. Both builds returned
the same two cutoff starts.

## Checking correctness

The pruned rules change the hash, so they are checked against references
instead of old hashes:

- [`tools/ref_check.cpp`](cuda/tools/ref_check.cpp) shares no code with the program.
  It steps every start below 2^N with plain 128-bit arithmetic and must give
  the same hash and cutoff starts. `hero_run.py check` and
  [`tools/validate_small.sh`](cuda/tools/validate_small.sh) run it.
- `-DARU_FORCE_SPOTCHECK=1` replays whole GPU batches on the CPU.
- [`verify_cutoffs.py`](cuda/verify_cutoffs.py) replays the cutoff starts with exact
  integers. [`tools/audit_cutoffs.py`](cuda/tools/audit_cutoffs.py) explains any
  difference between two cutoff lists.

## Files

- `cuda/collatz_cudav7.cu`: the program. The GPU kernels are in `shard72_*.cuh` and `prune_tables.cuh`.
- `cuda/stream_mode.hpp`: the interface the launcher uses.
- `cuda/hero_run.py`, `cuda/configs/`, `cuda/tools/hero_slurm.sh`: the launcher.
- `cuda/tools/`, `cuda/verify_cutoffs.py`: correctness tools.
- `benchmark-data/`: case samples, timings, chart scripts.

Licensed under the GNU GPL v3.
