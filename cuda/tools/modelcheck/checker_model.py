"""Integer-valued transcriptions of tools/cert_gpu.cuh (u128 = Int in [0, 2^128), every
operation that can wrap reduced mod 2^128 as C does). Line numbers cite cert_gpu.cuh."""
from z3 import And, Or, Not, If, IntVal
from int_model import u128, shr, P128, P64, MAXODD, c_step, mod_const, T_int


def inverse_host(d):
    """L377-381, exact u128 arithmetic in Python."""
    x = d
    for _ in range(7):
        x = (x * ((2 - d * x) % P128)) % P128
    return x


INV3, INV9, INV81 = inverse_host(3), inverse_host(9), inverse_host(81)


def merge_pm(x, n):
    """L124-130. Returns (result, y)."""
    r3 = mod_const(x, 3)
    y = u128(2 * u128(u128(x - 2) * INV3) + 1)                # L126
    ok, t = c_step(y)                                         # L128-129
    res = And(r3 == 2, Not(Or(y == 0, y >= n)), ok, t == x)   # L125, L127, L129
    return res, y


def merge_j2(x, n):
    """L132-140. Returns (result, n1)."""
    r9 = mod_const(x, 9)
    q = u128(u128(u128(x - 8) * INV9) + 1)                    # L134
    n1 = u128(4 * q - 1)                                      # L136
    ok1, t1 = c_step(n1)                                      # L139
    ok2, t2 = c_step(t1)
    res = And(r9 == 8, shr(q, 126) == 0, Not(Or(n1 == 0, n1 >= n)), ok1, ok2, t2 == x)  # L133-139
    return res, n1


def merge_oee_prefix(x, n):
    """L143-146: the tests before the loops (the loops can only turn true into false)."""
    m = shr(x, 1)                                             # L145
    return And(x % 2 == 1, x >= 3, m < n), m                  # L144, L146


def merge_oee_case(x, n, l):
    """L143-154 for the case trailing_ones(x) == l (constant). Returns (result, m, a, b)."""
    pre_ok, m = merge_oee_prefix(x, n)
    a, b = x, m
    oks = []
    for _ in range(l):                                        # L149
        ok, a = c_step(a)
        oks.append(ok)
    low2 = (a % (2 ** 32)) % 4 == 0                           # L150 (u32(a) & 3) == 0
    ok1, a = c_step(a)                                        # L151
    ok2, a = c_step(a)
    oks2 = [ok1, ok2]
    for _ in range(l + 1):                                    # L152
        ok, b = c_step(b)
        oks2.append(ok)
    res = And(pre_ok, *oks, low2, *oks2, a == b)              # L153
    return res, m


def far_bound(n):
    """L158-161."""
    a = u128(2 * n + 1)
    b = u128(shr(u128(u128(9 * u128(n + 1)) + 3), 2) - 1)
    return If(a > b, a, b), a, b


def preimage_ok(n):
    """L170-190. Returns (result, [(cond_i, m_i, back_i)])."""
    mods, res, shift, sub, back = (3, 9, 81), (2, 4, 10), (1, 3, 6), (1, 5, 73), (1, 3, 6)
    inv = (INV3, INV9, INV81)
    r81 = mod_const(n, 81)                                    # L174
    terms = []
    for i in range(3):
        guard = Not(n > shr(P128 - 1 - sub[i], shift[i]))     # L177 (~u128(0) - sub) >> shift
        num = u128(u128(n * 2 ** shift[i]) - sub[i])          # L178
        m = u128(num * inv[i])                                # L182
        t = m
        oks = []
        for _ in range(back[i]):                              # L186
            ok, t = c_step(t)
            oks.append(ok)
        cond = And(r81 % mods[i] == res[i], guard, m != 0, m < n, *oks, t == n)  # L176, L183, L187
        terms.append((cond, m, back[i]))
    return Or(*[c for c, _, _ in terms]), terms


def T_pow(x, k):
    for _ in range(k):
        x = T_int(x)
    return x
