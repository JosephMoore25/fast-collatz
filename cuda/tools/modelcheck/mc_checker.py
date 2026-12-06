"""Property 5: the independent checker tools/cert_gpu.cuh."""
import sys
import time
from common import *
from z3 import Int, Ints, IntVal
import int_model as IM
import checker_model as CM

L = int(sys.argv[1]) if len(sys.argv) > 1 else 11     # merge_oee bounded unroll: l = 1..L
# (l = 12 did not finish: z3 ran > 20 min past its 300 s timeout; all l follow by composition)


def u128var(name):
    v = Int(name)
    return v, And(0 <= v, v < 2 ** 128)


def step_props():
    x, cx = u128var("x")
    ok, nx = IM.c_step(x)
    prove("5 step: returns false <=> (x odd and 3x+1 >= 2^128)", [cx],
          ok == Not(And(x % 2 == 1, 3 * x + 1 >= 2 ** 128)), func="step (L83-92)", pre_text="all u128 x",
          pre_src="-", logic=None)
    prove("5 step: returns true => x' == T(x) exactly", [cx, ok], nx == IM.T_int(x), func="step (L83-92)",
          pre_text="all u128 x", pre_src="-", logic=None)


def ctz_props():
    x = BitVec("x", 128)
    lo, hi = Extract(63, 0, x), Extract(127, 64, x)
    c = If(lo != 0, ffs64(lo) - 1, 64 + (ffs64(hi) - 1))                 # L93-96
    prove("5 ctz128(x) == trailing zeros, x != 0", [x != 0], c == ctz_n(x, 128), func="ctz128 (L93-96)",
          pre_text="x != 0", pre_src="steps() L100 returns before x == 0; merge_oee: x odd")
    prove("5 ctz128(0) (informative: returns 63, not 128)", [x == 0], c == 128, func="ctz128 (L93-96)",
          pre_text="x == 0", pre_src="-", expect="COUNTEREXAMPLE", show={"ctz128(0)": c})
    nx = ~x
    lo, hi = Extract(63, 0, nx), Extract(127, 64, nx)
    t = If(lo != 0, ffs64(lo) - 1, 64 + (ffs64(hi) - 1))                 # L114 trailing_ones = ctz128(~x)
    prove("5 trailing_ones(x) == trailing ones, x != 2^128-1", [x != BitVecVal(-1, 128)], t == ctz_n(~x, 128),
          func="trailing_ones (L114)", pre_text="x != 2^128 - 1",
          pre_src="merge_oee: x = 2^128-1 fails step() in the first loop iteration (x > 0x55..54)")


def mod_props():
    x, cx = u128var("x")
    for m in (3, 9, 81):
        prove(f"5 mod_const<{m}>(x) == x mod {m}", [cx], IM.mod_const(x, m) == x % m, func="mod_const (L116-120)",
              pre_text="all u128 x", pre_src="-", logic=None)


def inverse_props():
    for d, inv in ((3, CM.INV3), (9, CM.INV9), (81, CM.INV81)):
        ok = (d * inv) % 2 ** 128 == 1
        note_result(f"5 inverse({d}) (7 Newton steps, host) * {d} == 1 mod 2^128 [inv = {hex(inv)}]",
                    "PROVED" if ok else "COUNTEREXAMPLE", func="inverse (L377-381)", pre_text="d = 3, 9, 81",
                    pre_src="Context::init L402", note="exact u128 arithmetic")
    # all odd d (64-bit): 6 Newton steps from x = d already give 192 >= 128 correct bits; check symbolic odd d
    # on 128 bits by the Newton lemma: d x = 1 mod 2^k => d x (2 - d x) = 1 mod 2^2k (k = 3 -> 6 -> ... -> 192)
    d, x, k2 = Ints("d x k2")
    # with e = d x - 1 divisible by K: d x (2 - d x) - 1 = -(e^2), divisible by K^2. Linear form: e = K t.
    t = Int("t")
    for K in (8, 64, 2 ** 12, 2 ** 24, 2 ** 48, 2 ** 96):
        e = K * t
        prove(f"5 Newton lemma: dx = 1 + {K}t => dx(2-dx) - 1 = -(K t)^2 divisible by K^2 (K={K})", [],
              ((1 + e) * (2 - (1 + e)) - 1) == -(e * e), func="inverse (L377-381)", pre_text="any integer t",
              pre_src="-", logic=None)


def far_props():
    n, cn = u128var("n")
    far, a, b = CM.far_bound(n)
    NMAX = (2 ** 128 - 4) // 9 - 1          # 9(n+1) + 3 <= 2^128 - 1
    pre = [cn, n >= 1, n <= NMAX]
    ceil94 = (9 * (n + 1) + 3) / 4
    prove("5 far_bound: no wrap, far == max(2n+1, ceil(9(n+1)/4) - 1)", pre,
          And(a == 2 * n + 1, b == ceil94 - 1, far == If(2 * n + 1 > ceil94 - 1, 2 * n + 1, ceil94 - 1)),
          func="far_bound (L158-161)", pre_text=f"1 <= n <= (2^128-4)/9 - 1", pre_src="starts n < 2^86 (cu:314)",
          logic=None)
    prove("5 far_bound wraps just above the domain (informative)", [cn, n == NMAX + 1],
          b == ceil94 - 1, func="far_bound (L158-161)", pre_text="n = (2^128-4)/9", pre_src="-",
          expect="COUNTEREXAMPLE", logic=None, show={"n": n, "b": b})
    # Completeness of the skip in closes_at (L164): x >= far => no merge function can return true.
    x, cxx = u128var("x")
    pm, y = CM.merge_pm(x, n)
    j2, n1 = CM.merge_j2(x, n)
    oee_pre, m = CM.merge_oee_prefix(x, n)
    prove("5 far_bound: x >= far(n) => merge_pm, merge_j2, merge_oee all false (skip loses nothing)",
          pre + [cxx, x >= far], And(Not(pm), Not(j2), Not(oee_pre)), func="closes_at (L162-167)",
          pre_text="1 <= n <= (2^128-4)/9 - 1, all u128 x", pre_src="-", logic=None,
          show={"n": n, "x": x})
    # and the precise claims of the task: x >= far => (2x-1)/3 >= n, (x-1)/2 >= n, 4(x+1)/9 - 1 >= n (real division)
    prove("5 far_bound: x >= far => 2x-1 >= 3n, x-1 >= 2n, 4(x+1) >= 9(n+1)", pre + [cxx, x >= far],
          And(2 * x - 1 >= 3 * n, x - 1 >= 2 * n, 4 * (x + 1) >= 9 * (n + 1)), func="far_bound (L158-161)",
          pre_text="as above", pre_src="-", logic=None)


def merge_soundness():
    x, cx = u128var("x")
    n, cn = u128var("n")
    pm, y = CM.merge_pm(x, n)
    prove("5 merge_pm true => 1 <= y < n and T(y) == x", [cx, cn, pm], And(y >= 1, y < n, IM.T_int(y) == x),
          func="merge_pm (L124-130)", pre_text="all u128 x, n", pre_src="-", logic=None)
    j2, n1 = CM.merge_j2(x, n)
    prove("5 merge_j2 true => 1 <= n1 < n and T^2(n1) == x", [cx, cn, j2],
          And(n1 >= 1, n1 < n, CM.T_pow(n1, 2) == x), func="merge_j2 (L132-140)", pre_text="all u128 x, n",
          pre_src="-", logic=None)
    # merge_oee: case l = trailing ones of x (lemma: trailing_ones() is exact for x != 2^128-1; for that x
    # the first step fails). Bounded unroll l = 1..L here; all l by composition (see REPORT).
    for l in range(1, L + 1):
        t0 = time.time()
        res, m = CM.merge_oee_case(x, n, l)
        has_l = And(x % 2 ** l == 2 ** l - 1, (x / 2 ** l) % 2 == 0)
        prove(f"5 merge_oee true (l={l}) => 1 <= m < n and T^(l+1)(m) == T^(l+2)(x)", [cx, cn, has_l, res],
              And(m >= 1, m < n, CM.T_pow(m, l + 1) == CM.T_pow(x, l + 2)), func="merge_oee (L143-154)",
              pre_text=f"trailing ones(x) = {l}", pre_src="-", logic=None, timeout_ms=300000)
    pre_ok, m = CM.merge_oee_prefix(x, n)
    prove("5 merge_oee prefix: x odd, x >= 3, m = x>>1 < n => 1 <= m = (x-1)/2 < n", [cx, cn, pre_ok],
          And(m >= 1, m < n, 2 * m + 1 == x), func="merge_oee (L143-154)", pre_text="all", pre_src="-", logic=None)


def preimage_soundness():
    n, cn = u128var("n")
    res, terms = CM.preimage_ok(n)
    for i, (cond, m, back) in enumerate(terms):
        prove(f"5 preimage_ok branch {i} (back={back}) true => 1 <= m < n and T^{back}(m) == n", [cn, cond],
              And(m >= 1, m < n, CM.T_pow(m, back) == n), func="preimage_ok (L170-190)", pre_text="all u128 n",
              pre_src="-", logic=None)
    # completeness (informative): every n = 2 mod 3, 4 mod 9, 10 mod 81 below 2^120, n > 1, is accepted
    for (r, md) in ((2, 3), (4, 9), (10, 81)):
        prove(f"5 preimage_ok accepts every n = {r} mod {md}, {md} < n < 2^120 (completeness)",
              [cn, n % md == r, n > md, n < 2 ** 120], res, func="preimage_ok (L170-190)",
              pre_text=f"n = {r} mod {md}", pre_src="-", logic=None)


if __name__ == "__main__":
    reset_results()
    step_props()
    ctz_props()
    mod_props()
    inverse_props()
    far_props()
    preimage_soundness()
    merge_soundness()
