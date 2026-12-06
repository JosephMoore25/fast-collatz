"""Property 6: lemmas for a planned faster checker (Int = unbounded integers unless stated)."""
import sys
import time
from common import *
from z3 import Int, Ints, IntVal
import int_model as IM
import checker_model as CM

T = IM.T_int


def residues():
    x = Int("x")
    for m, inv2 in ((9, 5), (81, 41)):
        assert (2 * inv2) % m == 1
        prove(f"6a x even => (x/2) mod {m} == {inv2}*(x mod {m}) mod {m}", [x >= 0, x % 2 == 0],
              (x / 2) % m == (inv2 * (x % m)) % m, func="residue update", pre_text="x >= 0 integer (all 128-bit x)",
              pre_src="-", logic=None)
        prove(f"6a x odd => ((3x+1)/2) mod {m} == {inv2}*(3*(x mod {m})+1) mod {m}", [x >= 0, x % 2 == 1],
              ((3 * x + 1) / 2) % m == (inv2 * (3 * (x % m) + 1)) % m, func="residue update",
              pre_text="x >= 0 odd integer (any 3x+1, so in particular 3x+1 < 2^128)", pre_src="-", logic=None)
    # For the checker's own code this composes with mc_checker.py: mod_const<m>(x) == x mod m and
    # step() ok => x' == T(x) (both proved for every u128 x). (A single z3 query stating the
    # composite on u128 did not finish in 25 min, so it is not run.)


def oee():
    u, t, y, j, w4 = Ints("u t y j w4")
    # closed form T^l(2^l y - 1) = 3^l y - 1: base l = 0 trivial; step: with u = 2^l y,
    # T(2u - 1) = 3u - 1, i.e. T^(l+1)(2^(l+1) y - 1) = T^l(2^l (3y) - 1) = 3^l (3y) - 1.
    prove("6b closed form, induction step: T(2u - 1) == 3u - 1 (u >= 1)", [u >= 1], T(2 * u - 1) == 3 * u - 1,
          func="OEE closed form", pre_text="u >= 1", pre_src="-", logic=None)
    # 3^l mod 4 alternates 1, 3
    prove("6b 3^l mod 4: t = 1 mod 4 => 3t = 3 mod 4, t = 3 mod 4 => 3t = 1 mod 4", [t >= 1],
          And(Implies(t % 4 == 1, (3 * t) % 4 == 3), Implies(t % 4 == 3, (3 * t) % 4 == 1)),
          func="OEE closed form", pre_text="t >= 1", pre_src="-", logic=None)
    # 3^l y - 1 = 0 mod 4 <=> (l even ? y : 3y) = 1 mod 4, with 3^l = 4j + c, c in {1, 3}; w4 = j*y
    for c, nm in ((1, "l even"), (3, "l odd")):
        P_y = 4 * w4 + c * y               # = (4j + c) y with w4 = j y
        prove(f"6b {nm}: 3^l y - 1 = 0 mod 4 <=> {'y' if c == 1 else '3y'} = 1 mod 4", [y >= 1],
              ((P_y - 1) % 4 == 0) == ((c * y) % 4 == 1), func="OEE closed form", pre_text="y >= 1, w4 = j y any",
              pre_src="-", logic=None)
    # merge: x = 2^l y - 1 (l >= 1, y odd), Y = 3^(l-1) y (odd): T^(l-1)(m) = Y - 1 = w (m = (x-1)/2 =
    # 2^(l-1) y - 1, closed form), T^l(x) = 3Y - 1 = z; z = 0 mod 4 => T^2(w) == T^2(z)
    Y = Int("Y")
    prove("6b merge: Y odd, z = 3Y-1 = 0 mod 4 => T^2(Y-1) == T^2(3Y-1)", [Y >= 1, Y % 2 == 1, (3 * Y - 1) % 4 == 0],
          T(T(Y - 1)) == T(T(3 * Y - 1)), func="OEE merge", pre_text="Y odd >= 1", pre_src="-", logic=None)
    # unrolled per l with y symbolic (unbounded): T^l(2^l y - 1) == 3^l y - 1
    for l in range(1, 65):
        yv = Int("y")
        x = 2 ** l * yv - 1
        for _ in range(l):
            x = T(x)
        prove(f"6b unrolled l={l}: T^l(2^l y - 1) == 3^l y - 1, y odd unbounded", [yv >= 1, yv % 2 == 1],
              x == 3 ** l * yv - 1, func="OEE closed form", pre_text="y odd", pre_src="-", logic=None,
              timeout_ms=120000)
    # exhaustive
    t0 = time.time()
    bad = 0
    count = 0
    for x in range(3, 1 << 22, 2):
        l = ((x + 1) & -(x + 1)).bit_length() - 1
        yy = (x + 1) >> l
        a = x
        for _ in range(l):
            a = (3 * a + 1) // 2 if a & 1 else a // 2
        if a != 3 ** l * yy - 1:
            bad += 1
        cond = a % 4 == 0
        if cond != ((yy if l % 2 == 0 else 3 * yy) % 4 == 1):
            bad += 1
        if cond:
            count += 1
            m = (x - 1) // 2
            b = m
            for _ in range(l + 1):
                b = (3 * b + 1) // 2 if b & 1 else b // 2
            a2 = a // 4
            if b != a2:
                bad += 1
    note_result("6b OEE closed form, mod-4 test and T^(l+1)(m) == T^(l+2)(x): every odd 3 <= x < 2^22",
                "PROVED" if bad == 0 else "COUNTEREXAMPLE", func="OEE", pre_text="odd 3 <= x < 2^22",
                pre_src="exhaustive", time_s=time.time() - t0, note=f"{count} merging x, {bad} failures")


def filters():
    x, n = Ints("x n")
    base = [x >= 0, n >= 1]
    prove("6c pm: x = 2 mod 3 => ((2x-1)/3 < n <=> x <= floor(3n/2))", base + [x % 3 == 2],
          ((2 * x - 1) / 3 < n) == (x <= (3 * n) / 2), func="merge_pm filter", pre_text="x = 2 mod 3, n >= 1",
          pre_src="-", logic=None)
    prove("6c j2: x = 8 mod 9 => (4(x+1)/9 - 1 < n <=> x + 1 <= 9 floor(n/4))", base + [x % 9 == 8],
          (4 * ((x + 1) / 9) - 1 < n) == (x + 1 <= 9 * (n / 4)), func="merge_j2 filter", pre_text="x = 8 mod 9",
          pre_src="-", logic=None)
    prove("6c j2 (no residue): 4(x+1) < 9(n+1) <=> x < ceil(9(n+1)/4) - 1", base,
          (4 * (x + 1) < 9 * (n + 1)) == (x < (9 * (n + 1) + 3) / 4 - 1), func="merge_j2 filter",
          pre_text="x >= 0", pre_src="-", logic=None)
    prove("6c oee: x odd => ((x-1)/2 < n <=> x < 2n + 1)", base + [x % 2 == 1],
          ((x - 1) / 2 < n) == (x < 2 * n + 1), func="merge_oee filter", pre_text="x odd", pre_src="-", logic=None)
    # with the checker's code: a true merge implies the bound, so skipping above it discards nothing
    xc, nc = Ints("xc nc")
    dom = [xc >= 0, xc < 2 ** 128, nc >= 1, nc < 2 ** 128]
    pm, _ = CM.merge_pm(xc, nc)
    j2, _ = CM.merge_j2(xc, nc)
    oe, _ = CM.merge_oee_prefix(xc, nc)
    prove("6c merge_pm(x, n) true => x <= floor(3n/2)", dom + [pm], xc <= (3 * nc) / 2, func="merge_pm",
          pre_text="all u128", pre_src="-", logic=None)
    prove("6c merge_j2(x, n) true => x + 1 <= 9 floor(n/4)", dom + [j2], xc + 1 <= 9 * (nc / 4), func="merge_j2",
          pre_text="all u128", pre_src="-", logic=None)
    prove("6c merge_oee(x, n) true => x < 2n + 1", dom + [oe], xc < 2 * nc + 1, func="merge_oee",
          pre_text="all u128", pre_src="-", logic=None)
    bound = If(2 * nc + 1 > 9 * (nc / 4), 2 * nc + 1, 9 * (nc / 4))
    prove("6c tight far bound: x >= max(2n+1, 9 floor(n/4)) => no merge (far_bound's b = ceil(9(n+1)/4)-1 >= 9 floor(n/4))",
          dom + [xc >= bound], And(Not(pm), Not(j2), Not(oe), (9 * (nc + 1) + 3) / 4 - 1 >= 9 * (nc / 4)),
          func="closes_at", pre_text="all u128", pre_src="-", logic=None)


if __name__ == "__main__":
    reset_results()
    residues()
    filters()
    oee()
