#!/usr/bin/env python3
"""Combine cert_check receipts into a verified frontier.

  cert_ledger.py init LEDGER --start S0 --bits N [--limit W]
  cert_ledger.py add LEDGER RECEIPT...
  cert_ledger.py status LEDGER

A receipt says that cert_check accepted a certificate for some classes (claims) of one window
[S, S + 2^N). Each window index w = (S - S0) / 2^N collects claims until they tile all
residues; it is then complete, and its digest is the SHA-256 of its sorted (claim, receipt)
list. The frontier F counts the complete windows from S0 in order, so every n < S0 + F 2^N is
verified (given that every n < S0 converges). The chain digest folds each absorbed window's
digest into the previous one, so one hash commits to the whole history of the proof.

What the ledger keeps is bounded: the frontier and chain, the claims of the open windows,
and the digests of complete windows beyond the frontier. Receipts are accepted only for
windows F <= w < F + W, so at most W windows are ever open. Receipts that are rejected:
not accepted by the checker, sampled (an audit is not a proof), a different N, a window
already behind the frontier or beyond the limit, and claims that overlap claims already in.

The checker's statement (every start is Good) does not depend on the program's sieve
settings, so receipts from builds with different settings may be combined; each receipt
keeps its own settings.
"""
import argparse
import hashlib
import json
import sys


def sha(data):
    return hashlib.sha256(data.encode()).hexdigest()


def rev_start(k, r):
    """The class r mod 2^k as the start of a dyadic interval of [0, 2^64)."""
    return int(format(r, "0%db" % k)[::-1], 2) << (64 - k) if k else 0


def interval(k, r):
    s = rev_start(k, r)
    return s, s + (1 << (64 - k))


def tiles(claims):
    """True if the claims' intervals tile [0, 2^64) exactly (they are already disjoint)."""
    at = 0
    for s, e in sorted(interval(k, r) for k, r, _ in claims):
        if s != at:
            return False
        at = e
    return at == 1 << 64


def load(path):
    with open(path) as f:
        return json.load(f)


def save(path, state):
    with open(path, "w") as f:
        json.dump(state, f, indent=1, sort_keys=True)


def cmd_init(args):
    state = {"format": "collatz-ledger-1", "S0": str(int(args.start, 0)), "N": args.bits, "limit": args.limit,
             "frontier": 0, "chain": sha("collatz-ledger-1 %s %d" % (args.start, args.bits)),
             "open": {}, "complete": {}, "receipts": 0}
    save(args.ledger, state)
    print("ledger %s: windows of 2^%d from %s, at most %d open" % (args.ledger, args.bits, args.start, args.limit))


def add_receipt(state, receipt):
    """Adds one receipt; returns None or the reason it was rejected."""
    if receipt.get("format") != "collatz-receipt-1":
        return "not a receipt"
    if not receipt["accepted"]:
        return "the checker rejected this certificate"
    if receipt["sample"] < 1:
        return "a sampled check (audit) cannot extend the proof"
    N, S0 = state["N"], int(state["S0"])
    if receipt["spec"]["N"] != N:
        return "window size 2^%d, not 2^%d" % (receipt["spec"]["N"], N)
    start = int(receipt["start"], 0)
    if start < S0 or (start - S0) % (1 << N):
        return "window start is not on the ledger's grid"
    w = (start - S0) >> N
    F = state["frontier"]
    if w < F or str(w) in state["complete"]:
        return "window %d is already complete" % w
    if w >= F + state["limit"]:
        return "window %d is beyond the scheduling limit (frontier %d + %d)" % (w, F, state["limit"])
    digest = sha(json.dumps(receipt, sort_keys=True))
    new = [(k, int(r, 0), digest) for k, r in receipt["claims"]]
    have = state["open"].get(str(w), [])
    have_iv = [interval(k, int(r)) for k, r, _ in have]
    for k, r, _ in new:
        s, e = interval(k, r)
        if any(s < he and hs < e for hs, he in have_iv):
            return "claim %d:%s overlaps a claim already in window %d" % (k, hex(r), w)
        have_iv.append((s, e))
    claims = have + [[k, str(r), d] for k, r, d in new]
    state["receipts"] += 1
    if tiles([(k, int(r), d) for k, r, d in claims]):
        state["open"].pop(str(w), None)
        state["complete"][str(w)] = sha(json.dumps(sorted(claims)))
        while str(state["frontier"]) in state["complete"]:
            state["chain"] = sha(state["chain"] + state["complete"].pop(str(state["frontier"])))
            state["frontier"] += 1
    else:
        state["open"][str(w)] = claims
    return None


def cmd_add(args):
    state = load(args.ledger)
    status = 0
    for path in args.receipts:
        reason = add_receipt(state, load(path))
        if reason:
            print("REJECTED %s: %s" % (path, reason))
            status = 1
        else:
            print("added %s" % path)
    save(args.ledger, state)
    report(state)
    return status


def report(state):
    S0, N, F = int(state["S0"]), state["N"], state["frontier"]
    X = S0 + F * (1 << N)
    print("frontier: %d complete windows; every n < %s (= %s + %d * 2^%d) is verified, given every n < %s converges"
          % (F, hex(X), hex(S0), F, N, hex(S0)))
    print("chain %s" % state["chain"])
    open_claims = sum(len(c) for c in state["open"].values())
    print("state: %d open windows (%d claims), %d complete windows beyond the frontier, %d receipts in all"
          % (len(state["open"]), open_claims, len(state["complete"]), state["receipts"]))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("init")
    s.add_argument("ledger")
    s.add_argument("--start", default="0")
    s.add_argument("--bits", type=int, required=True)
    s.add_argument("--limit", type=int, default=64)
    s = sub.add_parser("add")
    s.add_argument("ledger")
    s.add_argument("receipts", nargs="+")
    s = sub.add_parser("status")
    s.add_argument("ledger")
    args = p.parse_args()
    if args.cmd == "init":
        cmd_init(args)
    elif args.cmd == "add":
        sys.exit(cmd_add(args))
    else:
        report(load(args.ledger))


if __name__ == "__main__":
    main()
