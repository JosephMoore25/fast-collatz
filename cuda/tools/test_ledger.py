#!/usr/bin/env python3
"""Tests for cert_ledger.py with synthetic receipts (no certificates involved)."""
import importlib.util
import json
import os
import random

spec = importlib.util.spec_from_file_location("ledger", os.path.join(os.path.dirname(__file__), "cert_ledger.py"))
ledger = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ledger)

N = 40


def receipt(window, claims, accepted=True, sample=1.0, n=N, start0=0):
    return {"format": "collatz-receipt-1", "accepted": accepted, "sample": sample, "failures": 0,
            "spec": {"version": 1, "N": n, "M": n - 10, "K": 13, "C": 123, "preimage_mod": 81, "merge": 1,
                     "window_shift": 0, "offset": 0, "B": [28] * 16},
            "start": hex(start0 + (window << n)), "claims": [[k, hex(r)] for k, r in claims],
            "starts": "0x0", "bytes": 0, "certificates": ["00" * 32]}


def fresh(limit=8):
    return {"format": "collatz-ledger-1", "S0": "0", "N": N, "limit": limit, "frontier": 0,
            "chain": ledger.sha("start"), "open": {}, "complete": {}, "receipts": 0}


def split(depth):
    """The 2^depth classes r mod 2^depth: one unit per class."""
    return [(depth, r) for r in range(1 << depth)]


def run():
    checks = []

    def expect(cond, what):
        checks.append((cond, what))

    # Whole windows in order advance the frontier one by one.
    s = fresh()
    for w in range(3):
        expect(ledger.add_receipt(s, receipt(w, [(0, 0)])) is None, "whole window %d accepted" % w)
    expect(s["frontier"] == 3 and not s["open"] and not s["complete"], "frontier 3 after three whole windows")

    # Units in random order, across windows out of order: the frontier moves only when every
    # earlier window is complete, and the state is just the open claims.
    s = fresh()
    units = [(w, c) for w in range(4) for c in split(3)]
    random.Random(5).shuffle(units)
    frontiers = []
    for w, c in units:
        expect(ledger.add_receipt(s, receipt(w, [c])) is None, "unit %d %s accepted" % (w, c))
        frontiers.append(s["frontier"])
    expect(frontiers == sorted(frontiers) and s["frontier"] == 4, "frontier only grows, ends at 4")
    expect(not s["open"] and not s["complete"], "nothing left open")

    # Same units in another order give the same chain digest (the chain is order-independent
    # within a window, since a window's digest sorts its claims).
    s2 = fresh()
    for w, c in sorted(units):
        ledger.add_receipt(s2, receipt(w, [c]))
    expect(s2["chain"] == s["chain"], "chain digest independent of arrival order")

    # Mixed depths: 0 mod 2 whole, then 1 mod 4 and 3 mod 4.
    s = fresh()
    ledger.add_receipt(s, receipt(0, [(1, 0)]))
    expect(s["frontier"] == 0, "half a window is not complete")
    ledger.add_receipt(s, receipt(0, [(2, 1), (2, 3)]))
    expect(s["frontier"] == 1, "mixed depths complete the window")

    # Rejections.
    s = fresh(limit=2)
    ledger.add_receipt(s, receipt(0, [(1, 0)]))
    expect(ledger.add_receipt(s, receipt(0, [(2, 0)])) is not None, "overlapping claim rejected")
    expect(ledger.add_receipt(s, receipt(0, [(1, 1)], accepted=False)) is not None, "rejected certificate refused")
    expect(ledger.add_receipt(s, receipt(0, [(1, 1)], sample=0.01)) is not None, "sampled audit refused")
    expect(ledger.add_receipt(s, receipt(0, [(1, 1)], n=N + 1)) is not None, "other window size refused")
    expect(ledger.add_receipt(s, receipt(2, [(0, 0)])) is not None, "window beyond the limit refused")
    bad = receipt(0, [(1, 1)])
    bad["start"] = hex(5)
    expect(ledger.add_receipt(s, bad) is not None, "start off the grid refused")
    expect(ledger.add_receipt(s, receipt(0, [(1, 1)])) is None and s["frontier"] == 1, "the missing half completes it")
    expect(ledger.add_receipt(s, receipt(0, [(0, 0)])) is not None, "window behind the frontier refused")

    # State stays bounded: with a limit of W windows, a long run in random order never holds
    # more than W open windows.
    s = fresh(limit=4)
    rng = random.Random(9)
    pending = [(w, c) for w in range(200) for c in split(2)]
    most = 0
    queue = []
    while pending or queue:
        # A scheduler hands out only units within the limit.
        while pending and pending[0][0] < s["frontier"] + 4 and len(queue) < 12:
            queue.append(pending.pop(0))
        rng.shuffle(queue)
        w, c = queue.pop()
        expect(ledger.add_receipt(s, receipt(w, [c])) is None, "bounded run unit accepted")
        most = max(most, len(s["open"]) + len(s["complete"]))
    expect(s["frontier"] == 200 and most <= 4, "200 windows done with at most %d held" % most)
    size = len(json.dumps(s))
    expect(size < 2000, "final ledger state is %d bytes" % size)

    failed = [w for ok, w in checks if not ok]
    for w in failed:
        print("FAIL", w)
    print("%d checks, %d failed" % (len(checks), len(failed)))
    return not failed


if __name__ == "__main__":
    raise SystemExit(0 if run() else 1)
