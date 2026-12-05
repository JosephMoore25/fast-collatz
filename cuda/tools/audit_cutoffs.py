"""Explain every difference between two cutoff lists with exact integer arithmetic.

A cutoff start is one whose step-3 trajectory reaches n + 1 >= 2^C before it exits
(C = --cutoff-bits, 100 by default).
When the pruning rules change, starts can leave or join the list. For each start in
the symmetric difference this script replays, from the start itself, step 3 under the
old rules (two pairs per checkpoint, descent only) and under the new rules (K-step
jumps, merge exits), and the step-2 lookahead window of B steps after step 62. It
then checks that every start is accounted for:

  only in OLD: the new rules either prune it in step 2 with an exact certificate in
               the lookahead window (descent below the start, or a verified merge with
               a smaller number), or exit it in step 3 with a verified certificate
               before it reaches 2^100.
  only in NEW: the new rules really do reach 2^100 before exiting (so the record is
               required by the specification) and the old rules exited first.

  python3 tools/audit_cutoffs.py --bits 72 --jump 13 --lookahead 28 OLD.hex NEW.hex
"""

import argparse
import sys

CUTOFF_BITS = 100  # --cutoff-bits; the guard is 10 bits below
CUTOFF = 1 << CUTOFF_BITS
GUARD = 1 << (CUTOFF_BITS - 10)


def T(x):
    return (3 * x + 1) >> 1 if x & 1 else x >> 1


def trailing_ones(x):
    t = 0
    while x & 1:
        x >>= 1
        t += 1
    return t


def trailing_zeros(x):
    t = 0
    while not x & 1:
        x >>= 1
        t += 1
    return t


def pair(m):
    """One odd/even pair; returns (m, crossed) with the 2^100 test after the odd run."""
    for _ in range(min(trailing_ones(m), 8)):
        m = T(m)
    crossed = m + 1 >= CUTOFF
    if crossed:
        m = 1
    for _ in range(min(trailing_zeros(m), 31)):
        m = T(m)
    return m, crossed


def merge_partner(m, s, k_window, odd_in_window):
    """A verified smaller number whose path reaches m, under the new rules' merge exits."""
    if s < 64:
        return None
    if odd_in_window >= 2 and m % 9 == 8 and m + 1 <= 9 * (s // 4):
        n1 = 4 * ((m + 1) // 9) - 1
        assert n1 < s and T(T(n1)) == m
        return ("8 mod 9", n1)
    if m & 1:
        l = trailing_ones(m)
        x = m
        for _ in range(l):
            x = T(x)
        if l + 2 <= k_window and x % 4 == 0 and m <= 2 * s:
            n1 = (m - 1) // 2
            a, b = m, n1
            for _ in range(l + 2):
                a = T(a)
            for _ in range(l + 1):
                b = T(b)
            assert n1 < s and a == b
            return ("odd-even-even", n1)
    return None


def run_old(s, m):
    """Returns ('cutoff', checkpoints) or ('exit', checkpoints)."""
    cut = False
    for checkpoint in range(1, 1 << 20):
        m, c1 = pair(m)
        m, c2 = pair(m)
        cut = cut or c1 or c2
        if m + 1 < s:
            return ("cutoff" if cut else "exit", checkpoint)
    raise RuntimeError("no exit")


def run_new(s, m, k, merge):
    cut = False
    for rnd in range(1, 1 << 20):
        if m >= GUARD:
            m, c1 = pair(m)
            m, c2 = pair(m)
            cut = cut or c1 or c2
            if m + 1 < s:
                return ("cutoff" if cut else "exit", rnd, "descent")
            continue
        f = 0
        for _ in range(k):
            f += m & 1
            m = T(m)
            assert m + 1 < CUTOFF, f"a jump crossed 2^{CUTOFF_BITS}"
        if m + 1 < s:
            return ("cutoff" if cut else "exit", rnd, "descent")
        if merge:
            p = merge_partner(m, s, k, f)
            if p:
                return ("cutoff" if cut else "exit", rnd, p[0])
    raise RuntimeError("no exit")


def lookahead_certificate(s, m, width):
    """An exact certificate within the B steps after step 62, if there is one."""
    seen_odd, evens = False, 0
    for step in range(width + 1):
        if step and m + 1 < s + 1 and m < s:
            return f"descends below the start at step 62+{step}"
        if seen_odd and evens % 2 == 0 and m % 3 == 2 and (2 * m - 1) // 3 < s:
            n1 = (2 * m - 1) // 3
            assert T(n1) == m
            return f"merges with (2m-1)/3 < s at step 62+{step}"
        if m & 1:
            l = trailing_ones(m)
            x = m
            for _ in range(l):
                x = T(x)
            if step + l + 2 <= width and x % 4 == 0 and (m - 1) // 2 < s:
                return f"odd-even-even merge at step 62+{step}"
        if step == width:
            break
        if m & 1:
            seen_odd, evens = True, 0
        else:
            evens += 1
        m = T(m)
    return None


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--bits", type=int, default=72)
    ap.add_argument("--jump", type=int, required=True)
    ap.add_argument("--no-merge", action="store_true")
    ap.add_argument("--lookahead", type=int, default=24)
    ap.add_argument("--mod", type=int, default=9, choices=(9, 81))
    ap.add_argument("--cutoff-bits", type=int, default=100, help="ARU_CUTOFF_BITS of both builds")
    ap.add_argument("old")
    ap.add_argument("new")
    args = ap.parse_args()
    global CUTOFF_BITS, CUTOFF, GUARD
    CUTOFF_BITS = args.cutoff_bits
    CUTOFF, GUARD = 1 << CUTOFF_BITS, 1 << (CUTOFF_BITS - 10)
    depth = args.bits - 10
    read = lambda p: {int(line, 16) for line in open(p) if line.strip()}
    old, new = read(args.old), read(args.new)
    problems = 0
    tally = {}
    for s in sorted(old ^ new):
        m = s
        for _ in range(depth):
            m = T(m)
        o = run_old(s, m)
        n = run_new(s, m, args.jump, not args.no_merge)
        if s in old:
            assert o[0] == "cutoff", f"{s:X}: the old rules do not cut off"
            if args.mod == 81 and s % 81 == 10:
                n1 = (64 * s - 73) // 81
                x = n1
                for _ in range(6):
                    x = T(x)
                assert n1 < s and x == s
                why = "pruned in step 2: start = 10 mod 81 is T^6((64s-73)/81)"
            elif n[0] == "exit":
                why = f"step 3 exits by {n[2]} in round {n[1]}, before 2^{CUTOFF_BITS}"
            else:
                cert = lookahead_certificate(s, m, args.lookahead)
                why = f"pruned in step 2: {cert}" if cert else None
            if why is None:
                print(f"UNEXPLAINED only-old {s:X}: new rules give {n}")
                problems += 1
                continue
            key = "only-old: " + why.split(" in round")[0].split(" at step")[0]
        else:
            if n[0] != "cutoff":
                print(f"UNEXPLAINED only-new {s:X}: new rules give {n}")
                problems += 1
                continue
            key = f"only-new: old rules exit first ({o[0]}), new rules reach 2^{CUTOFF_BITS}"
            if o[0] == "cutoff":
                print(f"UNEXPLAINED only-new {s:X}: both rule sets cut off")
                problems += 1
                continue
        tally[key] = tally.get(key, 0) + 1
    for k, v in sorted(tally.items()):
        print(f"{v:6d}  {k}")
    print(f"{len(old & new)} in both, {len(old - new)} only old, {len(new - old)} only new, "
          f"{problems} unexplained")
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
