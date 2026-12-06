// Host re-implementation of the word-level code of work/shard72_gpu.cuh (copied function bodies,
// CUDA intrinsics emulated with their documented semantics), driven by diff_solver.py, which
// compares every answer with Python big-integer arithmetic. Reads one command per line on stdin,
// writes one answer line per command. All numbers in hex.
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <cstdlib>

typedef uint32_t u32;
typedef uint64_t u64;

static u32 __funnelshift_r(u32 lo, u32 hi, u32 shift) {
    const u64 v = (u64(hi) << 32) | lo;
    return u32(v >> (shift & 31));
}
static u32 __ffs(u32 x) { return u32(__builtin_ffs(int(x))); }
static u32 __clz(u32 x) { return x ? u32(__builtin_clz(x)) : 32; }

static const u32 THREEPOWERS[17] = {1, 3, 9, 27, 81, 243, 729, 2187, 6561, 19683, 59049, 177147, 531441,
                                    1594323, 4782969, 14348907, 43046721};

struct T4 { u32 lo, mid, hi, top; };
struct S3 { u32 lo, mid, hi; };

static int CTZV = 0;
static u32 shard_ctz(u32 x) { return CTZV == 1 ? 31 - __clz(x & (0u - x)) : __ffs(x) - 1; }

// shard_pair<CHECK>, L163-193, with U32LARGENUMBERCUTOFF = 1 << (C - 96)
static void shard_pair(T4& n, u32& cutoff, u32* steps, bool CHECK, u32 C) {
    const u32 U32LARGENUMBERCUTOFF = 1u << (C - 96);
    const u32 a = shard_ctz(~n.lo | (1u << 8));
    const u32 m = THREEPOWERS[a];
    const u32 x0 = __funnelshift_r(n.lo, n.mid, a);
    const u32 x1 = __funnelshift_r(n.mid, n.hi, a);
    const u32 x2 = __funnelshift_r(n.hi, n.top, a);
    const u32 x3 = n.top >> a;
    const u64 lo = u64(x0) * m + (m - 1);
    const u64 mid = u64(x1) * m + (lo >> 32);
    const u64 hi = u64(x2) * m + (mid >> 32);
    n = {u32(lo), u32(mid), u32(hi), x3 * m + u32(hi >> 32)};
    if (CHECK && n.top >= U32LARGENUMBERCUTOFF - 1) {
        if (n.top >= U32LARGENUMBERCUTOFF || (n.lo & n.mid & n.hi) == ~0u) {
            cutoff = 1;
            n = {1, 0, 0, 0};
        }
    }
    const u32 b = shard_ctz(n.lo | (1u << 31));
    n.lo = __funnelshift_r(n.lo, n.mid, b);
    n.mid = __funnelshift_r(n.mid, n.hi, b);
    n.hi = __funnelshift_r(n.hi, n.top, b);
    n.top >>= b;
    if (steps) *steps += a + b;
}

static bool shard_below(const T4& n, u32 G) {
    if (G <= 96) return __funnelshift_r(n.hi, n.top, G - 64) == 0;
    return (n.top >> (G - 96)) == 0;
}

static bool shard_less(const T4& n, S3 l) { // borrow of the 4-word n - limit
    u64 d = u64(n.lo) - l.lo; u32 b = u32(d >> 63);
    d = u64(n.mid) - l.mid - b; b = u32(d >> 63);
    d = u64(n.hi) - l.hi - b; b = u32(d >> 63);
    d = u64(n.top) - 0 - b; b = u32(d >> 63);
    const u32 borrow = 0u - b;
    return borrow != 0;
}
static bool shard_less3(const T4& n, S3 l) {
    u64 d = u64(n.lo) - l.lo; u32 b = u32(d >> 63);
    d = u64(n.mid) - l.mid - b; b = u32(d >> 63);
    d = u64(n.hi) - l.hi - b; b = u32(d >> 63);
    const u32 borrow = 0u - b;
    return borrow != 0;
}

static u32 jump_value(u32 e) { return e & ((1u << 24) - 1); }
static u32 jump_odd(u32 e) { return (e >> 24) & 15; }

static void jump4(T4& n, u32 e, u32 JUMP_K) { // L412-421
    const u32 m = THREEPOWERS[jump_odd(e)];
    const u32 c = jump_value(e);
    const u32 x0 = __funnelshift_r(n.lo, n.mid, JUMP_K);
    const u32 x1 = __funnelshift_r(n.mid, n.hi, JUMP_K);
    const u32 x2 = __funnelshift_r(n.hi, n.top, JUMP_K);
    const u32 x3 = n.top >> JUMP_K;
    const u64 lo = u64(x0) * m + c;
    const u64 mid = u64(x1) * m + (lo >> 32);
    const u64 hi = u64(x2) * m + (mid >> 32);
    n = {u32(lo), u32(mid), u32(hi), x3 * m + u32(hi >> 32)};
}
static void jump3(T4& n, u32 e, u32 JUMP_K) { // L381-390
    const u32 m = THREEPOWERS[jump_odd(e)];
    const u32 c = jump_value(e);
    const u32 x0 = __funnelshift_r(n.lo, n.mid, JUMP_K);
    const u32 x1 = __funnelshift_r(n.mid, n.hi, JUMP_K);
    const u32 x2 = n.hi >> JUMP_K;
    const u64 lo = u64(x0) * m + c;
    const u64 mid = u64(x1) * m + (lo >> 32);
    n.lo = u32(lo);
    n.mid = u32(mid);
    n.hi = x2 * m + u32(mid >> 32);
}

static S3 make_shard_start(u64 base, u32 suffix, u32 SHARD_HIGH, u32 M) { // L107-111
    const u32 h = suffix + SHARD_HIGH;
    const u64 low = base | (u64(h) << M);
    return {u32(low), u32(low >> 32), u32(u64(h) >> (64 - M))};
}
static void shard_minus_one(u64& base, u32& lo, u32& mid, u32& hi) { // L118-122
    const u32 borrow_mid = lo == 0;
    const u32 borrow_hi = borrow_mid && mid == 0;
    base = base - 1; lo = lo - 1; mid = mid - borrow_mid; hi = hi - borrow_hi;
}
static T4 seed(u32 plo, u32 pmid, u32 phi, u32 a, u32 SHARD_HIGH, u32 px, u32 py, u32 pz) { // L124-130
    a += SHARD_HIGH;
    const u64 lo = u64(a) * px + plo;
    const u64 mid = u64(a) * py + pmid + (lo >> 32);
    const u64 hi = u64(a) * pz + phi + (mid >> 32);
    return {u32(lo), u32(mid), u32(hi), u32(hi >> 32)};
}
static S3 add_shifted(u64 base, u32 v, u32 SHIFT) { // L291-299
    const u64 low = u64(v) << SHIFT;
    const u64 high = SHIFT ? u64(v) >> (64 - SHIFT) % 64 : 0;
    const u64 sum = base + low;
    const u64 top = high + (sum < low);
    return {u32(sum), u32(sum >> 32), u32(top)};
}
static S3 shard_state_start(S3 d) { // L512-520
    const u64 low = ((u64(d.mid) << 32) | d.lo) + 1;
    return {u32(low), u32(low >> 32), d.hi};
}
static u32 window_shift(u32 entry, u32 next) { // prune_tables.cuh L151-154 (window mode: J2 bit 28)
    const u32 q = next >> 29;
    return q ? q : u32((entry & (1u << 28)) != 0);
}
static bool window_exit(const T4& n, S3 limit, u32 current, u32 next, bool narrow) { // L360-370
    u32 q = window_shift(current, next);
    if ((limit.hi | limit.mid) == 0 && limit.lo < 63) q = 0;
    const T4 shifted{__funnelshift_r(n.lo, n.mid, q), __funnelshift_r(n.mid, n.hi, q),
                     narrow ? n.hi >> q : __funnelshift_r(n.hi, n.top, q), narrow ? 0u : n.top >> q};
    if (narrow) return shard_less3(shifted, limit);
    return shard_less(shifted, limit);
}

int main() {
    char op[32];
    while (scanf("%31s", op) == 1) {
        if (!strcmp(op, "pair")) { // pair C CHECK ctzv lo mid hi top cutoff
            u32 C, CHECK, lo, mid, hi, top, cut;
            scanf("%x %x %x %x %x %x %x %x", &C, &CHECK, &CTZV, &lo, &mid, &hi, &top, &cut);
            T4 n{lo, mid, hi, top}; u32 steps = 0;
            shard_pair(n, cut, &steps, CHECK != 0, C);
            printf("%x %x %x %x %x %x\n", n.lo, n.mid, n.hi, n.top, cut, steps);
        } else if (!strcmp(op, "below")) {
            u32 G, lo, mid, hi, top;
            scanf("%x %x %x %x %x", &G, &lo, &mid, &hi, &top);
            printf("%x\n", shard_below(T4{lo, mid, hi, top}, G) ? 1 : 0);
        } else if (!strcmp(op, "less")) {
            u32 lo, mid, hi, top, a, b, c;
            scanf("%x %x %x %x %x %x %x", &lo, &mid, &hi, &top, &a, &b, &c);
            printf("%x %x\n", shard_less(T4{lo, mid, hi, top}, S3{a, b, c}) ? 1 : 0,
                   shard_less3(T4{lo, mid, hi, top}, S3{a, b, c}) ? 1 : 0);
        } else if (!strcmp(op, "jump")) { // jump K narrow e lo mid hi top
            u32 K, narrow, e, lo, mid, hi, top;
            scanf("%x %x %x %x %x %x %x", &K, &narrow, &e, &lo, &mid, &hi, &top);
            T4 n{lo, mid, hi, top};
            if (narrow) jump3(n, e, K); else jump4(n, e, K);
            printf("%x %x %x %x\n", n.lo, n.mid, n.hi, n.top);
        } else if (!strcmp(op, "start")) { // start M baselo basehi lo mid hi suffix SH
            u32 M, bl, bh, lo, mid, hi, suffix, SH;
            scanf("%x %x %x %x %x %x %x %x", &M, &bl, &bh, &lo, &mid, &hi, &suffix, &SH);
            u64 base = (u64(bh) << 32) | bl;
            const S3 s = make_shard_start(base, suffix, SH, M);
            u64 lb = base; u32 l0 = lo, l1 = mid, l2 = hi;
            shard_minus_one(lb, l0, l1, l2);
            const S3 d = make_shard_start(lb, suffix, SH, M);
            const S3 back = shard_state_start(d);
            printf("%x %x %x %x %x %x %x %x %x %x %x %x %x\n", s.lo, s.mid, s.hi, u32(lb), u32(lb >> 32), l0, l1, l2,
                   d.lo, d.mid, d.hi, back.lo, back.mid);
        } else if (!strcmp(op, "seed")) { // seed plo pmid phi a SH px py pz
            u32 v[8];
            for (int i = 0; i < 8; ++i) scanf("%x", &v[i]);
            const T4 t = seed(v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7]);
            printf("%x %x %x %x\n", t.lo, t.mid, t.hi, t.top);
        } else if (!strcmp(op, "addsh")) { // addsh SHIFT baselo basehi v
            u32 SH, bl, bh, v;
            scanf("%x %x %x %x", &SH, &bl, &bh, &v);
            const S3 s = add_shifted((u64(bh) << 32) | bl, v, SH);
            printf("%x %x %x\n", s.lo, s.mid, s.hi);
        } else if (!strcmp(op, "window")) { // window narrow cur next lo mid hi top llo lmid lhi
            u32 narrow, cur, nxt, lo, mid, hi, top, a, b, c;
            scanf("%x %x %x %x %x %x %x %x %x %x", &narrow, &cur, &nxt, &lo, &mid, &hi, &top, &a, &b, &c);
            printf("%x\n", window_exit(T4{lo, mid, hi, top}, S3{a, b, c}, cur, nxt, narrow != 0) ? 1 : 0);
        } else {
            fprintf(stderr, "bad op %s\n", op);
            return 1;
        }
    }
    return 0;
}
