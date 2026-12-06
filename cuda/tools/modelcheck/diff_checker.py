"""Randomized differential test of a Python mirror of tools/cert_gpu.cuh (u128 = masked ints;
no 64-bit C++ compiler with unsigned __int128 is available here) against exact big-integer facts.
Usage: python diff_checker.py [scale]"""
import random
import sys
import time

SCALE = float(sys.argv[1]) if len(sys.argv) > 1 else 1.0
rng = random.Random(61206)
M128 = (1 << 128) - 1
M64 = (1 << 64) - 1
MAXODD = (0x5555555555555555 << 64) | 0x5555555555555554


def T(x):
    return (3 * x + 1) >> 1 if x & 1 else x >> 1


# ---- mirror (line numbers: tools/cert_gpu.cuh) ----
def step(x):                                    # L83-92
    if x & 1:
        if x > MAXODD:
            return False, x
        return True, (x + (x >> 1) + 1) & M128
    return True, x >> 1


def ffsll(v):
    return (v & -v).bit_length() if v else 0


def ctz128(x):                                  # L93-96
    lo = x & M64
    return (ffsll(lo) - 1) & 0xffffffff if lo else (64 + ((ffsll(x >> 64) - 1) & 0xffffffff)) & 0xffffffff


def trailing_ones(x):                           # L114
    return ctz128(~x & M128)


def mod_const(x, m):                            # L116-120
    p64 = (M64 % m + 1) % m
    return ((((x >> 64) % m) * p64 + (x & M64) % m) & M64) % m


def inverse(d):                                 # L377-381
    x = d
    for _ in range(7):
        x = (x * ((2 - d * x) & M128)) & M128
    return x


INV3, INV9, INV81 = inverse(3), inverse(9), inverse(81)


def merge_pm(x, n):                             # L124-130
    if mod_const(x, 3) != 2:
        return False, None
    y = (2 * (((x - 2) & M128) * INV3 & M128) + 1) & M128
    if y == 0 or y >= n:
        return False, y
    ok, t = step(y)
    return ok and t == x, y


def merge_j2(x, n):                             # L132-140
    if mod_const(x, 9) != 8:
        return False, None
    q = ((((x - 8) & M128) * INV9 & M128) + 1) & M128
    if q >> 126:
        return False, None
    n1 = (4 * q - 1) & M128
    if n1 == 0 or n1 >= n:
        return False, n1
    ok1, t = step(n1)
    ok2, t = step(t) if ok1 else (False, t)
    return ok1 and ok2 and t == x, n1


def merge_oee(x, n):                            # L143-154
    if not (x & 1) or x < 3:
        return False, None, None
    m = x >> 1
    if m >= n:
        return False, m, None
    l = trailing_ones(x)
    a, b = x, m
    for _ in range(l):
        ok, a = step(a)
        if not ok:
            return False, m, l
    if (a & 0xffffffff) & 3:
        return False, m, l
    for _ in range(2):
        ok, a = step(a)
        if not ok:
            return False, m, l
    for _ in range(l + 1):
        ok, b = step(b)
        if not ok:
            return False, m, l
    return a == b, m, l


def far_bound(n):                               # L158-161
    a = (2 * n + 1) & M128
    b = ((((9 * ((n + 1) & M128)) & M128) + 3 & M128) // 4 - 1) & M128
    return a if a > b else b


def closes_at(x, n, far):                       # L162-167
    if x < n:
        return True
    if x >= far:
        return False
    r9 = mod_const(x, 9)
    return (r9 % 3 == 2 and merge_pm(x, n)[0]) or (r9 == 8 and merge_j2(x, n)[0]) or merge_oee(x, n)[0]


def preimage_ok(n):                             # L170-190
    mods, res, shift, sub, back = (3, 9, 81), (2, 4, 10), (1, 3, 6), (1, 5, 73), (1, 3, 6)
    inv = (INV3, INV9, INV81)
    r81 = mod_const(n, 81)
    for i in range(3):
        if r81 % mods[i] != res[i]:
            continue
        if n > (M128 - sub[i]) >> shift[i]:
            continue
        num = ((n << shift[i]) & M128) - sub[i] & M128
        m = num * inv[i] & M128
        if m == 0 or m >= n:
            continue
        t, ok = m, True
        j = 0
        while j < back[i] and ok:
            ok, t = step(t)
            j += 1
        if ok and t == n:
            return True, (m, back[i])
    return False, None


# ---- tests ----
stats = {}
fails = []


def check(name, ok, detail):
    s = stats.setdefault(name, [0, 0])
    s[0] += 1
    if not ok:
        s[1] += 1
        if len(fails) < 30:
            fails.append((name, detail))


def r128(maxbits=128):
    k = rng.random()
    if k < 0.4:
        return rng.getrandbits(rng.randint(1, maxbits))
    if k < 0.6:
        e = rng.randint(1, maxbits - 1)
        return ((1 << e) + rng.randint(-4, 4)) & M128
    if k < 0.7:
        return (MAXODD + rng.randint(-4, 4)) & M128
    if k < 0.85:
        a = rng.randint(0, 100)
        return ((rng.getrandbits(rng.randint(0, 120)) << (a + 1)) | ((1 << a) - 1)) & M128
    return rng.getrandbits(maxbits)


def tz(x):
    return (x & -x).bit_length() - 1


def _unused_oee_exact(x, n):
    """Exact OEE relation: x odd >= 3, l trailing ones, T^l(x) = 0 mod 4, m = (x-1)/2 < n."""
    if not (x & 1) or x < 3:
        return False
    l = tz(x + 1)
    a = x
    for _ in range(l):
        a = T(a)
    return a % 4 == 0 and (x - 1) // 2 < n and 3 * x + 1 < (1 << 128) * 2 ** 0  # rough, refined by caller


def main():
    t0 = time.time()
    c = lambda k: max(10, int(k * SCALE))
    for _ in range(c(200000)):
        x = r128()
        ok, nx = step(x)
        check("step: false <=> odd and 3x+1 >= 2^128", ok == (not (x & 1 and 3 * x + 1 >= 1 << 128)), hex(x))
        if ok:
            check("step: x' == T(x)", nx == T(x), hex(x))
        if x:
            check("ctz128 == tz (x != 0)", ctz128(x) == tz(x), hex(x))
        if x != M128:
            check("trailing_ones == trailing ones (x != 2^128-1)", trailing_ones(x) == tz(x + 1), hex(x))
        for m in (3, 9, 81):
            check(f"mod_const<{m}>", mod_const(x, m) == x % m, hex(x))
    check("ctz128(0) == 63 (documented, not 128)", ctz128(0) == 63, "")
    for d, inv in ((3, INV3), (9, INV9), (81, INV81)):
        check("inverse(d) * d == 1 mod 2^128", d * inv & M128 == 1, d)
    # merges: x near the filter boundaries of n
    for _ in range(c(150000)):
        nb = rng.choice([20, 40, 64, 86, 86, 100, 124])
        n = max(2, rng.getrandbits(rng.randint(2, nb)))
        k = rng.random()
        if k < 0.25:
            x = 3 * n // 2 + rng.randint(-6, 6)
        elif k < 0.5:
            x = 9 * (n // 4) + rng.randint(-12, 6)
        elif k < 0.7:
            x = 2 * n + rng.randint(-6, 6)
        elif k < 0.85:
            x = rng.randrange(1, 3 * n)
        else:
            x = r128()
        x &= M128
        if x == 0:
            x = 1
        pm, y = merge_pm(x, n)
        if pm:
            check("merge_pm sound: 1 <= y < n, T(y) == x", 1 <= y < n and T(y) == x, (hex(x), hex(n)))
        if x % 3 == 2 and 3 * ((2 * x - 1) // 3) + 1 < 1 << 128:
            yy = (2 * x - 1) // 3
            check("merge_pm complete", pm == (1 <= yy < n), (hex(x), hex(n)))
        j2, n1 = merge_j2(x, n)
        if j2:
            check("merge_j2 sound: 1 <= n1 < n, T^2(n1) == x", 1 <= n1 < n and T(T(n1)) == x, (hex(x), hex(n)))
        if x % 9 == 8 and x < 1 << 126:
            nn = 4 * (x + 1) // 9 - 1
            check("merge_j2 complete", j2 == (1 <= nn < n), (hex(x), hex(n)))
        oe, m, l = merge_oee(x, n)
        if oe:
            a, b = x, m
            for _ in range(l + 2):
                a = T(a)
            for _ in range(l + 1):
                b = T(b)
            check("merge_oee sound: 1 <= m < n, T^(l+1)(m) == T^(l+2)(x)", 1 <= m < n and a == b and 2 * m + 1 == x,
                  (hex(x), hex(n)))
        if x & 1 and x >= 3 and x < 1 << 120:
            ll = tz(x + 1)
            a, fits = x, True
            for _ in range(ll):
                fits &= not (a & 1 and 3 * a + 1 >= 1 << 128)   # step() refuses such a step
                a = T(a)
            if fits:   # (the remaining steps only shrink or stay below the odd run's peak)
                check("merge_oee complete (x < 2^120, odd run fits in 128 bits)",
                      oe == (a % 4 == 0 and (x - 1) // 2 < n), (hex(x), hex(n)))
        if n <= (2 ** 128 - 4) // 9 - 1:
            far = far_bound(n)
            check("far_bound == max(2n+1, ceil(9(n+1)/4)-1)", far == max(2 * n + 1, -(-9 * (n + 1) // 4) - 1), hex(n))
            if x >= far:
                check("x >= far => no merge", not (pm or j2 or oe), (hex(x), hex(n)))
            # tight bound of 6c
            if x >= max(2 * n + 1, 9 * (n // 4)):
                check("x >= max(2n+1, 9 floor(n/4)) => no merge", not (pm or j2 or oe), (hex(x), hex(n)))
            check("closes_at == (x < n or some merge)", closes_at(x, n, far) == (x < n or pm or j2 or oe), (hex(x), hex(n)))
    for _ in range(c(150000)):
        n = r128() if rng.random() < 0.3 else rng.getrandbits(rng.randint(2, 90))
        k = rng.random()
        if k < 0.6:
            md, rs = rng.choice([(3, 2), (9, 4), (81, 10)])
            n = (n - n % md + rs) & M128
        ok, w = preimage_ok(n)
        if ok:
            m, back = w
            t = m
            for _ in range(back):
                t = T(t)
            check("preimage_ok sound: 1 <= m < n, T^j(m) == n", 1 <= m < n and t == n, hex(n))
        if 81 < n < 1 << 120 and (n % 3 == 2 or n % 9 == 4 or n % 81 == 10):
            check("preimage_ok complete (n in a sieve class, 81 < n < 2^120)", ok, hex(n))
    total = sum(v[0] for v in stats.values())
    print(f"checker differential test: {total} checks in {time.time() - t0:.1f} s")
    for k, (nc, bad) in stats.items():
        print(f"  {k:70s} {nc:8d} checks {bad:6d} failures")
    for f in fails[:20]:
        print("  FAIL", f)
    sys.exit(1 if any(v[1] for v in stats.values()) else 0)


if __name__ == "__main__":
    main()
