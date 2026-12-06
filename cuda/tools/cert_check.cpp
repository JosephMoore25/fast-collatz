// Independent checker for the certificates that collatz_cudav7.cu writes with
// ARU_CERTIFY=1 (format and statement in CERTIFY.md). It shares no code with the program
// and trusts none of its sieves, tables or kernels: every claim is reduced to the relation
//
//   Good(n):  there are m, u, w with 1 <= m < n and T^u(n) = T^w(m),
//
// for the shortened map T(x) = x/2 (x even), (3x+1)/2 (x odd), checked with exact integer
// arithmetic. If every n in the window [S, S + 2^N) except n = 1 is Good, then (by strong
// induction, given that every n < S converges) every n < S + 2^N converges.
//
// What it checks:
//  1. Coverage: the classes n = r mod 2^k of all records tile the 2-adic integers exactly
//     once (sorted as dyadic intervals of the bit-reversed residue), so that together they
//     hold every n in the window once. The starts counted must add up to 2^N.
//  2. Class records (rule DESCENT, PM, OEE): for the whole class within the window, with
//     the affine identity T^j(2^k q + r) = A_j q + B_j, some step j <= k gives a smaller m
//     that is affine in q and whose own path is fixed for every q. The inequality m < n is
//     linear in q, so testing the end points of the window's q range covers every member.
//  3. Prefix records (k = M): every one of the 2^10 starts n of the class is checked on its
//     own. A start listed with (steps t, exit e) must satisfy the exit's relation at
//     T^(M+t)(n); any other start must close by a preimage relation or within the next B
//     steps of its path after step M (B = the lookahead width of its odd count).
//  4. Exceptions: cutoff starts are followed with arbitrary precision until they descend.
//
// Usage: cert_check [--threads T] [--sample P] [--seed X] [--quiet] FILE...
//   --sample P checks the starts of a random fraction P of the prefix records (an audit);
//   coverage and every class record are still checked in full.
// Exit code 0: accepted. 1: rejected. 2: usage or I/O error.

#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cinttypes>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <mutex>
#include <random>
#include <string>
#include <thread>
#include <type_traits>
#include <vector>

using u32 = std::uint32_t;
using u64 = std::uint64_t;
using u128 = unsigned __int128;

#include "cert_u192.hpp"

// The checker's integer type ux: unsigned __int128, or u192 (tools/cert_u192.hpp) with
// CERT_WIDE=1. Windows must end at or below 2^WINDOW_MAX_BITS. A start n < 2^W then has
// T^j(n) < 2^(W + 0.585 j + 1) for the class records' affine steps j <= 62 and the prefix
// records' T^M(n), at most 2^(W + 37.3): 2^123.3 at W = 86 and 2^155.3 at W = 118, so the
// affine forms are exact. Every later value is checked by step() (which refuses where
// 3x + 1 would not fit) and handed to Big when it would not fit.
#ifndef CERT_WIDE
#define CERT_WIDE 0
#endif
using ux = std::conditional_t<CERT_WIDE, u192, u128>;
constexpr u32 UX_BITS = CERT_WIDE ? 192 : 128;
constexpr u32 WINDOW_MAX_BITS = CERT_WIDE ? 118 : 86;
static const ux UX_MAX = ~ux(0);
// x mod m for small m (u192: without a division).
template <u32 m> static inline u32 umod(const u128& x) { return u32(x % m); }
template <u32 m> static inline u32 umod(const u192& x) { return u192_mod<m>(x); }
static inline u32 umod_rt(const ux& x, u32 m) {
    return m == 3 ? umod<3>(x) : m == 9 ? umod<9>(x) : m == 81 ? umod<81>(x) : u32(x % m);
}

static std::string hex128(u128 v) {
    char t[40];
    if (v >> 64) snprintf(t, sizeof t, "0x%llx%016llx", (unsigned long long)(v >> 64), (unsigned long long)u64(v));
    else snprintf(t, sizeof t, "0x%llx", (unsigned long long)u64(v));
    return t;
}
[[maybe_unused]] static std::string hex128(const u192& v) { return u192_hex(v); }

// ---------------------------------------------------------------------------------------
// Arbitrary precision, only for the rare starts that leave 128 bits (192 with CERT_WIDE)
// and the cutoff starts.
struct Big {
    std::vector<u32> w; // little-endian, no leading zeros
    explicit Big(u128 v = 0) { while (v) { w.push_back(u32(v)); v >>= 32; } }
    explicit Big(const u192& v) {
        for (int i = 0; i < 3; ++i) { w.push_back(u32(v.w[i])); w.push_back(u32(v.w[i] >> 32)); }
        trim();
    }
    bool odd() const { return !w.empty() && (w[0] & 1); }
    void trim() { while (!w.empty() && w.back() == 0) w.pop_back(); }
    void half() {
        u32 carry = 0;
        for (size_t i = w.size(); i-- > 0;) { const u32 x = w[i]; w[i] = (x >> 1) | (carry << 31); carry = x & 1; }
        trim();
    }
    void three_plus_one_half() { // (3x + 1) / 2 for odd x
        u64 carry = 1;
        for (u32& x : w) { const u64 t = u64(x) * 3 + carry; x = u32(t); carry = t >> 32; }
        if (carry) w.push_back(u32(carry));
        half();
    }
    void step() { if (odd()) three_plus_one_half(); else half(); }
    bool less(const Big& o) const {
        if (w.size() != o.w.size()) return w.size() < o.w.size();
        for (size_t i = w.size(); i-- > 0;) if (w[i] != o.w[i]) return w[i] < o.w[i];
        return false;
    }
    size_t bits() const { return w.empty() ? 0 : 32 * (w.size() - 1) + (32 - __builtin_clz(w.back())); }
};

// ---------------------------------------------------------------------------------------
// The map on UX_BITS-bit values. step() returns false where 3x + 1 would not fit.
static const ux STEP_TOP = (UX_MAX - 1) / 3; // the largest x whose 3x + 1 fits
static inline bool step(ux& x) {
    if (x & 1) {
        if (x > STEP_TOP) return false;
        x = x + (x >> 1) + 1; // (3x + 1)/2 for odd x, without a multiply or a division
    } else {
        x >>= 1;
    }
    return true;
}
static inline bool steps(ux& x, u32 t) {
    for (u32 i = 0; i < t; ++i) if (!step(x)) return false;
    return true;
}
static inline u32 trailing_ones(ux x) {
    u32 l = 0;
    while (x & 1) { ++l; x >>= 1; }
    return l;
}

// The merge relations at a state x = T^u(n) of the path of n. Each finds an explicit smaller
// start m and checks T^w(m) = T^v(x) exactly.
// Preimage of one odd step: x = 2 mod 3 gives y = (2x - 1)/3, odd, with T(y) = x.
static bool merge_pm(ux x, ux n) {
    if (umod<3>(x) != 2) return false;
    const ux y = 2 * (x / 3) + 1; // = (2x - 1)/3
    if (y == 0 || y >= n) return false;
    ux t = y;
    return step(t) && t == x;
}
// Two steps back: x = 8 mod 9 gives n1 = 4(x + 1)/9 - 1 with T^2(n1) = x.
static bool merge_j2(ux x, ux n) {
    if (umod<9>(x) != 8) return false;
    const ux q = x / 9 + 1;          // (x + 1)/9
    if (q > UX_MAX / 4) return false;
    const ux n1 = 4 * q - 1;
    if (n1 == 0 || n1 >= n) return false;
    ux t = n1;
    return steps(t, 2) && t == x;
}
// Odd-even-even: x odd with l trailing ones, T^l(x) = 0 mod 4. Then m = (x - 1)/2 has
// T^(l+1)(m) = T^(l+2)(x).
static bool merge_oee(ux x, ux n) {
    if (!(x & 1) || x < 3) return false;
    const ux m = (x - 1) / 2;
    if (m >= n) return false;
    const u32 l = trailing_ones(x);
    ux a = x, b = m;
    if (!steps(a, l)) return false;
    if (u32(a) % 4 != 0) return false;
    if (!steps(a, 2) || !steps(b, l + 1)) return false;
    return a == b;
}
static bool closes_at(ux x, ux n) {
    return x < n || merge_pm(x, n) || merge_j2(x, n) || merge_oee(x, n);
}
// n itself is a later state of a smaller start (the program's preimage sieve, mod 81).
static int preimage_rule(ux n) {
    struct Rule { u32 mod, res, mult, sub, div, back; };
    // n = 2 mod 3: n = T((2n - 1)/3). n = 4 mod 9: n = T^3((8n - 5)/9).
    // n = 10 mod 81: n = T^6((64n - 73)/81).
    static const Rule rules[] = {{3, 2, 2, 1, 3, 1}, {9, 4, 8, 5, 9, 3}, {81, 10, 64, 73, 81, 6}};
    for (int i = 0; i < 3; ++i) {
        const Rule& r = rules[i];
        if (umod_rt(n, r.mod) != r.res) continue;
        if (n > (UX_MAX - r.sub) / r.mult) continue;
        const ux num = n * r.mult - r.sub;
        if (umod_rt(num, r.div) != 0) continue;
        const ux m = num / r.div;
        if (m == 0 || m >= n) continue;
        ux t = m;
        if (steps(t, r.back) && t == n) return i;
    }
    return -1;
}

// ---------------------------------------------------------------------------------------
// The certificate.
struct Spec {
    u32 version, N, M, K, C, pmod, merge, wshift, offset;
    u128 S;
    u32 B[16];
};
static Spec SPEC;
static u128 WINDOW_END; // S + 2^N

enum : u32 { REC_LEAF = 1, REC_PREFIX = 2, REC_PREFIX_GPU = 3 };
enum : u32 { RULE_DESCENT = 1, RULE_PM = 2, RULE_OEE = 3 };
enum : u32 { EXIT_DESCENT = 0, EXIT_J2 = 1, EXIT_OEE = 2, EXIT_WINDOW = 3, EXIT_CUTOFF = 4 };
constexpr u32 STEP_MAX = (1u << 19) - 1;

struct Interval { u64 start; u32 k; };
// A record's place in the window (its class's dyadic interval) and its SHA-256, for the
// sorted digest.
struct Keyed { u64 start; u32 k; std::array<unsigned char, 32> h; };
// a += b mod 2^256, little-endian 64-bit limbs.
static inline void add256(u64* a, const u64* b) {
    u64 carry = 0;
    for (int i = 0; i < 4; ++i) {
        const u128 t = u128(a[i]) + b[i] + carry;
        a[i] = u64(t);
        carry = u64(t >> 64);
    }
}
static inline u64 rev64(u64 x) {
    x = ((x >> 1) & 0x5555555555555555ull) | ((x & 0x5555555555555555ull) << 1);
    x = ((x >> 2) & 0x3333333333333333ull) | ((x & 0x3333333333333333ull) << 2);
    x = ((x >> 4) & 0x0F0F0F0F0F0F0F0Full) | ((x & 0x0F0F0F0F0F0F0F0Full) << 4);
    x = ((x >> 8) & 0x00FF00FF00FF00FFull) | ((x & 0x00FF00FF00FF00FFull) << 8);
    x = ((x >> 16) & 0x0000FFFF0000FFFFull) | ((x & 0x0000FFFF0000FFFFull) << 16);
    return (x >> 32) | (x << 32);
}
// The 2-adic class r mod 2^k as a dyadic interval of [0, 2^64): bit i of r is bit 63 - i.
static inline u64 class_start(u64 r, u32 k) { return k == 0 ? 0 : rev64(r) & (~0ull << (64 - k)); }

struct Stats {
    u64 class_records[4] = {}, empty_classes = 0, small_exceptions = 0;
    u64 prefix_records = 0, prefixes_checked = 0, group_mismatch = 0, gpu_prefixes = 0;
    u64 by_preimage = 0, by_lookahead = 0, lookahead_depth[48] = {};
    u64 listed = 0, listed_exit[8] = {}, listed_by_descent = 0, cutoffs_resolved = 0, saturated = 0;
    u64 checker_steps = 0;
    u64 canon[4] = {};    // sum mod 2^256 of the records' SHA-256 (canonical_add below)
    u128 starts = 0;      // starts in the window that the records cover
    u64 failures = 0;
    std::vector<std::string> messages;
    std::vector<Interval> intervals;
    std::vector<Keyed> keyed;
    void fail(const std::string& m) { ++failures; if (messages.size() < 20) messages.push_back(m); }
    void add(const Stats& o) {
        for (int i = 0; i < 4; ++i) class_records[i] += o.class_records[i];
        empty_classes += o.empty_classes; small_exceptions += o.small_exceptions;
        prefix_records += o.prefix_records; prefixes_checked += o.prefixes_checked; group_mismatch += o.group_mismatch;
        gpu_prefixes += o.gpu_prefixes;
        by_preimage += o.by_preimage; by_lookahead += o.by_lookahead;
        for (int i = 0; i < 48; ++i) lookahead_depth[i] += o.lookahead_depth[i];
        listed += o.listed; listed_by_descent += o.listed_by_descent;
        for (int i = 0; i < 8; ++i) listed_exit[i] += o.listed_exit[i];
        cutoffs_resolved += o.cutoffs_resolved; saturated += o.saturated;
        checker_steps += o.checker_steps; starts += o.starts; failures += o.failures;
        add256(canon, o.canon);
        for (auto& m : o.messages) if (messages.size() < 20) messages.push_back(m);
        intervals.insert(intervals.end(), o.intervals.begin(), o.intervals.end());
        keyed.insert(keyed.end(), o.keyed.begin(), o.keyed.end());
    }
};

// The window's members of the class n = r mod 2^k: n = 2^k q + r for q in [qlo, qhi].
static bool q_range(u32 k, u64 r, ux& qlo, ux& qhi) {
    const ux p = ux(1) << k;
    const ux last = WINDOW_END - 1;
    if (last < r) return false;
    const ux first = SPEC.S == 0 ? 1 : SPEC.S; // the window holds positive integers only
    qlo = first <= r ? 0 : (first - r + p - 1) / p;
    qhi = (last - r) / p;
    return qlo <= qhi;
}

// A start that the class arguments leave out (small n): follow it until it descends.
static bool direct_descent(ux n, u64& work) {
    if (n == 1) return true; // the base case
    ux x = n;
    for (u32 i = 0; i < 100000; ++i) {
        if (!step(x)) return false;
        ++work;
        if (x < n) return true;
    }
    return false;
}

// Affine forms x = A q + B over the class.
struct Affine { ux A, B; };
static inline ux eval(const Affine& f, ux q) { return f.A * q + f.B; }

// rel(q) holds at both ends of [qlo, qhi] for an affine m(q) compared with n(q) = 2^k q + r:
// 1 <= m(q) < n(q). Both sides are affine, so the end points decide every q between.
static bool smaller_on_range(const Affine& m, u32 k, u64 r, ux qlo, ux qhi) {
    const Affine n{ux(1) << k, r};
    for (ux q : {qlo, qhi}) {
        const ux mv = eval(m, q);
        if (mv == 0 || mv >= eval(n, q)) return false;
    }
    return true;
}

// Step an affine form whose parity is fixed (A even): the next form.
static inline bool affine_step(Affine& f) {
    if (f.A & 1) return false; // the parity would depend on q
    if (f.B & 1) { f.A = 3 * f.A / 2; f.B = (3 * f.B + 1) / 2; }
    else { f.A /= 2; f.B /= 2; }
    return true;
}

// The largest q0 in [qlo, qhi] such that the relation fails at q0, given that it holds at qhi
// and m - n is affine (so it fails on an initial segment). Returns false if it fails at qhi.
static bool failing_prefix(const Affine& m, u32 k, u64 r, ux qlo, ux qhi, ux& first_good) {
    auto ok = [&](ux q) {
        const ux mv = eval(m, q);
        return mv != 0 && mv < (ux(1) << k) * q + r;
    };
    if (!ok(qhi)) return false;
    ux lo = qlo, hi = qhi; // find the first good q
    if (ok(lo)) { first_good = lo; return true; }
    while (hi - lo > 1) { const ux mid = lo + (hi - lo) / 2; (ok(mid) ? hi : lo) = mid; }
    first_good = hi;
    return true;
}

// A class record: rule at some step j <= k, for every member in the window.
static void check_class(u32 k, u64 r, u32 rule, Stats& st) {
    if (k == 0 || k > 62 || (k < 64 && (r >> k) != 0) || rule < 1 || rule > 3) {
        st.fail("malformed class record k=" + std::to_string(k));
        return;
    }
    st.intervals.push_back({class_start(r, k), k});
    ++st.class_records[rule];
    ux qlo, qhi;
    if (!q_range(k, r, qlo, qhi)) { ++st.empty_classes; return; }
    st.starts += u128(qhi - qlo + 1);

    // Candidates m(q) for each step j, by rule. Accept the first that holds on the whole
    // range, else the first that holds from some q on, with the members below it checked
    // one by one (they are small: the class argument only fails for small q).
    std::vector<Affine> path(k + 1);
    path[0] = {ux(1) << k, r};
    for (u32 j = 0; j < k; ++j) { path[j + 1] = path[j]; affine_step(path[j + 1]); }
    std::vector<Affine> candidates;
    for (u32 j = 1; j <= k; ++j) {
        const Affine x = path[j];
        if (rule == RULE_DESCENT) {
            candidates.push_back(x); // m = T^j(n) itself (w = 0)
        } else if (rule == RULE_PM) {
            if (x.A % 3 == 0 && x.B % 3 == 2) {
                Affine y{2 * (x.A / 3), (2 * x.B - 1) / 3};
                Affine t = y;
                if (affine_step(t) && t.A == x.A && t.B == x.B) candidates.push_back(y);
            }
        }
    }
    if (rule == RULE_OEE) {
        for (u32 j = 0; j < k; ++j) {
            const Affine x = path[j];
            if (!(x.B & 1) || (x.A & 1)) continue;
            const u32 l = trailing_ones(x.B);
            if (j + l + 2 > k) continue;
            // l odd steps then two even steps, fixed for the class since j + l + 2 <= k.
            const Affine z = path[j + l + 2];
            const Affine y = path[j + l];
            if (y.B % 4 != 0 || y.A % 4 != 0) continue;
            Affine m{x.A / 2, (x.B - 1) / 2};
            Affine t = m;
            bool fixed = true;
            for (u32 i = 0; i <= l && fixed; ++i) fixed = affine_step(t);
            if (fixed && t.A == z.A && t.B == z.B) candidates.push_back(m);
        }
    }
    for (const Affine& m : candidates) {
        if (smaller_on_range(m, k, r, qlo, qhi)) return;
    }
    for (const Affine& m : candidates) {
        ux first_good;
        if (!failing_prefix(m, k, r, qlo, qhi, first_good)) continue;
        if (first_good - qlo > 4096) continue;
        bool all = true;
        for (ux q = qlo; q < first_good && all; ++q) {
            const ux n = (ux(1) << k) * q + r;
            all = n < (ux(1) << 40) && direct_descent(n, st.checker_steps);
            if (all) ++st.small_exceptions;
        }
        if (all) return;
    }
    st.fail("class record does not hold: k=" + std::to_string(k) + " r=" + hex128(r) + " rule=" +
            std::to_string(rule));
}

// Follow n with arbitrary precision until it descends below itself (cutoff starts, and
// paths that leave UX_BITS bits).
static bool big_descent(ux n, Stats& st) {
    Big b(n), start(n);
    for (u64 i = 0; i < (u64(1) << 32); ++i) {
        b.step();
        ++st.checker_steps;
        if (b.less(start)) { ++st.cutoffs_resolved; return true; }
    }
    return false;
}

// A start that ran in step 3, listed with t more steps from x = T^M(n). The exit word only
// marks cutoffs: the checker accepts any relation that holds there (descent, PM, J2, OEE),
// and with a window shift also a descent within the next K steps (the window rule
// certifies one inside the next jump). t = STEP_MAX means no step count: the checker then
// searches the path itself for the first closing relation.
static bool check_listed(ux n, ux x, u32 t, u32 e, Stats& st) {
    ++st.listed;
    ++st.listed_exit[e & 7];
    if (e == EXIT_CUTOFF) return big_descent(n, st);
    if (t == STEP_MAX) {
        ++st.saturated;
        for (u32 i = 0; i < (1u << 24); ++i) {
            if (closes_at(x, n)) return true;
            if (!step(x)) break;
            ++st.checker_steps;
        }
        return big_descent(n, st);
    }
    if (!steps(x, t)) return big_descent(n, st);
    st.checker_steps += t;
    if (x < n) { ++st.listed_by_descent; return true; }
    if (merge_pm(x, n) || merge_j2(x, n) || merge_oee(x, n)) return true;
    if (!SPEC.wshift) return false;
    for (u32 i = 0; i < SPEC.K; ++i) {
        if (!step(x)) return false;
        ++st.checker_steps;
        if (x < n) return true;
    }
    return false;
}

// A prefix record: the class n = base mod 2^M, one start at a time.
static void check_prefix(u32 group, u64 base, const u32* survivors, u32 count, bool check_starts, Stats& st) {
    ++st.prefix_records;
    const u32 M = SPEC.M;
    if ((base >> M) != 0 || count > 1024) { st.fail("malformed prefix record"); return; }
    st.intervals.push_back({class_start(base, M), M});
    // The window holds 2^N / 2^M = 2^10 members of every depth-M class (n = 0 is not one).
    st.starts += (SPEC.S == 0 && base == 0) ? 1023 : 1024;
    // T^M(base + 2^M h) = 3^f h + v, with the path of base fixed by its low M bits.
    Affine a{ux(1) << M, base};
    for (u32 j = 0; j < M; ++j) affine_step(a);
    u32 f = 0;
    for (ux p = a.A; p > 1; p /= 3) ++f;
    const u32 g = f >= SPEC.offset ? f - SPEC.offset : 99;
    if (g != group) ++st.group_mismatch;
    const u32 B = g < 16 ? SPEC.B[g] : 0;
    if (!check_starts) return;
    ++st.prefixes_checked;
    st.checker_steps += M;

    std::vector<int> listed(1024, -1);
    for (u32 i = 0; i < count; ++i) {
        const u32 s = survivors[i] & 1023;
        if (listed[s] >= 0) { st.fail("start listed twice in prefix " + hex128(base)); return; }
        listed[s] = int(i);
    }
    const ux H = SPEC.S >> M;
    for (u32 j = 0; j < 1024; ++j) {
        const ux h = H + j;
        const ux n = (h << M) + base;
        const ux x0 = a.A * h + a.B;
        if (n == 1) continue; // the base case
        if (listed[j] >= 0) {
            const u32 w = survivors[listed[j]];
            if (!check_listed(n, x0, w >> 13, (w >> 10) & 7, st))
                st.fail("listed start does not close: n=" + hex128(n) + " steps=" + std::to_string(w >> 13) +
                        " exit=" + std::to_string((w >> 10) & 7));
            continue;
        }
        if (preimage_rule(n) >= 0) { ++st.by_preimage; continue; }
        ux x = x0;
        bool ok = false;
        for (u32 i = 0; i <= B && !ok; ++i) {
            if (closes_at(x, n)) { ok = true; ++st.by_lookahead; ++st.lookahead_depth[std::min(i, 47u)]; break; }
            if (!step(x)) break;
            ++st.checker_steps;
        }
        if (!ok) st.fail("unlisted start does not close within B=" + std::to_string(B) + " steps: n=" + hex128(n));
    }
}

// ---------------------------------------------------------------------------------------
// SHA-256 (FIPS 180-4) of the bytes read, for the receipt: it binds the verdict to exactly
// the stream the program committed to (the program prints the same digest).
struct Sha256 {
    u32 h[8] = {0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19};
    unsigned char buf[64];
    u64 total = 0;
    static u32 rotr(u32 x, u32 n) { return (x >> n) | (x << (32 - n)); }
    void block(const unsigned char* p) {
        static const u32 k[64] = {
            0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
            0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
            0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
            0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
            0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
            0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
            0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
            0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2};
        u32 w[64];
        for (int i = 0; i < 16; i++) w[i] = u32(p[4 * i]) << 24 | u32(p[4 * i + 1]) << 16 | u32(p[4 * i + 2]) << 8 | p[4 * i + 3];
        for (int i = 16; i < 64; i++)
            w[i] = w[i - 16] + (rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3)) + w[i - 7] +
                   (rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10));
        u32 a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
        for (int i = 0; i < 64; i++) {
            const u32 t1 = hh + (rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25)) + ((e & f) ^ (~e & g)) + k[i] + w[i];
            const u32 t2 = (rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22)) + ((a & b) ^ (a & c) ^ (b & c));
            hh = g; g = f; f = e; e = d + t1; d = c; c = b; b = a; a = t1 + t2;
        }
        h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e; h[5] += f; h[6] += g; h[7] += hh;
    }
    void update(const void* data, size_t n) {
        const unsigned char* p = static_cast<const unsigned char*>(data);
        while (n > 0) {
            const size_t used = total % 64, take = std::min(n, size_t(64) - used);
            std::memcpy(buf + used, p, take);
            total += take; p += take; n -= take;
            if (total % 64 == 0) block(buf);
        }
    }
    Sha256 finished() const {
        Sha256 c = *this;
        const u64 bits = c.total * 8;
        const unsigned char pad = 0x80, zero = 0;
        c.update(&pad, 1);
        while (c.total % 64 != 56) c.update(&zero, 1);
        unsigned char len[8];
        for (int i = 0; i < 8; i++) len[i] = (unsigned char)(bits >> (56 - 8 * i));
        c.update(len, 8);
        return c;
    }
    void digest(unsigned char* out) const {
        const Sha256 c = finished();
        for (int i = 0; i < 8; i++)
            for (int j = 0; j < 4; j++) out[4 * i + j] = (unsigned char)(c.h[i] >> (24 - 8 * j));
    }
    std::string hex() const {
        const Sha256 c = finished();
        char out[65];
        for (int i = 0; i < 8; i++) snprintf(out + 8 * i, 9, "%08x", c.h[i]);
        return out;
    }
};
// The canonical digest: the sum mod 2^256 of the SHA-256 of every record (its words, as
// written). It does not depend on the order of records or chunks, so a rerun of the same
// unit, whose worker threads flush in a different order, gives the same value; the stream
// digest below does not. (A sum of hashes detects accidental differences; it is not
// collision resistant against a deliberate forger with a huge choice of records: with many
// records to choose from, Wagner's generalised birthday attack finds a set with a given sum.)
//
// The sorted digest ("canonical2") is the order-independent digest to rely on: the SHA-256
// of the records' SHA-256 values, taken in the order of the records' classes (r mod 2^k as
// the dyadic interval [rev(r), rev(r) + 2^(64-k)), ties by k and then by the hash). Every
// record names its class, and an accepted certificate's classes tile the window, so the
// order does not depend on how the stream was written, and two record multisets with the
// same sorted digest need a SHA-256 collision. It costs one SHA-256 block per two records,
// and the sort that the coverage check needs anyway.
struct Sha256;
static void canonical_add(Stats& st, const u32* words, size_t count);
// The stream digest: SHA-256 over the SHA-256 of each chunk (word count, then words), in
// file order, the header first. The program computes the same.
static void chunk_digest(const std::vector<u32>& words, unsigned char* out) {
    Sha256 s;
    const u32 count = u32(words.size());
    s.update(&count, 4);
    s.update(words.data(), 4 * words.size());
    s.digest(out);
}

static void canonical_add(Stats& st, const u32* words, size_t count) {
    Sha256 s;
    s.update(words, 4 * count);
    unsigned char d[32];
    s.digest(d);
    u64 v[4];
    for (int i = 0; i < 4; ++i) { // big-endian digest -> little-endian limbs
        v[i] = 0;
        for (int j = 0; j < 8; ++j) v[i] = (v[i] << 8) | d[8 * (3 - i) + j];
    }
    add256(st.canon, v);
    // The record's class: words[0] = type | ..., words[1..2] = r (REC_LEAF: k in bits 8..15;
    // prefix records: k = M).
    const u32 type = words[0] & 0xff;
    const u32 k = type == REC_LEAF ? (words[0] >> 8) & 0xff : SPEC.M;
    const u64 r = u64(words[1]) | (u64(words[2]) << 32);
    Keyed e;
    e.start = class_start(r, k > 64 ? 64 : k); // k > 64 only in a malformed record, which fails anyway
    e.k = k;
    std::memcpy(e.h.data(), d, 32);
    st.keyed.push_back(e);
}
static std::string sorted_digest(std::vector<Keyed>& keyed) {
    std::sort(keyed.begin(), keyed.end(), [](const Keyed& a, const Keyed& b) {
        if (a.start != b.start) return a.start < b.start;
        if (a.k != b.k) return a.k < b.k;
        return a.h < b.h;
    });
    Sha256 s;
    for (const Keyed& e : keyed) s.update(e.h.data(), 32);
    return s.hex();
}
static std::string hex256(const u64* a) {
    char t[65];
    for (int i = 0; i < 4; ++i) snprintf(t + 16 * i, 17, "%016llx", (unsigned long long)a[3 - i]);
    return t;
}

// ---------------------------------------------------------------------------------------
// Reading: the header, then chunks (a word count, then words) that worker threads check.
struct Chunk {
    std::vector<u32> words;
    unsigned char* digest = nullptr; // where the worker puts the chunk's SHA-256
};

static bool read_words(FILE* f, std::vector<u32>& out) {
    u32 count;
    if (fread(&count, 4, 1, f) != 1) return false;
    out.resize(count);
    return fread(out.data(), 4, count, f) == count;
}

int main(int argc, char** argv) {
    u32 threads = std::max(1u, std::thread::hardware_concurrency());
    double sample = 1.0;
    u64 seed = 1;
    bool quiet = false;
    std::vector<std::string> files;
    std::vector<std::pair<u32, u64>> claims;
    std::string receipt;
    for (int i = 1; i < argc; ++i) {
        const std::string a = argv[i];
        if (a == "--threads" && i + 1 < argc) threads = u32(std::max(1, atoi(argv[++i])));
        else if (a == "--sample" && i + 1 < argc) sample = atof(argv[++i]);
        else if (a == "--seed" && i + 1 < argc) seed = strtoull(argv[++i], nullptr, 0);
        else if (a == "--quiet") quiet = true;
        else if (a == "--receipt" && i + 1 < argc) receipt = argv[++i];
        else if (a == "--claim" && i + 1 < argc) {
            // k:r, the class n = r mod 2^k (a work unit's case line covers base mod 2^k).
            const std::string c = argv[++i];
            const size_t colon = c.find(':');
            if (colon == std::string::npos) { fprintf(stderr, "--claim needs k:r\n"); return 2; }
            const u32 k = u32(atoi(c.substr(0, colon).c_str()));
            const u64 r = strtoull(c.substr(colon + 1).c_str(), nullptr, 0);
            if (k > 62 || (k && (r >> k))) { fprintf(stderr, "bad claim %s\n", c.c_str()); return 2; }
            claims.push_back({k, r});
        }
        else if (!a.empty() && a[0] == '-') { fprintf(stderr, "unknown option %s\n", a.c_str()); return 2; }
        else files.push_back(a);
    }
    if (claims.empty()) claims.push_back({0, 0}); // the whole window
    if (files.empty()) { fprintf(stderr, "usage: cert_check [--threads T] [--sample P] FILE...\n"); return 2; }
    const auto t0 = std::chrono::steady_clock::now();

    std::mutex mutex;
    std::condition_variable cv_work, cv_room;
    std::deque<Chunk> queue;
    bool done = false;
    std::vector<Stats> results(threads);
    std::atomic<u64> chunk_counter{0};
    std::vector<std::thread> pool;
    for (u32 t = 0; t < threads; ++t) {
        pool.emplace_back([&, t] {
            Stats& st = results[t];
            for (;;) {
                Chunk c;
                {
                    std::unique_lock<std::mutex> lock(mutex);
                    cv_work.wait(lock, [&] { return done || !queue.empty(); });
                    if (queue.empty()) return;
                    c = std::move(queue.front());
                    queue.pop_front();
                }
                cv_room.notify_one();
                const u64 chunk_id = chunk_counter++;
                std::mt19937_64 rng(seed * 0x9E3779B97F4A7C15ull + chunk_id);
                std::uniform_real_distribution<double> uni(0, 1);
                const std::vector<u32>& w = c.words;
                chunk_digest(w, c.digest);
                for (size_t p = 0; p < w.size();) {
                    const u32 head = w[p];
                    const u32 type = head & 0xff;
                    if (p + 3 > w.size()) { st.fail("truncated record"); break; }
                    const u64 r = u64(w[p + 1]) | (u64(w[p + 2]) << 32);
                    const size_t rec_words = type == REC_PREFIX ? 3 + size_t(head >> 16) : 3;
                    if (p + rec_words <= w.size()) canonical_add(st, w.data() + p, rec_words);
                    if (type == REC_LEAF) {
                        check_class((head >> 8) & 0xff, r, head >> 16, st);
                        p += 3;
                    } else if (type == REC_PREFIX_GPU) {
                        // Checked start by start on the producer's GPU (tools/cert_gpu.cuh);
                        // here only its place in the coverage.
                        if ((r >> SPEC.M) != 0) st.fail("malformed GPU prefix record");
                        else {
                            ++st.gpu_prefixes;
                            st.intervals.push_back({class_start(r, SPEC.M), SPEC.M});
                            st.starts += (SPEC.S == 0 && r == 0) ? 1023 : 1024;
                        }
                        p += 3;
                    } else if (type == REC_PREFIX) {
                        const u32 count = head >> 16;
                        if (p + 3 + count > w.size()) { st.fail("truncated prefix record"); break; }
                        const bool check = sample >= 1.0 || uni(rng) < sample;
                        check_prefix((head >> 8) & 0xff, r, w.data() + p + 3, count, check, st);
                        p += 3 + count;
                    } else {
                        st.fail("unknown record type " + std::to_string(type));
                        break;
                    }
                }
            }
        });
    }

    u64 bytes = 0;
    // The worker pool is running from here on: an input error ends the process directly
    // (returning from main with joinable threads would call std::terminate).
    auto io_exit = [] { fflush(stdout); fflush(stderr); std::_Exit(2); };
    bool header_seen = false;
    std::vector<std::string> digests;
    std::deque<std::deque<std::array<unsigned char, 32>>> file_digests;
    for (const std::string& name : files) {
        FILE* f = fopen(name.c_str(), "rb");
        if (!f) { fprintf(stderr, "%s: cannot open\n", name.c_str()); io_exit(); }
        std::vector<u32> h;
        if (!read_words(f, h) || h.size() < 31 || h[0] != 0x4c4c4f43u || h[1] != 0x54524543u || h[2] != 1) {
            fprintf(stderr, "%s: not a version 1 certificate\n", name.c_str());
            io_exit();
        }
        Spec s{};
        s.version = h[2]; s.N = h[3]; s.M = h[4]; s.K = h[5]; s.C = h[6]; s.pmod = h[7]; s.merge = h[8];
        s.wshift = h[9]; s.offset = h[10];
        s.S = u128(h[11]) | (u128(h[12]) << 32) | (u128(h[13]) << 64) | (u128(h[14]) << 96);
        for (int g = 0; g < 16; ++g) s.B[g] = h[15 + g];
        if (!header_seen) {
            SPEC = s;
            header_seen = true;
            // CERT_WIDE=0 keeps the original bound (S < 2^86); CERT_WIDE=1 takes windows that
            // end at or below 2^118.
            const bool too_high = CERT_WIDE ? SPEC.S + (u128(1) << SPEC.N) > (u128(1) << WINDOW_MAX_BITS)
                                            : (SPEC.S >> WINDOW_MAX_BITS) != 0;
            if (SPEC.N > 80 || SPEC.M + 10 != SPEC.N || SPEC.S % (u128(1) << SPEC.M) != 0 || too_high) {
                fprintf(stderr, "unsupported window%s\n",
                        too_high && !CERT_WIDE ? " (above 2^86: use a CERT_WIDE=1 build)" : "");
                io_exit();
            }
            WINDOW_END = SPEC.S + (u128(1) << SPEC.N);
        } else if (std::memcmp(&s, &SPEC, sizeof s) != 0) {
            fprintf(stderr, "%s: a different specification\n", name.c_str());
            io_exit();
        }
        bytes += 4 * (1 + h.size());
        std::deque<std::array<unsigned char, 32>>& chunk_digests = file_digests.emplace_back();
        chunk_digests.emplace_back();
        chunk_digest(h, chunk_digests.back().data());
        for (;;) {
            Chunk c;
            if (!read_words(f, c.words)) break;
            bytes += 4 * (1 + c.words.size());
            chunk_digests.emplace_back(); // deque: the element stays put while workers write
            c.digest = chunk_digests.back().data();
            std::unique_lock<std::mutex> lock(mutex);
            cv_room.wait(lock, [&] { return queue.size() < 2 * threads; });
            queue.push_back(std::move(c));
            cv_work.notify_one();
        }
        fclose(f);
    }
    {
        std::lock_guard<std::mutex> lock(mutex);
        done = true;
    }
    cv_work.notify_all();
    for (auto& t : pool) t.join();
    for (auto& chunk_digests : file_digests) {
        Sha256 top;
        for (auto& d : chunk_digests) top.update(d.data(), 32);
        digests.push_back(top.hex());
    }
    Stats total;
    for (auto& r : results) total.add(r);

    // Coverage: within each claimed class (default: all of Z_2, k = 0), the records' dyadic
    // intervals must tile the claim's interval with no gap or overlap, and no record may lie
    // outside every claim.
    std::sort(total.intervals.begin(), total.intervals.end(),
              [](const Interval& a, const Interval& b) { return a.start < b.start; });
    std::vector<Interval> claimed;
    for (auto& c : claims) claimed.push_back({class_start(c.second, c.first), c.first});
    std::sort(claimed.begin(), claimed.end(), [](const Interval& a, const Interval& b) { return a.start < b.start; });
    auto end_of = [](const Interval& iv) { return u128(iv.start) + (u128(1) << (64 - iv.k)); };
    for (size_t i = 1; i < claimed.size(); ++i) {
        if (u128(claimed[i].start) < end_of(claimed[i - 1])) { fprintf(stderr, "claims overlap\n"); return 2; }
    }
    u64 gaps = 0, overlaps = 0, outside = 0;
    size_t p = 0;
    for (const Interval& c : claimed) {
        while (p < total.intervals.size() && end_of(total.intervals[p]) <= u128(c.start)) {
            if (outside++ < 5) total.messages.push_back("record outside the claims at 2-adic position " + hex128(total.intervals[p].start));
            ++p;
        }
        u128 at = c.start;
        while (p < total.intervals.size() && u128(total.intervals[p].start) < end_of(c)) {
            const Interval& iv = total.intervals[p++];
            if (u128(iv.start) > at) { if (gaps++ < 5) total.messages.push_back("coverage gap at 2-adic position " + hex128(at)); }
            else if (u128(iv.start) < at) { if (overlaps++ < 5) total.messages.push_back("coverage overlap at 2-adic position " + hex128(iv.start)); }
            if (end_of(iv) > end_of(c) || u128(iv.start) < u128(c.start)) {
                if (outside++ < 5) total.messages.push_back("record crosses a claim boundary at " + hex128(iv.start));
            }
            at = std::max(at, end_of(iv));
        }
        if (at < end_of(c)) { ++gaps; if (gaps < 6) total.messages.push_back("coverage gap from 2-adic position " + hex128(at)); }
    }
    for (; p < total.intervals.size(); ++p) {
        if (outside++ < 5) total.messages.push_back("record outside the claims at 2-adic position " + hex128(total.intervals[p].start));
    }
    // Every positive integer of the claims in [S, S + 2^N) once (2^N, or 2^N - 1 when S = 0,
    // for the whole range).
    u128 expected = 0;
    for (auto& c : claims) {
        ux qlo, qhi;
        if (q_range(c.first, c.second, qlo, qhi)) expected += u128(qhi - qlo + 1);
    }
    const bool starts_ok = total.starts == expected;
    const bool accepted = total.failures == 0 && gaps == 0 && overlaps == 0 && outside == 0 && starts_ok;
    const double seconds = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();

    printf("window [%s, %s) N=%u M=%u K=%u C=%u preimage mod %u merge %u window shift %u B=%u..%u\n",
           hex128(SPEC.S).c_str(), hex128(WINDOW_END).c_str(), SPEC.N, SPEC.M, SPEC.K, SPEC.C, SPEC.pmod,
           SPEC.merge, SPEC.wshift, SPEC.B[15], SPEC.B[0]);
    printf("bytes %" PRIu64 " (%.4f bits per start)\n", bytes, 8.0 * double(bytes) / double(u128(1) << SPEC.N));
    printf("class records: descent %" PRIu64 ", PM %" PRIu64 ", OEE %" PRIu64 " (empty in window %" PRIu64
           ", small starts checked directly %" PRIu64 ")\n",
           total.class_records[1], total.class_records[2], total.class_records[3], total.empty_classes,
           total.small_exceptions);
    printf("prefix records %" PRIu64 ", checked %" PRIu64 " (odd-count mismatches %" PRIu64 "); "
           "checked on the producer's GPU, coverage only here: %" PRIu64 "\n",
           total.prefix_records, total.prefixes_checked, total.group_mismatch, total.gpu_prefixes);
    printf("unlisted starts: preimage %" PRIu64 ", lookahead %" PRIu64 "; listed %" PRIu64
           " (exits descent %" PRIu64 ", J2 %" PRIu64 ", OEE %" PRIu64 ", window %" PRIu64 ", cutoff %" PRIu64
           "; plain descent seen at %" PRIu64 "; cutoffs resolved %" PRIu64 ", saturated %" PRIu64 ")\n",
           total.by_preimage, total.by_lookahead, total.listed, total.listed_exit[0], total.listed_exit[1],
           total.listed_exit[2], total.listed_exit[3], total.listed_exit[4], total.listed_by_descent,
           total.cutoffs_resolved, total.saturated);
    if (!quiet) {
        printf("lookahead depth of unlisted closures:");
        for (int i = 0; i < 48; ++i) if (total.lookahead_depth[i]) printf(" %d:%" PRIu64, i, total.lookahead_depth[i]);
        printf("\n");
    }
    printf("coverage of %zu claim(s): %zu classes, gaps %" PRIu64 ", overlaps %" PRIu64 ", outside %" PRIu64
           ", starts %s (expected %s)\n", claims.size(), total.intervals.size(), gaps, overlaps, outside,
           hex128(total.starts).c_str(), hex128(expected).c_str());
    printf("checker steps %" PRIu64 ", %.3f s on %u threads\n", total.checker_steps, seconds, threads);
    const std::string canonical2 = sorted_digest(total.keyed);
    printf("canonical %s\n", hex256(total.canon).c_str());
    printf("canonical2 %s\n", canonical2.c_str());
    for (const std::string& m : total.messages) printf("  %s\n", m.c_str());
    for (size_t i = 0; i < files.size(); ++i) printf("sha256 %s  %s\n", digests[i].c_str(), files[i].c_str());
    printf("%s: %" PRIu64 " failures\n", accepted ? "ACCEPTED" : "REJECTED", total.failures);
    if (!receipt.empty()) {
        // The receipt: the claim, the parameters, the certificate digests and the verdict.
        // tools/cert_ledger.py combines receipts into windows and a verified frontier.
        FILE* r = fopen(receipt.c_str(), "w");
        if (!r) { fprintf(stderr, "%s: cannot write\n", receipt.c_str()); return 2; }
        fprintf(r, "{\"format\": \"collatz-receipt-1\", \"accepted\": %s, \"sample\": %g, \"failures\": %" PRIu64 ","
                   " \"gpu_checked_prefixes\": %" PRIu64 ",\n",
                accepted ? "true" : "false", sample, total.failures, total.gpu_prefixes);
        fprintf(r, " \"spec\": {\"version\": %u, \"N\": %u, \"M\": %u, \"K\": %u, \"C\": %u, \"preimage_mod\": %u, "
                   "\"merge\": %u, \"window_shift\": %u, \"offset\": %u, \"B\": [",
                SPEC.version, SPEC.N, SPEC.M, SPEC.K, SPEC.C, SPEC.pmod, SPEC.merge, SPEC.wshift, SPEC.offset);
        for (int g = 0; g < 16; ++g) fprintf(r, "%s%u", g ? ", " : "", SPEC.B[g]);
        fprintf(r, "]},\n \"canonical\": \"%s\", \"canonical2\": \"%s\", \"start\": \"%s\", \"claims\": [",
                hex256(total.canon).c_str(), canonical2.c_str(), hex128(SPEC.S).c_str());
        for (size_t i = 0; i < claims.size(); ++i)
            fprintf(r, "%s[%u, \"%s\"]", i ? ", " : "", claims[i].first, hex128(claims[i].second).c_str());
        fprintf(r, "],\n \"starts\": \"%s\", \"bytes\": %" PRIu64 ", \"certificates\": [", hex128(total.starts).c_str(), bytes);
        for (size_t i = 0; i < digests.size(); ++i) fprintf(r, "%s\"%s\"", i ? ", " : "", digests[i].c_str());
        fprintf(r, "]}\n");
        fclose(r);
    }
    return accepted ? 0 : 1;
}
