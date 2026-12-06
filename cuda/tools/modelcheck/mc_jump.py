"""Property 2: the K-step jump of shard_step (shard72_gpu.cuh L378-437) and the affine lemma.

  2a table: build_jump_table (prune_tables.cuh L156-187) re-implemented; for every r < 2^K
     (K = 8..15): d = T^K(r) <= 3^f - 1 < 2^24, f <= K, and decoding (L141-142) returns d and f
     whatever flags are set (bits 28-31). Exhaustive + z3 (BV) for the decoding.
  2b (Int) affine lemma T^K(2^K q + r) = 3^f(r) q + T^K(r), r symbolic in [0, 2^K), q symbolic
     unbounded integer >= 0, K steps unrolled (also: same parity at every step). Plus the
     one-step induction lemma (for every K).
  2c (Int) four-word jump L412-421: n < 2^G (G = JUMP_GUARD_BITS = C - 10), entry (f, d) with
     d <= 3^f - 1: result == 3^f (n >> K) + d exactly, and result + 1 < 2^C (so skipping the
     cutoff test inside a jump is sound). Per K in {8, 13, 15}, C in {97, 100, 106, 110, 123}, f.
  2d (Int) narrow jump L381-390: n < 2^GN (GN = JUMP_NARROW_BITS): result == 3^f (n >> K) + d and
     result < 2^96, so the unwritten top word (0) stays right.
  2e (BV) the narrow guard shard_below<GN> (L379) => n.top == 0: holds only for n < 2^(GN+32).
"""
import sys
import time
from common import *
from z3 import Int, Ints, IntVal, Sum, Solver, sat, unsat
import int_model as IM
from solver_model import shard_below, jump_value, jump_odd, jump_narrow_bits

Ks = [8, 13, 15]
Cs = [97, 100, 106, 110, 123]


def build_table(K, merge=True, wshift=0):
    """prune_tables.cuh L156-187 (ARU_MERGE_EXITS=merge, ARU_WINDOW_SHIFT=wshift)."""
    T3 = [3 ** i for i in range(17)]
    J2 = 1 << (28 if wshift else 30)
    OEE = 1 << 31
    tab = []
    for r in range(1 << K):
        v, f, flags, shift = r, 0, 0, 0
        for i in range(1, K + 1):
            if v & 1:
                v = (3 * v + 1) // 2
                f += 1
            else:
                v //= 2
            for q in range(shift + 1, wshift + 1):
                if (v << q) >= r or (T3[f] << q) > (1 << i):
                    break
                shift = q
        if merge:
            if f >= 2 and v % 9 == 8:
                flags |= J2
            l = ((~r) & -(~r)).bit_length() - 1      # ctz(~r) on 64 bits
            if l >= 1 and l + 2 <= K:
                t = r
                for _ in range(l):
                    t = (3 * t + 1) // 2
                if t % 4 == 0:
                    flags |= OEE
        if wshift:
            if flags & OEE:
                shift = max(shift, 1)
            flags = (flags & J2) | (shift << 29)
        tab.append((v | (f << 24) | flags) & 0xffffffff)
    return tab


def table_lemma():
    for K in range(8, 16):
        t0 = time.time()
        ok = True
        for wshift in (0, 7):
            tab = build_table(K, True, wshift)
            for r, e in enumerate(tab):
                # independent T^K(r)
                x, f = r, 0
                for _ in range(K):
                    if x & 1:
                        x, f = (3 * x + 1) // 2, f + 1
                    else:
                        x //= 2
                d, ff = e & 0xffffff, (e >> 24) & 15
                if not (d == x and ff == f and f <= K and x <= 3 ** f - 1 and x < (1 << 24)):
                    ok = False
                    print("table mismatch", K, wshift, r, hex(e))
                    break
        note_result(f"2a jump table K={K}: entry decodes to (f, T^K(r)), T^K(r) <= 3^f-1 < 2^24 (all r, wshift 0/7)",
                    "PROVED" if ok else "COUNTEREXAMPLE", func="build_jump_table/jump_value/jump_odd",
                    pre_text="r < 2^K", pre_src="exhaustive", time_s=time.time() - t0, note="exhaustive enumeration")
    # decoding is independent of the flag bits
    d, f, fl = BitVec("d", 32), BitVec("f", 32), BitVec("fl", 32)
    e = d | (f << 24) | (fl << 28)
    prove("2a jump_value/jump_odd decode (d < 2^24, f < 16, any flags in bits 28-31)",
          [ULT(d, 1 << 24), ULT(f, 16), ULT(fl, 16)], And(jump_value(e) == d, jump_odd(e) == f),
          func="jump_value/jump_odd", pre_text="d < 2^24, f < 16", pre_src="prune_tables.cuh L128, L184")


def affine_lemma(K):
    """Unrolled K steps for every r < 2^K (one LIA query per r, q a symbolic unbounded integer >= 0).
    (A single query with r symbolic did not finish in 10 min at K = 8: the LIA core has to find the
    inductive invariant itself; the induction step below proves it for every K.)"""
    q = Int("q")
    s = Solver()
    s.set("timeout", 60000)
    s.add(q >= 0)
    t0 = time.time()
    bad = []
    unknown = 0
    for r in range(1 << K):
        y, f = r, 0
        for _ in range(K):
            if y & 1:
                y, f = (3 * y + 1) // 2, f + 1
            else:
                y //= 2
        x = 2 ** K * q + r
        par = []
        yy = r
        for _ in range(K):
            par.append(x % 2 == yy % 2)
            x = IM.T_int(x)
            yy = (3 * yy + 1) // 2 if yy & 1 else yy // 2
        s.push()
        s.add(Not(And(x == 3 ** f * q + y, *par)))
        res = s.check()
        s.pop()
        if res == sat:
            bad.append(r)
        elif res != unsat:
            unknown += 1
    dt = time.time() - t0
    result = "PROVED" if not bad and not unknown else ("COUNTEREXAMPLE" if bad else "TIMEOUT")
    note_result(f"2b affine lemma K={K}: T^K(2^K q + r) = 3^f(r) q + T^K(r), same parities, every r < 2^K, q >= 0",
                result, func="Lemma 2.3 (prune_tables.cuh L120)", pre_text="r < 2^K, q >= 0 unbounded integer",
                pre_src="-", time_s=dt, note=f"{1 << K} LIA queries, K steps unrolled; bad={bad[:5]} unknown={unknown}")


def affine_induction():
    # One step: X = R + 2E (E >= 0 integer, i.e. X == R mod 2) => same parity and
    # T(X) - T(R) = 3E (R odd) or E (R even). With E = 2^(j-1) 3^e q for j >= 1 this is the
    # induction step X_i - R_i = 2^(K-i) 3^(f_i) q -> X_(i+1) - R_(i+1) = 2^(K-i-1) 3^(f_(i+1)) q.
    R, E = Ints("R E")
    X = R + 2 * E
    prop = And(X % 2 == R % 2, IM.T_int(X) - IM.T_int(R) == If(R % 2 == 1, 3 * E, E))
    prove("2b affine lemma, induction step (all K): X = R + 2E => T(X) - T(R) = (R odd ? 3E : E)",
          [R >= 0, E >= 0], prop, func="Lemma 2.3", pre_text="R, E >= 0 integers", pre_src="-", logic=None)


def jump4_case(K, C, f):
    G = C - 10
    ws = [IM.word(s) for s in ("lo", "mid", "hi", "top")]
    n = tuple(w for w, _ in ws)
    pre = [c for _, c in ws]
    d = Int("d")
    N = IM.val128(*n)
    pre += [N < 2 ** G, d >= 0, d <= 3 ** f - 1]
    R = IM.val128(*IM.jump4(n, K, f, d))
    spec = 3 ** f * (N / 2 ** K) + d
    prop = And(R == spec, R + 1 < 2 ** C)
    return prove(f"2c jump4 K={K} C={C} f={f}: == 3^f (n>>K) + d, +1 < 2^C", pre, prop, func="shard_step jump (L412-421)",
                 pre_text=f"n < 2^{G}, d <= 3^f - 1", pre_src="L411 shard_below<JUMP_GUARD_BITS> (exact for reachable n, see 3)",
                 logic=None, show={"lo": n[0], "mid": n[1], "hi": n[2], "top": n[3], "d": d})


def jump3_case(K, f):
    GN = jump_narrow_bits(K)
    ws = [IM.word(s) for s in ("lo", "mid", "hi", "top")]
    n = tuple(w for w, _ in ws)
    pre = [c for _, c in ws]
    d = Int("d")
    N = IM.val128(*n)
    pre += [N < 2 ** GN, d >= 0, d <= 3 ** f - 1]
    r = IM.jump3(n, K, f, d)
    R = IM.val128(*r)
    spec = 3 ** f * (N / 2 ** K) + d
    prop = And(R == spec, spec < 2 ** 96, r[3] == 0)
    return prove(f"2d jump3 (narrow) K={K} GN={GN} f={f}: == 3^f (n>>K) + d < 2^96, top stays 0", pre, prop,
                 func="shard_step narrow jump (L381-390)", pre_text=f"n < 2^{GN}, d <= 3^f - 1",
                 pre_src="L379 shard_below<JUMP_NARROW_BITS> (exact only for n < 2^(GN+32), see 2e)", logic=None)


def narrow_guard(K):
    GN = jump_narrow_bits(K)
    lo, mid, hi, top = (BitVec(s, 32) for s in ("lo", "mid", "hi", "top"))
    n = (lo, mid, hi, top)
    N = words128(*n)
    g = shard_below(n, GN)
    show = {"lo": lo, "mid": mid, "hi": hi, "top": top}
    prove(f"2e narrow guard K={K}: shard_below<{GN}>(n) => top == 0, all 128-bit n", [g], top == 0,
          func="shard_below<JUMP_NARROW_BITS>", pre_text="none", pre_src="L379", expect="COUNTEREXAMPLE", show=show)
    prove(f"2e narrow guard K={K}: shard_below<{GN}>(n) <=> n < 2^{GN}, for n < 2^{GN + 32}",
          [ULT(N, BitVecVal(1, 128) << (GN + 32))], g == ULT(N, BitVecVal(1, 128) << GN),
          func="shard_below<JUMP_NARROW_BITS>", pre_text=f"n < 2^{GN+32}", pre_src="see 4: reachable n < 2^C - 1 or seed bound")
    for C in (100, 110, 119, 120, 121, 122, 123):
        if GN > C - 10:
            continue   # static_assert(JUMP_NARROW_BITS <= JUMP_GUARD_BITS) rejects this build
        # reachable states at a shard_step entry: n + 1 < 2^C (after a pair), n < 2^111.2 (seed)
        exp = "COUNTEREXAMPLE" if (1 << C) - 2 >= (1 << (GN + 32)) else "PROVED"
        prove(f"2e narrow guard K={K} C={C}: shard_below<{GN}>(n) => n < 2^{GN} for reachable n <= 2^C - 2",
              [g, ULE(N, BitVecVal((1 << C) - 2, 128))], ULT(N, BitVecVal(1, 128) << GN),
              func="shard_below<JUMP_NARROW_BITS>", pre_text=f"n <= 2^{C} - 2", pre_src="pair cutoff test L179-183",
              expect=exp, show=show)


if __name__ == "__main__":
    reset_results()
    table_lemma()
    affine_induction()
    for K in Ks:
        affine_lemma(K)
    for K in Ks:
        narrow_guard(K)
        for f in range(K + 1):
            jump3_case(K, f)
        for C in Cs:
            for f in range(K + 1):
                jump4_case(K, C, f)
    # static_assert(JUMP_NARROW_BITS > 64 && JUMP_NARROW_BITS <= JUMP_GUARD_BITS), shard72_gpu.cuh L341,
    # is unconditional under ARU_JUMP_BITS: list the (K, C) builds it rejects.
    mins = {K: jump_narrow_bits(K) + 10 for K in range(8, 16)}
    note_result("2f static_assert L341 (JUMP_NARROW_BITS <= C - 10, unconditional with jumps) needs C >= " +
                ", ".join(f"{v} at K={K}" for K, v in mins.items()), "INFO", func="jump_narrow_bits",
                note="so C=97 does not build at K=8..13 and C=100 does not build at K=8 (README says 97-123)")
