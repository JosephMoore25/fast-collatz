"""Randomized differential test: diff_solver.cpp (host copy of the shard72_gpu.cuh word code)
against Python big integers. Usage: python diff_solver.py [scale]   (scale 1.0 ~ 1.2e6 cases)."""
import os
import random
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
EXE = os.path.join(HERE, "build", "diff_solver.exe")
SCALE = float(sys.argv[1]) if len(sys.argv) > 1 else 1.0
rng = random.Random(20261206)
M32 = 0xffffffff


def T(x):
    return (3 * x + 1) >> 1 if x & 1 else x >> 1


def words(n):
    return [(n >> (32 * i)) & M32 for i in range(4)]


def val(ws):
    return sum(w << (32 * i) for i, w in enumerate(ws))


SPECIAL_WORDS = [0, 1, 2, 0x7fffffff, 0x80000000, 0xfffffffe, 0xffffffff, 0x55555555, 0xaaaaaaaa]


def rand128(maxv=None, lo=0):
    """Mixture: random bit length, all-ones words, word-boundary +/- small, trailing-ones patterns."""
    hi = (1 << 128) if maxv is None else maxv
    for _ in range(100):
        k = rng.random()
        if k < 0.35:
            v = rng.getrandbits(rng.randint(1, 128))
        elif k < 0.5:
            v = val([rng.choice(SPECIAL_WORDS) for _ in range(4)])
        elif k < 0.65:
            e = rng.choice([32, 64, 96, rng.randint(1, 127)])
            v = (1 << e) + rng.randint(-3, 3)
        elif k < 0.8:   # trailing ones / zeros
            a = rng.randint(0, 40)
            v = (rng.getrandbits(rng.randint(0, 120)) << (a + 1)) | ((1 << a) - 1)
            if rng.random() < 0.5:
                v <<= rng.randint(0, 40)
        elif k < 0.9 and maxv is not None:
            v = hi - rng.randint(1, 1 << rng.randint(1, 40))
        else:
            v = rng.getrandbits(128)
        v %= (1 << 128)
        if lo <= v < hi:
            return v
    return rng.randrange(lo, hi)


def run(cmds):
    p = subprocess.run([EXE], input="\n".join(cmds) + "\n", capture_output=True, text=True)
    if p.returncode != 0:
        raise RuntimeError(p.stderr)
    return p.stdout.split("\n")


stats = {}
failures = []


def check(name, ok, detail, expected_fail=False):
    s = stats.setdefault(name, [0, 0, 0])
    s[0] += 1
    if not ok:
        if expected_fail:
            s[2] += 1
        else:
            s[1] += 1
            if len(failures) < 50:
                failures.append((name, detail))


def ref_pair(n, C, CHECK):
    a = 0
    while a < 8 and (n >> a) & 1:
        a += 1
    x = n
    for _ in range(a):
        x = T(x)
    cut = 0
    if CHECK and x + 1 >= 1 << C:
        cut, x = 1, 1
    b = 0
    while b < 31 and not (x >> b) & 1:
        b += 1
    for _ in range(b):
        x = T(x)
    return x, cut, a + b


def test_pair(count):
    for C in (97, 100, 106, 110, 123):
        for CHECK in (0, 1):
            dom = (1 << 136) // 3 ** 8 if CHECK else 3 ** 8 << (C - 18)
            cmds, ins = [], []
            for i in range(count):
                n = rand128(dom - 1) if i % 3 else rand128(1 << (C - 10)) if not CHECK else rand128(dom - 1, lo=(1 << (C - 10)))
                ctzv = rng.randint(0, 1)
                w = words(n)
                cmds.append("pair %x %x %x %x %x %x %x 0" % (C, CHECK, ctzv, *w))
                ins.append(n)
            out = run(cmds)
            for n, line in zip(ins, out):
                r = [int(t, 16) for t in line.split()]
                x, cut, st = ref_pair(n, C, CHECK)
                ok = val(r[:4]) == x and r[4] == cut and r[5] == st
                check(f"pair C={C} CHECK={CHECK}", ok, (hex(n), line, hex(x), cut, st))


def jump_table(K):
    tab = []
    for r in range(1 << K):
        v, f = r, 0
        for _ in range(K):
            if v & 1:
                v, f = (3 * v + 1) // 2, f + 1
            else:
                v //= 2
        tab.append(v | (f << 24))
    return tab


def narrow_bits(K):
    return 96 + K - (3 ** K).bit_length()


def test_jump(count):
    for K in (8, 13, 15):
        tab = jump_table(K)
        GN = narrow_bits(K)
        for C in (97, 100, 106, 110, 123):
            G = C - 10
            for narrow in (0, 1):
                bound = 1 << (GN if narrow else G)
                cmds, ins = [], []
                for _ in range(count):
                    n = rand128(bound)
                    e = tab[n & ((1 << K) - 1)] | (rng.randint(0, 15) << 28)   # any flag bits
                    cmds.append("jump %x %x %x %x %x %x %x" % (K, narrow, e, *words(n)))
                    ins.append(n)
                out = run(cmds)
                for n, line in zip(ins, out):
                    r = val([int(t, 16) for t in line.split()])
                    x = n
                    for _ in range(K):
                        x = T(x)
                    ok = r == x and (x + 1 < (1 << C) if not narrow else x < 1 << 96)
                    check(f"jump K={K} {'narrow' if narrow else 'wide'} C={C}", ok, (hex(n), line, hex(x)))
                if narrow:
                    break   # the narrow domain does not depend on C


def test_below(count):
    Gs = sorted({C - 10 for C in (97, 100, 106, 110, 123)} | {narrow_bits(K) for K in (8, 13, 15)})
    for G in Gs:
        cmds, ins = [], []
        for _ in range(count):
            k = rng.random()
            if k < 0.3:
                n = (1 << G) + rng.randint(-2, 2)
            elif k < 0.5:
                n = rng.getrandbits(G - 32) | (rng.getrandbits(128 - G - 32 if G + 32 < 128 else 1) << (G + 32))
            else:
                n = rand128()
            n %= 1 << 128
            cmds.append("below %x %x %x %x %x" % (G, *words(n)))
            ins.append(n)
        out = run(cmds)
        for n, line in zip(ins, out):
            got = int(line, 16) == 1
            want = n < 1 << G
            expected = G == 96 or (G < 96 and n >= 1 << (G + 32))
            check(f"shard_below<{G}>", got == want, (hex(n), got), expected_fail=expected)


def test_less(count):
    cmds, ins = [], []
    for _ in range(count):
        n = rand128()
        if rng.random() < 0.3:
            l = n + rng.randint(-2, 2)
        else:
            l = rand128()
        l %= 1 << 96
        if rng.random() < 0.5:
            n %= 1 << 96
        cmds.append("less %x %x %x %x %x %x %x" % (*words(n), *words(l)[:3]))
        ins.append((n, l))
    out = run(cmds)
    for (n, l), line in zip(ins, out):
        a, b = (int(t, 16) for t in line.split())
        check("shard_less", a == (n < l), (hex(n), hex(l), line))
        check("shard_less3 (n < 2^96)" if n < 1 << 96 else "shard_less3 (n >= 2^96: precondition violated)",
              b == (n < l), (hex(n), hex(l), line), expected_fail=n >= 1 << 96)


def test_start(count):
    cmds, ins = [], []
    for _ in range(count):
        M = rng.choice(list(range(2, 63)) + [22, 40, 62, 62])
        base = rng.choice([1, 2, (1 << M) - 1, rng.randrange(1, 1 << M)])
        suffix = rng.choice([0, 1, 1023, rng.randrange(1024)])
        SH = rng.choice([0, (1 << 28) - (1 << 10) - 1, rng.randrange((1 << 28) - (1 << 10))])
        number = rng.choice([1, 2, 1 << 32, 1 << 64, (1 << 96) - 1, rng.randrange(1, 1 << 96)])
        w = words(number)
        cmds.append("start %x %x %x %x %x %x %x %x" % (M, base & M32, base >> 32, w[0], w[1], w[2], suffix, SH))
        ins.append((M, base, suffix, SH, number))
    out = run(cmds)
    for (M, base, suffix, SH, number), line in zip(ins, out):
        r = [int(t, 16) for t in line.split()]
        h = suffix + SH
        s = base + (h << M)
        ok1 = val(r[0:3]) == s
        ok2 = (r[3] | r[4] << 32) == base - 1 and val(r[5:8]) == number - 1
        ok3 = val(r[8:11]) == s - 1
        ok4 = (r[11] | r[12] << 32) == s & ((1 << 64) - 1)
        check("make_shard_start", ok1, (M, base, suffix, SH, line))
        check("shard_minus_one", ok2, (M, base, number, line))
        check("make_shard_start(shard_minus_one) == start - 1", ok3, (M, base, line))
        check("shard_state_start round trip (low 64 bits; hi word passed through)", ok4, (M, base, line))


def test_seed(count):
    cmds, ins = [], []
    for _ in range(count):
        f = rng.randint(0, 55)
        P = 3 ** f
        SH = rng.choice([0, rng.randrange(1 << 28)])
        a = rng.randrange((1 << 28) - SH) if rng.random() < 0.8 else (1 << 28) - SH - 1
        p = rng.choice([0, (1 << 96) - 1, rng.getrandbits(96), rng.getrandbits(rng.randint(1, 96))])
        pw = words(p)
        cmds.append("seed %x %x %x %x %x %x %x %x" % (pw[0], pw[1], pw[2], a, SH, P & M32, (P >> 32) & M32, P >> 64))
        ins.append((f, a, SH, p))
    out = run(cmds)
    for (f, a, SH, p), line in zip(ins, out):
        check("seed_shard_trajectory", val([int(t, 16) for t in line.split()]) == (a + SH) * 3 ** f + p, (f, a, SH, p, line))


def test_addsh(count):
    cmds, ins = [], []
    for _ in range(count):
        M = rng.randint(22, 62)
        b = rng.choice([1, (1 << M) - 1, rng.randrange(1, 1 << M)])
        high = rng.choice([0, 1, (1 << 28) - 1, rng.randrange(1 << 28)])
        if rng.random() < 0.5:
            SHIFT, base, v, spec = M + 1, 2 * b + 1, high, 2 * (b + (high << M)) + 1
        else:
            SHIFT, base, v, spec = M - 2, 9 * (b >> 2), 9 * high, 9 * ((b + (high << M)) // 4)
        cmds.append("addsh %x %x %x %x" % (SHIFT, base & M32, base >> 32, v))
        ins.append((SHIFT, base, v, spec))
    out = run(cmds)
    for (SHIFT, base, v, spec), line in zip(ins, out):
        r = val([int(t, 16) for t in line.split()])
        check("add_shifted (oee / j2 limits)", r == base + (v << SHIFT) == spec, (SHIFT, base, v, line))


def test_window(count):
    cmds, ins = [], []
    for _ in range(count):
        narrow = rng.randint(0, 1)
        n = rand128(1 << 96) if narrow else rand128()
        lim = rng.choice([rng.randrange(70), rand128(1 << 96)])
        cur, nxt = rng.getrandbits(32), rng.getrandbits(32)
        cmds.append("window %x %x %x %x %x %x %x %x %x %x" % (narrow, cur, nxt, *words(n), *words(lim)[:3]))
        ins.append((narrow, cur, nxt, n, lim))
    out = run(cmds)
    for (narrow, cur, nxt, n, lim), line in zip(ins, out):
        q = nxt >> 29 or (1 if cur & (1 << 28) else 0)
        if lim + 1 < 64:
            q = 0                                         # search3: merge = s >= 64
        check("window_exit (vs search3 (n >> q) < s - 1)", int(line, 16) == ((n >> q) < lim), (narrow, cur, nxt, hex(n), lim))


def demo_narrow_bug():
    """shard_step's narrow branch (L379-407) on a state the 4-word code can reach at C >= 121."""
    lines = []
    K = 13
    GN = narrow_bits(K)
    tab = jump_table(K)
    for n in ((1 << 120) + 12345, (1 << 122) + (1 << 87) + 5, (7 << 120) + rng.getrandbits(88)):
        w = words(n)
        g = run(["below %x %x %x %x %x" % (GN, *w)])[0]
        e = tab[n & ((1 << K) - 1)]
        out = run(["jump %x 1 %x %x %x %x %x" % (K, e, *w)])[0]
        r = val([int(t, 16) for t in out.split()])
        x = n
        for _ in range(K):
            x = T(x)
        lim = (1 << 86) - 2       # a start's descent limit s - 1 (s < 2^86)
        l3 = run(["less %x %x %x %x %x %x %x" % (*words(r), *words(lim)[:3])])[0].split()[1]
        lines.append(f"  n = {hex(n)}: shard_below<{GN}> = {g}; narrow jump gives {hex(r)}, T^{K}(n) = {hex(x)}; "
                     f"shard_less3(result, 2^86-2) = {l3} (true answer: {int(x < lim)})")
    return lines


if __name__ == "__main__":
    t0 = time.time()
    c = lambda k: max(10, int(k * SCALE))
    test_pair(c(40000))
    test_jump(c(12000))
    test_below(c(15000))
    test_less(c(100000))
    test_start(c(60000))
    test_seed(c(60000))
    test_addsh(c(60000))
    test_window(c(60000))
    total = sum(s[0] for s in stats.values())
    print(f"differential test: {total} cases in {time.time() - t0:.1f} s")
    for k, (nc, bad, exp) in stats.items():
        print(f"  {k:60s} {nc:8d} cases  {bad:6d} unexpected mismatches  {exp:6d} expected (precondition violated)")
    for f in failures[:20]:
        print("  FAIL", f)
    print("Demonstration of the narrow-guard gap (K = 13, C >= 121):")
    for l in demo_narrow_bug():
        print(l)
    sys.exit(1 if any(s[1] for s in stats.values()) else 0)
