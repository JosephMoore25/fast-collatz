#!/usr/bin/env python3
"""Run an open-ended fast-collatz verification over many GPUs and nodes, with checkpoints.

The run verifies upward from a start S (run.start) with no end, in windows of 2^N
numbers (N = run.bits): [S, S + 2^N), then [S + 2^N, S + 2 2^N), and so on. A window is
verified when its last unit is in; then RUN_DIR/verified.txt gets a line saying "every
n < X verified", where X is the end of the longest run of complete windows from S. X
only moves up. Stop at any time (Ctrl-C, Slurm, a crash, kill -9) and rerun the same
command to continue: at most the units a GPU holds (1 running + prefetch queued) are lost.

One coordinator hands out work units; one worker per GPU runs the binary in stream mode
(COLLATZ_STREAM=1, see stream_mode.hpp) with COLLATZ_START set to its window's start and
pulls units as it needs them, so every GPU works on its own and faster GPUs simply take
more units. Workers can join or leave at any time; the coordinator's per-window journals
are the checkpoint. Standard library only (3.8+).

Everything that changes between systems and runs lives in one config file per system
(configs/b200.ini, configs/local.ini): the run directory, N, unit size, build flags,
GPUs and host cores. --set SECTION.KEY=VALUE overrides a key for one command.

  hero_run.py sweep    --config C        # time build variants, recommend settings and rate
  hero_run.py check    --config C        # validate the configured build (needed by run)
  hero_run.py run      --config C        # on every node: plan, build, serve or join, work
  hero_run.py status   --config C        # from anywhere
  hero_run.py ctl      --config C drain|resume|shutdown|status
  hero_run.py finalize --config C --window W [--hex cutoffs.hex]   # one window's cutoff starts

The steps of `run` are also commands of their own, for other setups:

  hero_run.py build    [RUN_DIR]                              # prints the binary's path
  hero_run.py plan     RUN_DIR --bits 70 --start 2^73 [--unit-minutes 1 | --units U]
  hero_run.py serve    RUN_DIR [--port 0]                     # once, anywhere reachable
  hero_run.py work     RUN_DIR [--binary ./c72] [--gpus all]  # once per node

RUN_DIR must be on a filesystem the coordinator can write (journal, cutoffs) and, if
workers find the coordinator through RUN_DIR/coordinator.json, that they can read.
Otherwise give workers --server HOST:PORT --token TOKEN.

Progress is measured in prefixes: the depth-(N-10) nodes of the tree that each go to the
GPU (or, rarely, the CPU) with their 1024 suffixes. The plan splits one window into units
and every window uses the same units: unit u of window w travels as id w U + u. The plan
counts each unit's prefixes exactly, and the binary reports how many it ran, which the
coordinator checks. The speed shown as 2^x/s is the rate at which numbers are being
covered: prefix rate / prefixes per window * 2^N.
"""

import argparse
import asyncio
import collections
import hashlib
import heapq
import json
import math
import os
import queue
import re
import secrets
import signal
import socket
import subprocess
import sys
import threading
import time

PROTOCOL = 1
WHOLE_RANGE = (3, 2, 2, 9, 1, 0)  # base k odd value doubleeven evens: the whole range


# ---------------------------------------------------------------------------------------
# Small helpers

def log(*parts):
    print(time.strftime("%Y-%m-%d %H:%M:%S"), *parts, flush=True)


def write_atomic(path, text):
    tmp = "%s.tmp.%d" % (path, os.getpid())
    with open(tmp, "w") as f:
        f.write(text)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


def fmt_duration(seconds):
    if seconds is None or not math.isfinite(seconds):
        return "--"
    seconds = int(round(seconds))
    d, rest = divmod(seconds, 86400)
    h, rest = divmod(rest, 3600)
    m, s = divmod(rest, 60)
    if d:
        return "%dd%02dh%02dm" % (d, h, m)
    if h:
        return "%dh%02dm" % (h, m)
    return "%dm%02ds" % (m, s)


def pow2(x):
    """x > 0 as 2^e with two decimals."""
    return "2^%.2f" % math.log2(x) if x > 0 else "0"


# The window start S, as COLLATZ_START reads it (collatz_cudav7.cu, read_start()).
START_MAX_BITS = 86      # S + 2^N <= 2^86: the cutoff guard's proof covers step-3 values up to 2^(86+36)
START_HIGH_LIMIT = (1 << 28) - 1024   # S >> (N - 10) is kept in 32 bits, and 9 (suffix + it) must fit
WIDE_START_MAX_BITS = 118  # build.wide: S + 2^N <= 2^118, START_HIGH in 128 bits (collatz_cudav7.cu, read_start)


def wide_bits(text):
    """build.wide -> 0 (normal build), 160 or 192 (ARU_WIDE=1 with ARU_WIDE_BITS)."""
    t = str(text or "0").strip().lower()
    if t in ("0", "no", "false", "off", ""):
        return 0
    if t in ("1", "yes", "true", "on", "192"):
        return 192
    if t == "160":
        return 160
    raise ValueError("build.wide must be 0, 1 (= 192), 160 or 192, not %r" % text)


def parse_start(text):
    """Decimal, 0x hex, 2^k or a*2^k, joined by + (e.g. 2^73, 5*2^70+2^73)."""
    text = str(text or "0").replace(" ", "").replace("_", "")
    total = 0
    for term in text.split("+"):
        m = re.fullmatch(r"(?:(0[xX][0-9a-fA-F]+|[0-9]+)\*?)?(?:2\^([0-9]+))?", term)
        if not term or not m or (m.group(1) is None and m.group(2) is None):
            raise ValueError("bad start %r: give decimal, 0x hex, 2^k or a*2^k, joined by +" % text)
        a = int(m.group(1), 0) if m.group(1) else 1
        total += a << int(m.group(2)) if m.group(2) else a
    return total


def check_start(start, bits, wide=0):
    """None if a binary for 2^bits (wide: an ARU_WIDE build) can verify [start, start + 2^bits),
    else why not. The same tests as read_start() in collatz_cudav7.cu."""
    if start % (1 << (bits - 10)):
        return "the start must be a multiple of 2^%d (= 2^(N - 10))" % (bits - 10)
    if wide:
        if start >> bits >= (1 << (WIDE_START_MAX_BITS - bits)) - 1:
            return "the window must end at or below 2^%d (wide build)" % WIDE_START_MAX_BITS
        return None
    if start + (1 << bits) >= 1 << START_MAX_BITS or start >> (bits - 10) >= START_HIGH_LIMIT:
        return "the window must end below 2^%d and 2^(N + 18) (build.wide = 1 reaches 2^%d)" % (
            START_MAX_BITS, WIDE_START_MAX_BITS)
    return None


def cutoff_record_bytes(rules):
    """Bytes per cutoff start in a binary's D blocks: 16 for wide builds (-WIDE in its rules)."""
    return 16 if "-WIDE" in (rules or "") else 12


def split_rules(rules):
    """A binary's rules -> (rules without the start, its start): stream_rules() appends -S<hex> when S != 0."""
    rules, _, start = (rules or "").partition("-S")
    return rules, int(start, 16) if start else 0


def hex_log2(x):
    return "0x%X (2^%.4f)" % (x, math.log2(x)) if x > 0 else "0"


def window_dir(run_dir, w):
    return os.path.join(run_dir, "win%06d" % w)


VERIFIED_LINE = re.compile(r"\bwindow (\d+) (OK|FAILED)\b.*\bverified$")


def read_verified(run_dir):
    """{window: True (verified) or False (finished with conflicting results)} from verified.txt.
    A torn last line does not match, so that window is simply finished again."""
    closed = {}
    path = os.path.join(run_dir, "verified.txt")
    if os.path.exists(path):
        with open(path) as f:
            for line in f:
                m = VERIFIED_LINE.search(line.strip())
                if m:
                    closed[int(m.group(1))] = m.group(2) == "OK"
    return closed


def verified_bound(plan, closed):
    """(k, X): windows 0..k-1 are verified, so every n < X = S + k 2^N is."""
    k = 0
    while closed.get(k):
        k += 1
    return k, int(plan.get("start", "0")) + (k << plan["bits"])


def load_plan(run_dir):
    if not os.path.exists(os.path.join(run_dir, "plan.json")):
        sys.exit("%s holds no plan yet: run `hero_run.py plan` or `hero_run.py run` first" % run_dir)
    with open(os.path.join(run_dir, "plan.json")) as f:
        plan = json.load(f)
    ids, cases, prefixes = [], [], []
    with open(os.path.join(run_dir, "units.txt")) as f:
        for line in f:  # id prefixes case [case ...], each case six fields
            fields = line.split()
            ids.append(int(fields[0]))
            prefixes.append(int(fields[1]))
            cases.append(" ".join(fields[2:]))
    assert ids == list(range(len(ids))), "units.txt ids must be 0..U-1 in order"
    return plan, cases, prefixes


def read_journal(run_dir):
    """Results from journal.jsonl: {unit: entry}, conflicts, duplicates."""
    done, conflicts, duplicates = {}, [], 0
    path = os.path.join(run_dir, "journal.jsonl")
    if not os.path.exists(path):
        return done, conflicts, duplicates
    with open(path) as f:
        lines = f.readlines()
    for i, line in enumerate(lines):
        try:
            entry = json.loads(line)
        except ValueError:
            if i == len(lines) - 1:
                break  # torn last line after a crash: that unit simply runs again
            raise
        if "conflict" in entry:
            conflicts.append(entry)
            continue
        u = entry["u"]
        if u in done:
            duplicates += 1
        else:
            done[u] = entry
    return done, conflicts, duplicates


# ---------------------------------------------------------------------------------------
# Planning: the same tree and sieves as search1 in collatz_cudav7.cu

class Tree:
    def __init__(self, bits):
        self.bits = bits
        self.depth = bits - 10                      # MAXBITSINITIAL
        self.offset = self.depth * 306 // 485 + 1   # THREEPOWEROFFSET
        self.memo = {}

    @staticmethod
    def sieved(k, odd, evens):
        if 485 * odd <= 306 * k:
            return True                             # induction / descent
        return evens >= 2 and evens % 2 == 0 and 306 * (k - 1) >= 485 * (odd - 1)  # mod 3

    def children(self, node):
        base, k, odd, value, de, evens = node
        inplay = 1 if 306 * (k + 1) >= 485 * odd else 0
        a, b = value, value + 3 ** odd
        out = []
        if value % 2 == 0:
            out.append((base, k + 1, odd + 1, a + a // 2, (de | inplay) & ~2, 0))
            if de < 2:
                out.append((base | (1 << k), k + 1, odd, b // 2 + 1, de << 1, evens + 1))
        else:
            if de < 2:
                out.append((base, k + 1, odd, a // 2 + 1, de << 1, evens + 1))
            out.append((base | (1 << k), k + 1, odd + 1, b + b // 2, (de | inplay) & ~2, 0))
        return out

    def leaves(self, k, odd, de, evens):
        """(GPU prefixes, CPU prefixes) below a node; depends only on these four fields."""
        key = (k, odd, de, evens)
        hit = self.memo.get(key)
        if hit is not None:
            return hit
        if self.sieved(k, odd, evens):
            result = (0, 0)
        elif k == self.depth:
            result = (1, 0) if odd - self.offset < 16 else (0, 1)
        else:
            inplay = 1 if 306 * (k + 1) >= 485 * odd else 0
            g1, c1 = self.leaves(k + 1, odd + 1, (de | inplay) & ~2, 0)
            g2, c2 = self.leaves(k + 1, odd, de << 1, evens + 1) if de < 2 else (0, 0)
            result = (g1 + g2, c1 + c2)
        self.memo[key] = result
        return result

    def node_leaves(self, node):
        return self.leaves(node[1], node[2], node[4], node[5])


def cmd_plan(args):
    if not args.run_dir or not args.bits:
        sys.exit("plan needs RUN_DIR and --bits (or run.dir and run.bits in the config)")
    try:
        start = parse_start(args.start)
    except ValueError as e:
        sys.exit("run.start: %s" % e)
    try:
        wide = wide_bits(args.cfg.get("build", "wide"))
    except ValueError as e:
        sys.exit(str(e))
    why = check_start(start, args.bits, wide)
    if why:
        sys.exit("run.start = %s: %s" % (hex_log2(start), why))
    sys.setrecursionlimit(10000)
    tree = Tree(args.bits)
    if args.cases:
        roots = []
        with open(args.cases) as f:
            for line in f:
                if line.strip():
                    roots.append(tuple(int(x) for x in line.split()[:6]))
        domain = sum(1 << (args.bits - r[1]) for r in roots)
        source = os.path.abspath(args.cases)
    else:
        roots, domain, source = [WHOLE_RANGE], 1 << args.bits, "whole range"
    for r in roots:
        if not 2 <= r[1] <= tree.depth:
            sys.exit("case depth %d outside 2..%d" % (r[1], tree.depth))

    def work(node):
        g, c = tree.node_leaves(node)
        return g + args.cpu_weight * c

    total_gpu = total_cpu = 0
    for r in roots:
        g, c = tree.node_leaves(r)
        total_gpu += g
        total_cpu += c
    total_work = sum(work(r) for r in roots)
    if args.target_prefixes:
        target = args.target_prefixes
    elif args.units:
        target = max(1, total_work // args.units)
    elif args.unit_minutes:
        target = max(1, int(args.rate * 60 * args.unit_minutes))
    else:
        target = max(1, total_work // 60000)

    # Split every node heavier than the target into its children (sieved ones dropped:
    # they contribute nothing to the hash), depth first.
    pieces, stack = [], list(reversed(roots))
    while stack:
        node = stack.pop()
        g, c = tree.node_leaves(node)
        if g + c == 0:
            continue
        if work(node) <= target or node[1] >= tree.depth:
            pieces.append((node, g + c, work(node)))
        else:
            stack.extend(reversed(tree.children(node)))
    # Pack neighbouring small pieces into one unit, up to the target and max_cases.
    units, bin_ = [], None
    for node, p, w in pieces:
        if bin_ and bin_[2] + w <= target and len(bin_[0]) < args.max_cases:
            bin_[0].append(node)
            bin_[1] += p
            bin_[2] += w
        else:
            if bin_:
                units.append(tuple(bin_))
            bin_ = [[node], p, w]
    if bin_:
        units.append(tuple(bin_))
    # Largest first (by estimated work), so the run ends on small units.
    order = sorted(range(len(units)), key=lambda i: (-units[i][2], i))
    units = [units[i] for i in order]

    os.makedirs(args.run_dir, exist_ok=True)
    units_path = os.path.join(args.run_dir, "units.txt")
    if os.path.exists(units_path) and not args.force:
        sys.exit("%s exists; a plan is never replaced under a running checkpoint (use --force "
                 "only for a fresh RUN_DIR)" % units_path)
    lines = ["%d %d %s\n" % (i, p, "  ".join(" ".join(str(x) for x in node) for node in nodes))
             for i, (nodes, p, _) in enumerate(units)]
    text = "".join(lines)
    write_atomic(units_path, text)
    sizes = sorted(p for _, p, _ in units)
    plan = {
        "protocol": PROTOCOL, "bits": args.bits, "start": str(start), "source": source, "roots": len(roots),
        "units": len(units), "total_prefixes": total_gpu + total_cpu,
        "gpu_prefixes": total_gpu, "cpu_prefixes": total_cpu,
        "target_work": target, "cpu_weight": args.cpu_weight,
        "domain": str(domain), "domain_log2": math.log2(domain),
        "units_sha256": hashlib.sha256(text.encode()).hexdigest(),
        "created": time.strftime("%Y-%m-%d %H:%M:%S"),
        "wide": wide,  # build.wide: windows may reach 2^118, cutoff records are 16 bytes
    }
    write_atomic(os.path.join(args.run_dir, "plan.json"), json.dumps(plan, indent=2) + "\n")
    if args.cfg.path or args.cfg.sets:
        args.cfg.save(os.path.join(args.run_dir, "hero.ini"), args.run_dir)
    rate = args.rate
    print("Plan for windows of 2^%d from %s (%s): %d units per window, %.4g prefixes (%d on the CPU)."
          % (args.bits, hex_log2(start), source, len(units), plan["total_prefixes"], total_cpu))
    print("Unit prefixes: min %.3g, median %.3g, max %.3g; case depths %d-%d; %d cases in all."
          % (sizes[0], sizes[len(sizes) // 2], sizes[-1], min(n[1] for u in units for n in u[0]),
             max(n[1] for u in units for n in u[0]), len(pieces)))
    print("At %.3g prefixes/s per GPU: median unit %s, largest %s, one window %s on one GPU."
          % (rate, fmt_duration(sizes[len(sizes) // 2] / rate), fmt_duration(sizes[-1] / rate),
             fmt_duration(plan["total_prefixes"] / rate)))


# ---------------------------------------------------------------------------------------
# Coordinator

class Worker:
    def __init__(self, wid, info):
        self.id = wid
        self.info = info
        self.inflight = {}        # unit -> time leased
        self.progress_key = None  # (binary generation, last cumulative prefixes)
        self.done = 0
        self.session = 0          # bumped when the same worker id reconnects


class Window:
    """A window in progress, [start, start + 2^N): its journal and cutoffs file in RUN_DIR/winNNNNNN."""

    def __init__(self, run_dir, w, start, prefixes):
        self.w, self.start = w, start
        self.dir = window_dir(run_dir, w)
        os.makedirs(self.dir, exist_ok=True)
        self.done, conflicts, self.duplicates = read_journal(self.dir)
        self.conflicts = len(conflicts)
        self.done_prefixes = sum(prefixes[u] for u in self.done)
        self.journal = open(os.path.join(self.dir, "journal.jsonl"), "a")
        self.blob = open(os.path.join(self.dir, "cutoffs.bin"), "ab")

    def close(self):
        self.journal.close()
        self.blob.close()


class Coordinator:
    def __init__(self, args):
        self.args = args
        self.run_dir = args.run_dir
        self.plan, self.cases, self.prefixes = load_plan(self.run_dir)
        with open(os.path.join(self.run_dir, "units.txt"), "rb") as f:
            if hashlib.sha256(f.read()).hexdigest() != self.plan["units_sha256"]:
                sys.exit("units.txt does not match plan.json")
        self.U = len(self.cases)
        self.bits = self.plan["bits"]
        self.wide = self.plan.get("wide", 0)
        self.S = int(self.plan.get("start", "0"))
        self.total = self.plan["total_prefixes"]   # per window
        self.events = open(os.path.join(self.run_dir, "events.log"), "a")
        self.verified = open(os.path.join(self.run_dir, "verified.txt"), "a")
        self.closed = read_verified(self.run_dir)  # finished windows: True verified, False conflicts
        self.windows = {}                          # windows in progress
        self.pending, self.queued = [], set()      # heap of unit ids g = w U + u: lowest window first
        self.leases = collections.defaultdict(dict)  # g -> {worker id: time}
        self.workers = {}
        self.draining = False
        self.duplicates = 0
        self.conflicts = 0
        self.at_limit = False
        self.rules_path = os.path.join(self.run_dir, "rules.txt")
        self.rules = open(self.rules_path).read().strip() if os.path.exists(self.rules_path) else None
        self.counter = 0          # every prefix any worker reported, for the speed
        self.samples = collections.deque()
        self.token = None
        self.stop = None
        # A restart reads only the windows not yet finished.
        known = sorted(int(n[3:]) for n in os.listdir(self.run_dir) if re.fullmatch(r"win\d+", n))
        self.next_window = max(known + list(self.closed) + [-1]) + 1
        for w in known:
            if w not in self.closed:
                self.open_window(w)
        for W in list(self.windows.values()):
            if len(W.done) == self.U:
                self.finish_window(W)  # stopped between its last unit and its verified.txt line

    # -- windows --------------------------------------------------------------------------
    def window_start(self, w):
        return self.S + (w << self.bits)

    def open_window(self, w):
        W = self.windows[w] = Window(self.run_dir, w, self.window_start(w), self.prefixes)
        self.duplicates += W.duplicates
        self.conflicts += W.conflicts
        for u in range(self.U):
            if u not in W.done:
                heapq.heappush(self.pending, w * self.U + u)
                self.queued.add(w * self.U + u)
        self.next_window = max(self.next_window, w + 1)
        return W

    def finish_window(self, W):
        """The window's last unit is in: one line in verified.txt, and the window is closed."""
        h = p = c = 0
        for e in W.done.values():
            h ^= int(e["h"], 16)
            p += e["p"]
            c += e["c"]
        ok = W.conflicts == 0 and p == self.total
        self.closed[W.w] = ok
        k, X = verified_bound(self.plan, self.closed)
        end = W.start + (1 << self.bits)
        line = ("%s  window %d %s  [0x%X, 0x%X)  hash %X  cutoffs %d  units %d%s  every n < 0x%X (2^%.4f) verified\n"
                % (time.strftime("%Y-%m-%d %H:%M:%S"), W.w, "OK" if ok else "FAILED", W.start, end, h, c, self.U,
                   "" if ok else "  CONFLICTS %d (see %s)" % (W.conflicts, W.dir), X, math.log2(X) if X else 0))
        self.verified.write(line)
        self.verified.flush()
        os.fsync(self.verified.fileno())
        W.close()
        del self.windows[W.w]
        self.event("WINDOW %d %s: [0x%X, 0x%X) hash %X, %d cutoff starts. Every n < %s verified."
                   % (W.w, "verified" if ok else "FAILED (conflicting results; not counted)", W.start, end, h, c,
                      hex_log2(X)))

    # -- bookkeeping --------------------------------------------------------------------
    def event(self, text):
        line = "%s %s" % (time.strftime("%Y-%m-%d %H:%M:%S"), text)
        print(line, flush=True)
        self.events.write(line + "\n")
        self.events.flush()

    def is_done(self, g):
        W = self.windows.get(g // self.U)
        return W is None or g % self.U in W.done

    def requeue(self, g):
        if not self.is_done(g) and g not in self.queued and not self.leases.get(g):
            heapq.heappush(self.pending, g)
            self.queued.add(g)

    def drop_lease(self, worker, g):
        worker.inflight.pop(g, None)
        self.leases.get(g, {}).pop(worker.id, None)
        if not self.leases.get(g):
            self.leases.pop(g, None)

    def release(self, worker):
        for g in list(worker.inflight):
            self.drop_lease(worker, g)
            self.requeue(g)
        worker.inflight.clear()

    def lease(self, worker, g):
        worker.inflight[g] = time.time()
        self.leases[g][worker.id] = time.time()

    def active_workers(self):
        return [w for w in self.workers.values() if w.session > 0]

    def take(self, worker, n):
        """Up to n units, all of one window: the lowest window with units left to hand out.
        A new window opens only when no window has any left."""
        if self.draining:
            return {"units": [], "drain": True}
        if not self.pending:
            why = check_start(self.window_start(self.next_window), self.bits, self.wide)
            if why:
                if not self.at_limit:
                    self.at_limit = True
                    self.event("no window %d: %s" % (self.next_window, why))
                return {"units": [], "finished": True} if not self.leases else {"units": [], "retry": 30}
            W = self.open_window(self.next_window)
            self.event("window %d opened: [0x%X, 0x%X)" % (W.w, W.start, W.start + (1 << self.bits)))
        out, w_out = [], None
        while self.pending and len(out) < n:
            g = self.pending[0]
            if self.is_done(g) or self.leases.get(g) or g not in self.queued:
                heapq.heappop(self.pending)   # stale entry
                self.queued.discard(g)
                continue
            if w_out is not None and g // self.U != w_out:
                break
            heapq.heappop(self.pending)
            self.queued.discard(g)
            self.lease(worker, g)
            out.append([g, self.cases[g % self.U]])
            w_out = g // self.U
        if not out:
            return {"units": [], "retry": 2}
        return {"units": out, "start": str(self.window_start(w_out))}

    def reject(self, worker, g, why):
        self.event("REJECTED unit %d from %s: %s" % (g, worker.id, why))
        self.drop_lease(worker, g)
        self.requeue(g)
        return {"ok": False, "error": why}

    def record(self, worker, msg, payload):
        g = msg["unit"]
        w, u = divmod(g, self.U)
        W = self.windows.get(w)
        if W is None:
            if w in self.closed:   # a late copy of a unit of a finished window: dropped
                self.drop_lease(worker, g)
                return {"ok": True}
            return {"ok": False, "error": "unknown unit %d" % g}
        if msg["prefixes"] != self.prefixes[u]:
            return self.reject(worker, g, "%d prefixes, the plan has %d (wrong binary or N?)"
                               % (msg["prefixes"], self.prefixes[u]))
        if int(msg.get("start", -1)) != W.start:
            return self.reject(worker, g, "its binary verified from %s, window %d starts at 0x%X"
                               % (msg.get("start"), w, W.start))
        digest = hashlib.sha256(payload).hexdigest()[:16]
        for holder in list(self.leases.get(g, {})):
            other = self.workers.get(holder)
            if other is not None:
                other.inflight.pop(g, None)
        self.leases.pop(g, None)
        worker.inflight.pop(g, None)
        prior = W.done.get(u)
        if prior is not None:
            if prior["h"] == msg["hash"] and prior["c"] == msg["cutoffs"] and prior.get("d") == digest:
                self.duplicates += 1
            else:
                self.conflicts += 1
                W.conflicts += 1
                entry = {"conflict": u, "first": prior, "second": {"h": msg["hash"], "c": msg["cutoffs"],
                         "d": digest, "w": worker.id}, "t": time.time()}
                W.journal.write(json.dumps(entry) + "\n")
                W.journal.flush()
                os.fsync(W.journal.fileno())
                self.event("CONFLICT on unit %d of window %d: %s/%d from %s, %s/%d from %s"
                           % (u, w, prior["h"], prior["c"], prior["w"], msg["hash"], msg["cutoffs"], worker.id))
            return {"ok": True}
        # Cutoffs first, then the journal line that points at them: a crash in between
        # leaves only unreferenced bytes, and the unit runs again.
        offset = W.blob.tell()
        if payload:
            W.blob.write(payload)
            W.blob.flush()
            os.fsync(W.blob.fileno())
        entry = {"u": u, "h": msg["hash"], "p": msg["prefixes"], "c": msg["cutoffs"], "o": offset,
                 "n": len(payload), "d": digest, "s": msg.get("seconds"), "w": worker.id, "t": round(time.time(), 1)}
        W.journal.write(json.dumps(entry, separators=(",", ":")) + "\n")
        W.journal.flush()
        os.fsync(W.journal.fileno())
        W.done[u] = entry
        W.done_prefixes += msg["prefixes"]
        worker.done += 1
        if len(W.done) == self.U:
            self.finish_window(W)
        return {"ok": True}

    def progress(self, worker, msg):
        key = (msg.get("gen"), msg["prefixes"])
        old = worker.progress_key
        if old is not None and old[0] == key[0] and key[1] >= old[1]:
            self.counter += key[1] - old[1]
        elif old is not None:
            self.counter += key[1]  # a restarted binary counts from zero again
        worker.progress_key = key

    def status(self):
        now = time.time()
        self.samples.append((now, self.counter))
        while len(self.samples) > 2 and now - self.samples[1][0] >= self.args.window:
            self.samples.popleft()
        rate = 0.0
        if len(self.samples) >= 2 and now - self.samples[0][0] > 0:
            rate = (self.counter - self.samples[0][1]) / (now - self.samples[0][0])
        numbers_rate = rate / self.total * 2 ** self.bits if self.total else 0
        k, X = verified_bound(self.plan, self.closed)
        low = self.windows.get(min(self.windows)) if self.windows else None   # the next window to complete
        live = [g for g in self.pending if g in self.queued]
        nxt = min(live) // self.U if live else self.next_window
        return {
            "time": now, "rate_prefixes": rate, "rate_log2": math.log2(numbers_rate) if numbers_rate > 0 else None,
            "bits": self.bits, "start": str(self.S), "verified": str(X), "windows_verified": k,
            "windows_failed": sum(1 for ok in self.closed.values() if not ok),
            "window": low.w if low else None, "window_units_done": len(low.done) if low else 0,
            "window_fraction": low.done_prefixes / self.total if low else 0.0,
            "units": self.U, "inflight": sum(len(w.inflight) for w in self.active_workers()),
            "gpus": len(self.active_workers()),
            "eta_seconds": (self.total - low.done_prefixes) / rate if low and rate > 0 else None,
            "next_start": str(self.window_start(nxt)),
            "duplicates": self.duplicates, "conflicts": self.conflicts, "draining": self.draining,
            "total_prefixes": self.total, "domain_log2": self.bits,
        }

    # -- network ------------------------------------------------------------------------
    async def send(self, writer, obj):
        writer.write((json.dumps(obj, separators=(",", ":")) + "\n").encode())
        await writer.drain()

    async def handle(self, reader, writer):
        worker = None
        session = 0
        try:
            hello = json.loads(await asyncio.wait_for(reader.readline(), 30))
            if hello.get("token") != self.token or hello.get("protocol") != PROTOCOL:
                await self.send(writer, {"ok": False, "error": "bad token or protocol"})
                return
            if hello["op"] == "ctl":
                await self.send(writer, self.control(hello["cmd"]))
                return
            if hello.get("bits") != self.bits:
                await self.send(writer, {"ok": False, "error": "binary is for 2^%s, the plan for 2^%d"
                                         % (hello.get("bits"), self.bits)})
                return
            # The rules without the window start: each result carries its binary's start.
            rules = split_rules(hello["rules"])[0]
            if bool(self.wide) != ("-WIDE" in rules):
                await self.send(writer, {"ok": False, "error": "binary rules %s: the plan is for %s builds"
                                         % (rules, "wide" if self.wide else "normal (not wide)")})
                self.event("refused %s: rules %s, plan wide=%s" % (hello["worker"], rules, self.wide))
                return
            if self.rules is None:
                self.rules = rules
                write_atomic(self.rules_path, self.rules + "\n")
                self.event("rules fixed for this run: %s" % self.rules)
            if rules != self.rules:
                await self.send(writer, {"ok": False, "error": "binary rules %s differ from the run's %s"
                                         % (rules, self.rules)})
                self.event("refused %s: rules %s" % (hello["worker"], rules))
                return
            wid = hello["worker"]
            worker = self.workers.get(wid)
            if worker is None:
                worker = self.workers[wid] = Worker(wid, hello)
            else:
                self.release(worker)   # a reconnect supersedes the old connection
            worker.session += 1
            session = worker.session
            worker.progress_key = None
            for g in hello.get("inflight", []):
                if g // self.U in self.windows and not self.is_done(g):
                    self.lease(worker, g)
                    self.queued.discard(g)
            self.pending = [g for g in self.pending if g in self.queued]
            heapq.heapify(self.pending)
            self.event("worker %s joined (%d units carried over, %d GPUs now)"
                       % (wid, len(worker.inflight), len(self.active_workers())))
            await self.send(writer, {"ok": True, "bits": self.bits, "total_prefixes": self.total,
                                     "domain_log2": self.bits})
            while True:
                line = await asyncio.wait_for(reader.readline(), self.args.lease_timeout)
                if not line:
                    break
                if worker.session != session:
                    return
                msg = json.loads(line)
                op = msg["op"]
                if op == "get":
                    await self.send(writer, self.take(worker, max(1, int(msg.get("n", 1)))))
                elif op == "done":
                    payload = await reader.readexactly(msg["nbytes"]) if msg["nbytes"] else b""
                    await self.send(writer, self.record(worker, msg, payload))
                elif op == "progress":
                    self.progress(worker, msg)
                elif op == "error":
                    self.event("ERROR from %s: %s" % (worker.id, msg.get("message", "")))
                    for g in msg.get("units", []):
                        if g in worker.inflight:
                            self.drop_lease(worker, g)
                            self.requeue(g)
                    await self.send(writer, {"ok": True})
                elif op == "bye":
                    break
        except (asyncio.TimeoutError, asyncio.IncompleteReadError, ConnectionError, ValueError, KeyError) as e:
            if worker is not None:
                self.event("worker %s lost (%s)" % (worker.id, type(e).__name__))
        finally:
            if worker is not None and worker.session == session:
                n = len(worker.inflight)
                self.release(worker)
                worker.session = 0
                self.event("worker %s left (%d units back in the queue, %d GPUs now)"
                           % (worker.id, n, len(self.active_workers())))
            try:
                writer.close()
            except Exception:
                pass

    def control(self, cmd):
        if cmd == "drain":
            self.draining = True
            self.event("draining: no new units; workers finish what they hold and exit")
        elif cmd == "resume":
            self.draining = False
            self.event("resumed")
        elif cmd == "shutdown":
            self.event("shutdown requested")
            self.stop.set()
        elif cmd != "status":
            return {"ok": False, "error": "unknown command"}
        return {"ok": True, "status": self.status()}

    async def report_loop(self):
        while True:
            await asyncio.sleep(self.args.report)
            s = self.status()
            write_atomic(os.path.join(self.run_dir, "status.json"), json.dumps(s) + "\n")
            print(status_line(s), flush=True)

    async def main(self):
        self.stop = asyncio.Event()
        loop = asyncio.get_running_loop()
        for sig in (signal.SIGTERM,) if self.args.ignore_sigint else (signal.SIGINT, signal.SIGTERM):
            loop.add_signal_handler(sig, self.stop.set)
        if self.args.ignore_sigint:
            signal.signal(signal.SIGINT, signal.SIG_IGN)
        info_path = os.path.join(self.run_dir, "coordinator.json")
        old = {}
        if os.path.exists(info_path):
            with open(info_path) as f:
                old = json.load(f)
        # Keep the token across restarts, so workers reconnect without being told again.
        self.token = old.get("token") or secrets.token_hex(16)
        server = await asyncio.start_server(self.handle, self.args.host, self.args.port,
                                            limit=1 << 24)
        port = server.sockets[0].getsockname()[1]
        host = self.args.advertise or socket.getfqdn()
        write_atomic(info_path, json.dumps({"host": host, "port": port, "token": self.token,
                                            "pid": os.getpid(), "started": time.time()}) + "\n")
        os.chmod(info_path, 0o600)
        k, X = verified_bound(self.plan, self.closed)
        self.event("coordinator on %s:%d: windows of 2^%d from %s; every n < %s verified (%d windows); "
                   "%d windows in progress; rules %s"
                   % (host, port, self.bits, hex_log2(self.S), hex_log2(X), k, len(self.windows),
                      self.rules or "not fixed yet"))
        if self.conflicts:
            self.event("WARNING: the open windows' journals record %d conflicting duplicate results" % self.conflicts)
        reporter = asyncio.ensure_future(self.report_loop())
        await self.stop.wait()
        reporter.cancel()
        server.close()
        s = self.status()
        write_atomic(os.path.join(self.run_dir, "status.json"), json.dumps(s) + "\n")
        print(status_line(s), flush=True)
        self.event("coordinator stopped; every n < %s verified" % hex_log2(verified_bound(self.plan, self.closed)[1]))


def status_line(s, clock=True):
    rate = "2^%.2f/s" % s["rate_log2"] if s.get("rate_log2") is not None else "--/s"
    extra = ""
    if s.get("windows_failed"):
        extra += "  FAILED WINDOWS %d" % s["windows_failed"]
    if s.get("conflicts"):
        extra += "  CONFLICTS %d" % s["conflicts"]
    if s.get("draining"):
        extra += "  draining"
    win = ("window %d: %.2f%% (units %d/%d)" % (s["window"], 100 * s["window_fraction"], s["window_units_done"], s["units"])
           if s.get("window") is not None else "no window open")
    line = ("%s  every n < %s verified  %s  %d running  %d GPUs  window ETA %s%s"
            % (rate, hex_log2(int(s["verified"])), win, s["inflight"], s["gpus"], fmt_duration(s["eta_seconds"]), extra))
    return "%s  %s" % (time.strftime("%H:%M:%S", time.localtime(s["time"])), line) if clock else line


def cmd_serve(args):
    if not args.run_dir:
        sys.exit("serve needs RUN_DIR (or run.dir in the config)")
    asyncio.run(Coordinator(args).main())


# ---------------------------------------------------------------------------------------
# Client side

def server_address(args):
    if args.server:
        host, port = args.server.rsplit(":", 1)
        if not args.token:
            sys.exit("--server needs --token (see RUN_DIR/coordinator.json)")
        return host, int(port), args.token
    with open(os.path.join(args.run_dir, "coordinator.json")) as f:
        info = json.load(f)
    return info["host"], info["port"], info["token"]


class Connection:
    def __init__(self, host, port, timeout=60):
        self.sock = socket.create_connection((host, port), timeout=timeout)
        self.sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        self.file = self.sock.makefile("rb")

    def send(self, obj, payload=b""):
        self.sock.sendall((json.dumps(obj, separators=(",", ":")) + "\n").encode() + payload)

    def recv(self):
        line = self.file.readline()
        if not line:
            raise ConnectionError("coordinator closed the connection")
        return json.loads(line)

    def close(self):
        try:
            self.sock.close()
        except OSError:
            pass


CTL_COMMANDS = ("drain", "resume", "shutdown", "status")


def cmd_ctl(args):
    if len(args.words) > 2 or args.words[-1] not in CTL_COMMANDS:
        sys.exit("usage: hero_run.py ctl [RUN_DIR] {%s} [--server HOST:PORT --token T]" % ",".join(CTL_COMMANDS))
    args.cmd = args.words[-1]
    if not args.server and not args.run_dir:
        sys.exit("ctl needs RUN_DIR (or run.dir in the config) or --server and --token")
    try:
        host, port, token = server_address(args)
    except OSError as e:
        sys.exit("no coordinator address (%s)" % e)
    try:
        c = Connection(host, port)
        c.send({"op": "ctl", "cmd": args.cmd, "token": token, "protocol": PROTOCOL})
        reply = c.recv()
        c.close()
    except (OSError, ValueError) as e:
        sys.exit("no coordinator answering at %s:%s (%s)" % (host, port, e))
    if not reply.get("ok"):
        sys.exit(reply.get("error"))
    print(status_line(reply["status"]))


def cmd_status(args):
    if not args.run_dir:
        sys.exit("status needs RUN_DIR (or run.dir in the config)")
    plan = load_plan(args.run_dir)[0]
    closed = read_verified(args.run_dir)
    k, X = verified_bound(plan, closed)
    print("every n < %s verified: %d windows of 2^%d from %s (RUN_DIR/verified.txt)"
          % (hex_log2(X), k, plan["bits"], hex_log2(int(plan.get("start", "0")))))
    failed = sorted(w for w, ok in closed.items() if not ok)
    if failed:
        print("FAILED windows (conflicting results, not counted): %s" % ", ".join(map(str, failed)))
    path = os.path.join(args.run_dir, "status.json")
    if os.path.exists(path):
        with open(path) as f:
            s = json.load(f)
        age = time.time() - s["time"]
        print(status_line(s) + ("" if age < 300 else "  (status %s old)" % fmt_duration(age)))


# -- CPU binding ------------------------------------------------------------------------

def parse_cpulist(text):
    cpus = set()
    for part in text.split(","):
        part = part.strip()
        if not part:
            continue
        if "-" in part:
            a, b = part.split("-")
            cpus.update(range(int(a), int(b) + 1))
        else:
            cpus.add(int(part))
    return cpus


def gpu_cpu_affinity():
    """{physical GPU index: set of CPUs} from `nvidia-smi topo -m`, or {}."""
    try:
        out = subprocess.run(["nvidia-smi", "topo", "-m"], capture_output=True, text=True, timeout=30).stdout
    except (OSError, subprocess.SubprocessError):
        return {}
    lines = [l for l in out.splitlines() if l.strip()]
    if not lines:
        return {}
    header = [h.strip() for h in lines[0].split("\t")]
    if "CPU Affinity" not in header:
        return {}
    col = header.index("CPU Affinity")
    result = {}
    for line in lines[1:]:
        cells = [c.strip() for c in line.split("\t")]
        if cells and cells[0].startswith("GPU") and cells[0][3:].isdigit() and len(cells) > col:
            try:
                result[int(cells[0][3:])] = parse_cpulist(cells[col])
            except ValueError:
                pass
    return result


def physical_cores(cpus):
    """Group logical CPUs into physical cores (SMT siblings together), in CPU order."""
    cores = collections.OrderedDict()
    for cpu in sorted(cpus):
        try:
            base = "/sys/devices/system/cpu/cpu%d/topology/" % cpu
            key = (open(base + "physical_package_id").read().strip(), open(base + "core_id").read().strip())
        except OSError:
            key = ("cpu", cpu)
        cores.setdefault(key, []).append(cpu)
    return list(cores.values())


def plan_binding(gpus, physical, mode, cpus="all"):
    """CPUs for each worker slot: the GPU's local CPUs (from nvidia-smi topo), whole
    physical cores, shared evenly between the workers on the same set. cpus ("all" or a
    list such as 0-47) limits the CPUs used."""
    allowed = os.sched_getaffinity(0)
    if cpus and cpus != "all":
        allowed = allowed & parse_cpulist(cpus)
        if not allowed:
            sys.exit("--cpus %s leaves no CPU this process may use" % cpus)
    if mode == "none":
        return [None] * len(gpus)
    topo = gpu_cpu_affinity() if mode == "auto" else {}
    groups = collections.OrderedDict()
    for slot, phys in enumerate(physical):
        local = topo.get(phys, set()) & allowed if phys is not None else set()
        key = frozenset(local or allowed)
        groups.setdefault(key, []).append(slot)
    binding = [None] * len(gpus)
    for cpus, slots in groups.items():
        cores = physical_cores(cpus)
        per = len(cores) // len(slots)
        for i, slot in enumerate(slots):
            chunk = cores[i * per:(i + 1) * per] if per else cores
            binding[slot] = sorted(c for core in chunk for c in core)
    return binding


# -- one GPU ----------------------------------------------------------------------------

# Starts the binary: it dies with the worker thread that started it (so an agent killed
# with SIGKILL leaves nothing on the GPU), ignores the terminal's Ctrl-C (the agent drains
# instead), and runs on the given CPUs. A wrapper avoids preexec_fn in a threaded process.
LAUNCHER = """import ctypes, os, signal, sys
try:
    ctypes.CDLL(None, use_errno=True).prctl(1, signal.SIGKILL)  # PR_SET_PDEATHSIG
except Exception:
    pass
signal.signal(signal.SIGINT, signal.SIG_IGN)
if sys.argv[1]:
    os.sched_setaffinity(0, [int(c) for c in sys.argv[1].split(",")])
os.execv(sys.argv[2], sys.argv[2:])
"""

class GpuWorker(threading.Thread):
    def __init__(self, agent, slot, gpu, physical, cpus, threads):
        super().__init__(daemon=True)
        self.agent, self.slot, self.gpu, self.cpus, self.threads = agent, slot, gpu, cpus, threads
        self.physical = physical
        self.id = "%s/gpu%s/%d.%d" % (socket.gethostname(), gpu, os.getpid(), slot)
        self.events = queue.Queue()
        self.inflight = collections.OrderedDict()   # unit -> case line, in the binary
        self.waiting = collections.deque()          # [unit, case, start]: held for a binary with another start
        self.unsent = collections.deque()           # finished results not yet acknowledged
        self.bin_start = agent.first_start          # the binary's COLLATZ_START (not `start`: Thread.start)
        self.closing = False                        # stdin closed: the binary finishes its units and exits
        self.proc = None
        self.gen = 0
        self.restarts = 0
        self.ready = None
        self.progress = 0
        self.progress_time = time.time()
        self.conn = None
        self.finished = False
        self.done_units = 0
        self.failed = False
        self.log_path = os.path.join(agent.log_dir, "%s-gpu%s-%d.%d.log"
                                     % (socket.gethostname(), gpu, os.getpid(), slot))

    # -- the binary ---------------------------------------------------------------------
    def start_binary(self, start):
        self.gen += 1
        self.bin_start = start
        self.closing = False
        env = dict(os.environ)
        env.update({"COLLATZ_STREAM": "1", "COLLATZ_THREADS": str(self.threads), "COLLATZ_START": str(start)})
        if self.gpu is not None:
            env["CUDA_VISIBLE_DEVICES"] = str(self.gpu)
        logf = open(self.log_path, "ab")
        logf.write(("\n=== %s start gen %d, COLLATZ_START 0x%X, %d threads, CPUs %s\n"
                    % (time.strftime("%Y-%m-%d %H:%M:%S"), self.gen, start, self.threads,
                       "all" if self.cpus is None else ",".join(map(str, self.cpus)))).encode())
        logf.flush()
        cpus = ",".join(map(str, self.cpus)) if self.cpus else ""
        self.proc = subprocess.Popen([sys.executable, "-c", LAUNCHER, cpus, self.agent.binary],
                                     stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=logf, env=env, bufsize=0)
        logf.close()
        self.ready = None
        self.progress = 0
        self.progress_time = time.time()
        threading.Thread(target=self.read_binary, args=(self.proc, self.gen), daemon=True).start()

    def read_binary(self, proc, gen):
        out = proc.stdout
        start = -1   # the start this binary reports (in its rules), sent with each result
        rec = 12     # bytes per cutoff start (16 for a wide build, from its rules)
        try:
            while True:
                line = out.readline()
                if not line:
                    break
                fields = line.decode().split()
                tag = fields[0] if fields else ""
                if tag == "D":
                    unit, h, p, c, sec = int(fields[1]), fields[2], int(fields[3]), int(fields[4]), float(fields[5])
                    payload = b""
                    while len(payload) < rec * c:
                        chunk = out.read(rec * c - len(payload))
                        if not chunk:
                            raise EOFError("truncated cutoff block")
                        payload += chunk
                    self.events.put(("done", gen, {"unit": unit, "hash": h, "prefixes": p, "cutoffs": c,
                                                   "seconds": sec, "start": str(start)}, payload))
                elif tag == "P":
                    self.events.put(("progress", gen, int(fields[1])))
                elif tag == "R":
                    ready = dict(f.split("=", 1) for f in fields[1:])
                    start = split_rules(ready.get("rules"))[1]
                    rec = cutoff_record_bytes(ready.get("rules"))
                    self.events.put(("ready", gen, ready))
                else:
                    self.events.put(("garbage", gen, line[:200]))
        except Exception as e:  # a protocol error ends this binary
            self.events.put(("garbage", gen, repr(e)))
            proc.kill()
        proc.wait()
        self.events.put(("exit", gen, proc.returncode))

    def feed(self, units):
        lines = "".join("%d %s\n" % (u, case) for u, case in units)
        for u, case in units:
            self.inflight[u] = case
        try:
            self.proc.stdin.write(lines.encode())
            self.proc.stdin.flush()
        except (BrokenPipeError, OSError):
            pass  # the exit event follows

    def close_binary(self):
        """No more units for this binary: it finishes the ones it holds, then exits."""
        self.closing = True
        try:
            self.proc.stdin.close()
        except OSError:
            pass

    def restart(self):
        """A new binary: for the waiting units' window if any wait (and feed it those), else
        with the same start."""
        if not self.waiting:
            self.start_binary(self.bin_start)
            return
        start = self.waiting[0][2]
        self.agent.say("gpu %s: switching the binary to the window from 0x%X" % (self.gpu, start))
        self.start_binary(start)
        units = [[g, case] for g, case, s in self.waiting if s == start]
        self.waiting = collections.deque(x for x in self.waiting if x[2] != start)
        self.feed(units)
        if self.waiting:
            self.close_binary()

    def log_tail(self, n=12):
        try:
            with open(self.log_path, "rb") as f:
                f.seek(max(0, os.path.getsize(self.log_path) - 4000))
                return " | ".join(f.read().decode(errors="replace").strip().splitlines()[-n:])
        except OSError:
            return ""

    # -- the coordinator ----------------------------------------------------------------
    def connect(self):
        host, port, token = self.agent.address()
        conn = Connection(host, port)
        conn.send({"op": "hello", "protocol": PROTOCOL, "token": token, "worker": self.id,
                   "host": socket.gethostname(), "gpu": self.gpu, "bits": int(self.ready["maxbits"]),
                   "rules": self.ready["rules"], "threads": self.threads,
                   "inflight": list(self.inflight) + [x[0] for x in self.waiting]})
        reply = conn.recv()
        if not reply.get("ok"):
            conn.close()
            raise PermissionError(reply.get("error"))
        self.agent.note_plan(reply)
        return conn

    def rpc(self, obj, payload=b""):
        self.conn.send(obj, payload)
        return self.conn.recv()

    def drop_connection(self, why):
        if self.conn is not None:
            self.agent.say("gpu %s: lost the coordinator (%s); retrying, %d units keep running"
                           % (self.gpu, why, len(self.inflight)))
            self.conn.close()
        self.conn = None

    def run(self):
        try:
            self.loop()
        except Exception as e:
            self.failed = True
            self.agent.say("gpu %s: worker stopped: %r" % (self.gpu, e))
        finally:
            if self.proc and self.proc.poll() is None:
                self.proc.kill()
            if self.conn:
                try:
                    self.conn.send({"op": "bye"})
                except OSError:
                    pass
                self.conn.close()

    def loop(self):
        a = self.agent
        self.start_binary(self.bin_start)
        next_connect = 0.0
        next_progress = 0.0
        backoff = 1.0
        lost_since = None
        while True:
            now = time.time()
            if a.kill_now.is_set():
                # Hand over finished results if the coordinator is there; the rest go back
                # to the queue when this connection closes.
                try:
                    while self.conn is not None and self.unsent:
                        msg, payload = self.unsent[0]
                        self.conn.sock.settimeout(5)
                        self.rpc(dict(msg, op="done", nbytes=len(payload)), payload)
                        self.unsent.popleft()
                except (OSError, ValueError, ConnectionError):
                    pass
                return
            # Connect (after the binary reports its rules), or reconnect.
            if self.conn is None and self.ready and now >= next_connect:
                try:
                    self.conn = self.connect()
                    backoff, lost_since = 1.0, None
                except PermissionError as e:
                    a.say("gpu %s: refused by the coordinator: %s" % (self.gpu, e))
                    self.failed = True
                    return
                except (OSError, ValueError) as e:
                    lost_since = lost_since or now
                    next_connect = now + backoff
                    backoff = min(60.0, backoff * 2)
                    if now - lost_since > a.reconnect_timeout and not self.inflight:
                        a.say("gpu %s: no coordinator for %s; exiting" % (self.gpu, fmt_duration(now - lost_since)))
                        return
            try:
                if self.conn is not None:
                    # Results first, so the checkpoint never waits for new work.
                    while self.unsent:
                        msg, payload = self.unsent[0]
                        reply = self.rpc(dict(msg, op="done", nbytes=len(payload)), payload)
                        if not reply.get("ok"):
                            a.say("gpu %s: unit %d rejected: %s" % (self.gpu, msg["unit"], reply.get("error")))
                        self.unsent.popleft()
                    if now >= next_progress:
                        self.conn.send({"op": "progress", "gen": self.gen, "prefixes": self.progress,
                                        "inflight": list(self.inflight)})
                        next_progress = now + a.progress_every
                    want = a.prefetch + 1 - len(self.inflight) - len(self.waiting)
                    if (want > 0 and not self.finished and not a.draining.is_set() and self.ready and not self.closing
                            and self.proc.poll() is None and now >= getattr(self, "next_get", 0)):
                        reply = self.rpc({"op": "get", "n": want})
                        if reply.get("units"):
                            start = int(reply["start"])
                            if start == self.bin_start:
                                self.feed(reply["units"])
                            else:
                                # Another window: finish the units held, then restart the binary.
                                self.waiting.extend([g, case, start] for g, case in reply["units"])
                                self.close_binary()
                        elif reply.get("finished") or reply.get("drain"):
                            self.finished = True
                        else:
                            self.next_get = now + reply.get("retry", 5)
            except (OSError, ValueError, ConnectionError) as e:
                self.drop_connection(type(e).__name__)
                next_connect = time.time() + 1

            if (self.finished or a.draining.is_set()) and not self.inflight and not self.unsent:
                if self.proc.poll() is None:
                    self.proc.stdin.close()
                    self.proc.wait()
                return

            # Watch for a hung binary: units held but no progress for a long time.
            if self.inflight and self.ready and time.time() - self.progress_time > a.stall_timeout:
                a.say("gpu %s: no progress for %s; killing the binary" % (self.gpu, fmt_duration(a.stall_timeout)))
                self.proc.kill()
                self.progress_time = time.time()

            try:
                ev = self.events.get(timeout=0.5)
            except queue.Empty:
                continue
            kind, gen = ev[0], ev[1]
            if gen != self.gen:
                continue
            if kind == "ready":
                self.ready = ev[2]
                a.say("gpu %s: binary ready (2^%s, rules %s, %s threads, setup %ss)"
                      % (self.gpu, self.ready["maxbits"], self.ready["rules"], self.ready["threads"], self.ready["setup"]))
            elif kind == "progress":
                if ev[2] != self.progress:
                    self.progress_time = time.time()
                a.add_progress(ev[2] - self.progress if ev[2] >= self.progress else ev[2])
                self.progress = ev[2]
            elif kind == "done":
                msg, payload = ev[2], ev[3]
                self.inflight.pop(msg["unit"], None)
                self.unsent.append((msg, payload))
                self.done_units += 1
                a.add_done()
                self.progress_time = time.time()
            elif kind == "garbage":
                a.say("gpu %s: unexpected output from the binary: %r" % (self.gpu, ev[2]))
            elif kind == "exit":
                code = ev[2]
                lost = list(self.inflight)
                if code == 0 and not lost and (self.finished or a.draining.is_set()):
                    return
                if code == 0 and not lost and self.closing and self.waiting and not a.kill_now.is_set():
                    self.restart()   # done with its window: on to the waiting units' window
                    continue
                tail = self.log_tail()
                a.say("gpu %s: binary exited with code %s holding %d units: %s" % (self.gpu, code, len(lost), tail))
                if self.conn is not None:
                    try:
                        self.rpc({"op": "error", "units": lost,
                                  "message": "gpu %s binary exit %s: %s" % (self.gpu, code, tail[-600:])})
                    except (OSError, ValueError, ConnectionError):
                        self.drop_connection("error report")
                self.inflight.clear()
                if a.kill_now.is_set() or self.restarts >= a.max_restarts:
                    self.failed = True
                    a.say("gpu %s: giving up after %d restarts" % (self.gpu, self.restarts))
                    # Send what finished, then stop.
                    self.finished = True
                    if not self.unsent:
                        return
                    continue
                self.restarts += 1
                time.sleep(min(60, 5 * self.restarts))
                self.restart()


def resolve_gpus(spec):
    """'all' or a list such as 0,1,2 -> ([CUDA device ids], [physical index or None])."""
    visible = os.environ.get("CUDA_VISIBLE_DEVICES")
    if spec == "all":
        if visible:
            gpus = [g.strip() for g in visible.split(",") if g.strip()]
        else:
            try:
                out = subprocess.run(["nvidia-smi", "-L"], capture_output=True, text=True).stdout
            except OSError:
                out = ""
            gpus = [str(i) for i, l in enumerate(out.splitlines()) if l.startswith("GPU ")]
    else:
        gpus = [g.strip() for g in str(spec).split(",") if g.strip()]
        if visible:  # indices into the visible list, as CUDA numbers them
            v = [g.strip() for g in visible.split(",") if g.strip()]
            gpus = [v[int(g)] for g in gpus]
    if not gpus:
        sys.exit("no GPUs found")
    return gpus, [int(g) if g.isdigit() else None for g in gpus]


def default_threads(cpus, ngpus):
    """Host threads for one GPU: its share of physical cores."""
    return len(physical_cores(cpus)) if cpus else max(1, (os.cpu_count() or 1) // ngpus)


class Agent:
    def __init__(self, args):
        self.args = args
        self.binary = os.path.abspath(args.binary)
        self.prefetch = args.prefetch
        self.max_restarts = args.max_restarts
        self.stall_timeout = args.stall_timeout
        self.reconnect_timeout = args.reconnect_timeout
        self.progress_every = 5.0
        self.draining = threading.Event()
        self.kill_now = threading.Event()
        self.lock = threading.Lock()
        self.prefixes = 0
        self.units_done = 0
        self.plan = None
        self.first_start = 0
        self.log_dir = args.log_dir or (os.path.join(args.run_dir, "logs") if args.run_dir else "hero-logs")
        os.makedirs(self.log_dir, exist_ok=True)

    def address(self):
        return server_address(self.args)

    def say(self, text):
        log("[%s]" % socket.gethostname(), text)

    def note_plan(self, reply):
        self.plan = reply

    def add_progress(self, n):
        with self.lock:
            self.prefixes += n

    def add_done(self):
        with self.lock:
            self.units_done += 1

    def run(self):
        args = self.args
        # Start each binary for the window units will come from; a wrong guess only costs a restart.
        try:
            s = ask_status(*self.address(), timeout=10)
        except (OSError, ValueError, KeyError):
            s = None
        if s and s.get("next_start") is not None:
            self.first_start = int(s["next_start"])
        elif args.run_dir and os.path.exists(os.path.join(args.run_dir, "plan.json")):
            self.first_start = int(load_plan(args.run_dir)[0].get("start", "0"))
        gpus, physical = resolve_gpus(args.gpus)
        binding = plan_binding(gpus, physical, args.bind, args.cpus)
        workers = []
        for slot, gpu in enumerate(gpus):
            cpus = binding[slot]
            threads = args.threads or default_threads(cpus, len(gpus))
            workers.append(GpuWorker(self, slot, gpu, physical[slot], cpus, threads))
            self.say("gpu %s: %d host threads on CPUs %s" % (gpu, threads, "any" if cpus is None else
                                                            compress_cpulist(cpus)))

        def on_signal(signum, frame):
            if self.draining.is_set():
                self.say("second signal: stopping now; held units go back to the queue")
                self.kill_now.set()
            else:
                self.say("signal %d: draining (finishing held units); signal again to stop now" % signum)
                self.draining.set()
        signal.signal(signal.SIGINT, on_signal)
        signal.signal(signal.SIGTERM, on_signal if args.drain_on_term else
                      (lambda s, f: (self.say("SIGTERM: stopping now"), self.kill_now.set())))

        for w in workers:
            w.start()
        t_start = time.time()
        last_t, last_p = time.time(), 0
        next_report = time.time() + args.report
        deadline = time.time() + 3600 * args.hours if args.hours else None
        while any(w.is_alive() for w in workers):
            time.sleep(0.5)
            if deadline and time.time() >= deadline and not self.draining.is_set():
                self.say("%g hours are up: draining (finishing held units)" % args.hours)
                self.draining.set()
            if time.time() >= next_report:
                now = time.time()
                with self.lock:
                    p, d = self.prefixes, self.units_done
                rate = (p - last_p) / (now - last_t)
                last_t, last_p = now, p
                next_report = now + args.report
                line = "node: %d/%d GPUs, %d units done here, %s units held" % (
                    sum(w.is_alive() for w in workers), len(workers), d, sum(len(w.inflight) for w in workers))
                if self.plan and rate > 0:
                    line += ", %s/s" % pow2(rate / self.plan["total_prefixes"] * 2 ** self.plan["domain_log2"])
                # The whole run's progress, from the coordinator (all nodes), when it answers.
                s = coordinator_status(args.run_dir, timeout=5) if args.run_dir else None
                if s:
                    line = "%s  elapsed %s | %s" % (status_line(s, clock=False), fmt_duration(now - t_start), line)
                self.say(line)
        failed = [w.gpu for w in workers if w.failed]
        self.say("all GPU workers finished%s" % (" (failed: %s)" % ",".join(failed) if failed else ""))
        return 1 if failed else 0


def compress_cpulist(cpus):
    cpus = sorted(cpus)
    parts, start = [], None
    for i, c in enumerate(cpus):
        if start is None:
            start = c
        if i + 1 == len(cpus) or cpus[i + 1] != c + 1:
            parts.append(str(start) if start == c else "%d-%d" % (start, c))
            start = None
    return ",".join(parts)


def cmd_work(args):
    if not args.run_dir and not args.server:
        sys.exit("give RUN_DIR (or set run.dir in the config) or --server")
    if not args.binary:
        bits = args.cfg.int("run", "bits")
        if args.run_dir and os.path.exists(os.path.join(args.run_dir, "plan.json")):
            bits = load_plan(args.run_dir)[0]["bits"]
        out = os.path.join(args.run_dir, "bin") if args.run_dir else "hero-bin"
        args.binary = ensure_binary(BuildSpec.from_config(args.cfg, bits), out)
    sys.exit(Agent(args).run())


# ---------------------------------------------------------------------------------------
# Final result

def cmd_finalize(args):
    """One window's result from its journal, and optionally its cutoff starts as hex."""
    if not args.run_dir:
        sys.exit("finalize needs RUN_DIR (or run.dir in the config)")
    plan, cases, prefixes = load_plan(args.run_dir)
    wdir = window_dir(args.run_dir, args.window)
    if not os.path.isdir(wdir):
        sys.exit("window %d has not been started (%s)" % (args.window, wdir))
    done, conflicts, duplicates = read_journal(wdir)
    missing = [u for u in range(len(cases)) if u not in done]
    h, p, c = 0, 0, 0
    for u, e in done.items():
        h ^= int(e["h"], 16)
        p += e["p"]
        c += e["c"]
    ok = not missing and not conflicts and p == plan["total_prefixes"]
    blob_path = os.path.join(wdir, "cutoffs.bin")
    if args.hex:
        starts = []
        with open(blob_path, "rb") as blob, open(args.hex, "w") as out:
            for u in sorted(done):
                e = done[u]
                if not e["n"]:
                    continue
                blob.seek(e["o"])
                data = blob.read(e["n"])
                if len(data) != e["n"] or hashlib.sha256(data).hexdigest()[:16] != e.get("d", hashlib.sha256(data).hexdigest()[:16]):
                    sys.exit("cutoffs.bin does not match the journal for unit %d" % u)
                rec = 16 if plan.get("wide") else 12
                for i in range(0, len(data), rec):
                    v = int.from_bytes(data[i:i + rec], "little")
                    lo, mid, hi = v & 0xFFFFFFFF, (v >> 32) & 0xFFFFFFFF, v >> 64
                    if args.sort:
                        starts.append((hi, mid, lo))
                    else:
                        out.write("%X%08X%08X\n" % (hi, mid, lo))
            for hi, mid, lo in sorted(starts):
                out.write("%X%08X%08X\n" % (hi, mid, lo))
    start = int(plan.get("start", "0")) + (args.window << plan["bits"])
    print("Window %d [0x%X, 0x%X): units %d/%d, prefixes %d of %d planned, cutoff starts %d, duplicates %d "
          "(all agreeing), conflicts %d."
          % (args.window, start, start + (1 << plan["bits"]), len(done), len(cases), p, plan["total_prefixes"], c,
             duplicates, len(conflicts)))
    if missing:
        print("INCOMPLETE: %d units missing, e.g. %s" % (len(missing), missing[:10]))
    print("Complete hash = %X.%s" % (h, "" if ok else " (NOT FINAL)"))
    sys.exit(0 if ok else 1)


# ---------------------------------------------------------------------------------------
# Configuration
#
# One INI file per system (configs/*.ini) holds what changes between systems and runs.
# Every command reads it from --config FILE, else $HERO_CONFIG, else RUN_DIR/hero.ini
# (which plan writes). --set SECTION.KEY=VALUE overrides a key, and a command's own
# options override both. [run], [node] and [coordinator] keys are also the options of
# plan, work and serve (same names, - as _).

HERE = os.path.dirname(os.path.abspath(__file__))

CONFIG_DEFAULTS = collections.OrderedDict([
    ("run", collections.OrderedDict([
        ("dir", ""), ("bits", "70"), ("start", "0"), ("unit_minutes", "1"), ("rate", "6e8"), ("require_check", "yes")])),
    ("build", collections.OrderedDict([
        ("arch", "auto"), ("nvcc", "auto"), ("lookahead", "32"), ("wide_groups", "16"), ("narrow_bits", ""),
        ("jump", "13"), ("cutoff", "123"), ("merge", "1"), ("window_shift", "0"), ("preimage_mod", "81"), ("fast", "yes"),
        ("unroll", ""), ("jump_wide", "0"), ("block_threads", ""), ("gpu_expand", "0"), ("wide", "0"),
        ("extra", "")])),
    ("node", collections.OrderedDict()),
    ("coordinator", collections.OrderedDict()),
    ("sweep", collections.OrderedDict([
        ("cases", "benchmark-data/shards70-timing.txt"), ("bits", "70"), ("repeats", "2"),
        ("variants", "base"), ("out", "")])),
    ("check", collections.OrderedDict([
        ("small_bits", "32 36"), ("cases", "benchmark-data/shards70-timing.txt"), ("bits", "70"),
        ("ref_threads", "auto")])),
])
CONFIG_COMMANDS = {"run": "plan", "node": "work", "coordinator": "serve"}


def parse_bool(text):
    t = str(text).strip().lower()
    if t in ("1", "yes", "true", "on"):
        return True
    if t in ("0", "no", "false", "off", ""):
        return False
    raise ValueError("not a yes/no value: %r" % text)


class Config:
    def __init__(self, path=None, sets=()):
        import configparser
        self.path = os.path.abspath(path) if path else None
        self.sets = list(sets)
        self.values = collections.OrderedDict((s, collections.OrderedDict()) for s in CONFIG_DEFAULTS)
        if path:
            cp = configparser.ConfigParser(inline_comment_prefixes=(";", "#"), interpolation=None)
            try:
                with open(path) as f:
                    cp.read_file(f)
            except (OSError, configparser.Error) as e:
                sys.exit("cannot read config %s: %s" % (path, e))
            for section in cp.sections():
                for key, value in cp.items(section, raw=True):
                    self.put(section, key, value, path)
        for item in self.sets:
            name, eq, value = item.partition("=")
            if not eq or "." not in name:
                sys.exit("--set wants SECTION.KEY=VALUE, not %r" % item)
            section, key = name.split(".", 1)
            self.put(section.strip(), key.strip(), value.strip(), "--set")

    def put(self, section, key, value, where):
        if section not in self.values:
            sys.exit("%s: unknown section [%s]; known: %s" % (where, section, ", ".join(self.values)))
        self.values[section][key.replace("-", "_")] = value

    def get(self, section, key):
        v = self.values[section].get(key)
        return CONFIG_DEFAULTS[section].get(key, "") if v is None else v

    def int(self, section, key):
        return int(self.get(section, key))

    def float(self, section, key):
        return float(self.get(section, key))

    def bool(self, section, key):
        return parse_bool(self.get(section, key))

    def explicit(self, section):
        return self.values[section]

    def build_settings(self):
        return collections.OrderedDict((k, self.get("build", k)) for k in CONFIG_DEFAULTS["build"])

    def save(self, path, run_dir):
        """[run] and [build] in full (they define the run); other sections as given."""
        lines = ["; Written by hero_run.py from %s on %s.\n" % (self.path or "--set", time.strftime("%Y-%m-%d %H:%M:%S")),
                 "; Commands given RUN_DIR and no --config read this file.\n"]
        for section in self.values:
            items = collections.OrderedDict(self.values[section])
            if section in ("run", "build"):
                full = collections.OrderedDict((k, self.get(section, k)) for k in CONFIG_DEFAULTS[section])
                full.update(items)
                items = full
            if section == "run":
                items["dir"] = os.path.abspath(run_dir)
            if items:
                lines.append("\n[%s]\n" % section)
                lines.extend("%s = %s\n" % (k, v) for k, v in items.items())
        write_atomic(path, "".join(lines))


def config_check_keys(cfg, subparsers):
    """Refuse unknown keys, so a typo doesn't silently fall back to a default."""
    for section, items in cfg.values.items():
        allowed = set(CONFIG_DEFAULTS[section])
        if section in CONFIG_COMMANDS:
            allowed |= {a.dest for a in subparsers[CONFIG_COMMANDS[section]]._actions} - {"help", "run_dir", "config", "set"}
        for key in items:
            if key not in allowed and not (section == "sweep" and key.startswith("variant.")):
                sys.exit("config: unknown key %s.%s; known: %s" % (section, key, ", ".join(sorted(allowed))))


def config_default(action, key, value):
    if isinstance(action, (argparse._StoreTrueAction, argparse._StoreFalseAction)):
        try:
            return parse_bool(value)
        except ValueError as e:
            sys.exit("config: %s: %s" % (key, e))
    if str(value).strip().lower() in ("auto", "") and action.default is None:
        return None
    if action.choices and value not in action.choices:
        sys.exit("config: %s = %s; choose from %s" % (key, value, ", ".join(action.choices)))
    if action.type is not None:
        try:
            action.type(value)
        except (TypeError, ValueError):
            sys.exit("config: %s = %r is not a valid value" % (key, value))
    return value


def find_path(path):
    """A data file given relative to the working directory or to this repository."""
    if not path or os.path.isabs(path) or os.path.exists(path):
        return path
    alt = os.path.join(HERE, path)
    return alt if os.path.exists(alt) else path


# ---------------------------------------------------------------------------------------
# Building the binary

FAST_MACROS = (("ARU_JUMP_NARROW", "1"), ("ARU_SHARD_CARRY", "1"), ("ARU_SHARD_SMEM_REG", "1"),
               ("ARU_SHARD_UNROLL", "4"))


class BuildError(RuntimeError):
    pass


def find_nvcc(setting):
    import shutil
    if setting and setting != "auto":
        return setting
    cuda = os.environ.get("CUDA_HOME") or os.environ.get("CUDA_PATH")
    for c in (shutil.which("nvcc"), os.path.join(cuda, "bin", "nvcc") if cuda else None, "/usr/local/cuda/bin/nvcc"):
        if c and os.access(c, os.X_OK):
            return c
    sys.exit("nvcc not found: put it on PATH, set CUDA_HOME, or set build.nvcc")


_ARCH_CACHE = {}


def detect_arch(setting):
    """build.arch ('auto', 'sm_100' or 'sm_100+sm_120') -> ['sm_100', ...]."""
    if setting and setting != "auto":
        return setting.split("+")
    if "auto" not in _ARCH_CACHE:
        try:
            out = subprocess.run(["nvidia-smi", "--query-gpu=compute_cap", "--format=csv,noheader"],
                                 capture_output=True, text=True, timeout=60).stdout
        except (OSError, subprocess.SubprocessError):
            out = ""
        caps = sorted({l.strip() for l in out.splitlines() if l.strip() and l.strip()[0].isdigit()})
        if not caps:
            sys.exit("cannot read the GPU architecture from nvidia-smi; set build.arch (e.g. sm_100 for B200)")
        _ARCH_CACHE["auto"] = ["sm_" + c.replace(".", "") for c in caps]
    return _ARCH_CACHE["auto"]


_SOURCE_DIGEST = []


def source_digest():
    if not _SOURCE_DIGEST:
        h = hashlib.sha256()
        for name in sorted(os.listdir(HERE)):
            if name.endswith((".cu", ".cuh", ".hpp")):
                h.update(name.encode())
                with open(os.path.join(HERE, name), "rb") as f:
                    h.update(f.read())
        _SOURCE_DIGEST.append(h.hexdigest())
    return _SOURCE_DIGEST[0]


class BuildSpec:
    """One binary: [build] settings, N and the GPU arch. Its name carries an id of
    everything but N (flags, arch, source), so edited sources or flags give a new binary
    and `check` results apply to every N."""

    def __init__(self, settings, bits, arch, nvcc, extra_macros=()):
        import shlex
        s = self.settings = collections.OrderedDict(settings)
        self.bits, self.arch, self.nvcc = int(bits), list(arch), nvcc
        b, k, c = int(s["lookahead"]), int(s["jump"]), int(s["cutoff"])
        wide = int(s["wide_groups"] or 16)
        narrow = int(s["narrow_bits"] or b)
        merge = int(s["merge"]) if k else 0
        mod = int(s["preimage_mod"])
        self.rule_args = (b, k, merge, mod, wide, narrow, c)
        self.rules = "B%d/%d/%d-K%d-M%d-P%d-C%d" % (b, wide, narrow, k, merge, mod, c)  # as stream_rules()
        m = collections.OrderedDict([
            ("ARU_MAXBITS", str(self.bits)), ("ARU_PRUNED", "1"), ("ARU_LOOKAHEAD_BITS", str(b)),
            ("ARU_LOOKAHEAD_WIDE_GROUPS", str(wide)), ("ARU_LOOKAHEAD_NARROW_BITS", str(narrow)),
            ("ARU_JUMP_BITS", str(k)), ("ARU_MERGE_EXITS", str(merge)), ("ARU_PREIMAGE_MOD", str(mod)),
            ("ARU_CUTOFF_BITS", str(c))])
        if int(s["window_shift"]):
            m["ARU_WINDOW_SHIFT"] = str(int(s["window_shift"]))
        if parse_bool(s["fast"]):
            m.update(FAST_MACROS)
        if s["unroll"]:
            m["ARU_SHARD_UNROLL"] = str(int(s["unroll"]))
        if parse_bool(s["jump_wide"]):
            m["ARU_JUMP_WIDE"] = "1"
        if s["block_threads"]:
            m["ARU_THREADS"] = str(int(s["block_threads"]))
        if int(s["gpu_expand"] or 0):
            m["ARU_GPU_EXPAND"] = str(int(s["gpu_expand"]))
        self.raw = []
        for tok in shlex.split(s["extra"] or ""):
            if tok.startswith("-D"):
                name, _, value = tok[2:].partition("=")
                m[name] = value or "1"
            else:
                self.raw.append(tok)
        for name, value in extra_macros:
            m[name] = value
        self.window_shift = int(m.get("ARU_WINDOW_SHIFT", 0))
        if not 0 <= self.window_shift <= 7:
            raise ValueError("window_shift must be between 0 and 7")
        if self.window_shift:
            self.rules += "-W%d" % self.window_shift
        # build.wide: windows up to 2^118 and a cutoff up to 2^(width - 5) (collatz_cudav7.cu).
        self.wide = wide_bits(s.get("wide"))
        if self.wide:
            m["ARU_WIDE"] = "1"
            m["ARU_WIDE_BITS"] = str(self.wide)
            if not 96 < c <= self.wide - 5:
                raise ValueError("build.cutoff must be in (96, %d] for a %d-bit wide build" % (self.wide - 5, self.wide))
            self.rules += "-WIDE"  # as stream_rules()
        elif not 96 < c <= 123:
            raise ValueError("build.cutoff must be in (96, 123] (build.wide = 1 allows up to 187)")
        self.macros = m
        ident = json.dumps([self.arch, [(k2, v) for k2, v in m.items() if k2 != "ARU_MAXBITS"], self.raw,
                            source_digest()])
        self.id = hashlib.sha256(ident.encode()).hexdigest()[:10]
        self.name = "c%d-B%dK%dC%d-%s-%s" % (self.bits, b, k, c, "+".join(self.arch), self.id)

    @classmethod
    def from_config(cls, cfg, bits=None, overrides=None, extra_macros=()):
        settings = cfg.build_settings()
        settings.update(overrides or {})
        return cls(settings, bits if bits is not None else cfg.int("run", "bits"),
                   detect_arch(settings["arch"]), find_nvcc(settings["nvcc"]), extra_macros)

    def command(self, output):
        if len(self.arch) == 1:
            arch = ["-arch=%s" % self.arch[0]]
        else:
            arch = []
            for a in self.arch:
                arch += ["-gencode", "arch=compute_%s,code=%s" % (a[3:], a)]
        return ([self.nvcc, "-std=c++17", "-O3", "-diag-suppress", "177"] + arch
                + ["-D%s=%s" % kv for kv in self.macros.items()] + self.raw
                + ["-o", output, os.path.join(HERE, "collatz_cudav7.cu")])


def ensure_binary(spec, out_dir, quiet=False):
    """The binary for spec in out_dir, built if it isn't there yet (atomically, so
    several nodes may race to build it)."""
    path = os.path.join(os.path.abspath(out_dir), spec.name)
    if os.access(path, os.X_OK):
        return path
    os.makedirs(out_dir, exist_ok=True)
    tmp = "%s.tmp.%s.%d.%d" % (path, socket.gethostname(), os.getpid(), threading.get_ident())
    cmd = spec.command(tmp)
    if not quiet:
        log("building %s (%s, %s)" % (spec.name, spec.rules, " ".join(cmd[1:-3])))
    start = time.time()
    r = subprocess.run(cmd, capture_output=True, text=True)
    with open(path + ".build.log", "w") as f:
        f.write(" ".join(cmd) + "\n" + r.stdout + r.stderr)
    if r.returncode != 0 or not os.path.exists(tmp):
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise BuildError("build of %s failed (%s): %s" % (spec.name, path + ".build.log",
                                                          (r.stderr or r.stdout).strip()[-800:]))
    os.replace(tmp, path)
    write_atomic(path + ".json", json.dumps({
        "name": spec.name, "bits": spec.bits, "rules": spec.rules, "arch": spec.arch, "id": spec.id,
        "settings": spec.settings, "command": cmd[:-3] + ["-o", path, cmd[-1]], "source_sha256": source_digest(),
        "built": time.strftime("%Y-%m-%d %H:%M:%S"), "host": socket.gethostname(),
        "seconds": round(time.time() - start, 1)}, indent=2) + "\n")
    if not quiet:
        log("built %s in %.0f s" % (path, time.time() - start))
    return path


def build_all(specs, out_dir):
    """Build several binaries in parallel: {spec.name: path or BuildError}."""
    from concurrent.futures import ThreadPoolExecutor
    unique = collections.OrderedDict((s.name, s) for s in specs)
    todo = [s for s in unique.values() if not os.access(os.path.join(out_dir, s.name), os.X_OK)]
    if todo:
        log("building %d binaries in %s" % (len(todo), out_dir))

    def one(spec):
        try:
            return ensure_binary(spec, out_dir, quiet=True)
        except BuildError as e:
            return e
    with ThreadPoolExecutor(max_workers=max(1, min(8, os.cpu_count() or 1))) as pool:
        return dict(zip(unique, pool.map(one, unique.values())))


def cmd_build(args):
    cfg = args.cfg
    bits = args.bits or cfg.int("run", "bits")
    out = args.out or (os.path.join(args.run_dir, "bin") if args.run_dir else "hero-bin")
    try:
        print(ensure_binary(BuildSpec.from_config(cfg, bits), out))
    except BuildError as e:
        sys.exit(str(e))


# ---------------------------------------------------------------------------------------
# Timed runs of a binary (sweep and check)

def run_binary(binary, stdin_text, out_path, err_path, gpu=None, cpus=None, threads=1, env=None):
    """One normal (non-stream) run. compute_s is the time from the 'Setup seconds' line
    to the 'Complete hash' line, so table setup and process teardown are left out."""
    e = dict(os.environ)
    e.update(env or {})
    e["COLLATZ_THREADS"] = str(threads)
    if gpu is not None:
        e["CUDA_VISIBLE_DEVICES"] = str(gpu)
    t0 = time.time()
    t_setup = t_end = None
    text = []
    with open(out_path, "wb") as out:
        proc = subprocess.Popen([sys.executable, "-c", LAUNCHER, ",".join(map(str, cpus)) if cpus else "", binary],
                                stdin=subprocess.PIPE, stdout=out, stderr=subprocess.PIPE, env=e)
        try:
            proc.stdin.write(stdin_text.encode())
            proc.stdin.close()
        except (BrokenPipeError, OSError):
            pass
        for raw in proc.stderr:
            line = raw.decode(errors="replace")
            text.append(line)
            if "Setup seconds" in line:
                t_setup = time.time()
            if "Complete hash" in line:
                t_end = time.time()
        rc = proc.wait()
    t1 = time.time()
    err = "".join(text)
    with open(err_path, "w") as f:
        f.write(err)

    def grab(pattern):
        m = re.search(pattern, err)
        return m.group(1) if m else None
    with open(out_path, "rb") as f:
        cutoffs = sum(1 for line in f if line.strip())
    setup = grab(r"Setup seconds = ([0-9]+(?:\.[0-9]+)?)")
    spots = grab(r"Spot checks = ([0-9]+)")
    return {"rc": rc, "hash": grab(r"Complete hash = ([0-9A-F]+)"), "cutoffs": cutoffs,
            "setup_s": float(setup) if setup else None, "spot_checks": int(spots) if spots else None,
            "compute_s": (t_end - t_setup) if t_setup and t_end else None, "wall_s": t1 - t0}


def sorted_lines(path):
    with open(path) as f:
        return sorted(l.strip() for l in f if l.strip())


def case_prefixes(bits, text):
    """Total prefixes of the case lines in text, counted as plan counts them."""
    sys.setrecursionlimit(10000)
    tree = Tree(bits)
    total = 0
    for line in text.splitlines():
        if line.strip():
            g, c = tree.node_leaves(tuple(int(x) for x in line.split()[:6]))
            total += g + c
    return total


def sample_env(cfg, bits):
    """COLLATZ_START for sample runs: run.start, so speeds and spot checks are at the run's height."""
    try:
        start = parse_start(cfg.get("run", "start"))
    except ValueError as e:
        sys.exit("run.start: %s" % e)
    why = check_start(start, bits, wide_bits(cfg.get("build", "wide")))
    if why:
        sys.exit("run.start = %s for the 2^%d sample: %s" % (hex_log2(start), bits, why))
    return {"COLLATZ_START": str(start)}, start


def node_slots(cfg, max_slots=None):
    """[(gpu, cpus, threads)] for this node from [node] gpus, bind, cpus, threads."""
    w = cfg.explicit("node")
    gpus, physical = resolve_gpus(w.get("gpus", "all"))
    if max_slots:
        gpus, physical = gpus[:max_slots], physical[:max_slots]
    binding = plan_binding(gpus, physical, w.get("bind", "auto"), w.get("cpus", "all"))
    t = w.get("threads", "auto")
    return [(g, binding[i], int(t) if t not in ("", "auto") else default_threads(binding[i], len(gpus)))
            for i, g in enumerate(gpus)]


# ---------------------------------------------------------------------------------------
# sweep: time build variants on a case file, one run per GPU at a time

# Overrides of the config's [build] (and `threads`, host threads per GPU), relative to it.
SWEEP_VARIANTS = collections.OrderedDict([
    ("base", ""),
    ("nofast", "fast=no"),                       # is the fast kernel (1.3x on the 5070 Ti) a win here?
    ("u3", "unroll=3"),
    ("u2", "unroll=2"),
    ("t512", "block_threads=512"),               # several blocks per SM on the B200
    ("k14", "jump=14"),
    ("k14w", "jump=14 jump_wide=1"),             # 8-byte slots: one shared load per jump
    ("k15", "jump=15"),                          # +7.9% on the B200 (3 Dec)
    ("k15u3", "jump=15 unroll=3"),
    ("k15t512", "jump=15 block_threads=512"),
    ("th8", "threads=8"),                        # host threads per GPU, vs the default share
    ("th6", "threads=6"),
    ("exp", "gpu_expand=10"),                    # one host thread per GPU; +6% GPU time
    ("k15exp", "jump=15 gpu_expand=10"),
    ("ctz", "extra=-DARU_SHARD_CTZ=1"),
    ("pow3", "extra=-DARU_SHARD_POW3=0"),
    ("b32", "lookahead=32"),                     # 8 GiB; against a B=34 base (the 2^70 windows' choice)
    ("b34", "lookahead=34"),                     # 32 GiB of HBM and host RAM per process
    ("b36", "lookahead=36"),                     # 128 GiB
    ("b37w8", "lookahead=37 wide_groups=8 narrow_bits=32"),   # 132 GiB; groups 0-7 hold 99.8%
    ("k15b36", "jump=15 lookahead=36"),
    ("k15b37w8", "jump=15 lookahead=37 wide_groups=8 narrow_bits=32"),
])


def sweep_variant(cfg, name, table, bits):
    import shlex
    overrides, threads = {}, None
    for tok in shlex.split(table[name]):
        key, eq, value = tok.partition("=")
        if not eq:
            sys.exit("sweep variant %s: %r is not KEY=VALUE" % (name, tok))
        if key == "threads":
            threads = int(value)
        elif key == "extra":
            overrides["extra"] = (cfg.get("build", "extra") + " " + value).strip()
        elif key in CONFIG_DEFAULTS["build"]:
            overrides[key] = value
        else:
            sys.exit("sweep variant %s: unknown key %s" % (name, key))
    return BuildSpec.from_config(cfg, bits, overrides), threads, overrides


def cmd_sweep(args):
    cfg = args.cfg
    table = collections.OrderedDict(SWEEP_VARIANTS)
    for key, value in cfg.explicit("sweep").items():
        if key.startswith("variant."):
            table[key[len("variant."):]] = value
    names = (args.variants or cfg.get("sweep", "variants")).split()
    if names == ["all"]:
        names = list(table)
    unknown = [n for n in names if n not in table]
    if unknown:
        sys.exit("unknown sweep variants %s; known: %s" % (" ".join(unknown), " ".join(table)))
    if "base" in names:
        names.remove("base")
    names.insert(0, "base")
    bits = cfg.int("sweep", "bits")
    cases = find_path(args.cases or cfg.get("sweep", "cases"))
    with open(cases) as f:
        text = f.read()
    prefixes = case_prefixes(bits, text)
    env, start = sample_env(cfg, bits)
    repeats = args.repeats or cfg.int("sweep", "repeats")
    out = os.path.abspath(args.out or cfg.get("sweep", "out") or time.strftime("sweep-%Y%m%d-%H%M%S"))
    os.makedirs(out, exist_ok=True)
    slots = node_slots(cfg)

    variants, seen = [], {}
    for name in names:
        spec, threads, overrides = sweep_variant(cfg, name, table, bits)
        key = (spec.name, threads)
        if key in seen:
            log("sweep: %s is the same build as %s; skipped" % (name, seen[key]))
            continue
        seen[key] = name
        variants.append({"name": name, "spec": spec, "threads": threads, "overrides": overrides})
    log("sweep: %d variants x %d runs on %s (%d prefixes, 2^%d, start %s), GPUs %s, results in %s"
        % (len(variants), repeats, cases, prefixes, bits, hex_log2(start), ",".join(s[0] for s in slots), out))
    built = build_all([v["spec"] for v in variants], os.path.join(out, "bin"))
    for v in variants:
        v["binary"] = built[v["spec"].name]
        v["runs"] = []
        if isinstance(v["binary"], BuildError):
            log("sweep: %s: %s" % (v["name"], v["binary"]))

    jobs = queue.Queue()
    for r in range(repeats):
        for v in variants:
            if not isinstance(v["binary"], BuildError):
                jobs.put((v, r))

    def gpu_loop(gpu, cpus, threads):
        while True:
            try:
                v, r = jobs.get_nowait()
            except queue.Empty:
                return
            stem = os.path.join(out, "%s.%d" % (v["name"], r))
            res = run_binary(v["binary"], text, stem + ".hex", stem + ".err", gpu, cpus, v["threads"] or threads, env)
            res.update(gpu=gpu, threads=v["threads"] or threads, repeat=r)
            v["runs"].append(res)
            log("sweep: %-9s run %d on GPU %s: %s s, hash %s, rc %d"
                % (v["name"], r + 1, gpu, "%.2f" % res["compute_s"] if res["compute_s"] else "--", res["hash"], res["rc"]))

    threads_ = [threading.Thread(target=gpu_loop, args=s, daemon=True) for s in slots]
    for t in threads_:
        t.start()
    for t in threads_:
        t.join()

    # Per variant: the fastest good run; variants with the same rules must agree.
    ref = {}
    rows = []
    for v in variants:
        good = [r for r in v["runs"] if r["rc"] == 0 and r["compute_s"]]
        best = min(good, key=lambda r: r["compute_s"]) if good else None
        row = {"variant": v["name"], "rules": v["spec"].rules, "overrides": v["overrides"], "threads": v["threads"],
               "binary": v["binary"] if isinstance(v["binary"], str) else None,
               "runs": v["runs"], "best": best, "status": ""}
        if isinstance(v["binary"], BuildError):
            row["status"] = "BUILD FAILED"
        elif not best:
            row["status"] = "FAILED (rc %s)" % ",".join(str(r["rc"]) for r in v["runs"])
        else:
            hashes = {r["hash"] for r in good}
            lists = {tuple(sorted_lines(os.path.join(out, "%s.%d.hex" % (v["name"], r["repeat"])))) for r in good}
            if len(hashes) > 1 or len(lists) > 1:
                row["status"] = "MISMATCH between its own runs"
            elif v["spec"].rules in ref:
                other = ref[v["spec"].rules]
                same = other["best"]["hash"] == best["hash"] and other["cutoff_list"] == next(iter(lists))
                row["status"] = ("= %s" % other["variant"]) if same else "MISMATCH vs %s" % other["variant"]
            else:
                row["cutoff_list"] = next(iter(lists))
                ref[v["spec"].rules] = row
        rows.append(row)

    base = rows[0]["best"]["compute_s"] if rows and rows[0]["best"] else None
    lines = ["Sweep of %s (2^%d from %s, %d prefixes), best of %d, GPUs %s, %s"
             % (cases, bits, hex_log2(start), prefixes, repeats, ",".join(s[0] for s in slots),
                time.strftime("%Y-%m-%d %H:%M")),
             "%-10s %-26s %4s %9s %8s %11s %7s %-9s %8s  %s"
             % ("variant", "rules", "thr", "compute_s", "setup_s", "prefixes/s", "vs base", "hash", "cutoffs", "check")]
    for row in rows:
        b = row["best"]
        if b:
            row["rate"] = prefixes / b["compute_s"]
            lines.append("%-10s %-26s %4d %9.2f %8.1f %11.4g %7s %-9s %8d  %s"
                         % (row["variant"], row["rules"], b["threads"], b["compute_s"], b["setup_s"] or 0, row["rate"],
                            "%.3fx" % (base / b["compute_s"]) if base else "--", b["hash"], b["cutoffs"], row["status"]))
        else:
            lines.append("%-10s %-26s %s" % (row["variant"], row["rules"], row["status"]))
    ok = [r for r in rows if r["best"] and not r["status"].startswith(("MISMATCH", "FAILED", "BUILD"))]
    bad = [r for r in rows if r["status"].startswith(("MISMATCH", "FAILED", "BUILD"))]
    if ok:
        win = min(ok, key=lambda r: r["best"]["compute_s"])
        lines.append("")
        lines.append("Fastest: %s, %.4g prefixes/s per GPU%s." % (
            win["variant"], win["rate"], " (%.3fx base)" % (base / win["best"]["compute_s"]) if base else ""))
        lines.append("To use it, set in the config:")
        for k, v in win["overrides"].items():
            lines.append("  [build] %s = %s" % (k, v))
        if win["threads"]:
            lines.append("  [node] threads = %d" % win["threads"])
        lines.append("  [run] rate = %.3g" % win["rate"])
        if win["overrides"]:
            lines.append("then run `hero_run.py check` with it before a run.")
    if bad:
        lines.append("")
        lines.append("PROBLEMS: %s" % ", ".join("%s: %s" % (r["variant"], r["status"]) for r in bad))
    report = "\n".join(lines)
    print(report)
    with open(os.path.join(out, "summary.txt"), "w") as f:
        f.write(report + "\n")
    for row in rows:
        row.pop("cutoff_list", None)
    write_atomic(os.path.join(out, "results.json"), json.dumps(rows, indent=2, default=str) + "\n")
    sys.exit(1 if bad else 0)


# ---------------------------------------------------------------------------------------
# check: validate the configured build before a run

def check_record_paths(run_dir, spec):
    """Where a passed check of this build is recorded: the run directory, and this
    repository's checks/ (so a new run directory with the same build needs no new check)."""
    name = "passed-%s.json" % spec.id
    return [os.path.join(run_dir, "check", name), os.path.join(HERE, "checks", name)]


def cmd_check(args):
    cfg = args.cfg
    if not args.run_dir:
        sys.exit("check needs RUN_DIR (or run.dir in the config): results go to RUN_DIR/check")
    out = os.path.join(os.path.abspath(args.run_dir), "check")
    os.makedirs(out, exist_ok=True)
    spec = BuildSpec.from_config(cfg)
    small = [int(x) for x in (args.small_bits or cfg.get("check", "small_bits")).split()]
    sbits = cfg.int("check", "bits")
    cases = find_path(cfg.get("check", "cases"))
    with open(cases) as f:
        sample = f.read()
    forced = (("ARU_FORCE_SPOTCHECK", "1"),)
    small_specs = [BuildSpec.from_config(cfg, n, extra_macros=forced) for n in small]
    sample_spec = BuildSpec.from_config(cfg, sbits)
    sample_forced = BuildSpec.from_config(cfg, sbits, extra_macros=forced)
    log("check: build %s (rules %s), reference at 2^%s, spot checks on %s; output in %s"
        % (spec.id, spec.rules, ",".join(map(str, small)), cases, out))

    bins = build_all(small_specs + [sample_spec, sample_forced], os.path.join(out, "bin"))
    failed = [str(b) for b in bins.values() if isinstance(b, BuildError)]
    # tools/ref_check.cpp is 128-bit (cutoff <= 123). The reference runs start at 0 with N <= 40,
    # where no path comes near 2^113, so a wide build's cutoff (and guard) cannot change its
    # hash there: the reference at C = 123 must give the same hash.
    ref_c = min(spec.rule_args[6], 123)
    if ref_c != spec.rule_args[6]:
        log("check: reference with cutoff 2^%d for the wide build's 2^%d (no reference path comes near either)"
            % (ref_c, spec.rule_args[6]))
    ref = os.path.join(out, "ref_check-C%d-W%d" % (ref_c, spec.window_shift))
    r = subprocess.run([os.environ.get("CXX", "g++"), "-O2", "-std=c++17", "-pthread",
                        "-DREF_CUTOFF_BITS=%d" % ref_c, "-DARU_WINDOW_SHIFT=%d" % spec.window_shift,
                        "-o", ref, os.path.join(HERE, "tools", "ref_check.cpp")],
                       capture_output=True, text=True)
    if r.returncode:
        failed.append("ref_check build failed: " + r.stderr[-800:])
    if failed:
        sys.exit("check: FAILED to build:\n" + "\n".join(failed))

    gpu, cpus, threads = node_slots(cfg, max_slots=1)[0]
    rt = cfg.get("check", "ref_threads")
    ref_threads = int(rt) if rt not in ("", "auto") else (len(os.sched_getaffinity(0)) or 1)
    b, k, merge, mod, wide, narrow, c = spec.rule_args
    results, ok = {"small": [], "sample": {}}, True
    env = {"COLLATZ_CHECK_PRECOMPUTE": "1"} if b <= 28 else {}
    for n, s in zip(small, small_specs):
        stem = os.path.join(out, "n%d" % n)
        t0 = time.time()
        with open(stem + ".ref.hex", "w") as fo, open(stem + ".ref.err", "w") as fe:
            rr = subprocess.run([ref, str(n), str(b), str(k), str(merge), str(mod), str(ref_threads), str(wide),
                                 str(narrow)], stdout=fo, stderr=fe)
        with open(stem + ".ref.err") as fe:
            m = re.search(r"Complete hash = ([0-9A-F]+)", fe.read())
        ref_hash = m.group(1) if m else None
        res = run_binary(bins[s.name], "3 2 2 9 1 0\n", stem + ".hex", stem + ".err", gpu, cpus, threads, env)
        same = sorted_lines(stem + ".hex") == sorted_lines(stem + ".ref.hex")
        good = rr.returncode == 0 and res["rc"] == 0 and ref_hash and ref_hash == res["hash"] and same
        ok = ok and bool(good)
        results["small"].append({"bits": n, "reference": ref_hash, "program": res["hash"], "rc": res["rc"],
                                 "cutoffs_equal": same, "spot_checks": res["spot_checks"], "passed": bool(good)})
        log("check: 2^%d: %s (reference %s, program %s, %s cutoffs, %s whole-batch spot checks, %.0f s)"
            % (n, "PASS" if good else "FAIL", ref_hash, res["hash"], res["cutoffs"], res["spot_checks"], time.time() - t0))
    stem = os.path.join(out, "sample")
    senv, start = sample_env(cfg, sbits)
    a = run_binary(bins[sample_spec.name], sample, stem + ".hex", stem + ".err", gpu, cpus, threads, senv)
    f = run_binary(bins[sample_forced.name], sample, stem + ".forced.hex", stem + ".forced.err", gpu, cpus, threads, senv)
    same = sorted_lines(stem + ".hex") == sorted_lines(stem + ".forced.hex")
    good = a["rc"] == 0 and f["rc"] == 0 and a["hash"] and a["hash"] == f["hash"] and same
    ok = ok and bool(good)
    results["sample"] = {"cases": cases, "bits": sbits, "start": str(start), "hash": a["hash"], "forced_hash": f["hash"],
                         "cutoffs": a["cutoffs"], "cutoffs_equal": same, "spot_checks": f["spot_checks"],
                         "rc": [a["rc"], f["rc"]], "compute_s": a["compute_s"], "passed": bool(good)}
    log("check: sample from %s: %s (hash %s, forced spot checks %s with hash %s, %d cutoffs)"
        % (hex_log2(start), "PASS" if good else "FAIL", a["hash"], f["spot_checks"], f["hash"], a["cutoffs"]))
    record = {"passed": ok, "id": spec.id, "rules": spec.rules, "arch": spec.arch, "settings": spec.settings,
              "source_sha256": source_digest(), "host": socket.gethostname(), "gpu": gpu,
              "time": time.strftime("%Y-%m-%d %H:%M:%S"), "results": results}
    write_atomic(os.path.join(out, "check-%s.json" % spec.id), json.dumps(record, indent=2) + "\n")
    if ok:
        for path in check_record_paths(args.run_dir, spec):
            try:
                os.makedirs(os.path.dirname(path), exist_ok=True)
                write_atomic(path, json.dumps(record, indent=2) + "\n")
            except OSError:
                pass
        print("Check PASSED for build %s (%s). Gate: 2^%d sample from %s, hash %s with %d cutoffs."
              % (spec.id, spec.rules, sbits, hex_log2(start), a["hash"], a["cutoffs"]))
    else:
        print("Check FAILED for build %s; see %s" % (spec.id, out))
    sys.exit(0 if ok else 1)


# ---------------------------------------------------------------------------------------
# run: everything one node does, with one command

def ask_status(host, port, token, timeout=10):
    c = Connection(host, port, timeout=timeout)
    c.send({"op": "ctl", "cmd": "status", "token": token, "protocol": PROTOCOL})
    reply = c.recv()
    c.close()
    return reply.get("status") if reply.get("ok") else None


def coordinator_status(run_dir, timeout=10):
    """The coordinator's status if it answers, else None."""
    try:
        with open(os.path.join(run_dir, "coordinator.json")) as f:
            info = json.load(f)
        return ask_status(info["host"], info["port"], info["token"], timeout)
    except (OSError, ValueError, KeyError):
        return None


def coordinator_ctl(run_dir, cmd):
    try:
        with open(os.path.join(run_dir, "coordinator.json")) as f:
            info = json.load(f)
        c = Connection(info["host"], info["port"], timeout=10)
        c.send({"op": "ctl", "cmd": cmd, "token": info["token"], "protocol": PROTOCOL})
        c.recv()
        c.close()
    except (OSError, ValueError, KeyError):
        pass


def cmd_run(args):
    t_cmd = time.time()
    cfg = args.cfg
    if not args.run_dir:
        sys.exit("run needs RUN_DIR (or run.dir in the config)")
    run_dir = os.path.abspath(args.run_dir)
    # Under Slurm every node runs this; only the first may plan and start the coordinator.
    leader = not args.join and os.environ.get("SLURM_NODEID", "0") == "0"
    plan_path = os.path.join(run_dir, "plan.json")
    me = "[%s]" % socket.gethostname()
    if leader and not os.path.exists(plan_path):
        os.makedirs(run_dir, exist_ok=True)
        cmd_plan(parse_args(["plan", run_dir] + args.config_argv))
    deadline = time.time() + args.wait
    while not os.path.exists(plan_path):
        if time.time() > deadline:
            sys.exit("no plan in %s after %s" % (run_dir, fmt_duration(args.wait)))
        time.sleep(5)
    plan = load_plan(run_dir)[0]
    if plan["bits"] != cfg.int("run", "bits"):
        sys.exit("%s holds a plan for windows of 2^%d but the config says run.bits = %s"
                 % (run_dir, plan["bits"], cfg.get("run", "bits")))
    try:
        start = parse_start(cfg.get("run", "start"))
    except ValueError as e:
        sys.exit("run.start: %s" % e)
    if start != int(plan.get("start", "0")):
        sys.exit("%s holds a run from %s but the config says run.start = %s (a run's start never changes; "
                 "give a new run.dir to start elsewhere)" % (run_dir, hex_log2(int(plan.get("start", "0"))),
                                                             cfg.get("run", "start")))
    spec = BuildSpec.from_config(cfg, plan["bits"])
    if leader and cfg.bool("run", "require_check") and not args.unchecked:
        if not any(os.path.exists(p) for p in check_record_paths(run_dir, spec)):
            sys.exit("build %s (%s) has not passed `hero_run.py check` for this run directory.\n"
                     "Run `hero_run.py check` with the same config first, or give --unchecked "
                     "(or run.require_check = no) for a test." % (spec.id, spec.rules))

    status = coordinator_status(run_dir)
    serve = None
    if status is None and leader:
        binary = ensure_binary(spec, os.path.join(run_dir, "bin"))
        log(me, "starting the coordinator (output in %s)" % os.path.join(run_dir, "coordinator.out"))
        with open(os.path.join(run_dir, "coordinator.out"), "ab") as out:
            serve = subprocess.Popen([sys.executable, os.path.abspath(__file__), "serve", run_dir, "--ignore-sigint"]
                                     + args.config_argv, stdout=out, stderr=subprocess.STDOUT, start_new_session=True)
        t0 = time.time()
        while status is None:
            if serve.poll() is not None:
                sys.exit("the coordinator exited with code %s; see %s/coordinator.out" % (serve.returncode, run_dir))
            if time.time() - t0 > 300:
                serve.terminate()
                sys.exit("the coordinator did not answer within 5 minutes")
            time.sleep(1)
            status = coordinator_status(run_dir)
    else:
        while status is None:
            if time.time() > deadline:
                sys.exit("no coordinator answered for %s after %s" % (run_dir, fmt_duration(args.wait)))
            log(me, "waiting for the coordinator")
            time.sleep(15)
            status = coordinator_status(run_dir)
        binary = ensure_binary(spec, os.path.join(run_dir, "bin"))
    log(me, "coordinator up: %s" % status_line(status))

    wargv = ["work", run_dir, "--binary", binary] + args.config_argv
    if args.hours is not None:
        wargv += ["--hours", str(args.hours)]
    t_work = time.time()
    code = Agent(parse_args(wargv)).run()
    t_work = time.time() - t_work
    signal.signal(signal.SIGINT, signal.default_int_handler)
    signal.signal(signal.SIGTERM, signal.SIG_DFL)

    if serve is not None:
        # Keep the coordinator while other nodes still work, then stop it.
        try:
            last = 0
            while serve.poll() is None:
                s = coordinator_status(run_dir)
                if s is None or s["gpus"] == 0:
                    break
                if time.time() - last > 300:
                    log(me, "this node is done; serving %d GPUs elsewhere until they finish (Ctrl-C leaves the "
                        "coordinator running)" % s["gpus"])
                    last = time.time()
                time.sleep(10)
            if serve.poll() is None:
                coordinator_ctl(run_dir, "shutdown")
                serve.wait(timeout=120)
        except KeyboardInterrupt:
            log(me, "leaving the coordinator running (pid %d)" % serve.pid)
    k, X = verified_bound(plan, read_verified(run_dir))
    log(me, "every n < %s verified (%d windows of 2^%d); run the same command again to continue"
        % (hex_log2(X), k, plan["bits"]))
    wall = time.time() - t_cmd
    log(me, "this session: %s wall (%.1f s), of which GPU work %s (%.1f s)"
        % (fmt_duration(wall), wall, fmt_duration(t_work), t_work))
    sys.exit(code)


# ---------------------------------------------------------------------------------------

def build_parser():
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--config", help="the system's config file (default: $HERO_CONFIG, else RUN_DIR/hero.ini)")
    common.add_argument("--set", action="append", default=[], metavar="SECTION.KEY=VALUE",
                        help="override a config key (repeatable)")
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    subs = {}

    def add(name, **kw):
        subs[name] = sub.add_parser(name, parents=[common], **kw)
        return subs[name]

    s = add("run", help="one command per node: plan, build, serve or join, work; prints X at the end")
    s.add_argument("run_dir", nargs="?")
    s.add_argument("--hours", type=float, help="drain after this many hours (overrides node.hours)")
    s.add_argument("--join", action="store_true", help="never plan or start a coordinator; wait for them")
    s.add_argument("--unchecked", action="store_true", help="run a build that `check` has not passed (tests)")
    s.add_argument("--wait", type=float, default=1800, help="seconds to wait for a plan or coordinator")
    s.set_defaults(func=cmd_run)

    s = add("build", help="build the binary the config describes and print its path")
    s.add_argument("run_dir", nargs="?")
    s.add_argument("--bits", type=int, help="N (default: run.bits)")
    s.add_argument("--out", help="directory (default: RUN_DIR/bin)")
    s.set_defaults(func=cmd_build)

    s = add("sweep", help="time build variants on a case file, one run per GPU at a time")
    s.add_argument("--variants", help="names to run (default: sweep.variants; 'all' for every one)")
    s.add_argument("--cases", help="case file (default: sweep.cases, the 72-bit timing sample)")
    s.add_argument("--repeats", type=int, help="runs per variant; the fastest counts (default: sweep.repeats)")
    s.add_argument("--out", help="results directory (default: sweep.out, else ./sweep-DATE)")
    s.set_defaults(func=cmd_sweep)

    s = add("check", help="validate the configured build: reference at small N, spot checks on the sample")
    s.add_argument("run_dir", nargs="?")
    s.add_argument("--small-bits", help="N values for the exhaustive reference (default: check.small_bits)")
    s.set_defaults(func=cmd_check)

    s = add("plan", help="split the range into work units")
    s.add_argument("run_dir", nargs="?")
    s.add_argument("--bits", type=int, help="N: the window size 2^N (the binary's ARU_MAXBITS)")
    s.add_argument("--start", default="0", help="S, where the first window starts, e.g. 2^73 (a multiple of 2^(N-10))")
    s.add_argument("--cases", help="plan over these case lines instead of the whole range (tests)")
    s.add_argument("--unit-minutes", type=float, help="unit size in minutes of one GPU at --rate")
    s.add_argument("--units", type=int, help="about this many units instead")
    s.add_argument("--target-prefixes", type=int, help="largest unit, in prefixes (overrides the others)")
    s.add_argument("--max-cases", type=int, default=64, help="most cases packed into one unit")
    s.add_argument("--cpu-weight", type=int, default=1000,
                   help="a CPU-fallback prefix counts as this many GPU prefixes when sizing units")
    s.add_argument("--rate", type=float, default=6e8, help="prefixes/s per GPU, for unit sizes and estimates")
    s.add_argument("--force", action="store_true")
    s.set_defaults(func=cmd_plan)

    s = add("serve", help="run the coordinator")
    s.add_argument("run_dir", nargs="?")
    s.add_argument("--host", default="0.0.0.0", help="address to listen on")
    s.add_argument("--port", type=int, default=0, help="0 picks a free port (written to coordinator.json)")
    s.add_argument("--advertise", help="host name workers should use (default: this host's FQDN)")
    s.add_argument("--report", type=float, default=60, help="seconds between status lines")
    s.add_argument("--window", type=float, default=600, help="seconds the speed is averaged over")
    s.add_argument("--lease-timeout", type=float, default=600,
                   help="a worker silent this long is dropped and its units requeued")
    s.add_argument("--ignore-sigint", action="store_true", help=argparse.SUPPRESS)
    s.set_defaults(func=cmd_serve)

    s = add("work", help="run one worker per GPU on this node")
    s.add_argument("run_dir", nargs="?")
    s.add_argument("--server", help="HOST:PORT, instead of RUN_DIR/coordinator.json")
    s.add_argument("--token")
    s.add_argument("--binary", help="default: the config's build, made if missing")
    s.add_argument("--gpus", default="all", help="'all' or a list such as 0,1,2 (repeats allowed, for tests)")
    s.add_argument("--threads", type=int, help="host threads per GPU (default: its physical cores)")
    s.add_argument("--bind", choices=["auto", "split", "none"], default="auto",
                   help="auto: each GPU's local CPUs (nvidia-smi topo), split evenly; split: all CPUs "
                        "split evenly; none: no pinning")
    s.add_argument("--cpus", default="all", help="use only these CPUs, e.g. 0-47 (default: all)")
    s.add_argument("--hours", type=float, default=0, help="drain after this many hours (0: no limit)")
    s.add_argument("--prefetch", type=int, default=2, help="units queued in each binary beyond the running one")
    s.add_argument("--max-restarts", type=int, default=3, help="binary restarts per GPU before giving up")
    s.add_argument("--stall-timeout", type=float, default=1800, help="kill a binary with no progress this long")
    s.add_argument("--reconnect-timeout", type=float, default=3600)
    s.add_argument("--report", type=float, default=60, help="seconds between progress lines")
    s.add_argument("--log-dir")
    s.add_argument("--drain-on-term", action="store_true",
                   help="SIGTERM drains like SIGINT instead of stopping at once")
    s.set_defaults(func=cmd_work)

    s = add("status", help="print X (every n < X verified) and the last status line")
    s.add_argument("run_dir", nargs="?")
    s.set_defaults(func=cmd_status)

    s = add("ctl", help="drain | resume | shutdown | status, sent to the coordinator")
    # [RUN_DIR] CMD: an optional positional before a required one would take CMD as
    # RUN_DIR when --server is given, so split them in cmd_ctl.
    s.add_argument("words", nargs="+", metavar="[RUN_DIR] {drain,resume,shutdown,status}")
    s.add_argument("--server")
    s.add_argument("--token")
    s.set_defaults(func=cmd_ctl)

    s = add("finalize", help="one window's hash and cutoff count from its journal; --hex lists its cutoff starts")
    s.add_argument("run_dir", nargs="?")
    s.add_argument("--window", type=int, required=True, help="window number (0 starts at run.start)")
    s.add_argument("--hex", help="also write every cutoff start as hex, unit by unit")
    s.add_argument("--sort", action="store_true", help="sort the --hex output (in memory)")
    s.set_defaults(func=cmd_finalize)
    return p, subs


def parse_args(argv):
    """Parse a command line, with defaults from the config file and --set."""
    parser, subs = build_parser()
    args = parser.parse_args(argv)
    if args.cmd == "ctl":
        args.run_dir = args.words[0] if len(args.words) == 2 else None
    path = args.config or os.environ.get("HERO_CONFIG")
    run_dir = getattr(args, "run_dir", None)
    if not path and run_dir and os.path.exists(os.path.join(run_dir, "hero.ini")):
        path = os.path.join(run_dir, "hero.ini")
    cfg = Config(path, args.set)
    config_check_keys(cfg, subs)
    section = {v: k for k, v in CONFIG_COMMANDS.items()}.get(args.cmd)
    if section:
        sp = subs[args.cmd]
        actions = {a.dest: a for a in sp._actions}
        defaults = {}
        items = collections.OrderedDict(cfg.explicit(section))
        if section == "run" and (cfg.path or cfg.sets):
            for key in ("bits", "start", "unit_minutes", "rate"):
                items.setdefault(key, cfg.get("run", key))
        for key, value in items.items():
            if key in actions:
                defaults[key] = config_default(actions[key], "%s.%s" % (section, key), value)
        if args.cmd == "work" and "hours" in defaults and defaults["hours"] is None:
            defaults["hours"] = 0
        sp.set_defaults(**defaults)
        args = parser.parse_args(argv)
    if hasattr(args, "run_dir") and not args.run_dir and cfg.get("run", "dir"):
        args.run_dir = os.path.abspath(cfg.get("run", "dir"))
    args.cfg = cfg
    args.config_argv = (["--config", cfg.path] if cfg.path else []) + [x for s in cfg.sets for x in ("--set", s)]
    return args


def main():
    args = parse_args(sys.argv[1:])
    try:
        args.func(args)
    except BuildError as e:
        sys.exit(str(e))


if __name__ == "__main__":
    main()
