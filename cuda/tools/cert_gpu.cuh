#pragma once
// On-device checker for the per-start layer of an ARU_CERTIFY certificate (CERTIFY.md).
//
// The program's certify build leaves, for every batch of depth-M prefixes, a buffer of
// certificate words in GPU memory: per prefix with step-3 survivors, its launch index, the
// survivor count and one packed word (suffix | exit << 10 | steps << 13) per survivor. The
// CPU checker (tools/cert_check.cpp) needs all of it copied to the host, which at N = 52 is
// about 170 GB/s on an RTX 5070 Ti. This checker reads the buffer where it is and checks
// every start of every prefix in the batch with the same relation as cert_check:
//
//   Good(n):  there are m, u, w with 1 <= m < n and T^u(n) = T^w(m),
//
// for T(x) = x/2 (x even), (3x+1)/2 (x odd), with exact 128-bit arithmetic (192-bit with
// CERT_WIDE=1, see ux below). It shares no
// code with the program: no lookahead bitvectors, no jump table, no 306/485 approximation,
// no sieve. It includes nothing from the program and is given only the prefix records, the
// certificate words and the claim's parameters (S, M, K, window shift, odd-count offset and
// the lookahead width per odd-count group, which only bound how far it searches).
//
// Per start n = base + 2^M h of a prefix, with T^M(n) = A h + V computed by stepping base's
// affine form M times:
//  - a listed start (exit e, steps t) must close at x = T^(M+t)(n): x < n, or a PM, J2 or
//    OEE merge with an explicit smaller start that is stepped forward to meet x; with a
//    window shift, a descent within K more steps is also accepted;
//  - an unlisted start must be n = T^j(m) for an explicit smaller m (n = 2 mod 3, 4 mod 9,
//    10 mod 81), or close as above within B steps after step M;
//  - cutoff starts, saturated step counts that do not close within 2^20 steps, and paths
//    that leave 128 bits (192 with CERT_WIDE) are handed to the host, which follows them with arbitrary
//    precision until they descend (big_descent below).
// Malformed buffers (a prefix listed twice, a start listed twice, counts out of range) are
// failures. Coverage (that the records tile the window) and the class records stay with
// cert_check, which reads the structural stream the program still writes.

#include <cuda_runtime.h>

#include "cert_u192.hpp"

#include <algorithm>
#include <chrono>
#include <cinttypes>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <mutex>
#include <string>
#include <type_traits>
#include <vector>

namespace certgpu {

using u32 = std::uint32_t;
using u64 = std::uint64_t;
using u128 = unsigned __int128;
using ull = unsigned long long;

#ifndef CERT_WIDE
#define CERT_WIDE 0
#endif
// The checker's integer type ux: unsigned __int128, or u192 (tools/cert_u192.hpp) with
// CERT_WIDE=1. Windows must end at or below 2^WINDOW_MAX_BITS. A start n < 2^W then has
// T^M(n) = 3^f h + v < 3^M 2^(W - M) + 3^M <= 2^(W + 0.585 M + 1) <= 2^(W + 37.3) (M <= 62),
// which is 2^123.3 at W = 86 and 2^155.3 at W = 118, so A h + V is exact; every later
// value is either checked by step() (which refuses where 3x + 1 would not fit) or is
// below a bound derived from n (Bounds, far_bound: at most 9(n + 1)/4 + 1 < 2^(W + 2)).
using ux = std::conditional_t<CERT_WIDE, u192, u128>;
constexpr u32 UX_BITS = CERT_WIDE ? 192 : 128;
constexpr u32 WINDOW_MAX_BITS = CERT_WIDE ? 118 : 86;

constexpr u32 STEP_MAX = (1u << 19) - 1;    // a step count the producer did not record
constexpr u32 SEARCH_LIMIT = 1u << 20;      // steps searched on the GPU for such a start
constexpr u32 FAIL_SLOTS = 16;              // failing starts reported per batch
constexpr u32 EXC_CAPACITY = 1u << 14;      // starts handed to the host per batch
constexpr u32 WARPS_PER_BLOCK = 8;

enum : u32 {
    C_PREFIXES, C_STARTS, C_LISTED, C_PREIMAGE, C_LOOKAHEAD, C_STEPS, C_SATURATED, C_EXCEPTIONS,
    C_FAILURES, C_MALFORMED, C_COUNT
};
enum : u32 { FAIL_LISTED = 1, FAIL_UNLISTED = 2, FAIL_MALFORMED = 3 };
enum : u32 { EXC_CUTOFF = 1, EXC_LONG = 2 };

struct Spec {
    u128 S;                  // the window [S, S + 2^(M+10))
    u32 M, K, wshift, offset;
    u32 B[16];               // lookahead width per odd-count group
    ux inv3, inv9, inv81;    // inverses mod 2^UX_BITS, for exact division
    u32 H81, H9, p81;        // (S >> M) mod 81 and mod 9, 2^M mod 81 (fast path residues)
    u32 scan_jumps;          // COLLATZ_CERT_GPU_JUMPSCAN=1: unlisted starts search with jumps
    u32 skip;                // COLLATZ_CERT_GPU_SKIP (timing only; any value rejects): 1 preimage, 2 lookahead, 4 listed
};

struct Out {
    ull count[C_COUNT];
    u32 fail_kind[FAIL_SLOTS];
    u64 fail_lo[FAIL_SLOTS], fail_hi[FAIL_SLOTS];
    u32 exc_kind[EXC_CAPACITY];
    u64 exc_lo[EXC_CAPACITY], exc_hi[EXC_CAPACITY];
};

// ---------------------------------------------------------------------------------------
// The map, on 128-bit values. step() returns false where 3x + 1 would not fit.
__host__ __device__ __forceinline__ u128 make128(u64 hi, u64 lo) { return (u128(hi) << 64) | lo; }
// (2^UX_BITS - 2) / 3: the largest odd x whose 3x + 1 fits.
__host__ __device__ __forceinline__ ux step_top() {
#if CERT_WIDE
    return u192::from_words(0x5555555555555554ull, 0x5555555555555555ull, 0x5555555555555555ull);
#else
    return make128(0x5555555555555555ull, 0x5555555555555554ull);
#endif
}
__host__ __device__ __forceinline__ bool step(ux& x) {
    if (x & 1) {
        // 3x + 1 < 2^UX_BITS exactly when x <= (2^UX_BITS - 2) / 3 = 0x5555...54.
        if (x > step_top()) return false;
        x = x + (x >> 1) + 1; // (3x + 1)/2 for odd x
    } else {
        x >>= 1;
    }
    return true;
}
__host__ __device__ __forceinline__ u32 ctz128(u128 x) { // x != 0
    const u64 lo = u64(x);
#ifdef __CUDA_ARCH__
    return lo ? u32(__ffsll((long long)lo) - 1) : 64 + u32(__ffsll((long long)u64(x >> 64)) - 1);
#else
    return lo ? u32(__builtin_ctzll(lo)) : 64 + u32(__builtin_ctzll(u64(x >> 64)));
#endif
}
__host__ __device__ __forceinline__ u32 ctzx(u128 x) { return ctz128(x); }
__host__ __device__ __forceinline__ u32 ctzx(const u192& x) { return u192_ctz(x); }
// t steps; runs of even steps are taken as one shift.
__host__ __device__ __forceinline__ bool steps(ux& x, u32 t, ull& work) {
    while (t > 0) {
        if (x == 0) return false;
        if (x & 1) {
            if (!step(x)) return false;
            --t;
        } else {
            u32 z = ctzx(x);
            z = z < t ? z : t;
            x >>= z;
            t -= z;
        }
        ++work;
    }
    return true;
}
__host__ __device__ __forceinline__ u32 trailing_ones(ux x) { return ctzx(~x); }
// x mod m for a small constant m: 2^64 mod m, then the two limbs.
template <u32 m>
__host__ __device__ __forceinline__ u32 mod_const(u128 x) {
    constexpr u64 p64 = (~0ull % m + 1) % m;
    return u32(((u64(x >> 64) % m) * p64 + u64(x) % m) % m);
}

template <u32 m>
__host__ __device__ __forceinline__ u32 mod_const(const u192& x) { return u192_mod<m>(x); }

// The merge relations at a state x = T^u(n): an explicit m < n with T^w(m) = T^v(x).
// Preimage of one odd step: x = 2 mod 3 gives y = (2x - 1)/3, odd, with T(y) = x.
__host__ __device__ __forceinline__ bool merge_pm(const Spec& sp, ux x, ux n) {
    if (mod_const<3>(x) != 2) return false;
    const ux y = 2 * ((x - 2) * sp.inv3) + 1; // (x - 2)/3 is exact
    if (y == 0 || y >= n) return false;
    ux t = y;
    return step(t) && t == x;
}
// Two steps back: x = 8 mod 9 gives n1 = 4(x + 1)/9 - 1 with T^2(n1) = x.
__host__ __device__ __forceinline__ bool merge_j2(const Spec& sp, ux x, ux n) {
    if (mod_const<9>(x) != 8) return false;
    const ux q = (x - 8) * sp.inv9 + 1; // (x + 1)/9
    if (q >> (UX_BITS - 2)) return false; // 4q - 1 must fit
    const ux n1 = 4 * q - 1;
    if (n1 == 0 || n1 >= n) return false;
    ux t = n1;
    return step(t) && step(t) && t == x;
}
// Odd-even-even: x odd with l trailing ones and T^l(x) = 0 mod 4. Then m = (x - 1)/2 has
// T^(l+1)(m) = T^(l+2)(x).
__host__ __device__ __forceinline__ bool merge_oee(ux x, ux n) {
    if (!(x & 1) || x < 3) return false;
    const ux m = x >> 1;
    if (m >= n) return false;
    const u32 l = trailing_ones(x);
    ux a = x, b = m;
    for (u32 i = 0; i < l; ++i) if (!step(a)) return false;
    if (u32(a) & 3) return false;
    if (!step(a) || !step(a)) return false;
    for (u32 i = 0; i <= l; ++i) if (!step(b)) return false;
    return a == b;
}
// Every merge's m is at least min((2x-1)/3, (x-1)/2, 4(x+1)/9 - 1). When x >= 2n + 1 and
// x + 1 >= ceil(9(n+1)/4), none is below n, so no residue needs to be computed: far(n) is
// the least such x.
__host__ __device__ __forceinline__ ux far_bound(ux n) {
    const ux a = 2 * n + 1, b = (9 * (n + 1) + 3) / 4 - 1;
    return a > b ? a : b;
}
__host__ __device__ __forceinline__ bool closes_at(const Spec& sp, ux x, ux n, ux far) {
    if (x < n) return true;
    if (x >= far) return false;
    const u32 r9 = mod_const<9>(x);
    return (r9 % 3 == 2 && merge_pm(sp, x, n)) || (r9 == 8 && merge_j2(sp, x, n)) || merge_oee(x, n);
}
// n itself is a later state of a smaller start: n = T((2n-1)/3) for n = 2 mod 3,
// n = T^3((8n-5)/9) for n = 4 mod 9, n = T^6((64n-73)/81) for n = 10 mod 81.
__host__ __device__ __forceinline__ bool preimage_ok(const Spec& sp, ux n, u32 r81) { // r81 = n mod 81
    const u32 mods[3] = {3, 9, 81}, res[3] = {2, 4, 10}, shift[3] = {1, 3, 6}, sub[3] = {1, 5, 73},
              back[3] = {1, 3, 6};
    const ux inv[3] = {sp.inv3, sp.inv9, sp.inv81};
    for (int i = 0; i < 3; ++i) {
        if (r81 % mods[i] != res[i]) continue;
        if (n > ((~ux(0)) - sub[i]) >> shift[i]) continue;
        const ux num = (n << shift[i]) - sub[i];
        // n = res mod mods[i] makes num divisible by mods[i] (2*2-1 = 3, 4*8-5 = 27,
        // 10*64-73 = 7*81), so this is num / mods[i]. Soundness does not rest on that: m is
        // stepped forward below and must reach n exactly.
        const ux m = num * inv[i];
        if (m == 0 || m >= n) continue;
        ux t = m;
        bool ok = true;
        for (u32 j = 0; j < back[i] && ok; ++j) ok = step(t);
        if (ok && t == n) return true;
    }
    return false;
}

__device__ __forceinline__ void report_failure(Out* out, ux n, u32 kind) {
    const ull slot = atomicAdd(&out->count[C_FAILURES], 1ull);
    if (slot < FAIL_SLOTS) {
        out->fail_kind[slot] = kind;
        out->fail_lo[slot] = u64(n);
        out->fail_hi[slot] = u64(n >> 64);
    }
}
__device__ __forceinline__ void hand_to_host(Out* out, ux n, u32 kind) {
    const ull slot = atomicAdd(&out->count[C_EXCEPTIONS], 1ull);
    if (slot < EXC_CAPACITY) {
        out->exc_kind[slot] = kind;
        out->exc_lo[slot] = u64(n);
        out->exc_hi[slot] = u64(n >> 64);
    }
}

// The buffer has one word count per producer warp, then equal segments. Each segment is a
// sequence of (launch index, survivor count, survivor words). at[i] gets the position of
// prefix i's entry; every malformation is a failure.
__global__ void index_kernel(const u32* cert, u32 warps, u32 seg_words, u32 prefixes, u32* at, Out* out) {
    const u32 w = blockIdx.x * blockDim.x + threadIdx.x;
    if (w >= warps) return;
    const u32 used = cert[w];
    if (used > seg_words) { atomicAdd(&out->count[C_MALFORMED], 1ull); return; }
    u32 pos = warps + w * seg_words;
    const u32 end = pos + used;
    while (pos < end) {
        if (end - pos < 2) { atomicAdd(&out->count[C_MALFORMED], 1ull); return; }
        const u32 idx = cert[pos], total = cert[pos + 1];
        if (idx >= prefixes || total == 0 || total > 1024 || end - pos - 2 < total) {
            atomicAdd(&out->count[C_MALFORMED], 1ull);
            return;
        }
        if (atomicCAS(&at[idx], ~0u, pos) != ~0u) { atomicAdd(&out->count[C_MALFORMED], 1ull); return; }
        pos += 2 + total;
    }
}

// One warp per prefix record (records: stride words each, base in the first two).
__global__ void __launch_bounds__(WARPS_PER_BLOCK * 32)
check_kernel(Spec sp, const u32* records, u32 stride, u32 prefixes, const u32* cert, const u32* at, Out* out) {
    __shared__ u32 listed_bits[WARPS_PER_BLOCK][32];
    constexpr u32 full = 0xffffffffu;
    const u32 lane = threadIdx.x % 32, wib = threadIdx.x / 32;
    u32* bits = listed_bits[wib];
    const u32 nwarps = gridDim.x * WARPS_PER_BLOCK;
    ull c[C_COUNT] = {};
    const ux H = sp.S >> sp.M;
    for (u32 p = blockIdx.x * WARPS_PER_BLOCK + wib; p < prefixes; p += nwarps) {
        const u64 base = u64(records[size_t(p) * stride]) | (u64(records[size_t(p) * stride + 1]) << 32);
        if (sp.M < 64 && (base >> sp.M) != 0) {
            if (lane == 0) report_failure(out, base, FAIL_MALFORMED);
            continue;
        }
        // T^M(base + 2^M h) = A h + V: the first M parities are those of base.
        ux A = ux(1) << sp.M, V = base;
        u32 f = 0;
        for (u32 j = 0; j < sp.M; ++j) {
            if (V & 1) { A = (A >> 1) * 3; V = V + (V >> 1) + 1; ++f; }
            else { A >>= 1; V >>= 1; }
        }
        const u32 g = f >= sp.offset ? f - sp.offset : 99;
        const u32 look = g < 16 ? sp.B[g] : 0;
        if (lane == 0) ++c[C_PREFIXES];

        const u32 pos = at[p];
        const u32 count = pos == ~0u ? 0 : cert[pos + 1];
        const u32* words = cert + pos + 2;
        bits[lane] = 0;
        __syncwarp();
        bool dup = false;
        for (u32 i = lane; i < count; i += 32) {
            const u32 s = words[i] & 1023;
            const u32 old = atomicOr(&bits[s >> 5], 1u << (s & 31));
            dup |= (old >> (s & 31)) & 1;
        }
        __syncwarp();
        if (__any_sync(full, dup)) {
            if (lane == 0) report_failure(out, base, FAIL_MALFORMED);
            continue;
        }
        // Unlisted starts: a smaller preimage, or a closing relation within B steps.
        for (u32 j = lane; j < 1024; j += 32) {
            const ux h = H + j;
            const ux n = (h << sp.M) + base;
            if (n == 0) continue; // not in the window
            ++c[C_STARTS];
            if ((bits[j >> 5] >> (j & 31)) & 1) continue;
            if (n == 1) continue; // the base case
            if (preimage_ok(sp, n, mod_const<81>(n))) { ++c[C_PREIMAGE]; continue; }
            ux x = A * h + V;
            const ux far = far_bound(n);
            bool ok = false;
            for (u32 i = 0; i <= look; ++i) {
                if (closes_at(sp, x, n, far)) { ok = true; break; }
                if (!step(x)) break;
                ++c[C_STEPS];
            }
            if (ok) ++c[C_LOOKAHEAD];
            else report_failure(out, n, FAIL_UNLISTED);
        }
        // Listed starts: the relation at T^(M+t)(n).
        for (u32 i = lane; i < count; i += 32) {
            const u32 w = words[i];
            const u32 s = w & 1023, e = (w >> 10) & 7, t = w >> 13;
            const ux h = H + s;
            const ux n = (h << sp.M) + base;
            if (n <= 1) continue;
            ++c[C_LISTED];
            if (e == 4) { hand_to_host(out, n, EXC_CUTOFF); continue; }
            ux x = A * h + V;
            if (t == STEP_MAX) {
                ++c[C_SATURATED];
                bool ok = false;
                const ux far = far_bound(n);
                for (u32 k = 0; k < SEARCH_LIMIT; ++k) {
                    if (closes_at(sp, x, n, far)) { ok = true; break; }
                    if (!step(x)) break;
                    ++c[C_STEPS];
                }
                if (!ok) hand_to_host(out, n, EXC_LONG);
                continue;
            }
            if (!steps(x, t, c[C_STEPS])) { hand_to_host(out, n, EXC_LONG); continue; }
            if (x < n || merge_pm(sp, x, n) || merge_j2(sp, x, n) || merge_oee(x, n)) continue;
            bool ok = false;
            if (sp.wshift) {
                for (u32 k = 0; k < sp.K && !ok; ++k) {
                    if (!step(x)) break;
                    ++c[C_STEPS];
                    ok = x < n;
                }
            }
            if (!ok) report_failure(out, n, FAIL_LISTED);
        }
    }
    for (u32 k = 0; k < C_EXCEPTIONS; ++k) { // the counters kept per lane
        ull v = c[k];
        for (u32 o = 16; o > 0; o /= 2) v += __shfl_down_sync(full, v, o);
        if (lane == 0 && v) atomicAdd(&out->count[k], v);
    }
}

#include "cert_gpu_fast.inc"

// ---------------------------------------------------------------------------------------
// Host side. Arbitrary precision for the starts handed back (cutoffs and long paths).
struct Big {
    std::vector<u32> w; // little-endian, no leading zeros
    explicit Big(u128 v = 0) { while (v) { w.push_back(u32(v)); v >>= 32; } }
    bool odd() const { return !w.empty() && (w[0] & 1); }
    void trim() { while (!w.empty() && w.back() == 0) w.pop_back(); }
    void half() {
        u32 carry = 0;
        for (size_t i = w.size(); i-- > 0;) { const u32 x = w[i]; w[i] = (x >> 1) | (carry << 31); carry = x & 1; }
        trim();
    }
    void step() {
        if (odd()) {
            u64 carry = 1;
            for (u32& x : w) { const u64 t = u64(x) * 3 + carry; x = u32(t); carry = t >> 32; }
            if (carry) w.push_back(u32(carry));
        }
        half();
    }
    bool less(const Big& o) const {
        if (w.size() != o.w.size()) return w.size() < o.w.size();
        for (size_t i = w.size(); i-- > 0;) if (w[i] != o.w[i]) return w[i] < o.w[i];
        return false;
    }
};
static bool big_descent(u128 n, u64& work) {
    Big b(n), start(n);
    for (u64 i = 0; i < (u64(1) << 32); ++i) {
        b.step();
        ++work;
        if (b.less(start)) return true;
    }
    return false;
}
static std::string hex128(u128 v) {
    char t[40];
    if (v >> 64) snprintf(t, sizeof t, "0x%" PRIx64 "%016" PRIx64, u64(v >> 64), u64(v));
    else snprintf(t, sizeof t, "0x%" PRIx64, u64(v));
    return t;
}
static ux inverse(ux d) { // d odd: Newton's iteration doubles the correct low bits (3 -> 384)
    ux x = d;
    for (int i = 0; i < 7; ++i) x *= ux(2) - d * x;
    return x;
}

// The run's totals over all batches.
struct Totals {
    std::mutex mutex;
    ull count[C_COUNT] = {};
    ull resolved = 0, host_steps = 0, batches = 0;
    double index_ms = 0, kernel_ms = 0, wall_ms = 0; // COLLATZ_CERT_GPU_TIME=1
    std::vector<std::string> messages;
};
static Totals TOTALS;

// One per batch slot: scratch for the index and the results.
struct Context {
    Spec spec{};
    u32* at = nullptr;
    u32 at_capacity = 0;
    Out* d_out = nullptr;
    Out* h_out = nullptr;
    int sms = 0;
    const JumpTable* table = nullptr;
    bool plain = false;   // COLLATZ_CERT_GPU_PLAIN=1: the plain kernel (for comparisons)
    void init(const Spec& s) {
        if (s.M + 10 > 80 || s.S + (u128(1) << (s.M + 10)) > (u128(1) << WINDOW_MAX_BITS)) {
            fprintf(stderr, "GPU certificate check: the window must end at or below 2^%u%s\n", WINDOW_MAX_BITS,
                    CERT_WIDE ? "" : " (build with CERT_WIDE=1 for windows up to 2^118)");
            std::exit(EXIT_FAILURE);
        }
        spec = s;
        spec.inv3 = inverse(3); spec.inv9 = inverse(9); spec.inv81 = inverse(81);
        spec.H81 = u32((spec.S >> spec.M) % 81);
        spec.H9 = u32((spec.S >> spec.M) % 9);
        spec.p81 = u32((u128(1) << spec.M) % 81);
        plain = std::getenv("COLLATZ_CERT_GPU_PLAIN") != nullptr;
        if (const char* k = std::getenv("COLLATZ_CERT_GPU_SKIP")) spec.skip = u32(atoi(k));
        spec.scan_jumps = std::getenv("COLLATZ_CERT_GPU_JUMPSCAN") != nullptr;
        if (!plain) table = device_jump_table(spec);
        if (!d_out) {
            if (cudaMalloc(&d_out, sizeof(Out)) != cudaSuccess || cudaMallocHost(&h_out, sizeof(Out)) != cudaSuccess) {
                fprintf(stderr, "GPU certificate check: allocation failed\n");
                std::exit(EXIT_FAILURE);
            }
            int dev = 0;
            cudaGetDevice(&dev);
            cudaDeviceGetAttribute(&sms, cudaDevAttrMultiProcessorCount, dev);
        }
    }
    void release() {
        if (at) cudaFree(at);
        if (d_out) cudaFree(d_out);
        if (h_out) cudaFreeHost(h_out);
        at = nullptr; d_out = nullptr; h_out = nullptr; at_capacity = 0;
    }
    // Checks one batch whose solve has finished on stream; returns the batch's failures.
    u64 check(cudaStream_t stream, const u32* records, u32 stride, u32 prefixes, const u32* cert, u32 warps,
              u32 seg_words) {
        if (prefixes > at_capacity) {
            if (at) cudaFree(at);
            at_capacity = prefixes + prefixes / 4;
            if (cudaMalloc(&at, size_t(at_capacity) * sizeof(u32)) != cudaSuccess) {
                fprintf(stderr, "GPU certificate check: allocation failed\n");
                std::exit(EXIT_FAILURE);
            }
        }
        static const bool timing = std::getenv("COLLATZ_CERT_GPU_TIME") != nullptr;
        cudaEvent_t ev[3];
        if (timing) for (auto& e : ev) cudaEventCreate(&e);
        const auto wall0 = std::chrono::steady_clock::now();
        if (timing) cudaEventRecord(ev[0], stream);
        cudaMemsetAsync(d_out, 0, offsetof(Out, fail_kind), stream);
        cudaMemsetAsync(at, 0xff, size_t(prefixes) * sizeof(u32), stream);
        if (warps) index_kernel<<<(warps + 255) / 256, 256, 0, stream>>>(cert, warps, seg_words, prefixes, at, d_out);
        if (timing) cudaEventRecord(ev[1], stream);
        const u32 blocks = std::min<u32>((prefixes + WARPS_PER_BLOCK - 1) / WARPS_PER_BLOCK, u32(sms) * 8);
        if (blocks && plain) check_kernel<<<blocks, WARPS_PER_BLOCK * 32, 0, stream>>>(spec, records, stride, prefixes, cert, at, d_out);
        if (blocks && !plain)
            check_kernel_fast<<<blocks, WARPS_PER_BLOCK * 32, 0, stream>>>(spec, records, stride, prefixes, cert, at, d_out, table);
        if (timing) cudaEventRecord(ev[2], stream);
        cudaMemcpyAsync(h_out, d_out, offsetof(Out, exc_kind), cudaMemcpyDeviceToHost, stream);
        if (cudaStreamSynchronize(stream) != cudaSuccess || cudaGetLastError() != cudaSuccess) {
            fprintf(stderr, "GPU certificate check: kernel failed\n");
            std::exit(EXIT_FAILURE);
        }
        const Out& o = *h_out;
        const ull exc = o.count[C_EXCEPTIONS];
        u64 failures = o.count[C_FAILURES] + o.count[C_MALFORMED];
        std::vector<std::string> msgs;
        static const char* kinds[] = {"", "listed start does not close", "unlisted start does not close",
                                      "malformed prefix"};
        for (u32 i = 0; i < std::min<ull>(o.count[C_FAILURES], FAIL_SLOTS); ++i)
            msgs.push_back(std::string(kinds[o.fail_kind[i] & 3]) + ": n=" + hex128((u128(o.fail_hi[i]) << 64) | o.fail_lo[i]));
        if (o.count[C_MALFORMED]) msgs.push_back("malformed certificate buffer");
        ull resolved = 0, host_steps = 0;
        if (exc > EXC_CAPACITY) {
            failures += exc;
            msgs.push_back("too many starts for the host: " + std::to_string(exc));
        } else if (exc) {
            std::vector<u64> lo(exc), hi(exc);
            cudaMemcpy(lo.data(), d_out->exc_lo, exc * sizeof(u64), cudaMemcpyDeviceToHost);
            cudaMemcpy(hi.data(), d_out->exc_hi, exc * sizeof(u64), cudaMemcpyDeviceToHost);
            for (ull i = 0; i < exc; ++i) {
                const u128 n = (u128(hi[i]) << 64) | lo[i];
                u64 work = 0;
                if (big_descent(n, work)) ++resolved;
                else { ++failures; msgs.push_back("handed-back start does not descend: n=" + hex128(n)); }
                host_steps += work;
            }
        }
        float index_ms = 0, kernel_ms = 0;
        if (timing) {
            cudaEventElapsedTime(&index_ms, ev[0], ev[1]);
            cudaEventElapsedTime(&kernel_ms, ev[1], ev[2]);
            for (auto& e : ev) cudaEventDestroy(e);
        }
        const double wall_ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - wall0).count();
        std::lock_guard<std::mutex> lock(TOTALS.mutex);
        TOTALS.index_ms += index_ms;
        TOTALS.kernel_ms += kernel_ms;
        TOTALS.wall_ms += wall_ms;
        for (u32 k = 0; k < C_COUNT; ++k) TOTALS.count[k] += o.count[k];
        TOTALS.resolved += resolved;
        TOTALS.host_steps += host_steps;
        ++TOTALS.batches;
        for (auto& m : msgs) if (TOTALS.messages.size() < 20) TOTALS.messages.push_back(m);
        return failures;
    }
};

// Prints the run's verdict; returns true if every checked start held.
static bool report() {
    const Totals& t = TOTALS;
    const ull failures = t.count[C_FAILURES] + t.count[C_MALFORMED] + (t.count[C_EXCEPTIONS] - t.resolved);
    fprintf(stderr,
            "GPU certificate check: %llu batches, %llu prefixes, %llu starts (preimage %llu, lookahead %llu, "
            "listed %llu, saturated %llu), %llu GPU steps, %llu handed to the host (%llu resolved, %llu steps): "
            "%s, %llu failures.\n",
            t.batches, t.count[C_PREFIXES], t.count[C_STARTS], t.count[C_PREIMAGE], t.count[C_LOOKAHEAD],
            t.count[C_LISTED], t.count[C_SATURATED], t.count[C_STEPS], t.count[C_EXCEPTIONS], t.resolved,
            t.host_steps, failures ? "REJECTED" : "ACCEPTED", failures);
    if (std::getenv("COLLATZ_CERT_GPU_TIME"))
        fprintf(stderr, "GPU certificate check time: index %.1f ms, check kernel %.1f ms, check() wall %.1f ms\n",
                t.index_ms, t.kernel_ms, t.wall_ms);
    for (const auto& m : t.messages) fprintf(stderr, "  %s\n", m.c_str());
    return failures == 0;
}

} // namespace certgpu
