"""Property 1: shard_pair<CHECK> (shard72_gpu.cuh L163-193).

The pair is straight-line code: [L167 a = ctz] -> [L168-184 odd run + cutoff] -> [L187-191 even run].
It is proved in three lemmas that compose literally (each consumes the previous one's output):
  1a (BV)  L167: a = shard_ctz(~lo | 1<<8) == min(trailing ones of n, 8), for every n.
  1b (Int, per C, CHECK, a): L168-184 give exactly T^a(n) (a odd steps, each input odd) with no
           lost carry, and the cutoff fires exactly when T^a(n) + 1 >= 2^C.
             CHECK=false domain: n + 1 <= 3^8 2^(C-18); proves T^a(n) + 1 < 2^C (the omitted test
               could not fire) and n < 2^(C-10) => T^a(n) + 1 <= 3^8 2^(C-18) (so the 2nd pair of a
               checkpoint is in the domain again; the even run only lowers n).
             CHECK=true domain: n + 1 <= floor(2^136 / 3^8) (~2^123.32), which holds for every caller
               (n < 2^123, see REPORT.md).
  1c (BV)  L187-191: for every 128-bit state x, the result is x >> b with b = min(trailing zeros, 31)
           (= b even T-steps, since the low b bits are 0), and steps += a + b counts T-steps.
"""
import sys
import time
from common import *
from z3 import BoolVal, Int, Ints
import int_model as IM
from solver_model import shard_ctz

Cs = [int(c) for c in (sys.argv[1].split(",") if len(sys.argv) > 1 else "97,100,106,110,123".split(","))]


def lemma_a():
    lo = BitVec("lo", 32)
    a = shard_ctz(~lo | bvv(1 << 8, 32))                               # L167
    spec = bvv(0, 32)
    allones = None
    for i in range(8):
        bit = Extract(i, i, lo) == 1
        allones = bit if allones is None else And(allones, bit)
        spec = spec + If(allones, bvv(1, 32), bvv(0, 32))
    prove("1a shard_pair L167: a == min(trailing ones(n), 8)", [], a == spec, func="shard_pair",
          pre_text="all n", pre_src="-")
    a1 = shard_ctz(~lo | bvv(1 << 8, 32), 1)
    prove("1a' same with ARU_SHARD_CTZ=1 (31 - clz(x & -x))", [], a1 == spec, func="shard_ctz",
          pre_text="all n", pre_src="-")


def lemma_c():
    lo, mid, hi, top = (BitVec(s, 32) for s in ("lo", "mid", "hi", "top"))
    X = words128(lo, mid, hi, top)
    b = shard_ctz(lo | bvv(1 << 31, 32))                              # L187
    r = (funnelshift_r(lo, mid, b), funnelshift_r(mid, hi, b),        # L188, L189
         funnelshift_r(hi, top, b), LShR(top, b))                     # L190, L191
    bs = bvv(0, 32)
    allz = None
    for i in range(31):
        bit = Extract(i, i, X) == 0
        allz = bit if allz is None else And(allz, bit)
        bs = bs + If(allz, bvv(1, 32), bvv(0, 32))
    lowzero = (X & ((bvv(1, 128) << ZeroExt(96, bs)) - 1)) == 0
    prop = And(b == bs, words128(*r) == LShR(X, ZeroExt(96, bs)), lowzero)
    prove("1c shard_pair L187-191: n >> b, b == min(tz(n), 31), low b bits zero (b even T-steps)",
          [], prop, func="shard_pair", pre_text="all 128-bit states", pre_src="-")
    # ARU_SHARD_CTZ = 1 gives the same b
    b1 = shard_ctz(lo | bvv(1 << 31, 32), 1)
    prove("1c' L187 with ARU_SHARD_CTZ=1", [], b1 == bs, func="shard_ctz", pre_text="all", pre_src="-")


def lemma_funnel():
    """The Int model's split form of __funnelshift_r, lo div 2^s + (hi mod 2^s) 2^(32-s), equals the
    intrinsic's definition. Proved on 64-bit vectors, where div 2^s / mod 2^s / * 2^(32-s) / + are
    LShR / mask / shl / add and the 64-bit width shows the sum does not wrap (so the Int operations,
    which are these BV operations on in-range values, compute the same number). z3's LIA core
    needed > 100 s per shift for the same identity stated on Ints."""
    lo, hi = BitVec("lo", 32), BitVec("hi", 32)
    for sh in range(32):
        literal = ZeroExt(32, funnelshift_r(lo, hi, bvv(sh, 32)))
        split = LShR(ZeroExt(32, lo), sh) + ((ZeroExt(32, hi) & ((1 << sh) - 1)) << (32 - sh)) if sh else ZeroExt(32, lo)
        prove(f"1f funnelshift_r == lo div 2^s + (hi mod 2^s) 2^(32-s) (no wrap), s={sh}", [],
              And(literal == split, ULT(split, BitVecVal(1, 64) << 32)), func="int_model",
              pre_text="all words", pre_src="-")


def odd_case(C, CHECK, a, dom_hi=None, expect="PROVED", tag=""):
    ws = [IM.word(s) for s in ("lo", "mid", "hi", "top")]
    n = tuple(w for w, _ in ws)
    pre = [c for _, c in ws]
    cin = Int("cin")
    N = IM.val128(*n)
    # case a: min(trailing ones, 8) == a  (lemma 1a links this to the code's ctz)
    k = Int("k")                       # n = 2^(a+1) k + 2^a - 1 (bit a clear) or 2^8 k + 255
    pre.append(k >= 0)
    pre.append(N == (2 ** (a + 1) * k + 2 ** a - 1 if a < 8 else 256 * k + 255))
    (rlo, rmid, rhi, rtop), cut, fire = IM.pair_odd(n, C, CHECK, a, cin)
    R = IM.val128(rlo, rmid, rhi, rtop)
    x = N
    obl = []
    for i in range(a):
        obl.append(x % 2 == 1)                                        # step i is an odd T-step
        x = (3 * x + 1) / 2
    v = x
    fire_s = v + 1 >= 2 ** C
    if CHECK:
        bound = dom_hi if dom_hi is not None else (1 << 136) // 3 ** 8
        pre.append(N + 1 <= bound)
        prop = And(R == If(fire_s, 1, v), cut == If(fire_s, 1, cin), *obl)
        ptxt = "n + 1 <= floor(2^136/3^8)" if dom_hi is None else f"n + 1 <= {hex(bound)}"
        src = "shard_step L440-444 / shard_checkpoint L205-206: n < 2^123 at every call (REPORT.md sec. 4)"
    else:
        bound = 3 ** 8 << (C - 18)
        pre.append(N + 1 <= bound)
        prop = And(R == v, Not(fire_s), Implies(N < 2 ** (C - 10), v + 1 <= bound), *obl)
        ptxt = "n + 1 <= 3^8 2^(C-18)"
        src = "shard_checkpoint L201-203: shard_below<C-10> (n < 2^(C-10)); 2nd pair: bound from 1st"
    show = {"lo": n[0], "mid": n[1], "hi": n[2], "top": n[3], "code": R, "spec": v}
    return prove(f"1b shard_pair<{str(CHECK).lower()}> odd run C={C} a={a}{tag}", pre, prop,
                 func="shard_pair", pre_text=ptxt + f", a={a}", pre_src=src, expect=expect,
                 logic=None, show=show)


if __name__ == "__main__":
    reset_results()
    lemma_a()
    lemma_c()
    lemma_funnel()
    for C in Cs:
        for CHECK in (False, True):
            t0 = time.time()
            for a in range(9):
                odd_case(C, CHECK, a)
    # Tightness of CUTOFFPOWER <= 123: at C = 124 the states n + 1 < 2^124 that a cutoff test lets
    # through overflow 128 bits in the a = 8 case (hypothetical build; the code static_asserts C <= 123).
    odd_case(124, True, 8, dom_hi=1 << 124, expect="COUNTEREXAMPLE", tag=" (C=124, n+1 <= 2^124: tightness)")
    # And the exact domain is tight: one more than floor(2^136/3^8) admits an overflow? (informative)
    odd_case(123, True, 8, dom_hi=(1 << 136) // 3 ** 8 + 2 ** 8, expect="COUNTEREXAMPLE",
             tag=" (domain + 2^8: tightness of floor(2^136/3^8))")
