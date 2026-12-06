"""Integer-valued (linear integer arithmetic) transcriptions of the arithmetic-heavy word code.

Why a second model: bit-blasting the 32x32->64 multiplications and proving they agree with a
wide product (multiplier re-association) times out in z3's SAT core even for m = 27 (see
REPORT.md). In linear integer arithmetic with constant multipliers the same identity is
proved in well under a second. The semantics are still exact: every u32 / u64 / u128 value is
an Int in [0, 2^w), and every C operation whose result can wrap is reduced mod 2^w exactly as
C does (u32(x) = x mod 2^32, x >> s = x div 2^s, ...). Shift amounts must be constants: the
callers case-split on them (a, K, q) and prove separately, on bit-vectors, which case the
word code's own ctz selects.
"""
from z3 import Int, Ints, And, Or, Not, If, Implies, IntVal

P32 = 2 ** 32
P64 = 2 ** 64
P128 = 2 ** 128


def word(name):
    v = Int(name)
    return v, And(0 <= v, v < P32)


def u32(x):
    return x % P32


def u64(x):
    return x % P64


def u128(x):
    return x % P128


def shr(x, s):
    return x / (2 ** s) if s else x


def funnelshift_r_literal(lo, hi, s):
    """low 32 bits of (hi:lo) >> (s & 31), s a Python constant: the literal definition."""
    s &= 31
    return u32(shr(hi * P32 + lo, s))


def funnelshift_r(lo, hi, s):
    """The same for words lo, hi in [0, 2^32): lo >> s | (hi mod 2^s) << (32 - s). The two forms are
    proved equal for every s in mc_pair.py (lemma 1f); this one is far easier for the LIA solver."""
    s &= 31
    if s == 0:
        return lo
    return lo / (2 ** s) + (hi % (2 ** s)) * (2 ** (32 - s))


def val128(lo, mid, hi, top):
    return lo + P32 * mid + P64 * hi + P32 * P64 * top


# ---- shard72_gpu.cuh -------------------------------------------------------------------------
def pair_odd(n, C, CHECK, a, cutoff_in):
    """shard72_gpu.cuh L168-184 for the case a (constant); returns ((lo,mid,hi,top), cutoff)."""
    lo, mid, hi, top = n
    U = 1 << (C - 96)                                         # U32LARGENUMBERCUTOFF
    m = 3 ** a                                                # L168 shard_three_power(a)
    x0 = funnelshift_r(lo, mid, a)                            # L169
    x1 = funnelshift_r(mid, hi, a)                            # L170
    x2 = funnelshift_r(hi, top, a)                            # L171
    x3 = shr(top, a)                                          # L172
    lo64 = u64(x0 * m + (m - 1))                              # L173
    mid64 = u64(x1 * m + shr(lo64, 32))                       # L174
    hi64 = u64(x2 * m + shr(mid64, 32))                       # L175
    nlo, nmid, nhi = u32(lo64), u32(mid64), u32(hi64)         # L176
    ntop = u32(x3 * m + u32(shr(hi64, 32)))           # L176 x3 * m + u32(hi >> 32), u32 wrap
    cut = cutoff_in
    fire = None
    if CHECK:
        allones = And(nlo == P32 - 1, nmid == P32 - 1, nhi == P32 - 1)   # L180 (lo & mid & hi) == ~0u
        fire = And(ntop >= U - 1, Or(ntop >= U, allones))     # L179-180
        cut = If(fire, 1, cutoff_in)                          # L181
        nlo = If(fire, 1, nlo)                                # L182 n = {1, 0, 0, 0}
        nmid = If(fire, 0, nmid)
        nhi = If(fire, 0, nhi)
        ntop = If(fire, 0, ntop)
    return (nlo, nmid, nhi, ntop), cut, fire


def jump4(n, K, f, c):
    """L412-421: four-word jump with m = 3^f (case f) and c = jump_value(e)."""
    lo, mid, hi, top = n
    m = 3 ** f                                                # L412
    x0 = funnelshift_r(lo, mid, K)                            # L414
    x1 = funnelshift_r(mid, hi, K)                            # L415
    x2 = funnelshift_r(hi, top, K)                            # L416
    x3 = shr(top, K)                                          # L417
    lo64 = u64(x0 * m + c)                                    # L418
    mid64 = u64(x1 * m + shr(lo64, 32))                       # L419
    hi64 = u64(x2 * m + shr(mid64, 32))                       # L420
    return (u32(lo64), u32(mid64), u32(hi64), u32(u32(x3 * m) + u32(shr(hi64, 32))))  # L421


def jump3(n, K, f, c):
    """L381-390: narrow jump; n.top is neither read nor written."""
    lo, mid, hi, top = n
    m = 3 ** f                                                # L381
    x0 = funnelshift_r(lo, mid, K)                            # L383
    x1 = funnelshift_r(mid, hi, K)                            # L384
    x2 = shr(hi, K)                                           # L385
    lo64 = u64(x0 * m + c)                                    # L386
    mid64 = u64(x1 * m + shr(lo64, 32))                       # L387
    return (u32(lo64), u32(mid64), u32(u32(x2 * m) + u32(shr(mid64, 32))), top)  # L388-390


def seed_shard_trajectory(plo, pmid, phi, a, SH, px, py, pz):
    """L124-130 with the power words px, py, pz constants (case f)."""
    a = u32(a + SH)                                           # L125
    lo = u64(a * px + plo)                                    # L126
    mid = u64(a * py + pmid + shr(lo, 32))                    # L127
    hi = u64(a * pz + phi + shr(mid, 32))                     # L128
    return (u32(lo), u32(mid), u32(hi), u32(shr(hi, 32)))     # L129


# ---- tools/cert_gpu.cuh ----------------------------------------------------------------------
MAXODD = (0x5555555555555555 << 64) | 0x5555555555555554


def c_step(x):
    """cert_gpu.cuh L83-92. Returns (ok, x')."""
    odd = x % 2 == 1                                          # L84
    ok = Or(Not(odd), Not(x > MAXODD))                        # L86
    nx = If(odd, u128(u128(x + shr(x, 1)) + 1), shr(x, 1))    # L87 / L89
    return ok, nx


def mod_const(x, m):
    """cert_gpu.cuh L116-120."""
    p64 = ((P64 - 1) % m + 1) % m                             # L118 (~0ull % m + 1) % m
    hi = shr(x, 64) % P64                                     # u64(x >> 64)
    lo = x % P64                                              # u64(x)
    return u64(u64((hi % m) * p64) + lo % m) % m              # L119


def T_int(x):
    return If(x % 2 == 1, (3 * x + 1) / 2, x / 2)
