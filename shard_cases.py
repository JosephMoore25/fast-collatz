"""Generate reproducible, disjoint samples with the full 72-bit sieve depth."""

import argparse
from functools import lru_cache
import json
from pathlib import Path
import random


PREFIX_DEPTH = 62
FIRST_GPU_GROUP = 40
PAST_GPU_GROUP = 56
ROOT = (3, 2, 2, 9, 1, 0)


def pruned(depth, odd, _double_even, evens):
    return (485 * odd <= 306 * depth
            or evens >= 2 and evens % 2 == 0 and 306 * (depth - 1) >= 485 * (odd - 1))


def branches(depth, odd, double_even, evens):
    in_play = int(306 * (depth + 1) >= 485 * odd)
    yield depth + 1, odd + 1, (double_even | in_play) & ~2, 0
    if double_even < 2:
        yield depth + 1, odd, double_even * 2, evens + 1


@lru_cache(maxsize=None)
def counts(depth, odd, double_even, evens):
    if pruned(depth, odd, double_even, evens):
        return 0, 0, 0
    if depth == PREFIX_DEPTH:
        return (1, 0, odd) if odd < PAST_GPU_GROUP else (0, 1, odd)
    children = [counts(*child) for child in branches(depth, odd, double_even, evens)]
    return sum(c[0] for c in children), sum(c[1] for c in children), max(c[2] for c in children)


def descend(case, branch):
    base, depth, odd, value, double_even, evens = case
    child_depth, child_odd, child_double, child_evens = branch
    odd_step = child_odd != odd
    high_bit = (value & 1) ^ (not odd_step)
    child_value = value + high_bit * 3**odd
    child_value = child_value + child_value // 2 if odd_step else child_value // 2 + 1
    assert child_value <= 3**child_odd
    return base + (high_bit << depth), child_depth, child_odd, child_value, child_double, child_evens


def sample(depth, size, budget, seed):
    rng = random.Random(seed)
    pool = {}
    for _ in range(20_000):
        case = ROOT
        while case[1] < depth:
            _, k, odd, _, double_even, evens = case
            options = [b for b in branches(k, odd, double_even, evens) if not pruned(*b)]
            if not options:
                break
            case = descend(case, rng.choice(options))
        base, k, odd, _, double_even, evens = case
        if k != depth:
            continue
        gpu, cpu, largest = counts(k, odd, double_even, evens)
        # Avoid assigning a large unfiltered CPU tail to the rapid GPU assay.
        if 0 < gpu and gpu + 8 * cpu <= budget // 3:
            pool[base] = (case, gpu, cpu, largest)

    # Sample from distinct workload sizes and submit the larger cases first.
    pool = sorted(pool.values(), key=lambda row: (row[1] + 8 * row[2], row[0][0]))
    if len(pool) < size:
        raise ValueError("Too few suitable shards at this depth and budget")
    selected = []
    remaining = budget
    for i in range(size):
        target = (8 + 6 * (size - 1 - 2 * i) / max(1, size - 1)) * budget / (8 * size)
        window = [row for row in pool if row[1] + 8 * row[2] <= min(target, remaining)]
        if not window:
            raise ValueError("Increase depth or prefix budget")
        row = rng.choice(window[-min(40, len(window)):])
        selected.append(row)
        pool.remove(row)
        remaining -= row[1] + 8 * row[2]
    return selected


def edge_case():
    """A valid depth-61 root with a 128-bit state and one CPU fallback leaf."""
    case = ROOT
    while case[1] < PREFIX_DEPTH - 1:
        _, depth, odd, _, double_even, evens = case
        available = list(branches(depth, odd, double_even, evens))
        take_even = depth >= 49 and (depth - 49) % 2 == 0
        case = descend(case, available[int(take_even)])
    _, depth, odd, state, double_even, evens = case
    gpu, cpu, largest = counts(depth, odd, double_even, evens)
    assert state >= 2**64 and gpu == cpu == 1
    return [(case, gpu, cpu, largest)]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--depth", type=int, default=36)
    parser.add_argument("--shards", type=int, default=8)
    parser.add_argument("--prefix-budget", type=int, default=120_000_000)
    parser.add_argument("--seed", type=int, default=72)
    parser.add_argument("--edge", action="store_true", help="Generate a tiny shard with rare CPU fallback")
    args = parser.parse_args()
    if not 30 <= args.depth <= PREFIX_DEPTH or args.shards <= 0 or args.prefix_budget <= 0:
        parser.error("Require depth 30â€“62 and positive shard and prefix budgets")
    rows = edge_case() if args.edge else sample(args.depth, args.shards, args.prefix_budget, args.seed)
    cases = [{"input": case, "gpu_prefixes": gpu, "cpu_fallback_prefixes": cpu,
              "max_odd_count": largest} for case, gpu, cpu, largest in rows]
    assert len({case["input"][0] for case in cases}) == len(cases)
    args.output.write_text("".join(" ".join(map(str, case["input"])) + "\n" for case in cases),
                           encoding="utf-8")
    depth = rows[0][0][1]
    manifest = {"bits": 72, "shard_depth": depth, "seed": args.seed, "cases": cases}
    args.output.with_suffix(".json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"{len(cases)} shards, {sum(c['gpu_prefixes'] for c in cases):,} GPU prefixes, "
          f"{sum(c['cpu_fallback_prefixes'] for c in cases):,} CPU fallback prefixes, "
          f"{len(cases) * 2**(72-depth):,} covered starts")


if __name__ == "__main__":
    main()
