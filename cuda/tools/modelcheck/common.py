"""Shared z3 helpers: PTX/CUDA intrinsic models, the exact map T on wide bit-vectors, and a
prove() runner that logs one JSON line per property to results/<script>.jsonl.

Intrinsic semantics assumed (CUDA Math API / PTX ISA):
  __funnelshift_r(lo, hi, s) = low 32 bits of ((hi:lo) >> (s & 31))
  __ffs(x)  = 1 + index of the lowest set bit, 0 for x == 0
  __clz(x)  = number of leading zero bits (32 for 0)
  __ffsll   = 64-bit __ffs
  sub.cc / subc chains: d = a - (b + CF), CF := borrow out (PTX's "carry" for subtraction);
  subc.u32 d, 0, 0 = -CF.
"""
import json
import os
import sys
import time

from z3 import (And, BitVec, BitVecVal, Concat, Extract, If, LShR, Not, Or, Solver, SolverFor,
                ULT, ULE, UGT, UGE, ZeroExt, sat, unsat, simplify, is_true, Implies, URem, UDiv)

HERE = os.path.dirname(os.path.abspath(__file__))
TIMEOUT_MS = int(os.environ.get("MC_TIMEOUT_MS", "600000"))


def bvv(v, w):
    return BitVecVal(v, w)


def u64(x32):
    """u64(x) of a u32."""
    return ZeroExt(32, x32)


def lo32(x64):
    return Extract(31, 0, x64)


def hi32(x64):
    return Extract(63, 32, x64)


def funnelshift_r(lo, hi, s):
    """__funnelshift_r: low 32 bits of (hi:lo) >> (s & 31)."""
    sh = s & 31 if not isinstance(s, int) else bvv(s & 31, 32)
    return Extract(31, 0, LShR(Concat(hi, lo), ZeroExt(32, sh)))


def ctz_n(x, width):
    """trailing zeros of a width-bit x as a 32-bit BV; width for x == 0."""
    r = bvv(width, 32)
    for i in reversed(range(width)):
        r = If(Extract(i, i, x) == 1, bvv(i, 32), r)
    return r


def ffs32(x):
    return If(x == 0, bvv(0, 32), ctz_n(x, 32) + 1)


def ffs64(x):
    return If(x == 0, bvv(0, 32), ctz_n(x, 64) + 1)


def clz32(x):
    r = bvv(32, 32)
    for i in range(32):  # lowest index last-assigned wins -> highest set bit decides
        r = If(Extract(i, i, x) == 1, bvv(31 - i, 32), r)
    return r


def words128(lo, mid, hi, top):
    return Concat(top, hi, mid, lo)


def wide(x, w):
    return ZeroExt(w - x.size(), x)


def T(x):
    """Exact T on a bit-vector that is wide enough for 3x+1 (caller's responsibility)."""
    return If(Extract(0, 0, x) == 1, LShR(3 * x + 1, 1), LShR(x, 1))


def is_odd(x):
    return Extract(0, 0, x) == 1


def pow3_of(f_bv, width, kmax):
    """3^f as a width-bit BV from a symbolic f (32-bit), via an if-chain (f <= kmax)."""
    r = bvv(0, width)
    for k in reversed(range(kmax + 1)):
        r = If(f_bv == k, bvv(3 ** k, width), r)
    return r


# ---------------------------------------------------------------------------------------------
_results_file = None


def _rf():
    global _results_file
    if _results_file is None:
        os.makedirs(os.path.join(HERE, "results"), exist_ok=True)
        name = os.path.splitext(os.path.basename(sys.argv[0]))[0]
        _results_file = open(os.path.join(HERE, "results", name + ".jsonl"), "a", encoding="utf-8")
    return _results_file


def record(entry):
    f = _rf()
    f.write(json.dumps(entry) + "\n")
    f.flush()


def prove(name, precond, prop, *, func="", pre_text="", pre_src="", expect="PROVED",
          timeout_ms=None, show=None, logic="QF_BV", note=""):
    """Check precond => prop for all values. UNSAT of precond & !prop => PROVED.

    show: dict label -> z3 expr evaluated in a counterexample model.
    expect: what we expect ("PROVED" or "COUNTEREXAMPLE"), for the report only.
    """
    s = SolverFor(logic) if logic else Solver()
    s.set("timeout", timeout_ms or TIMEOUT_MS)
    for p in (precond if isinstance(precond, (list, tuple)) else [precond]):
        s.add(p)
    s.add(Not(prop))
    t0 = time.time()
    r = s.check()
    dt = time.time() - t0
    cex = None
    if r == unsat:
        res = "PROVED"
    elif r == sat:
        res = "COUNTEREXAMPLE"
        m = s.model()
        cex = {}
        for k, e in (show or {}).items():
            v = m.eval(e, model_completion=True)
            try:
                cex[k] = hex(v.as_long())
            except Exception:
                cex[k] = str(v)
    else:
        res = "TIMEOUT" if "timeout" in str(s.reason_unknown()) or "canceled" in str(s.reason_unknown()) else "UNKNOWN(" + s.reason_unknown() + ")"
    entry = dict(name=name, func=func, pre=pre_text, pre_src=pre_src, result=res,
                 expect=expect, time_s=round(dt, 2), cex=cex, note=note)
    record(entry)
    flag = "" if res == expect else "   <-- differs from expectation"
    print(f"[{res:14s}] {dt:8.2f}s  {name}{flag}", flush=True)
    if cex:
        for k, v in cex.items():
            print(f"      {k} = {v}", flush=True)
    return res, cex


def note_result(name, result, *, func="", pre_text="", pre_src="", time_s=0.0, note="", expect=None, cex=None):
    """Record a non-z3 result (exhaustive enumeration, exact arithmetic)."""
    entry = dict(name=name, func=func, pre=pre_text, pre_src=pre_src, result=result,
                 expect=expect or result, time_s=round(time_s, 2), cex=cex, note=note)
    record(entry)
    print(f"[{result:14s}] {time_s:8.2f}s  {name}  {note}", flush=True)


def reset_results():
    name = os.path.splitext(os.path.basename(sys.argv[0]))[0]
    p = os.path.join(HERE, "results", name + ".jsonl")
    if os.path.exists(p):
        os.remove(p)
