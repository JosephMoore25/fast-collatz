#pragma once
// Tables for the pruning switches (ARU_LOOKAHEAD_BITS, ARU_JUMP_BITS, ARU_MERGE_EXITS,
// ARU_PREIMAGE_MOD). Included by collatz_cudav7.cu after the constants.

// ---------------------------------------------------------------------------
// Step 2 lookahead bitvectors BV_g (paper section 4), built on the GPU so that
// B > 24 is practical. lookahead_maxval is dip'_B / dip_B of Definition 4.3 in
// units of 306k - 485f, for the low B bits of m + 1 (the record's "number").
// It is the same computation as the original CPU precompute, which is kept as
// precompute_cpu_reference() and compared bit for bit when COLLATZ_CHECK_PRECOMPUTE
// is set.
//
// Group g (odd count THREEPOWEROFFSET + g at depth MAXBITSINITIAL) looks B_g =
// lookahead_bits(g) steps ahead. BV_g has 2^(B_g - 5) words plus LASTBITSTEPS words
// that repeat its first words, and the 16 bitvectors are stored one after another.
// Memory is about 2^(B+1) bytes for 16 groups of width B: 8 GiB at B = 32, 128 GiB at 36.

__host__ __device__ constexpr u32 lookahead_bits(u32 g) {
    return g < ARU_LOOKAHEAD_WIDE_GROUPS ? ARU_LOOKAHEAD_BITS : ARU_LOOKAHEAD_NARROW_BITS;
}
__host__ __device__ constexpr u64 lookahead_mask(u32 g) { return (u64(1) << lookahead_bits(g)) - 1; }
__host__ __device__ constexpr u64 lookahead_words(u32 g) {
    return (u64(1) << (lookahead_bits(g) - 5)) + LASTBITSTEPS;
}
__host__ __device__ constexpr u64 lookahead_offset(u32 g) { // words before BV_g
    constexpr u32 wide = ARU_LOOKAHEAD_WIDE_GROUPS;
    return u64(g < wide ? g : wide) * lookahead_words(0)
         + u64(g > wide ? g - wide : 0) * lookahead_words(15);
}
constexpr u64 LOOKAHEAD_TOTAL_WORDS = lookahead_offset(16);

__host__ __device__ inline u32 ctz64_hd(u64 x) { // x != 0
#ifdef __CUDA_ARCH__
    return u32(__ffsll((long long)x) - 1);
#else
    return u32(__builtin_ctzll(x));
#endif
}

__host__ __device__ inline bool lookahead_doubleeven(u64 upordown, u32 i, u32 B) {
    const u32 a = ctz64_hd((upordown >> i) + 1);
    if (i + a + 2 > B) return false;
    return ((upordown >> (i + a)) & 0b11) == 0;
}

// n0 < 2^B with B <= 40: the simulated values stay below 2^B (3/2)^B + 2 < 2^64.
__host__ __device__ inline i32 lookahead_maxval(u64 n0, u32 B) {
    // Parities of the next B steps. The arithmetic is on m + 1: m odd <=> m + 1 even.
    u64 upordown = 0;
    u64 n = n0;
    for (u32 i = 0; i < B; i++) {
        if (n % 2 == 0) { n = n + n / 2; upordown |= u64(1) << i; }
        else { n = n / 2 + 1; }
    }
    i32 curval = 0, maxval = 0;
    u32 numevens = 0;
    bool seen_odd = false;
    for (u32 i = 0; i < B; i++) {
        if ((upordown >> i) & 1) {
            // Odd-Even-Even: odd steps from here, then two even steps (Lemma 2.9).
            if (curval + (i32)NUMERATOR > maxval && lookahead_doubleeven(upordown, i, B))
                maxval = curval + NUMERATOR;
            curval -= (DENOMINATOR - NUMERATOR);
            numevens = 0;
            seen_odd = true;
        } else {
            curval += NUMERATOR;
            numevens += 1;
            // Path-Merging: an even number of even steps after an odd one (Lemma 2.8).
            if (seen_odd && numevens % 2 == 0 && curval + ((i32)DENOMINATOR - (i32)NUMERATOR) > maxval)
                maxval = curval + (DENOMINATOR - NUMERATOR);
        }
        if (curval > maxval) maxval = curval;
    }
    return maxval;
}

__host__ __device__ inline i32 lookahead_cutoff(u32 group) {
    return i32(DENOMINATOR * THREEPOWEROFFSET) - i32(NUMERATOR * MAXBITSINITIAL) + i32(group * DENOMINATOR);
}

// Bit idx of BV_g is n0 = idx * 3^f mod 2^B (the inverse of index = n0 * magic), so that
// the 2^A suffixes of one prefix are adjacent; it is set when BV_g keeps n0. Each word
// recomputes maxval for its 32 n0 instead of reading a 2^B-byte table of them, so the
// build needs no memory beyond the bitvectors (16 maxvals per n0 in all; fine at B <= 40).
__global__ void lookahead_bits_kernel(u32* bv, u32 group, u64 power3) {
    const u32 B = lookahead_bits(group);
    const u64 word = u64(blockIdx.x) * blockDim.x + threadIdx.x;
    if (word >= lookahead_words(group)) return;
    const u64 w = word & ((u64(1) << (B - 5)) - 1);
    const i32 cutoff = lookahead_cutoff(group);
    u32 bits = 0;
    for (u32 j = 0; j < 32; j++) {
        const u64 n0 = ((w * 32 + j) * power3) & lookahead_mask(group);
        if (lookahead_maxval(n0, B) <= cutoff) bits |= 1u << j;
    }
    bv[word] = bits;
}

// ---------------------------------------------------------------------------
// Step 2 preimage sieve: start n is skipped when n = T^j(n1) for some n1 < n, which
// depends only on n mod PREIMAGE_MOD.
//  mod 9  (paper 2.2): n = 2 mod 3 is T((2n-1)/3); n = 4 mod 9 is T^3((8n-5)/9).
//  mod 81 adds n = 10 mod 81: n = T^6((64n - 73)/81), with steps odd, odd, odd, even,
//  odd, even (e.g. 7 -> 11 -> 17 -> 26 -> 13 -> 20 -> 10). No other class mod 81 has
//  such a preimage (exhaustive backward search, pruning-study/mod3k.py).
// Survivors of one prefix fit in the warp's shared-memory list: at most 5/9 (or 44/81)
// of the 2^LASTBITS suffixes pass the preimage sieve, 572 at most. precompute() checks
// every row of the sieve against this capacity.
constexpr u32 SURVIVOR_CAPACITY = 576;

inline bool preimage_kept(u32 r) {
    const u32 r9 = r % 9;
    const bool kept9 = r9 == 0 || r9 == 1 || r9 == 3 || r9 == 6 || r9 == 7;
    if (PREIMAGE_MOD == 9) return kept9;
    return kept9 && r != 10;
}

// ---------------------------------------------------------------------------
// Step 3 jump table (Lemma 2.3): for n = 2^K h + r, T^K(n) = 3^f h + T^K(r), where f is
// the number of odd steps. Entry r: x = T^K(r) | J2 << 30 | OEE << 31, y = 3^f.
//  J2:  f >= 2 and T^K(r) = 8 mod 9, so T^K(n) = 8 mod 9 for every n = r mod 2^K.
//       Then m = T^K(n) = T^2(n1) for n1 = 4(m + 1)/9 - 1 (paper 2.3, the m = 8 mod 9
//       variant): n1 is odd, T(n1) = 6t - 1 and T^2(n1) = 9t - 1 with m + 1 = 9t.
//  OEE: r is odd with l trailing ones, l + 2 <= K, and T^l(r) = 0 mod 4: from any
//       m = r mod 2^K come l odd steps then two even steps, so the path of m joins
//       that of (m - 1)/2 (Lemma 2.9).
// Entry r packs T^K(r) < 3^K <= 3^15 < 2^24 in bits 0-23, f in bits 24-27, J2 in bit 30
// and OEE in bit 31. The GPU keeps the table in shared memory (4 2^K bytes per block).
constexpr u32 JUMP_K = ARU_JUMP_BITS ? ARU_JUMP_BITS : 1;
constexpr u32 JUMP_MASK = (1u << JUMP_K) - 1;
constexpr u32 JUMP_VALUE_MASK = (1u << 24) - 1;
#ifndef ARU_WINDOW_SHIFT
#define ARU_WINDOW_SHIFT 0
#endif
static_assert(ARU_WINDOW_SHIFT >= 0 && ARU_WINDOW_SHIFT <= 7);
static_assert(!ARU_WINDOW_SHIFT || (ARU_JUMP_BITS && ARU_MERGE_EXITS && ARU_SHARD_WORDS));
// In window mode bits 29-31 hold the certified shift (including OEE) and bit 28 holds J2.
constexpr u32 JUMP_J2 = 1u << (ARU_WINDOW_SHIFT ? 28 : 30);
constexpr u32 JUMP_OEE = 1u << 31;
__host__ __device__ constexpr u32 jump_value(u32 e) { return e & JUMP_VALUE_MASK; }
__host__ __device__ constexpr u32 jump_odd(u32 e) { return (e >> 24) & 15; }
// From n < 2^JUMP_GUARD_BITS, K <= 17 steps keep n + 1 below 2^CUTOFFPOWER: each step
// multiplies n + 1 by at most 3/2, and (3/2)^17 2^(C-10) < 2^(C-0.05).
constexpr u32 JUMP_GUARD_BITS = CUTOFFPOWER - 10;
static_assert(JUMP_K <= 15 && JUMP_GUARD_BITS + 10 == CUTOFFPOWER);

using JumpEntry = u32;
static const JumpEntry* D_JUMP = nullptr; // device copy, set in main()

__host__ __device__ inline u32 window_shift(u32 entry, u32 next) {
    const u32 q = next >> 29;
    return q ? q : u32((entry & JUMP_J2) != 0);
}

inline std::vector<JumpEntry> build_jump_table() {
    std::vector<JumpEntry> table(size_t(1) << JUMP_K);
    for (u64 r = 0; r < table.size(); r++) {
        u64 v = r; u32 f = 0;
        u32 flags = 0, shift = 0;
        for (u32 i = 1; i <= JUMP_K; i++) {
            if (v & 1) { v = (3 * v + 1) / 2; f++; } else v /= 2;
            // For m = r + 2^K h this checkpoint equals v + 3^f 2^(K-i) h.
            // Bound the intercept and slope separately to prove 2^q T^i(m) < m
            // for every high part h. Keep the best certificate in the window.
            for (u32 q = shift + 1; q <= ARU_WINDOW_SHIFT; ++q) {
                if ((v << q) >= r || (u64(THREEPOWERSU32[f]) << q) > (1u << i)) break;
                shift = q;
            }
        }
        if (ARU_MERGE_EXITS) {
            if (f >= 2 && v % 9 == 8) flags |= JUMP_J2;
            const u32 l = u32(__builtin_ctzll(~r));
            if (l >= 1 && l + 2 <= JUMP_K) {
                u64 t = r;
                for (u32 i = 0; i < l; i++) t = (3 * t + 1) / 2;
                if (t % 4 == 0) flags |= JUMP_OEE;
            }
        }
        if (ARU_WINDOW_SHIFT) {
            if (flags & JUMP_OEE) shift = std::max(shift, 1u);
            flags = (flags & JUMP_J2) | (shift << 29);
        }
        table[r] = u32(v) | (f << 24) | flags;
    }
    return table;
}
