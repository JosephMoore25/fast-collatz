#!/usr/bin/env python3
"""Time the corrected control and optimized CUDA variants."""

import argparse
from concurrent.futures import ThreadPoolExecutor, wait, FIRST_EXCEPTION
from contextlib import ExitStack
from dataclasses import dataclass
from datetime import datetime, timezone
from functools import reduce
import json
import operator
import os
from pathlib import Path
from queue import Empty, SimpleQueue
import re
import statistics
import subprocess
import time



ROOT = Path(__file__).resolve().parent
ROOT_CASE = "3 2 2 9 1 0"
@dataclass(frozen=True)
class Variant:
    stream_masks: bool = True
    reuse_buffers: bool = True
    batch_size: int = 65536
    narrow96: bool = False
    lane_cutoff: bool = False
    lookahead_order: bool = False
    compact_prefix: bool = False
    threads: int = 256
    restrict_pointers: bool = True
    min_blocks: int = 0
    shard_words: int = 0
    shard_kernel: int = 0
    shard_slots: int = 1
    shard_cutoff_capacity: int = 4096
    shard_cursor_reuse: bool = False
    shard_power_lut: bool = False


VARIANTS = {
    "control": Variant(False, False, restrict_pointers=False),
    "masks": Variant(reuse_buffers=False),
    "pooled": Variant(stream_masks=False),
    "optimized": Variant(),
    "batch-128k": Variant(batch_size=131072),
    "batch-256k": Variant(batch_size=262144),
    "batch-512k": Variant(batch_size=524288),
    "batch-1m": Variant(batch_size=1048576),
    "compact-512k": Variant(batch_size=524288, compact_prefix=True),
    "compact-1m": Variant(batch_size=1048576, compact_prefix=True),
    "compact-1m-no-restrict": Variant(batch_size=1048576, compact_prefix=True,
                                      restrict_pointers=False),
    "compact-1m-128t": Variant(batch_size=1048576, compact_prefix=True,
                              threads=128, min_blocks=12),
    "lane-cutoff": Variant(lane_cutoff=True),
    "narrow96": Variant(narrow96=True),
    "batch-128k-narrow96": Variant(batch_size=131072, narrow96=True),
    "batch-256k-narrow96": Variant(batch_size=262144, narrow96=True),
    "lookahead-order": Variant(lookahead_order=True),
    "batch-128k-order": Variant(batch_size=131072, lookahead_order=True),
    "batch-256k-order": Variant(batch_size=262144, lookahead_order=True),
    "shard-wide": Variant(batch_size=1048576, shard_words=8),
    "shard-pack20": Variant(batch_size=1048576, shard_words=5),
    "shard-pack16": Variant(batch_size=1048576, shard_words=4),
    "shard-cursor": Variant(batch_size=1048576, shard_words=4, shard_cursor_reuse=True),
    "shard-lut": Variant(batch_size=1048576, shard_words=4, shard_power_lut=True),
    "shard-coop": Variant(batch_size=1048576, shard_words=4, shard_kernel=1),
    "shard-refill": Variant(batch_size=1048576, shard_words=4, shard_kernel=2),
    "shard-async": Variant(batch_size=1048576, shard_words=4, shard_slots=3),
    "shard-combined": Variant(batch_size=1048576, shard_words=4, shard_kernel=2, shard_slots=3),
    "shard-combined20": Variant(batch_size=1048576, shard_words=5, shard_kernel=2, shard_slots=3),
    "shard-retry-test": Variant(batch_size=1048576, shard_words=4, shard_cutoff_capacity=1),
}
CASE_RESULT = re.compile(
    r"^Case (\d+) launches=(\d+) spot_checks=(\d+)(?: prefix_checks=(\d+))?"
    r" hash=([0-9A-F]{8}) seconds=([\d.]+)$", re.M
)
SETUP = re.compile(r"^Setup seconds = ([\d.]+)\.$", re.M)
SHARD_RESULT = re.compile(
    r"^Shard case (\d+) GPU prefixes=(\d+) CPU prefixes=(\d+) cutoff retries=(\d+)$", re.M
)


def case_environment():
    return {**os.environ, "ARU_CASE_REPORT": "1"}


def gpu_query(option):
    result = subprocess.check_output(
        ["nvidia-smi", option, "--format=csv,noheader,nounits"], text=True
    )
    return [line.strip() for line in result.splitlines() if line.strip()]


def wait_for_idle(timeout):
    deadline = time.monotonic() + timeout
    while True:
        compute = gpu_query("--query-compute-apps=pid")
        utilization = gpu_query("--query-gpu=utilization.gpu")
        if not compute and utilization and all(int(value) <= 10 for value in utilization):
            return
        if time.monotonic() >= deadline:
            raise RuntimeError(f"GPU was occupied at {utilization}% with compute PIDs {compute}")
        time.sleep(2)


def build(bits, variant, results, prefix_check_every, arch="sm_120"):
    config = VARIANTS[variant]
    suffix = "" if prefix_check_every == 64 else f"-checks-{prefix_check_every}"
    if arch != "sm_120":
        suffix += f"-{arch}"
    executable = ROOT / "build" / f"{variant}-{bits}{suffix}"
    executable.parent.mkdir(exist_ok=True)
    command = [
        "nvcc", "-std=c++17", "-O3", "-lineinfo", f"-arch={arch}", "-Xptxas=-v",
        f"-DARU_MAXBITS={bits}", f"-DARU_STREAM_MASKS={int(config.stream_masks)}",
        f"-DARU_REUSE_BUFFERS={int(config.reuse_buffers)}", f"-DARU_BATCHSIZE={config.batch_size}",
        f"-DARU_NARROW96={int(config.narrow96)}", f"-DARU_LANE_CUTOFF={int(config.lane_cutoff)}",
        f"-DARU_LOOKAHEAD_ORDER={int(config.lookahead_order)}",
        f"-DARU_COMPACT_PREFIX={int(config.compact_prefix)}",
        f"-DARU_RESTRICT_POINTERS={int(config.restrict_pointers)}",
        f"-DARU_THREADS={config.threads}", f"-DARU_MIN_BLOCKS={config.min_blocks}",
        f"-DARU_PREFIX_CHECK_EVERY={prefix_check_every}",
        f"-DARU_SHARD_WORDS={config.shard_words}", f"-DARU_SHARD_KERNEL={config.shard_kernel}",
        f"-DARU_SHARD_SLOTS={config.shard_slots}",
        f"-DARU_SHARD_CUTOFF_CAPACITY={config.shard_cutoff_capacity}",
        f"-DARU_SHARD_CURSOR_REUSE={int(config.shard_cursor_reuse)}",
        f"-DARU_SHARD_POWER_LUT={int(config.shard_power_lut)}",
        "-o", str(executable), str(ROOT / "collatz_cudav7.cu"),
    ]
    with (results / f"build-{variant}-{bits}.log").open("w") as log:
        print(" ".join(command), file=log, flush=True)
        subprocess.run(command, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT, check=True)
    return executable


def run_worker(executable, cases, prefix, timeout):
    result = subprocess.run(
        [str(executable)], input="\n".join(cases) + "\n", text=True,
        capture_output=True, cwd=ROOT, timeout=timeout, env=case_environment(),
    )
    prefix.with_suffix(".stdout").write_text(result.stdout, encoding="utf-8")
    prefix.with_suffix(".stderr").write_text(result.stderr, encoding="utf-8")
    if result.returncode:
        raise RuntimeError(f"{prefix.name} returned {result.returncode}, see its stderr log")
    return parse_worker(result.stdout, result.stderr, len(cases), prefix)


def parse_worker(stdout, stderr, count, prefix):
    setup = SETUP.search(stderr)
    matches = CASE_RESULT.findall(stderr)
    if not setup or [int(row[0]) for row in matches] != list(range(1, count + 1)):
        raise RuntimeError(f"{prefix.name} did not report every case")
    work = SHARD_RESULT.findall(stderr)
    if work and [int(row[0]) for row in work] != list(range(1, count + 1)):
        raise RuntimeError(f"{prefix.name} did not report work for every case")

    flags = []
    for line in stdout.splitlines():
        if not re.fullmatch(r"[0-9A-Fa-f]{1,24}", line):
            raise RuntimeError(f"Unexpected output from {prefix.name}: {line}")
        flags.append(int(line, 16))

    return {
        "setup_seconds": float(setup[1]),
        "case_seconds": sum(float(row[5]) for row in matches),
        "launches": sum(int(row[1]) for row in matches),
        "spot_checks": sum(int(row[2]) for row in matches),
        "prefix_checks": sum(int(row[3] or 0) for row in matches),
        "case_hashes": [row[4] for row in matches],
        "case_prefixes": [[int(row[1]), int(row[2])] for row in work],
        "cutoff_retries": sum(int(row[3]) for row in work),
        "cutoff_starts": flags,
    }


def run_dynamic(executable, cases, workers, prefix, deadline):
    work = SimpleQueue()
    for task in enumerate(cases):
        work.put(task)

    def worker(process, path, task):
        indices = []
        with path.with_suffix(".stderr").open("w", encoding="utf-8") as error_log:
            while True:
                index, case = task
                indices.append(index)
                process.stdin.write(case + "\n")
                process.stdin.flush()
                for line in process.stderr:
                    error_log.write(line)
                    row = CASE_RESULT.fullmatch(line.rstrip("\n"))
                    if row:
                        if int(row[1]) != len(indices):
                            raise RuntimeError(f"{path.name} reported cases out of order")
                        break
                else:
                    raise RuntimeError(f"{path.name} exited before finishing shard {index}")
                try:
                    task = work.get_nowait()
                except Empty:
                    break
            process.stdin.close()
            for line in process.stderr:
                error_log.write(line)
        if process.wait(timeout=max(0, deadline - time.monotonic())):
            raise RuntimeError(f"{path.name} failed, see its stderr log")
        result = parse_worker(path.with_suffix(".stdout").read_text(encoding="utf-8"),
                              path.with_suffix(".stderr").read_text(encoding="utf-8"),
                              len(indices), path)
        return indices, result

    with ExitStack() as stack, ThreadPoolExecutor(max_workers=workers) as pool:
        processes = []
        try:
            futures = []
            # Seed one shard per worker so the fastest process cannot claim all tiny shards.
            initial = [work.get_nowait() for _ in range(workers)]
            for i, task in enumerate(initial):
                path = prefix.parent / f"{prefix.name}-worker{i}"
                output = stack.enter_context(path.with_suffix(".stdout").open("w", encoding="utf-8"))
                process = subprocess.Popen([str(executable)], cwd=ROOT, stdin=subprocess.PIPE,
                                           stdout=output, stderr=subprocess.PIPE, text=True, bufsize=1,
                                           env=case_environment())
                stack.callback(process.stdin.close)
                stack.callback(process.stderr.close)
                processes.append(process)
                futures.append(pool.submit(worker, process, path, task))
            _, pending = wait(futures, timeout=max(0, deadline - time.monotonic()),
                              return_when=FIRST_EXCEPTION)
            for future in futures:
                if future.done() and future.exception() is not None:
                    future.result()
            if pending:
                raise TimeoutError("Timed shard workers exceeded the shared deadline")
            return [future.result() for future in futures]
        finally:
            for process in processes:
                if process.poll() is None:
                    process.kill()
            for process in processes:
                process.wait()


def verify_cutoffs(starts, bits, deadline=None):
    for start in sorted(set(starts)):
        if deadline is not None and time.monotonic() >= deadline:
            raise TimeoutError("Benchmark time budget expired during exact cutoff replay")
        if not 1 <= start < 1 << bits:
            raise RuntimeError(f"Invalid cutoff start {start:#x}")
        n = start
        for step in range(1_000_000):
            if deadline is not None and step % 4096 == 0 and time.monotonic() >= deadline:
                raise TimeoutError("Benchmark time budget expired during exact cutoff replay")
            if n == 1 or n < start:
                break
            n = ((3 * n + 1) if n & 1 else n) >> 1
        else:
            raise RuntimeError(f"Exact CPU replay unresolved for {start:#x}")


def run(executable, cases, workers, prefix, idle_timeout, run_timeout, bits, dynamic=False):
    wait_for_idle(idle_timeout)
    start = time.monotonic()
    deadline = start + run_timeout

    def run_part(index, part):
        timeout = deadline - time.monotonic()
        if timeout <= 0:
            raise TimeoutError("Benchmark time budget expired before starting workers")
        return run_worker(executable, part, prefix.parent / f"{prefix.name}-worker{index}", timeout)

    if dynamic:
        assignments = run_dynamic(executable, cases, workers, prefix, deadline)
    else:
        with ThreadPoolExecutor(max_workers=workers) as pool:
            indices = [list(range(i, len(cases), workers)) for i in range(workers)]
            futures = [pool.submit(run_part, i, [cases[j] for j in part])
                       for i, part in enumerate(indices)]
            assignments = [(part, future.result()) for part, future in zip(indices, futures)]
    results = [result for _, result in assignments]
    cutoffs = sorted(start for item in results for start in item["cutoff_starts"])
    verify_cutoffs(cutoffs, bits, deadline)
    hashes = [value for item in results for value in item["case_hashes"]]
    case_prefixes = [work for item in results for work in item["case_prefixes"]]
    if bits == 72:
        indices = [index for part, _ in assignments for index in part]
        if sorted(indices) != list(range(len(cases))) or len(case_prefixes) != len(cases):
            raise RuntimeError("Missing or repeated shard results")
        hashes = [value for _, value in sorted(zip(indices, hashes))]
        case_prefixes = [value for _, value in sorted(zip(indices, case_prefixes))]
    return {
        "wall_seconds": time.monotonic() - start,
        "setup_seconds_max": max(item["setup_seconds"] for item in results),
        "worker_case_seconds_max": max(item["case_seconds"] for item in results),
        "workers": workers,
        "launches": sum(item["launches"] for item in results),
        "spot_checks": sum(item["spot_checks"] for item in results),
        "prefix_checks": sum(item["prefix_checks"] for item in results),
        "hash": f"{reduce(operator.xor, (int(value, 16) for value in hashes), 0):08X}",
        "case_hashes": hashes,
        "case_prefixes": case_prefixes,
        "case_assignments": [part for part, _ in assignments],
        "cutoff_retries": sum(item["cutoff_retries"] for item in results),
        "cutoff_starts": cutoffs,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bits", nargs="+", type=int, required=True)
    parser.add_argument("--variants", nargs="+", choices=VARIANTS, default=["control", "optimized"])
    parser.add_argument("--repeats", type=int, default=2)
    parser.add_argument("--workers", type=int, default=1)
    parser.add_argument("--case-file", type=Path)
    parser.add_argument("--idle-timeout", type=float, default=45)
    parser.add_argument("--run-timeout", type=float, default=600)
    parser.add_argument("--arch", choices=("sm_120", "sm_100"), default="sm_120")
    parser.add_argument("--build-only", action="store_true", help="Compile without using a GPU")
    parser.add_argument("--dynamic", action="store_true", help="Assign each 72-bit shard to the next free worker")
    parser.add_argument("--prefix-check-every", type=int, default=64,
                        help="Check four prefixes on the first launch and at this interval; zero disables prefix sampling")
    args = parser.parse_args()
    cases = [ROOT_CASE] if args.case_file is None else [
        line.strip() for line in args.case_file.read_text(encoding="utf-8").splitlines() if line.strip()
    ]
    if not 1 <= args.workers <= len(cases) or args.repeats < 1:
        parser.error("Require at least one case per worker and a positive repeat count")
    if args.run_timeout <= 0:
        parser.error("Require a positive run timeout")
    if not 0 <= args.prefix_check_every <= 2**32 - 1:
        parser.error("Prefix-check interval must be a nonnegative 32-bit integer")
    if len(set(cases)) != len(cases) or not all(12 <= bits <= 72 for bits in args.bits):
        parser.error("Require distinct case lines and cutoff exponents between 12 and 72")
    if max(args.bits) > 51 and any(VARIANTS[variant].compact_prefix for variant in args.variants):
        parser.error("Compact prefix variants support cutoff exponents up to 51")
    if args.dynamic and args.bits != [72]:
        parser.error("Dynamic dispatch requires --bits 72")
    full_cases = cases == [ROOT_CASE] or cases == (ROOT / "cases_tiny").read_text().splitlines()
    if 72 in args.bits and not args.build_only and full_cases:
        parser.error("Timed 72-bit runs require an explicit shard sample")
    manifest = args.case_file.with_suffix(".json") if args.case_file else None
    expected_work = None
    if manifest and manifest.exists() and 72 in args.bits:
        entries = json.loads(manifest.read_text(encoding="utf-8"))["cases"]
        if [" ".join(map(str, entry["input"])) for entry in entries] != cases:
            parser.error("Shard manifest does not match the case file")
        expected_work = [[entry["gpu_prefixes"], entry["cpu_fallback_prefixes"]] for entry in entries]

    results = ROOT / "logs" / datetime.now(timezone.utc).strftime("bench-%Y%m%d-%H%M%S-%f")
    results.mkdir(parents=True)
    if args.case_file:
        (results / "cases.txt").write_text("\n".join(cases) + "\n", encoding="utf-8")
    print(f"Results: {results}", flush=True)
    for bits in args.bits:
        executables = {variant: build(bits, variant, results, args.prefix_check_every, args.arch)
                       for variant in args.variants}
        if args.build_only:
            for executable in executables.values():
                print(executable, flush=True)
            continue
        times = {variant: [] for variant in args.variants}
        signature = None
        for repeat in range(1, args.repeats + 1):
            order = args.variants if repeat % 2 else args.variants[::-1]
            for variant in order:
                label = f"{variant}-{bits}-r{repeat}"
                print(f"Starting {label} ({args.workers} workers, {len(cases)} cases)", flush=True)
                row = run(executables[variant], cases, args.workers, results / label,
                          args.idle_timeout, min(56, args.run_timeout),
                          bits, args.dynamic)
                if args.prefix_check_every and row["launches"] and not row["prefix_checks"]:
                    raise RuntimeError(f"{label} ran GPU work without the configured prefix checks")
                if bits == 72 and expected_work is not None and row["case_prefixes"] != expected_work:
                    raise RuntimeError(f"{label} disagrees with the independently counted shard prefixes")
                row.update(variant=variant, bits=bits, repeat=repeat, cases=len(cases), arch=args.arch,
                           batch_size=VARIANTS[variant].batch_size,
                           prefix_check_every=args.prefix_check_every)
                if full_cases:
                    row["covered_starts_per_second"] = (1 << bits) / row["wall_seconds"]
                with (results / "results.jsonl").open("a", encoding="utf-8") as stream:
                    print(json.dumps(row), file=stream, flush=True)
                current = (row["case_hashes"], row["cutoff_starts"], row["case_prefixes"])
                if signature is None:
                    signature = current
                elif signature != current:
                    raise RuntimeError(f"{label} disagrees with the first run for this cutoff")
                times[variant].append(row["wall_seconds"])
                print(
                    f"{label} {row['wall_seconds']:.3f}s wall; {row['setup_seconds_max']:.3f}s setup; "
                    f"{row['worker_case_seconds_max']:.3f}s longest worker; "
                    f"hash {row['hash']}; launches {row['launches']}; "
                    f"whole-batch checks {row['spot_checks']}; prefix checks {row['prefix_checks']}; "
                    f"cutoff starts {len(row['cutoff_starts'])}; retries {row['cutoff_retries']}",
                    flush=True,
                )
        print(f"2^{bits} median wall seconds: " + ", ".join(
            f"{name} {statistics.median(values):.3f}" for name, values in times.items()
        ), flush=True)


if __name__ == "__main__":
    main()
