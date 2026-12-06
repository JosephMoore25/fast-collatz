"""Settle the cutoff starts (the outliers) of a run with exact integer arithmetic.

A start whose path reaches n + 1 >= 2^C is cut off: the GPU stops following it and reports
it, so the run's claim ("every n in the window converges") holds for it only once it has
been followed separately. This script follows each one with Python integers (no width
limit) until it drops below itself, which, given that every smaller number converges, is
all that is needed. It also checks that each start lies in the window and that its path
really reaches 2^C (if --cutoff is given). A few reach 2^C only after a first drop below
themselves: the program tests for descent at the end of each K-step jump, so a drop inside
a jump goes unseen and the start runs on. Those are counted apart; they are not errors.

  python3 tools/replay_cutoffs.py [--cutoff C] [--start S --bits N] FILE.hex [...]

FILE holds one start per line in hex (the program's stdout, or hero_run.py finalize --hex).
Exit code 0 if every start descends (and the checks hold), 1 otherwise.
"""

import argparse
import math
import sys
import time


def parse_start(text):
    total = 0
    for term in str(text).replace(" ", "").split("+"):
        if "^" in term:
            a, _, e = term.partition("2^")
            total += (int(a.rstrip("*"), 0) if a.rstrip("*") else 1) << int(e)
        else:
            total += int(term, 0)
    return total


def follow(s, cutoff, limit=10**7):
    """(steps to drop below s, peak before that, when 2^cutoff is reached) for the shortened
    map. when: "first" (before the first drop below s), "late" (only after it: the drop was
    inside one of the program's K-step jumps, where it tests for descent only at the jump's
    end, so it carried on), or "never" (within the limit)."""
    n, peak, steps, when, first = s, s, 0, "first" if cutoff is None else None, None
    while steps < limit:
        n = (3 * n + 1) >> 1 if n & 1 else n >> 1
        steps += 1
        if first is None and n > peak:
            peak = n
        if when is None and n + 1 >= 1 << cutoff:
            when = "first" if first is None else "late"
        if first is None and n < s:
            first = steps
        if first is not None and when is not None:
            break
        if first is not None and steps > first + 100000:
            break
    return first, peak, when or "never"


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--cutoff", type=int, help="C: check that each path reaches 2^C first")
    ap.add_argument("--start", default=None, help="window start S (2^k, a*2^k, hex or decimal)")
    ap.add_argument("--bits", type=int, help="window size 2^N")
    ap.add_argument("files", nargs="+")
    a = ap.parse_args()
    starts = []
    for f in a.files:
        with open(f) as src:
            starts += [int(line, 16) for line in src if line.strip()]
    lo = parse_start(a.start) if a.start is not None else None
    t0 = time.time()
    bad = outside = not_reached = late = 0
    max_steps, max_peak = 0, 0
    for s in sorted(set(starts)):
        if lo is not None and a.bits is not None and not lo <= s < lo + (1 << a.bits):
            outside += 1
        steps, peak, when = follow(s, a.cutoff)
        if steps is None:
            bad += 1
            print("  does not descend within the step limit: 0x%X" % s)
            continue
        not_reached += when == "never"
        late += when == "late"
        if when == "never" and not_reached <= 5:
            print("  never reaches 2^C: 0x%X" % s)
        max_steps = max(max_steps, steps)
        max_peak = max(max_peak, peak)
    ok = bad == 0 and outside == 0 and not_reached == 0
    print("   replay: %d cutoff starts (%d distinct), all descend: %s; outside the window %d; never reaching 2^C %d "
          "(reaching it only after a descent inside a jump: %d); longest descent %d steps, highest peak 2^%.2f; %.2f s"
          % (len(starts), len(set(starts)), "yes" if bad == 0 else "NO (%d)" % bad, outside, not_reached, late,
             max_steps, math.log2(max_peak) if max_peak else 0, time.time() - t0))
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
