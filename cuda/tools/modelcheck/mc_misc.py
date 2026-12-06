"""Property 3: the small solver helpers of shard72_gpu.cuh."""
import sys
from common import *
from z3 import Int, Ints
import int_model as IM
from solver_model import (shard_less, shard_less3, shard_below, add_shifted, make_shard_start,
                          shard_minus_one, shard_state_start, window_exit, jump_narrow_bits)

SEED_MAX_BITS = 112   # n at step-3 entry is < 2^111.2 (mc_bounds.py); 112 used as the reachable bound

def words(prefix=""):
    return tuple(BitVec(prefix + s, 32) for s in ("lo", "mid", "hi", "top"))


def less_props():
    n = words()
    L = tuple(BitVec("l" + s, 32) for s in ("lo", "mid", "hi"))
    N = words128(*n)
    LV = ZeroExt(32, Concat(L[2], L[1], L[0]))
    show = {"n": N, "limit": LV}
    prove("3 shard_less(n, limit) == (n < limit)", [], shard_less(n, L) == ULT(N, LV), func="shard_less",
          pre_text="all n (128-bit), limit (96-bit)", pre_src="-")
    prove("3 shard_less3(n, limit) == (n < limit) given n.top == 0", [n[3] == 0], shard_less3(n, L) == ULT(N, LV),
          func="shard_less3", pre_text="n.top == 0", pre_src="L379 narrow guard + 2d (result < 2^96); window_exit<true> L366-368")
    prove("3 shard_less3 without n.top == 0 (expected to fail)", [], shard_less3(n, L) == ULT(N, LV), func="shard_less3",
          pre_text="none", pre_src="-", expect="COUNTEREXAMPLE", show=show)


def below_props():
    n = words()
    N = words128(*n)
    show = {"lo": n[0], "mid": n[1], "hi": n[2], "top": n[3]}
    Gs = sorted({C - 10 for C in (97, 100, 106, 110, 123)} | {jump_narrow_bits(K) for K in (8, 13, 15)})
    for G in Gs:
        g = shard_below(n, G)
        exp = "PROVED" if G > 96 else "COUNTEREXAMPLE"
        prove(f"3 shard_below<{G}>(n) == (n < 2^{G}), all 128-bit n", [], g == ULT(N, BitVecVal(1, 128) << G),
              func="shard_below", pre_text="none", pre_src="-", expect=exp, show=show)
        if G <= 96:
            exp = "PROVED" if G < 96 else "COUNTEREXAMPLE"
            prove(f"3 shard_below<{G}>(n) == (n < 2^{G}) for n < 2^{min(G + 32, 128)}",
                  [ULT(N, BitVecVal(1, 128) << min(G + 32, 127))] if G + 32 < 128 else [],
                  g == ULT(N, BitVecVal(1, 128) << G), func="shard_below", pre_text=f"n < 2^{G+32}",
                  pre_src="-", expect=exp, show=show)
        # reachable states for the 4-word guard G = C - 10: n <= max(2^C - 2, seed bound)
        C = G + 10
        if C in (97, 100, 106, 110, 123):
            bound = max((1 << C) - 2, (1 << SEED_MAX_BITS) - 1)
            exp = "COUNTEREXAMPLE" if G == 96 else "PROVED"
            prove(f"3 shard_below<{G}> (C={C} guard) exact on reachable n <= max(2^{C}-2, 2^{SEED_MAX_BITS}-1)",
                  [ULE(N, BitVecVal(bound, 128))], g == ULT(N, BitVecVal(1, 128) << G), func="shard_below",
                  pre_text=f"n <= {hex(bound)}", pre_src="cutoff test L179-183 / seed bound (sec. 4)", expect=exp, show=show)


def add_shifted_props(Ms):
    for M in Ms:
        b, hgh = Ints("base high")
        pre = [b >= 1, b < 2 ** M, hgh >= 0, hgh < 2 ** 28]
        s = b + hgh * 2 ** M
        # make_merge_base L286-288
        oee_base = IM.u64(2 * b + 1)
        j2_base = IM.u64(9 * IM.shr(b, 2))
        for SHIFT, base, v, spec, nm in ((M + 1, oee_base, hgh, 2 * s + 1, "oee: 2s+1"),
                                         (M - 2, j2_base, IM.u32(9 * hgh), 9 * (s / 4), "j2: 9 floor(s/4)")):
            low = IM.u64(v * 2 ** SHIFT)                           # L294
            high = IM.shr(v, (64 - SHIFT) % 64) if SHIFT else 0     # L295
            sm = IM.u64(base + low)                                 # L296
            top = IM.u64(high + If(sm < low, 1, 0))                 # L297
            res = IM.u32(sm) + 2 ** 32 * IM.u32(IM.shr(sm, 32)) + 2 ** 64 * IM.u32(top)  # L298
            prove(f"3 add_shifted<{SHIFT}> M={M} ({nm}) == base + v 2^SHIFT == {nm}", pre,
                  And(res == base + v * 2 ** SHIFT, res == spec, spec < 2 ** 96), func="add_shifted/make_merge_base",
                  pre_text="1 <= base < 2^M, high < 2^28", pre_src="read_start cu:314-315 (high < 2^28); records (base < 2^M)",
                  logic=None)


def seed_props(fmax=55):
    for f in range(fmax + 1):
        P = 3 ** f
        px, py, pz = P & 0xffffffff, (P >> 32) & 0xffffffff, P >> 64
        plo, pmid, phi, a, SH = Ints("plo pmid phi a SH")
        pre = [And(0 <= v, v < 2 ** 32) for v in (plo, pmid, phi, a, SH)] + [a + SH < 2 ** 28]
        r = IM.seed_shard_trajectory(plo, pmid, phi, a, SH, px, py, pz)
        R = IM.val128(*r)
        prove(f"3 seed_shard_trajectory f={f}: == (a + SHARD_HIGH) 3^f + p", pre,
              R == (a + SH) * P + plo + 2 ** 32 * pmid + 2 ** 64 * phi, func="seed_shard_trajectory",
              pre_text="a + SHARD_HIGH < 2^28, p < 2^96, power = 3^f", pre_src="read_start cu:314-315; f = offset+g <= 55",
              logic=None)


def start_props(Ms):
    for M in Ms:
        base = BitVec("base", 64)
        lo, mid, hi = BitVec("lo", 32), BitVec("mid", 32), BitVec("hi", 32)
        suffix, SH = BitVec("suffix", 32), BitVec("SH", 32)
        pre = [ULE(1, base), ULT(base, BitVecVal(1, 64) << M), ULT(suffix, 1 << 10), ULT(SH, (1 << 28) - (1 << 10))]
        h = ZeroExt(64, suffix + SH)
        S = ZeroExt(32, base) + (h << M)                               # 96-bit start base + h 2^M
        st = make_shard_start(base, lo, mid, hi, suffix, SH, M)
        prove(f"3 make_shard_start M={M} == base + h 2^M", pre, Concat(st[2], st[1], st[0]) == S,
              func="make_shard_start", pre_text="base < 2^M, suffix < 2^10, SHARD_HIGH < 2^28 - 2^10",
              pre_src="records; read_start cu:315")
        less = shard_minus_one(base, lo, mid, hi)
        number = Concat(hi, mid, lo)
        prove(f"3 shard_minus_one M={M}: base-1, number-1 exact", [ULE(1, base), number != 0],
              And(less[0] == base - 1, Concat(less[3], less[2], less[1]) == number - 1, ULT(less[0], base)),
              func="shard_minus_one", pre_text="base >= 1, number >= 1",
              pre_src="search1 induction sieve prunes even bases at k=1 (cu:1219); number = T^M(base)+1 >= 1")
        d = make_shard_start(less[0], less[1], less[2], less[3], suffix, SH, M)
        back = shard_state_start(d)
        prove(f"3 shard_state_start(make_shard_start(shard_minus_one(p))) == make_shard_start(p) M={M}", pre,
              Concat(back[2], back[1], back[0]) == Concat(st[2], st[1], st[0]), func="shard_state_start",
              pre_text="as make_shard_start, base >= 1", pre_src="L307 limit.descent")


def merge_activation(Ms):
    for M in Ms:
        base, high = BitVec("base", 128), BitVec("high", 128)
        s = base + (high << M)
        gpu = Or(high != 0, Not(ULT(base, 64)))                        # L314 high != 0 || !merge.small (L287)
        cpu = UGE(s, 64)                                               # cu:1549 merge = base(=start) >= 64
        prove(f"3 merge exits on (GPU L314) <=> start >= 64 (CPU search3 cu:1549), M={M}",
              [ULE(1, base), ULT(base, BitVecVal(1, 128) << M), ULT(high, 1 << 28)], gpu == cpu, func="seed_shard_state",
              pre_text="1 <= base < 2^M, high < 2^28", pre_src="-", expect="PROVED" if M >= 6 else "COUNTEREXAMPLE",
              show={"base": base, "high": high})


def window_props():
    for narrow in (True, False):
        for J2bit in (28,):  # window mode: J2 in bit 28 (prune_tables.cuh L139)
            n = words()
            L = tuple(BitVec("l" + s, 32) for s in ("lo", "mid", "hi"))
            cur, nxt = BitVec("cur", 32), BitVec("next", 32)
            res, q = window_exit(n, L, cur, nxt, narrow, bvv(1 << J2bit, 32))
            N = words128(*n)
            LV = ZeroExt(32, Concat(L[2], L[1], L[0]))
            # CPU search3 (cu:1578-1581): q = merge ? window_shift(e, next) : 0, merge = s >= 64, limit = s - 1
            qs = LShR(nxt, 29)
            ws = If(qs != 0, qs, If((cur & (1 << J2bit)) != 0, bvv(1, 32), bvv(0, 32)))
            qcpu = If(UGE(LV + 1, 64), ws, bvv(0, 32))
            pre = [n[3] == 0] if narrow else []
            prove(f"3 window_exit<{str(narrow).lower()}> == ((n >> q) < s - 1) with the CPU's q", pre,
                  And(q == qcpu, res == ULT(LShR(N, ZeroExt(96, qcpu)), LV)), func="window_exit",
                  pre_text="n.top == 0" if narrow else "all", pre_src="narrow: L379 guard (see 2e)" if narrow else "-")


if __name__ == "__main__":
    reset_results()
    less_props()
    below_props()
    window_props()
    merge_activation(list(range(2, 9)) + [22, 40, 62])
    start_props(list(range(2, 63)))
    add_shifted_props(list(range(22, 63)))
    seed_props()
