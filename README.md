# fast-collatz

Verifies the Collatz conjecture for every n < 2^N on NVIDIA GPUs, by showing
that every starting number eventually drops below itself. It follows the
algorithm of [Angeltveit's verifier](https://github.com/vigleik0/collatz),
with extra sieves and a faster kernel, and is tuned for the B200.

One B200 covers 2^60 in 1.33 hours, and each extra bit costs about 1.87×.
`hero_run.py` spreads a run over many GPUs and nodes, with checkpoints.

The CUDA verifier, benchmarks, and Python coordinator live in [`cuda/`](cuda/).
Run `make` from the repository root to list build and validation targets.

## Go API starter

Build and run the HTTP/1.1 server locally with Go 1.27.4 or later.

```bash
make server
./build/collatz-server
curl -fsS http://127.0.0.1:8080/healthz
```

Open `http://127.0.0.1:8080/docs` for Swagger UI or fetch `/openapi.yaml` for
the generated OpenAPI specification. Huma generates both from the typed routes
registered on Go’s standard HTTP router. The Swagger UI page loads its assets from unpkg.

Pass `-config server/config.example.yaml` to use the example, which listens on
`localhost:5000`. Configuration precedence is built-in defaults, then YAML,
then environment variables, then `-addr` for the listen address. Without a
file, the server defaults to `127.0.0.1:8080`.

| YAML field | Environment variable |
| --- | --- |
| `server.host`, `server.port` | `SERVER_HOST`, `SERVER_PORT` |
| `server.{read_header,read,write,idle,shutdown}_timeout` | Corresponding `SERVER_…_TIMEOUT`, for example `SERVER_READ_TIMEOUT=15s` |
| `database.url` | `DB_URL` |
| `database.pool.max` | `DB_POOL_MAX` |

Set `DB_URL` to enable PostgreSQL. The server opens the pool and checks the
connection before accepting HTTP requests. It runs without a database when
the URL is empty. Prefer supplying credentials through the environment.
### PostgreSQL migrations

Run Goose before starting the server against a new or existing database.
Migration files live in `server/db/migrations/`. Add a new numbered file for
each schema change and leave applied migrations intact.

```bash
go install github.com/pressly/goose/v3/cmd/goose@v3.30.2
GOOSE_DRIVER=postgres GOOSE_DBSTRING="$DB_URL" goose -dir server/db/migrations up
```

The first migration creates the `collatz` schema. It can also be applied to a
database initialized with the old schema script.

Server CI builds the Go code, runs unit tests, and lints PostgreSQL migrations
with Squawk on pull requests and pushes to `main`. The integration job runs
`goose up`, starts the server with `DB_URL`, and checks `/healthz`. Run the
build and unit tests from `server/` with `go build ./...` and `go test ./...`;
they require no PostgreSQL service.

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
