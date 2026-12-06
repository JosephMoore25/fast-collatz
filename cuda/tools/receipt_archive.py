#!/usr/bin/env python3
"""Fold per-unit receipts into small, re-auditable archive entries.

  receipt_archive.py leaf RECEIPT [--log PROGRAM_STDERR] -o LEAF
  receipt_archive.py fold LEAF... --samples S -o ENTRY
  receipt_archive.py verify-sample ENTRY LEAF
  receipt_archive.py verify-window ENTRY LEAF...
  receipt_archive.py fold-entries ENTRY... -o GROUP
  receipt_archive.py budget [--windows-per-octave W] [--samples S] [--top 100]

A unit's LEAF is the deterministic part of its evidence: the claim, the build parameters,
the checker's verdict and counts, the canonical (order-independent) digest of the
structural stream, and the program's trajectory hash and GPU-check counts. Rerunning the
same unit with the same build gives the same leaf, byte for byte; fields that vary between
reruns (the stream digest, which depends on the order threads flush, byte and batch counts,
host and time) are left out.

An ENTRY replaces the leaves of a contiguous range of windows [S, S + 2^N), [S + 2^N, ...),
whose units' claims tile each window:
  - the Merkle root of the leaves, ordered by the 2-adic position of their claims;
  - totals (starts, prefixes, per-start counts) and the XOR of the units' hashes, which is
    the window's hash however it was split;
  - S leaves chosen by Fiat-Shamir from the root (so not by the producer), each with its
    Merkle path, so that a later auditor can rerun just those units and check them.
Everything else is discarded. Losing a leaf loses the ability to audit that unit later
without rerunning the whole window (verify-window); it does not change the claim, which
the checks established when the unit was accepted.

fold-entries does the same one level up (entries into a group, e.g. an octave), keeping
each entry's root and totals but not its samples.
"""
import argparse
import hashlib
import json
import math
import re
import sys

LEAF_FORMAT = "collatz-leaf-2" # 2: 64-bit program hash, canonical2, no "GPU steps"
ENTRY_FORMAT = "collatz-archive-entry-1"
GROUP_FORMAT = "collatz-archive-group-1"


def canon(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"))


def h(data):
    return hashlib.sha256(data).hexdigest()


def leaf_hash(leaf):
    return h(b"\x00" + canon(leaf).encode())


def node_hash(a, b):
    return h(b"\x01" + bytes.fromhex(a) + bytes.fromhex(b))


def rev_start(k, r):
    return int(format(r, "0%db" % k)[::-1], 2) << (64 - k) if k else 0


def position(leaf):
    return (int(leaf["start"], 0), min(rev_start(k, int(r, 0)) for k, r in leaf["claims"]))


def tiles(claims):
    ivs = sorted((rev_start(k, int(r, 0)), rev_start(k, int(r, 0)) + (1 << (64 - k))) for k, r in claims)
    at = 0
    for s, e in ivs:
        if s != at:
            return False
        at = e
    return at == 1 << 64


def load(path):
    with open(path) as f:
        return json.load(f)


def save(path, obj):
    with open(path, "w") as f:
        json.dump(obj, f, indent=1, sort_keys=True)


# ---------------------------------------------------------------------------------------
# Merkle tree: leaves in order; an odd node at a level is carried up unchanged.
def merkle_levels(hashes):
    levels = [list(hashes)]
    while len(levels[-1]) > 1:
        cur, nxt = levels[-1], []
        for i in range(0, len(cur) - 1, 2):
            nxt.append(node_hash(cur[i], cur[i + 1]))
        if len(cur) % 2:
            nxt.append(cur[-1])
        levels.append(nxt)
    return levels


def merkle_path(levels, index):
    path = []
    for level in levels[:-1]:
        sib = index ^ 1
        if sib < len(level):
            path.append(["L" if sib < index else "R", level[sib]])
        index //= 2
    return path


def path_root(leaf_h, path):
    x = leaf_h
    for side, sib in path:
        x = node_hash(sib, x) if side == "L" else node_hash(x, sib)
    return x


def fiat_shamir(root, count, samples):
    """samples distinct indices in [0, count), derived from the root only."""
    chosen, i = [], 0
    while len(chosen) < min(samples, count):
        v = int(h(("collatz-archive-sample %s %d" % (root, i)).encode()), 16) % count
        if v not in chosen:
            chosen.append(v)
        i += 1
    return sorted(chosen)


# ---------------------------------------------------------------------------------------
# Counts that any correct checker reproduces. ("GPU steps" is left out: it measures the
# checker's own work, which differs between checker versions and options.)
GPU_FIELDS = ["prefixes", "starts", "preimage", "lookahead", "listed", "saturated", "handed to the host"]


def parse_program_log(text):
    prog = {}
    m = re.search(r"Complete hash64 = ([0-9A-F]+)", text) or re.search(r"Complete hash = ([0-9A-F]+)", text)
    if m:
        prog["hash"] = m.group(1) # 64-bit where the program prints it (low 8 digits = the 32-bit hash)
    m = re.search(r"GPU certificate check: (.*)", text)
    if m:
        line = m.group(1)
        gpu = {}
        for name in GPU_FIELDS:
            mm = re.search(r"([0-9]+) " + re.escape(name), line) if name in ("GPU steps", "handed to the host", "prefixes") \
                else re.search(re.escape(name) + r" ([0-9]+)", line)
            if mm:
                gpu[name.replace(" ", "_")] = int(mm.group(1))
        mm = re.search(r"([0-9]+) starts", line)
        if mm:
            gpu["starts"] = int(mm.group(1))
        gpu["verdict"] = "ACCEPTED" if "ACCEPTED" in line else "REJECTED"
        prog["gpu_check"] = gpu
    m = re.search(r"Certificate: [0-9]+ words.*?([0-9]+) leaves.*?([0-9]+) prefixes \(([0-9]+) CPU\)", text)
    if m: # record counts (not the word count, which includes one header word per chunk)
        prog["class_records"], prog["prefixes"], prog["cpu_prefixes"] = (int(m.group(i)) for i in (1, 2, 3))
    return prog


def cmd_leaf(args):
    r = load(args.receipt)
    if r.get("format") != "collatz-receipt-1" or "canonical" not in r:
        sys.exit("not a receipt with a canonical digest (rebuild cert_check)")
    leaf = {"format": LEAF_FORMAT, "start": r["start"], "spec": r["spec"],
            "claims": sorted([[k, hex(int(x, 0))] for k, x in r["claims"]], key=lambda c: rev_start(c[0], int(c[1], 0))),
            "accepted": r["accepted"], "sample": r["sample"], "failures": r["failures"],
            "starts": r["starts"], "gpu_checked_prefixes": r.get("gpu_checked_prefixes", 0),
            "canonical": r["canonical"]}
    if "canonical2" in r:
        leaf["canonical2"] = r["canonical2"] # the sorted (collision-resistant) digest
    if args.log:
        with open(args.log, errors="replace") as f:
            leaf["program"] = parse_program_log(f.read())
    save(args.output, leaf)
    print("leaf %s %s" % (leaf_hash(leaf), args.output))


def check_leaves(leaves):
    specs = {canon(l["spec"]) for l in leaves}
    if len(specs) != 1:
        return "leaves of different builds or window sizes"
    for l in leaves:
        if l.get("format") not in (LEAF_FORMAT, "collatz-leaf-1"):
            return "not a leaf"
        if not l["accepted"] or l["sample"] < 1 or l["failures"]:
            return "a leaf whose check did not accept the whole unit"
        g = l.get("program", {}).get("gpu_check")
        if l["gpu_checked_prefixes"] and (not g or g.get("verdict") != "ACCEPTED"):
            return "a leaf with GPU-checked prefixes but no accepted GPU check"
    N = leaves[0]["spec"]["N"]
    windows = {}
    for l in leaves:
        windows.setdefault(int(l["start"], 0), []).extend(l["claims"])
    starts = sorted(windows)
    if any(b - a != 1 << N for a, b in zip(starts, starts[1:])):
        return "the windows are not contiguous"
    for s0, claims in windows.items():
        if not tiles(claims):
            return "the claims of window %s do not tile it exactly" % hex(s0)
    return None


def range_of(leaves):
    N = leaves[0]["spec"]["N"]
    starts = [int(l["start"], 0) for l in leaves]
    return [hex(min(starts)), hex(max(starts) + (1 << N))]


def totals_of(leaves):
    t = {"units": len(leaves), "starts": 0, "gpu_checked_prefixes": 0, "hash_xor": 0}
    gsum = {}
    for l in leaves:
        t["starts"] += int(l["starts"], 0)
        t["gpu_checked_prefixes"] += l["gpu_checked_prefixes"]
        p = l.get("program", {})
        if "hash" in p:
            t["hash_xor"] ^= int(p["hash"], 16)
        for k, v in p.get("gpu_check", {}).items():
            if isinstance(v, int):
                gsum[k] = gsum.get(k, 0) + v
    t["starts"] = hex(t["starts"])
    t["hash_xor"] = "%016X" % t["hash_xor"]
    t["gpu_check"] = gsum
    return t


def cmd_fold(args):
    leaves = [load(p) for p in args.leaves]
    why = check_leaves(leaves)
    if why:
        sys.exit("REFUSED: " + why)
    leaves.sort(key=position)
    hashes = [leaf_hash(l) for l in leaves]
    levels = merkle_levels(hashes)
    root = levels[-1][0]
    picks = fiat_shamir(root, len(leaves), args.samples)
    entry = {"format": ENTRY_FORMAT, "start": leaves[0]["start"], "range": range_of(leaves), "spec": leaves[0]["spec"],
             "root": root, "totals": totals_of(leaves),
             "samples": [{"index": i, "leaf": leaves[i], "path": merkle_path(levels, i)} for i in picks]}
    save(args.output, entry)
    print("entry %s: [%s, %s), %d units, root %s, %d samples, hash %s" % (
        args.output, entry["range"][0], entry["range"][1], len(leaves), root, len(picks), entry["totals"]["hash_xor"]))


def cmd_verify_sample(args):
    e, leaf = load(args.entry), load(args.leaf)
    lh = leaf_hash(leaf)
    for s in e["samples"]:
        if s["leaf"]["start"] == leaf["start"] and s["leaf"]["claims"] == leaf["claims"]:
            same = leaf_hash(s["leaf"]) == lh
            in_root = path_root(lh, s["path"]) == e["root"]
            idx_ok = s["index"] in fiat_shamir(e["root"], e["totals"]["units"], len(e["samples"]))
            ok = same and in_root and idx_ok
            print("%s: rerun leaf %s the stored one; path %s the root; index %s chosen by the root" % (
                "MATCH" if ok else "MISMATCH", "equals" if same else "DIFFERS FROM",
                "reaches" if in_root else "does not reach", "was" if idx_ok else "was NOT"))
            if not same:
                for k in sorted(set(leaf) | set(s["leaf"])):
                    if canon(leaf.get(k)) != canon(s["leaf"].get(k)):
                        print("  field %s: stored %s, rerun %s" % (k, canon(s["leaf"].get(k))[:120], canon(leaf.get(k))[:120]))
            return 0 if ok else 1
    print("NOT RETAINED: this unit was not sampled; auditing it needs every leaf of the window (verify-window)")
    return 2


def cmd_verify_window(args):
    e = load(args.entry)
    leaves = [load(p) for p in args.leaves]
    why = check_leaves(leaves)
    if why:
        print("REJECTED: " + why)
        return 1
    leaves.sort(key=position)
    root = merkle_levels([leaf_hash(l) for l in leaves])[-1][0]
    ok = root == e["root"] and canon(totals_of(leaves)) == canon(e["totals"])
    print("%s: recomputed root %s, stored %s" % ("MATCH" if ok else "MISMATCH", root, e["root"]))
    return 0 if ok else 1


def entry_hash(e):
    return h(b"\x02" + canon({k: e[k] for k in ("range", "spec", "root", "totals")}).encode())


def cmd_fold_entries(args):
    entries = [load(p) for p in args.entries]
    entries.sort(key=lambda e: int(e["start"], 0))
    levels = merkle_levels([entry_hash(e) for e in entries])
    t = {"entries": len(entries), "units": 0, "starts": 0, "hash_xor": 0}
    for e in entries:
        t["units"] += e["totals"]["units"]
        t["starts"] += int(e["totals"]["starts"], 0)
        t["hash_xor"] ^= int(e["totals"]["hash_xor"], 16)
    t["starts"] = hex(t["starts"])
    t["hash_xor"] = "%016X" % t["hash_xor"]
    group = {"format": GROUP_FORMAT, "root": levels[-1][0], "totals": t,
             "range": [entries[0]["range"][0], entries[-1]["range"][1]],
             "entries": [{k: e[k] for k in ("range", "root", "totals")} for e in entries] if args.keep_index else []}
    save(args.output, group)
    print("group %s: %d entries, root %s" % (args.output, len(entries), group["root"]))


# ---------------------------------------------------------------------------------------
def cmd_budget(args):
    """Archive size per octave [2^(N-1), 2^N) and in total, from the exact tree counts."""
    sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
    from tree_counts import tree  # tools/tree_counts.py
    rate, unit_min = args.rate, args.unit_minutes
    tot_units = tot_receipts = tot_archive = 0
    print("%-17s %10s %12s %10s %10s %12s" % ("octave", "units", "receipts", "entries", "units/ent", "archive"))
    for n in range(args.bottom, args.top + 1):
        p = tree(n - 1)[0]
        units = p / (rate * 60 * unit_min)
        entries = min(args.windows_per_octave, max(1, int(units)))
        per_entry = units / entries
        depth = max(1, math.ceil(math.log2(max(2, per_entry))))
        size = entries * (args.entry_bytes + args.samples * (args.leaf_bytes + depth * args.path_bytes))
        tot_units += units
        tot_receipts += units * args.leaf_bytes
        tot_archive += size
        if n % args.every == 0 or n == args.top:
            print("[2^%d, 2^%d)%s %10.3g %12s %10d %10.3g %12s" % (n - 1, n, " " * (6 - len(str(n)) - len(str(n - 1))),
                  units, fmt(units * args.leaf_bytes), entries, per_entry, fmt(size)))
    print("total to 2^%d: %.3g units; every leaf kept: %s; archive: %s (%d entries per octave, %d samples each)" % (
        args.top, tot_units, fmt(tot_receipts), fmt(tot_archive), args.windows_per_octave, args.samples))


def fmt(b):
    for u, s in ((1e18, "EB"), (1e15, "PB"), (1e12, "TB"), (1e9, "GB"), (1e6, "MB"), (1e3, "kB")):
        if b >= u:
            return "%.3g %s" % (b / u, s)
    return "%.0f B" % b


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("leaf"); s.add_argument("receipt"); s.add_argument("--log"); s.add_argument("-o", "--output", required=True)
    s = sub.add_parser("fold"); s.add_argument("leaves", nargs="+"); s.add_argument("--samples", type=int, default=8)
    s.add_argument("-o", "--output", required=True)
    s = sub.add_parser("verify-sample"); s.add_argument("entry"); s.add_argument("leaf")
    s = sub.add_parser("verify-window"); s.add_argument("entry"); s.add_argument("leaves", nargs="+")
    s = sub.add_parser("fold-entries"); s.add_argument("entries", nargs="+"); s.add_argument("--keep-index", action="store_true")
    s.add_argument("-o", "--output", required=True)
    s = sub.add_parser("budget")
    s.add_argument("--windows-per-octave", type=int, default=4096)
    s.add_argument("--samples", type=int, default=8)
    s.add_argument("--bottom", type=int, default=72)
    s.add_argument("--top", type=int, default=100)
    s.add_argument("--every", type=int, default=4)
    s.add_argument("--rate", type=float, default=6e8)
    s.add_argument("--unit-minutes", type=float, default=1)
    s.add_argument("--entry-bytes", type=int, default=1200)
    s.add_argument("--leaf-bytes", type=int, default=1100)
    s.add_argument("--path-bytes", type=int, default=75)
    args = p.parse_args()
    fn = {"leaf": cmd_leaf, "fold": cmd_fold, "verify-sample": cmd_verify_sample, "verify-window": cmd_verify_window,
          "fold-entries": cmd_fold_entries, "budget": cmd_budget}[args.cmd]
    sys.exit(fn(args) or 0)


if __name__ == "__main__":
    main()
