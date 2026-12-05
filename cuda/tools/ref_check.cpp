// Independent reference for collatz_cudav7.cu at small N.
//
// It shares no code with the main program. Instead of the step-1 search tree, the
// step-2 bitvectors (magic indices, wraparound) and the step-3 jump table, it takes
// every start n < 2^N one at a time and applies the same rules to it directly, with
// plain step-by-step T on 128-bit integers. It prints the same hash and the same
// cutoff starts. Every merge exit is also checked exactly: the smaller number n1 is
// computed and its path is shown to reach the value the exit was taken at.
//
//   g++ -O2 -std=c++17 -pthread -o ref_check tools/ref_check.cpp
//   ./ref_check N [B=24] [K=0] [MERGE=K?1:0] [MOD=9] [THREADS=8] [WIDE=16] [NARROW=B]
// matches  echo "3 2 2 9 1 0" | ./c<N>  built with
//   -DARU_MAXBITS=N -DARU_LOOKAHEAD_BITS=B -DARU_JUMP_BITS=K -DARU_MERGE_EXITS=MERGE
//   -DARU_PREIMAGE_MOD=MOD -DARU_LOOKAHEAD_WIDE_GROUPS=WIDE -DARU_LOOKAHEAD_NARROW_BITS=NARROW
// (groups g < WIDE look B steps ahead, the others NARROW steps).
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <vector>
#include <thread>
#include <atomic>
#include <mutex>
#include <algorithm>
using u32 = uint32_t; using u64 = uint64_t; using u128 = unsigned __int128;

#ifndef ARU_WINDOW_SHIFT
#define ARU_WINDOW_SHIFT 0
#endif

static int N, B, K, MERGE, MOD, MBI, TPO, WIDE, NARROW;
constexpr int NUM = 306, DEN = 485; // 485/306 > log2(3)
#ifndef REF_CUTOFF_BITS
#define REF_CUTOFF_BITS 100 // the program's ARU_CUTOFF_BITS
#endif
constexpr int CUTOFF_BITS = REF_CUTOFF_BITS, GUARD_BITS = CUTOFF_BITS - 10, A_CAP = 8, B_CAP = 31;

// Terms joined by '+': decimal, 0x hex, 2^k, or a*2^k (e.g. 2^73, 0x200000000000000000000, 5*2^70).
static bool parse_u128(const char* text, u128& out) {
    out = 0;
    const char* p = text;
    for (;;) {
        u128 term = 1;
        bool have = false;
        if (p[0] != '2' || p[1] != '^') {
            const bool hex = p[0] == '0' && (p[1] == 'x' || p[1] == 'X');
            if (hex) p += 2;
            term = 0;
            for (;; ++p) {
                int d = -1;
                if (*p >= '0' && *p <= '9') d = *p - '0';
                else if (hex && *p >= 'a' && *p <= 'f') d = *p - 'a' + 10;
                else if (hex && *p >= 'A' && *p <= 'F') d = *p - 'A' + 10;
                if (d < 0) break;
                const u128 next = term * (hex ? 16 : 10) + d;
                if (next / (hex ? 16 : 10) != term) return false;
                term = next;
                have = true;
            }
            if (!have) return false;
            if (*p == '*') ++p; else goto add;
            if (p[0] != '2' || p[1] != '^') return false;
        }
        {
            p += 2;
            int k = 0;
            if (*p < '0' || *p > '9') return false;
            while (*p >= '0' && *p <= '9') k = 10 * k + (*p++ - '0');
            if (k > 126 || (term >> (127 - k)) != 0) return false;
            term <<= k;
        }
    add:
        if (out + term < out) return false;
        out += term;
        if (*p == 0) return true;
        if (*p++ != '+') return false;
    }
}

static inline u128 T(u128 x) { return (x & 1) ? (3 * x + 1) / 2 : x / 2; }
static inline int trailing_ones(u128 x) { int t = 0; while (x & 1) { x >>= 1; t++; } return t; }
static inline int trailing_zeros(u128 x) { int t = 0; while (!(x & 1)) { x >>= 1; t++; } return t; }

// The paper's dip_B (Definition 4.3) in units of 306k - 485f, over the B steps after m,
// with the program's conventions: Path-Merging needs an odd step inside the window, and
// the Odd-Even-Even pattern must end inside the window.
static int dip(u128 m, int B) {
    std::vector<int> odd(B + 1);
    for (int i = 1; i <= B; i++) { odd[i] = int(m & 1); m = T(m); }
    std::vector<int> cur(B + 1, 0);
    for (int k = 1; k <= B; k++) cur[k] = cur[k - 1] + (odd[k] ? NUM - DEN : NUM);
    int best = 0, last_odd = 0, evens = 0;
    for (int k = 0; k <= B; k++) {
        if (k >= 1) {
            if (odd[k]) { last_odd = k; evens = 0; } else evens++;
        }
        best = std::max(best, cur[k]);
        // Path-Merging (Lemmas 2.7, 2.8): T^k(m) = 2 mod 3 after an odd step and an even
        // number of even steps; it merges with (2 T^k(m) - 1)/3.
        if (last_odd && evens % 2 == 0) best = std::max(best, cur[k] + DEN - NUM);
        // Odd-Even-Even (Lemma 2.9): odd steps k+1..k+l, then two even steps.
        if (k < B && odd[k + 1]) {
            int l = 0; while (k + l + 1 <= B && odd[k + l + 1]) l++;
            if (k + l + 2 <= B && !odd[k + l + 1] && !odd[k + l + 2]) best = std::max(best, cur[k] + NUM);
        }
    }
    return best;
}

static bool preimage_kept(u64 r) { // r = start mod MOD
    const u64 r9 = r % 9;
    const bool kept9 = r9 == 0 || r9 == 1 || r9 == 3 || r9 == 6 || r9 == 7;
    return MOD == 9 ? kept9 : kept9 && r % 81 != 10;
}

struct Result {
    u32 hash = 0;
    u64 starts = 0, leaves = 0, cpu_leaves = 0, candidates = 0, rounds = 0;
    u64 exit_descent = 0, exit_j2 = 0, exit_oee = 0, exit_dip = 0;
    std::vector<u128> cutoffs;
};

[[noreturn]] static void fail(const char* what, u128 s) {
    fprintf(stderr, "ref_check: %s for start %llX%016llX\n", what, (unsigned long long)(u64)(s >> 64),
            (unsigned long long)(u64)s);
    std::exit(2);
}

// One odd/even pair: a = min(trailing ones, 8) odd steps, the cutoff test, then
// b = min(trailing zeros, 31) even steps.
static void pair(u128& m, u128 s, bool& cut, Result& r) {
    int a = std::min(trailing_ones(m), A_CAP);
    for (int i = 0; i < a; i++) m = T(m);
    if (m + 1 >= (u128(1) << CUTOFF_BITS)) {
        if (!cut) r.cutoffs.push_back(s);
        cut = true;
        m = 1;
    }
    int b = std::min(trailing_zeros(m), B_CAP);
    for (int i = 0; i < b; i++) m = T(m);
}

static void step3(u128 s, u128 m, Result& r) {
    r.candidates++;
    bool cut = false;
    for (;;) {
        r.rounds++;
        if (K == 0 || (m >> GUARD_BITS) != 0) {
            pair(m, s, cut, r); pair(m, s, cut, r);
            r.hash ^= u32(m + 1);
            if (m + 1 < s) { r.exit_descent++; return; }
            continue;
        }
        int f = 0;
        for (int i = 0; i < K; i++) { f += int(m & 1); m = T(m); }
        if (m + 1 >= (u128(1) << CUTOFF_BITS)) fail("jump crossed the cutoff", s);
        r.hash ^= u32(m + 1);
        if (m + 1 < s) { r.exit_descent++; return; }
        if (!MERGE || s < 64) continue;
        if (ARU_WINDOW_SHIFT) {
            if ((m >> ARU_WINDOW_SHIFT) >= s - 1) continue;
            const u64 period = u64(1) << K, residue = u64(m) % period;
            u128 low = residue, high = residue + period, actual = m;
            u32 q = 0;
            for (int i = 0; i < K; ++i) {
                low = T(low); high = T(high); actual = T(actual);
                for (int a = 1; a <= ARU_WINDOW_SHIFT; ++a)
                    if ((low << a) < residue && ((high - low) << a) <= period) {
                        if ((actual << a) >= m) fail("bad window factor", s);
                        q = std::max(q, u32(a));
                    }
            }
            if (f >= 2 && m % 9 == 8) {
                const u128 partner = 4 * ((m + 1) / 9) - 1;
                if (T(T(partner)) != m) fail("bad J2 witness", s);
                q = std::max(q, 1u);
            }
            const int odd = trailing_ones(m);
            if (odd && odd + 2 <= K) {
                u128 v = m;
                for (int i = 0; i < odd; ++i) v = T(v);
                if (v % 4 == 0) {
                    u128 partner = (m - 1) / 2;
                    for (int i = 0; i < odd + 1; ++i) partner = T(partner);
                    if (partner != T(T(v))) fail("bad OEE witness", s);
                    q = std::max(q, 1u);
                }
            }
            if ((m >> q) < s - 1) { r.exit_dip++; return; }
            continue;
        }
        // m = 8 mod 9 (with >= 2 odd steps in the window, so it is a property of the
        // window's residue): m = T^2(n1) with n1 = 4(m + 1)/9 - 1.
        if (f >= 2 && m % 9 == 8 && m + 1 <= 9 * (s / 4)) {
            const u128 n1 = 4 * ((m + 1) / 9) - 1;
            if (!(n1 < s) || T(T(n1)) != m) fail("bad 8 mod 9 merge", s);
            r.exit_j2++; return;
        }
        // Odd-Even-Even inside the next K steps, and (m - 1)/2 < s.
        if (m & 1) {
            const int l = trailing_ones(m);
            u128 x = m; for (int i = 0; i < l; i++) x = T(x);
            if (l + 2 <= K && x % 4 == 0 && m <= 2 * s) {
                const u128 n1 = (m - 1) / 2;
                u128 a = m, b = n1;
                for (int i = 0; i < l + 2; i++) a = T(a);
                for (int i = 0; i < l + 1; i++) b = T(b);
                if (!(n1 < s) || a != b) fail("bad Odd-Even-Even merge", s);
                r.exit_oee++; return;
            }
        }
    }
}

static void check_start(u128 n, Result& r) {
    r.starts++;
    // The case "3 2 2 9 1 0": n = 3 mod 4, two odd steps, Odd-Even-Even in play.
    u128 v = T(T(n));
    u32 k = 2, f = 2, de = 1, ne = 0;
    for (;;) {
        if (DEN * f <= NUM * k) return;                                         // Descent (Thm 4.1)
        if (ne >= 2 && ne % 2 == 0 && NUM * (k - 1) >= DEN * (f - 1)) return;   // Path-Merging
        if ((int)k == MBI) break;
        const u32 inplay = NUM * (k + 1) >= DEN * f;
        if (v & 1) { v = (3 * v + 1) / 2; f++; de = (de | inplay) & ~2u; ne = 0; }
        else { if (de >= 2) return; v /= 2; de <<= 1; ne++; }                   // Odd-Even-Even
        k++;
    }
    r.leaves++;
    const int g = int(f) - TPO;
    if (g < 16) {
        const int cutoff = DEN * TPO - NUM * MBI + DEN * g;
        if (dip(v, g < WIDE ? B : NARROW) > cutoff) return;
    } else {
        r.cpu_leaves++;
    }
    if (!preimage_kept(n % MOD)) return;
    step3(n, v, r);
}

int main(int argc, char** argv) {
    if (argc < 2) { fprintf(stderr, "usage: ref_check N [B] [K] [MERGE] [MOD] [THREADS]\n"); return 1; }
    N = atoi(argv[1]);
    B = argc > 2 ? atoi(argv[2]) : 24;
    K = argc > 3 ? atoi(argv[3]) : 0;
    MERGE = argc > 4 ? atoi(argv[4]) : (K ? 1 : 0);
    MOD = argc > 5 ? atoi(argv[5]) : 9;
    const int threads = argc > 6 ? atoi(argv[6]) : 8;
    WIDE = argc > 7 ? atoi(argv[7]) : 16;
    NARROW = argc > 8 ? atoi(argv[8]) : B;
    if (N < 20 || N > 44 || B < 16 || B > 40 || NARROW < 16 || NARROW > B || WIDE < 0 || WIDE > 16 || K < 0 || K > 15 || (MERGE && !K) || (MOD != 9 && MOD != 81)) {
        fprintf(stderr, "bad arguments\n"); return 1;
    }
    MBI = N - 10;
    // COLLATZ_START = S, as in the program: check the window [S, S + 2^N) instead of [0, 2^N).
    u128 start = 0;
    if (const char* text = std::getenv("COLLATZ_START"); text && *text) {
        if (!parse_u128(text, start) || start % (u128(1) << MBI) != 0 || (start >> 80) != 0) {
            fprintf(stderr, "bad COLLATZ_START %s\n", text); return 1;
        }
    }
    TPO = MBI * NUM / DEN + 1;
    const u64 quarters = u64(1) << (N - 2); // starts 4q + 3 < 2^N
    const u64 chunk = u64(1) << 20;
    std::atomic<u64> next{0};
    std::vector<Result> res(threads);
    std::vector<std::thread> ts;
    for (int t = 0; t < threads; t++) ts.emplace_back([&, t] {
        for (u64 c; (c = next.fetch_add(chunk)) < quarters;)
            for (u64 q = c; q < std::min(quarters, c + chunk); q++) check_start(start + 4 * q + 3, res[t]);
    });
    for (auto& t : ts) t.join();
    Result all;
    for (auto& r : res) {
        all.hash ^= r.hash; all.starts += r.starts; all.leaves += r.leaves; all.cpu_leaves += r.cpu_leaves;
        all.candidates += r.candidates; all.rounds += r.rounds;
        all.exit_descent += r.exit_descent; all.exit_j2 += r.exit_j2; all.exit_oee += r.exit_oee; all.exit_dip += r.exit_dip;
        all.cutoffs.insert(all.cutoffs.end(), r.cutoffs.begin(), r.cutoffs.end());
    }
    fprintf(stderr, "Window exits = %llu, total rounds = %llu\n",
            (unsigned long long)all.exit_dip, (unsigned long long)all.rounds);
    std::sort(all.cutoffs.begin(), all.cutoffs.end());
    for (u128 s : all.cutoffs) printf("%llX%016llX\n", (unsigned long long)(u64)(s >> 64), (unsigned long long)(u64)s);
    fprintf(stderr, "N=%d B=%d (groups >= %d: %d) K=%d merge=%d mod=%d: starts %llu, leaves %llu (%llu without lookahead), "
                    "candidates %llu, rounds %.3f per candidate, exits descent %llu / 8 mod 9 %llu / OEE %llu, "
                    "cutoffs %zu\nComplete hash = %X.\n",
            N, B, WIDE, NARROW, K, MERGE, MOD, (unsigned long long)all.starts, (unsigned long long)all.leaves,
            (unsigned long long)all.cpu_leaves, (unsigned long long)all.candidates,
            all.candidates ? double(all.rounds) / all.candidates : 0.0, (unsigned long long)all.exit_descent,
            (unsigned long long)all.exit_j2, (unsigned long long)all.exit_oee, all.cutoffs.size(), all.hash);
}
