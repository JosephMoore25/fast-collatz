"""Line-by-line z3 transcriptions of work/shard72_gpu.cuh (the solver kernel's word code).

Every z3 line carries the source line it mirrors ("L<nn>"). Words are 32-bit BitVecs, u64
temporaries are 64-bit BitVecs, so u32/u64 wrap-around is modelled exactly.
"""
from common import *

THREE = [3 ** i for i in range(17)]


def shard_ctz(x, variant=0):
    # L99-105 shard_ctz, x != 0
    if variant == 1:
        return bvv(31, 32) - clz32(x & (bvv(0, 32) - x))      # L101 31 - __clz(x & (0u - x))
    return ffs32(x) - 1                                        # L103 __ffs(x) - 1


def shard_pair(n, C, CHECK, a_case, cutoff_in, ctz_variant=0):
    """L163-193 shard_pair<CHECK>. n = (lo, mid, hi, top). The table lookup m = 3^a is done for
    the case a == a_case (the caller asserts a == a_case). Returns (n', cutoff', a, b)."""
    lo, mid, hi, top = n
    U = 1 << (C - 96)                                          # U32LARGENUMBERCUTOFF (cu:204)
    a = shard_ctz(~lo | bvv(1 << 8, 32), ctz_variant)          # L167
    m = bvv(THREE[a_case], 32)                                 # L168 shard_three_power(a), a == a_case
    x0 = funnelshift_r(lo, mid, a)                             # L169
    x1 = funnelshift_r(mid, hi, a)                             # L170
    x2 = funnelshift_r(hi, top, a)                             # L171
    x3 = LShR(top, a)                                          # L172 (a <= 8)
    lo64 = u64(x0) * u64(m) + u64(m - 1)                       # L173
    mid64 = u64(x1) * u64(m) + LShR(lo64, 32)                  # L174
    hi64 = u64(x2) * u64(m) + LShR(mid64, 32)                  # L175
    nlo, nmid, nhi = lo32(lo64), lo32(mid64), lo32(hi64)       # L176
    ntop = x3 * m + lo32(LShR(hi64, 32))                       # L176 (u32 wrap)
    cut = cutoff_in
    if CHECK:
        outer = UGE(ntop, bvv(U - 1, 32))                      # L179
        inner = Or(UGE(ntop, bvv(U, 32)), (nlo & nmid & nhi) == bvv(0xffffffff, 32))  # L180
        fire = And(outer, inner)
        cut = If(fire, bvv(1, 32), cutoff_in)                  # L181
        nlo = If(fire, bvv(1, 32), nlo)                        # L182
        nmid = If(fire, bvv(0, 32), nmid)
        nhi = If(fire, bvv(0, 32), nhi)
        ntop = If(fire, bvv(0, 32), ntop)
    else:
        fire = None
    b = shard_ctz(nlo | bvv(1 << 31, 32), ctz_variant)         # L187
    rlo = funnelshift_r(nlo, nmid, b)                          # L188
    rmid = funnelshift_r(nmid, nhi, b)                         # L189
    rhi = funnelshift_r(nhi, ntop, b)                          # L190
    rtop = LShR(ntop, b)                                       # L191 (b <= 31)
    return (rlo, rmid, rhi, rtop), cut, a, b, (nlo, nmid, nhi, ntop)


def shard_below(n, G):
    # L155-160 shard_below<G>
    lo, mid, hi, top = n
    assert 64 < G < 128                                        # L157
    if G <= 96:
        return funnelshift_r(hi, top, bvv(G - 64, 32)) == 0   # L158
    return LShR(top, bvv(G - 96, 32)) == 0                     # L159


def sub_borrow_chain(a_words, b_words):
    """sub.cc / subc.cc chain: returns the final borrow (0/1) as a 1-bit BV."""
    cf = bvv(0, 33)
    for i, (x, y) in enumerate(zip(a_words, b_words)):
        d = ZeroExt(1, x) - ZeroExt(1, y) - cf                 # a - (b + CF) in 33 bits
        cf = ZeroExt(32, Extract(32, 32, d))                   # borrow out
    return Extract(0, 0, cf)


def shard_less(n, limit):
    # L139-151: sub.cc lo; subc.cc mid; subc.cc hi; subc.cc top-0; subc.u32 %0,0,0 (= -CF)
    lo, mid, hi, top = n
    llo, lmid, lhi = limit
    bor = sub_borrow_chain([lo, mid, hi, top], [llo, lmid, lhi, bvv(0, 32)])
    borrow = bvv(0, 32) - ZeroExt(31, bor)                     # L146 subc.u32 %0, 0, 0
    return borrow != 0                                         # L150


def shard_less3(n, limit):
    # L344-355
    lo, mid, hi, top = n
    llo, lmid, lhi = limit
    bor = sub_borrow_chain([lo, mid, hi], [llo, lmid, lhi])
    borrow = bvv(0, 32) - ZeroExt(31, bor)                     # L350
    return borrow != 0                                         # L354


def jump_value(e):
    return e & bvv((1 << 24) - 1, 32)                          # prune_tables.cuh L141


def jump_odd(e):
    return LShR(e, 24) & 15                                    # prune_tables.cuh L142


def jump4(n, e, K, f_case):
    """L412-421: the four-word K-step jump; m = slot_power(e) = 3^jump_odd(e) (case f_case)."""
    lo, mid, hi, top = n
    m = bvv(THREE[f_case], 32)                                 # L412 slot_power -> shard_three_power(jump_odd(s))
    c = jump_value(e)                                          # L413
    x0 = funnelshift_r(lo, mid, bvv(K, 32))                    # L414
    x1 = funnelshift_r(mid, hi, bvv(K, 32))                    # L415
    x2 = funnelshift_r(hi, top, bvv(K, 32))                    # L416
    x3 = LShR(top, bvv(K, 32))                                 # L417
    lo64 = u64(x0) * u64(m) + u64(c)                           # L418
    mid64 = u64(x1) * u64(m) + LShR(lo64, 32)                  # L419
    hi64 = u64(x2) * u64(m) + LShR(mid64, 32)                  # L420
    return (lo32(lo64), lo32(mid64), lo32(hi64), x3 * m + lo32(LShR(hi64, 32)))  # L421


def jump3(n, e, K, f_case):
    """L381-390: the narrow (three-word) jump; n.top is neither read nor written."""
    lo, mid, hi, top = n
    m = bvv(THREE[f_case], 32)                                 # L381
    c = jump_value(e)                                          # L382
    x0 = funnelshift_r(lo, mid, bvv(K, 32))                    # L383
    x1 = funnelshift_r(mid, hi, bvv(K, 32))                    # L384
    x2 = LShR(hi, bvv(K, 32))                                  # L385
    lo64 = u64(x0) * u64(m) + u64(c)                           # L386
    mid64 = u64(x1) * u64(m) + LShR(lo64, 32)                  # L387
    nlo = lo32(lo64)                                           # L388
    nmid = lo32(mid64)                                         # L389
    nhi = x2 * m + lo32(LShR(mid64, 32))                       # L390
    return (nlo, nmid, nhi, top)                               # top untouched


def jump_narrow_bits(K):
    # L333-339
    p = 3 ** K
    width = p.bit_length()
    return 96 + K - width


def make_shard_start(base64, lo, mid, hi, suffix, SHARD_HIGH, M):
    # L107-111 (prefix.lo/mid/hi unused)
    h = suffix + SHARD_HIGH                                    # L108
    low = base64 | (ZeroExt(32, h) << M)                       # L109
    return (lo32(low), hi32(low), lo32(LShR(ZeroExt(32, h), 64 - M)))  # L110


def shard_minus_one(base64, lo, mid, hi):
    # L118-122
    borrow_mid = If(lo == 0, bvv(1, 32), bvv(0, 32))           # L119
    borrow_hi = If(And(borrow_mid != 0, mid == 0), bvv(1, 32), bvv(0, 32))  # L120
    return (base64 - 1, lo - 1, mid - borrow_mid, hi - borrow_hi)  # L121


def seed_shard_trajectory(plo, pmid, phi, a, SHARD_HIGH, px, py, pz):
    # L124-130
    a = a + SHARD_HIGH                                         # L125
    lo = u64(a) * u64(px) + u64(plo)                           # L126
    mid = u64(a) * u64(py) + u64(pmid) + LShR(lo, 32)          # L127
    hi = u64(a) * u64(pz) + u64(phi) + LShR(mid, 32)           # L128
    return (lo32(lo), lo32(mid), lo32(hi), lo32(LShR(hi, 32)))  # L129


def add_shifted(base64, v, SHIFT):
    # L291-299
    assert SHIFT < 64                                          # L293
    low = ZeroExt(32, v) << SHIFT                              # L294
    high = LShR(ZeroExt(32, v), (64 - SHIFT) % 64) if SHIFT else bvv(0, 64)  # L295
    s = base64 + low                                           # L296
    top = high + If(ULT(s, low), bvv(1, 64), bvv(0, 64))       # L297
    return (lo32(s), hi32(s), lo32(top))                       # L298


def shard_state_start(d):
    # L512-520
    dlo, dmid, dhi = d
    low = ((ZeroExt(32, dmid) << 32) | ZeroExt(32, dlo)) + 1   # L518
    return (lo32(low), hi32(low), dhi)                         # L519


def window_shift(entry, nxt, J2):
    # prune_tables.cuh L151-154
    q = LShR(nxt, 29)
    return If(q != 0, q, If((entry & J2) != 0, bvv(1, 32), bvv(0, 32)))


def window_exit(n, limit, current, nxt, narrow, J2):
    # L360-370
    lo, mid, hi, top = n
    llo, lmid, lhi = limit
    q = window_shift(current, nxt, J2)                         # L363
    q = If(And((lhi | lmid) == 0, ULT(llo, 63)), bvv(0, 32), q)  # L364
    shifted = (funnelshift_r(lo, mid, q), funnelshift_r(mid, hi, q),       # L365
               LShR(hi, q) if narrow else funnelshift_r(hi, top, q),       # L366
               bvv(0, 32) if narrow else LShR(top, q))                     # L367
    if narrow:
        return shard_less3(shifted, limit), q                  # L368
    return shard_less(shifted, limit), q                       # L369
