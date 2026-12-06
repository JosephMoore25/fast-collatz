"""Exact counts of the sieve tree of a whole-range 2^N run (the case line 3 2 2 9 1 0):
GPU prefixes, CPU-fallback prefixes and class records (pruned branches), using the same
rules as shard_cases.py / search1. Class records: descent and PM prunes, plus the OEE
records written where double_even >= 2 removes the even branch, plus the 2 root classes."""
import sys
from functools import lru_cache
sys.setrecursionlimit(10000)

def tree(bits):
    depth_m = bits - 10
    first = depth_m * 306 // 485 + 1
    past = first + 16
    def pruned(d, odd, de, ev):
        return 485 * odd <= 306 * d or (ev >= 2 and ev % 2 == 0 and 306 * (d - 1) >= 485 * (odd - 1))
    @lru_cache(maxsize=None)
    def counts(d, odd, de, ev):
        if pruned(d, odd, de, ev):
            return 0, 0, 1
        if d == depth_m:
            return (1, 0, 0) if odd < past else (0, 1, 0)
        in_play = int(306 * (d + 1) >= 485 * odd)
        g, c, l = counts(d + 1, odd + 1, (de | in_play) & ~2, 0)
        if de < 2:
            g2, c2, l2 = counts(d + 1, odd, de * 2, ev + 1)
            g, c, l = g + g2, c + c2, l + l2
        else:
            l += 1  # OEE class record for the removed even branch
        return g, c, l
    g, c, l = counts(2, 2, 1, 0)  # ROOT = (base 3, depth 2, odd 2, value 9, double_even 1, evens 0)
    return g, c, l + 2

if __name__ == "__main__":
    for bits in map(int, sys.argv[1:]):
        g, c, l = tree(bits)
        print(f"N={bits}: gpu_prefixes={g} cpu_prefixes={c} class_records={l}")
