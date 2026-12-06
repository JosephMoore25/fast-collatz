/*
 Compile with something like
 "nvcc -std=c++17 -O3 -arch=sm_100 -o collatz_cudav7 collatz_cudav7.cu".
 Adjust -arch according to your GPU.
 Adjust MAXBITS and CUTOFFPOWER as appropriate. CUTOFFPOWER (-DARU_CUTOFF_BITS) must be in (96, 123]
 (in (96, 187] with -DARU_WIDE=1).
 Run with "echo "3 2 2 9 1 0" | ./collatz_cudav7" for a complete calculation, or
 use one of the files cases_tiny, cases_small or cases_big. Simply run
 "head -n $i cases_small | tail -n 1 | ./collatz_cudav7" to run the i'th case.
 It will output all starting numbers which go above 2^CUTOFFPOWER.
 Pipe to  "{ echo "ibase=16"; cat; } | bc" to get decimal output.

 Note that changing any of the constants will change the hash.
*/

#include <cuda_runtime.h>
#include <cstdint>
#include <cinttypes>
#include <type_traits>
#include <array>
#include <iostream>
#include <vector>
#include <string>
#include <algorithm>
#include <cstdio>
#include <sstream>
#include <cstring>
#include <unistd.h>
#include <chrono>
#include <stdlib.h>
#include <fstream>
#include <random>
#include <thread>
#include <atomic>
#include <mutex>
#include <condition_variable>
#include <deque>

// This is purely to make the Rust names for integer types work:
using u8 = std::uint8_t;
using i16 = std::int16_t;
using u16 = std::uint16_t;
using i32 = std::int32_t;
using u32 = std::uint32_t;
using u64 = std::uint64_t;
using isize = std::size_t;
using u128 = __uint128_t;

// Adjust MAXBITS and CUTOFFPOWER to your liking before compiling.
// Experiment with the remaining constants at your own risk.
#ifndef ARU_MAXBITS
#define ARU_MAXBITS 45
#endif
#ifndef ARU_STREAM_MASKS
#define ARU_STREAM_MASKS 1
#endif
#ifndef ARU_REUSE_BUFFERS
#define ARU_REUSE_BUFFERS 1
#endif
#ifndef ARU_THREADS
#if defined(ARU_PRUNED) && ARU_PRUNED
#define ARU_THREADS 1024
#else
#define ARU_THREADS 256
#endif
#endif
#ifndef ARU_BATCHSIZE
#define ARU_BATCHSIZE (1u << 20)
#endif
#ifndef ARU_NARROW96
#define ARU_NARROW96 0
#endif
#ifndef ARU_NARROW_MAX_BITS
#define ARU_NARROW_MAX_BITS 86
#endif
#ifndef ARU_LANE_CUTOFF
#define ARU_LANE_CUTOFF 0
#endif
#ifndef ARU_LOOKAHEAD_ORDER
#define ARU_LOOKAHEAD_ORDER 0
#endif
#ifndef ARU_PREFIX_CHECK_EVERY
#define ARU_PREFIX_CHECK_EVERY 64
#endif
// ARU_FORCE_SPOTCHECK=1: every worker replays its first batch on the CPU (as well as the
// random ones). 2 (tests): every batch of the shard kernel is replayed.
#ifndef ARU_FORCE_SPOTCHECK
#define ARU_FORCE_SPOTCHECK 0
#endif
#ifndef ARU_COMPACT_PREFIX
#define ARU_COMPACT_PREFIX 0
#endif
#ifndef ARU_RESTRICT_POINTERS
#define ARU_RESTRICT_POINTERS 1
#endif
#ifndef ARU_MIN_BLOCKS
#define ARU_MIN_BLOCKS 0
#endif
#if ARU_RESTRICT_POINTERS
#define ARU_RESTRICT __restrict__
#else
#define ARU_RESTRICT
#endif
// ARU_GPU_EXPAND = L > 0: the last L levels of step 1 run on the GPU (shard72_expand.cuh),
// which cuts the host's work per GPU by about 1.9^L. Needs ARU_SHARD_CARRY=1. Same hash.
#ifndef ARU_GPU_EXPAND
#define ARU_GPU_EXPAND 0
#endif
#ifndef ARU_SHARD_WORDS
#define ARU_SHARD_WORDS (ARU_GPU_EXPAND ? 6 : 5)
#endif
#ifndef ARU_SHARD_KERNEL
#define ARU_SHARD_KERNEL 2
#endif
#ifndef ARU_SHARD_SLOTS
#define ARU_SHARD_SLOTS 3
#endif
#ifndef ARU_SHARD_CUTOFF_CAPACITY
#define ARU_SHARD_CUTOFF_CAPACITY 4096
#endif
#ifndef ARU_SHARD_CURSOR_REUSE
#define ARU_SHARD_CURSOR_REUSE 0
#endif
// ARU_HOST_ONLY=1: measurement build. Runs step 1 (search1), the CPU prefixes (search2)
// and the record packing, but sends nothing to the GPU, so its hash is meaningless. Its
// wall time at COLLATZ_THREADS=T is the host's throughput with T cores, to compare with
// the GPU busy time of a normal run (cores needed per GPU = host CPU-seconds / GPU busy).
#ifndef ARU_HOST_ONLY
#define ARU_HOST_ONLY 0
#endif
#ifndef ARU_SHARD_POWER_LUT
#define ARU_SHARD_POWER_LUT 0
#endif
// ARU_CERTIFY=1: write a certificate of the run for tools/cert_check.cpp (certify.hpp,
// CERTIFY.md). Same hash and cutoffs. Needs the jump kernel with merge exits, the carry
// kernel and 5-word records, and no GPU expand or stream mode.
#ifndef ARU_CERTIFY
#define ARU_CERTIFY 0
#endif
// ARU_WIDE=1: windows may end at 2^118 instead of 2^86 (START_MAX_BITS). Step 3 keeps n
// in ARU_WIDE_BITS bits on the GPU (shard72_gpu.cuh: 192 by default, six words, or 160)
// and in 256 bits on the CPU (wide_int.hpp), START_HIGH is 128 bits, and the cutoff may go
// up to 2^(ARU_WIDE_BITS - 5): 2^187 at 192 bits, 2^155 at 160. Below 2^86, with the same
// flags and cutoff, a wide build computes the same values, so it prints the same hash and
// cutoffs. Only the fast shard kernel supports it: K-step jumps with merge exits, the carry
// kernel, no window shift (its exit test is written for four words) and no GPU expand (its
// seeds are 32-bit). Certificates are supported: the checkers are built 192-bit
// (CERT_WIDE, tools/cert_u192.hpp) and accept windows ending at or below 2^118.
//
// Why 192: a start n whose path passes 2^C is cut off and must be followed separately
// (exactly, on the CPU: tools/replay_cutoffs.py). A path rises k bits above its start with
// probability about 2^-k (log2 of the value is a random walk whose tail exponent is 1);
// measured at 2^100 the rate is 2^-(k+3) per start (59 per 2^44 starts at k = 35, 67,862 at
// k = 25). Summed over every start below 2^100 that is about 2^(195 - C) cutoffs: some 2^40
// at C = 155 (far too many to replay) but only some 300 at C = 187, each replayed in well
// under a millisecond. CERTIFICATES_AND_STORAGE.md, section 11, has the measurements.
#ifndef ARU_WIDE
#define ARU_WIDE 0
#endif
#ifndef ARU_WIDE_BITS
#define ARU_WIDE_BITS 192
#endif
static_assert(ARU_WIDE_BITS == 160 || ARU_WIDE_BITS == 192);
// Pruning switches. The defaults reproduce the reference hashes in the README.
// ARU_PRUNED=1 selects the validated pruned set (see README): 13-step jumps with merge
// exits, lookahead B = 32 and the mod 81 preimage sieve, with 1024-thread blocks.
#ifndef ARU_PRUNED
#define ARU_PRUNED 0
#endif
#if ARU_PRUNED
#ifndef ARU_LOOKAHEAD_BITS
#define ARU_LOOKAHEAD_BITS 32
#endif
#ifndef ARU_JUMP_BITS
#define ARU_JUMP_BITS 13
#endif
#ifndef ARU_PREIMAGE_MOD
#define ARU_PREIMAGE_MOD 81
#endif
#endif
// ARU_LOOKAHEAD_BITS: B, the lookahead width of step 2 (the paper's B = 24), up to 40.
//   Groups g >= ARU_LOOKAHEAD_WIDE_GROUPS use ARU_LOOKAHEAD_NARROW_BITS instead, since the
//   high odd-count groups hold few candidates (see lookahead_bits() in prune_tables.cuh).
// ARU_JUMP_BITS: 0 runs step 3 as odd/even pairs; K > 0 runs it as K-step table jumps.
// ARU_MERGE_EXITS: with jumps, also stop at jump boundaries when a merge rule applies.
// ARU_PREIMAGE_MOD: 9 (the paper's mod 9 preimage sieve) or 81.
#ifndef ARU_LOOKAHEAD_BITS
#define ARU_LOOKAHEAD_BITS 24
#endif
#ifndef ARU_JUMP_BITS
#define ARU_JUMP_BITS 0
#endif
#ifndef ARU_MERGE_EXITS
#define ARU_MERGE_EXITS (ARU_JUMP_BITS ? 1 : 0)
#endif
#ifndef ARU_PREIMAGE_MOD
#define ARU_PREIMAGE_MOD 9
#endif
#ifndef ARU_LOOKAHEAD_WIDE_GROUPS
#define ARU_LOOKAHEAD_WIDE_GROUPS 16
#endif
#ifndef ARU_LOOKAHEAD_NARROW_BITS
#define ARU_LOOKAHEAD_NARROW_BITS ARU_LOOKAHEAD_BITS
#endif
static_assert(ARU_LOOKAHEAD_BITS >= 16 && ARU_LOOKAHEAD_BITS <= 40);
static_assert(ARU_LOOKAHEAD_NARROW_BITS >= 16 && ARU_LOOKAHEAD_NARROW_BITS <= ARU_LOOKAHEAD_BITS);
static_assert(ARU_LOOKAHEAD_WIDE_GROUPS <= 16);
static_assert(ARU_JUMP_BITS == 0 || (ARU_JUMP_BITS >= 8 && ARU_JUMP_BITS <= 15));
static_assert(!ARU_MERGE_EXITS || ARU_JUMP_BITS);
static_assert(ARU_PREIMAGE_MOD == 9 || ARU_PREIMAGE_MOD == 81);
static_assert(!ARU_WIDE || (ARU_SHARD_WORDS == 5 && ARU_SHARD_KERNEL == 2 && ARU_JUMP_BITS && ARU_MERGE_EXITS
                             && !ARU_GPU_EXPAND && ARU_MAXBITS - 10 >= 22),
              "ARU_WIDE needs the shard kernel with jumps and merge exits, 5-word records, N >= 32, "
              "and no GPU expand");
static_assert(!ARU_CERTIFY || (ARU_JUMP_BITS && ARU_MERGE_EXITS && ARU_SHARD_WORDS == 5 && !ARU_GPU_EXPAND
                               && ARU_SHARD_KERNEL == 2),
              "ARU_CERTIFY needs jumps with merge exits, 5-word records and no GPU expand");
const u32 MAXBITS = ARU_MAXBITS;
static_assert(!ARU_SHARD_WORDS || (!ARU_COMPACT_PREFIX && !ARU_LOOKAHEAD_ORDER));
static_assert(!ARU_SHARD_WORDS || (ARU_SHARD_WORDS == 4 || ARU_SHARD_WORDS == 5 || ARU_SHARD_WORDS == 6
                                    || ARU_SHARD_WORDS == 8));
static_assert(!ARU_GPU_EXPAND || ARU_SHARD_WORDS == 6);
static_assert(ARU_SHARD_SLOTS > 0 && ARU_SHARD_CUTOFF_CAPACITY > 0);
// Starts whose trajectory reaches n + 1 >= 2^CUTOFFPOWER are cut off and reported. n lives
// in 128 bits, and one odd run (a <= 8) multiplies n + 1 by at most (3/2)^8 < 2^4.68 before
// the test, so CUTOFFPOWER <= 123. The jump guard (prune_tables.cuh) is CUTOFFPOWER - 10.
// Raising it from 100 shrinks the cutoff list by about 2x per bit, and changes the hash
// wherever a start used to be cut off.
#ifndef ARU_CUTOFF_BITS
#define ARU_CUTOFF_BITS 100
#endif
const u32 CUTOFFPOWER = ARU_CUTOFF_BITS;
#if ARU_WIDE
#include "wide_int.hpp"
// n lives in ARU_WIDE_BITS bits on the GPU; one odd run multiplies n + 1 by less than
// 2^4.68 before the test, so C <= ARU_WIDE_BITS - 5. The CPU's 256 bits leave room to spare.
static_assert(CUTOFFPOWER > 96 && CUTOFFPOWER <= ARU_WIDE_BITS - 5);
using Wide = WideInt;
const Wide LARGENUMBERCUTOFF = Wide(u32(1)) << CUTOFFPOWER;
// Only the four-word kernels (not built in a wide build) read this; the wide kernel tests
// the cutoff on the top two words (shard_cutoff in shard72_gpu.cuh).
const u32 U32LARGENUMBERCUTOFF = CUTOFFPOWER < 128 ? (u32)1 << (CUTOFFPOWER % 32) : 0;
#else
static_assert(CUTOFFPOWER > 96 && CUTOFFPOWER <= 123);
using Wide = u128;
const u128 LARGENUMBERCUTOFF = (u128)1 << CUTOFFPOWER;
const u32 U32LARGENUMBERCUTOFF = (u32)1 << (CUTOFFPOWER - 96);
#endif
// The widest lookahead; group g uses lookahead_bits(g) <= STEPSIZEINITIAL.
const u32 STEPSIZEINITIAL = ARU_LOOKAHEAD_BITS;
const u32 PREIMAGE_MOD = ARU_PREIMAGE_MOD;
const u32 LASTBITS = 10;
const u32 BATCHSIZE = ARU_BATCHSIZE;
static_assert(BATCHSIZE > 0);
const u32 NUMERATOR = 306; // NUMERATOR / DENOMINATOR is a rational
                           // approximation to log(2)/log(3)
const u32 DENOMINATOR = 485;
const u32 LASTBITSTEPS = ((1 << LASTBITS) + 31)/32;
const u32 HASHTABLESIZE = 256;
const u32 PREFIX_WORDS = ARU_COMPACT_PREFIX ? 4 : 8;
const u32 PREFIX_DEPTH = MAXBITS - LASTBITS;
using PrefixValue = std::conditional_t<ARU_COMPACT_PREFIX && PREFIX_DEPTH <= 40, u64, u128>;
// 3^41 fits in 65 bits. Its high bit uses one spare bit in the base word.
const u32 COMPACT_HIGH_BIT = 31;
const u32 COMPACT_BASE_MASK = (1u << COMPACT_HIGH_BIT) - 1;
static_assert(!ARU_COMPACT_PREFIX || (PREFIX_DEPTH <= 41 && !ARU_LOOKAHEAD_ORDER));
const u32 SAMPLED_PREFIXES = ARU_PREFIX_CHECK_EVERY ? 4 : 0;
// The hash is the XOR of n + 1 mod 2^64 over every checkpoint of every candidate. Its low
// 32 bits are the original 32-bit hash (the reference hashes in the README). On the GPU
// each bucket and sample is two words: the low halves first (HASHTABLESIZE buckets, then
// SAMPLED_PREFIXES samples), then the high halves in the same order from HASH_HI.
using Hash = u64;
const u32 HASH_HI = HASHTABLESIZE + SAMPLED_PREFIXES;
const u32 HASH_WORDS = 2 * HASH_HI;
static inline Hash hash_join(u32 lo, u32 hi) { return Hash(lo) | (Hash(hi) << 32); }
const u32 SPOTCHECKFREQUENCY = 10000; // How often we run a check on the CPU

constexpr u32 THREEPOWERSU32[17] = {1, 3, 9, 27, 81, 243, 729, 2187, 6561,
                                    19683, 59049, 177147, 531441, 1594323,
                                    4782969, 14348907, 43046721};

__constant__ uint16_t THREEPOWERSU16[9] = {1, 3, 9, 27, 81, 243, 729, 2187, 6561};
__constant__ u32 THREEPOWERS_DEV[16] = {1, 3, 9, 27, 81, 243, 729, 2187, 6561, 19683, 59049,
                                        177147, 531441, 1594323, 4782969, 14348907};

u128 THREEPOWERS[80]; // Initialised in main()

#define MAXBITSINITIAL (MAXBITS - LASTBITS)

// The window: COLLATZ_START = S (default 0) verifies [S, S + 2^MAXBITS) instead of
// [0, 2^MAXBITS), assuming every n < S converges. Start base + suffix 2^MAXBITSINITIAL
// (base < 2^MAXBITSINITIAL from step 1, suffix < 2^10 from step 2) becomes
// base + (suffix + START_HIGH) 2^MAXBITSINITIAL, so S must be a multiple of
// 2^MAXBITSINITIAL. Steps 1-3 depend on the low bits of a start only through the tree,
// which is the same for every window; the suffix enters as a number (the seed, the limits,
// the lookahead index, the preimage row), and those take the shifted value.
u128 START = 0;
#if ARU_WIDE
// S + 2^MAXBITS <= 2^118: values entering step 3 stay below 2^(118 + 36) = 2^154, and one
// odd run of at most 8 steps keeps them below 2^(C + 4.7) <= 2^ARU_WIDE_BITS until the
// cutoff test.
using StartHigh = u128;
constexpr u32 START_MAX_BITS = 118;
#else
using StartHigh = u32;
constexpr u32 START_MAX_BITS = 86; // S + 2^MAXBITS <= 2^86: values entering step 3 stay below 2^(86 + 36)
#endif
StartHigh START_HIGH = 0; // S >> MAXBITSINITIAL

static std::string u128_hex(u128 v) {
    char text[40];
    if (v >> 64) snprintf(text, sizeof(text), "%llX%016llX", (unsigned long long)(v >> 64), (unsigned long long)u64(v));
    else snprintf(text, sizeof(text), "%llX", (unsigned long long)u64(v));
    return text;
}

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

// Reads COLLATZ_START; exits with a message if it cannot be used.
static void read_start() {
    const char* text = std::getenv("COLLATZ_START");
    if (!text || !*text) return;
    u128 s;
    if (!parse_u128(text, s)) {
        fprintf(stderr, "COLLATZ_START=%s: give decimal, 0x hex, 2^k or a*2^k, joined by +\n", text);
        std::exit(EXIT_FAILURE);
    }
    const u128 step = u128(1) << MAXBITSINITIAL;
    if (s % step != 0) {
        fprintf(stderr, "COLLATZ_START=%s: must be a multiple of 2^%u (= 2^(N - 10) at N = %u)\n",
                text, MAXBITSINITIAL, MAXBITS);
        std::exit(EXIT_FAILURE);
    }
#if ARU_WIDE
    // The kernel keeps h = suffix + START_HIGH < 2^(118 - M) <= 2^96 (M >= 22) in three
    // words for the seed, and as a u128 for the limits (9 h 2^(M-2) < 2^122).
    if ((s >> MAXBITS) >= (u128(1) << (START_MAX_BITS - MAXBITS)) - 1) {
        fprintf(stderr, "COLLATZ_START=%s: the window must end at or below 2^%u\n", text, START_MAX_BITS);
        std::exit(EXIT_FAILURE);
    }
    if (false) {
#else
    if ((s >> MAXBITS) >= (u128(1) << (START_MAX_BITS - MAXBITS)) - 1
        || (s >> MAXBITSINITIAL) >= u128((1u << 28) - (1u << LASTBITS))) {
#endif
        // The kernel keeps suffix + START_HIGH in 32 bits, and 9 times it for the 8 mod 9 limit.
        fprintf(stderr, "COLLATZ_START=%s: the window must end at or below 2^%u and 2^(N + 18)\n",
                text, START_MAX_BITS);
        std::exit(EXIT_FAILURE);
    }
#if !ARU_SHARD_WORDS
    if (s != 0) {
        fprintf(stderr, "COLLATZ_START needs the shard kernel (ARU_SHARD_WORDS != 0)\n");
        std::exit(EXIT_FAILURE);
    }
#endif
    START = s;
    START_HIGH = StartHigh(s >> MAXBITSINITIAL);
}
#define ONETHIRD 2863311531 // Inverse to 3 in the units of Z/(2^32)
#define ONETHIRD64 0xAAAAAAAAAAAAAAABull // Inverse to 3 in the units of Z/(2^64)
#define THREEPOWEROFFSET (MAXBITSINITIAL * NUMERATOR / DENOMINATOR + 1)
#define ctzu32 __builtin_ctz

#include "prune_tables.cuh"
#if ARU_CERTIFY
#include "certify.hpp"
#endif

struct ShardPipeline;
struct StreamUnit;
// Stream mode (stream_mode.hpp) needs records that do not depend on their root.
#define ARU_STREAM_CAPABLE (ARU_SHARD_WORDS == 5 || ARU_SHARD_WORDS == 6)

// Lookup tables, written once by main() and precompute(), then read-only and
// shared by every worker thread.
struct Tables {
    // The 16 lookahead bitvectors BV_g, lookahead_words(g) words each, BV_g at
    // lookahead_offset(g).
    std::vector<u32> lookahead;
    const u32* bv(u32 g) const { return lookahead.data() + lookahead_offset(g); }
    std::array<u64, 16> magicnumbers; // 3^-(THREEPOWEROFFSET + g) mod 2^64
    std::vector<std::vector<u32>> mod9sieve; // PREIMAGE_MOD rows of 2^LASTBITS bits
    std::vector<JumpEntry> jump;              // 2^ARU_JUMP_BITS entries when jumps are on
};
static Tables TABLES;

// A search1 starting point, as on one line of a case file.
struct Task {
    u128 base;
    u32 sigfig, threepower;
    u128 number;
    u32 doubleeven, numevens;
};

// Per-worker state. Each host thread owns one, so workers share nothing mutable.
struct PrecomputedData {
    std::array<std::vector<u32>, 16> bigpairvector2;
    Hash complete_hash = 0;
    u32 spot_check_count = 0;
    u64 prefix_check_count = 0;
    u64 batch_ordinal = 0;
    bool report_cutoffs = true;
    u64 shard_base = 0;
    u32 shard_depth = 0;
    u64 shard_gpu_prefixes = 0;
    u64 shard_cpu_prefixes = 0;
    u32 shard_retries = 0;
#if ARU_SHARD_WORDS
    ShardPipeline* shard_pipeline = nullptr;
#endif
#if ARU_REUSE_BUFFERS
    u32* batch_input = nullptr;
    u32* batch_hash = nullptr;
#endif
#if ARU_LOOKAHEAD_ORDER
    std::vector<u32> ordered_batch;
#endif
#if ARU_SHARD_WORDS
    // Pinned per-group buffers that search1 writes records into. On submit the
    // buffer is handed to a pipeline slot, so there is no extra host copy.
    std::array<u32*, 16> fill{};
    std::array<size_t, 16> fill_words{};
#endif
#if ARU_GPU_EXPAND
    // Pinned buffer of depth-EXPAND_DEPTH nodes for expand_kernel, and how many it holds.
    u32* expand_fill = nullptr;
    u32 expand_count = 0;
    std::array<double, 16> expand_share = {0.05, 0.1, 0.15, 0.15, 0.15, 0.12, 0.1, 0.08,
                                           0.05, 0.03, 0.02, 0.01, 0.01, 0.01, 0.01, 0.01};
    u64 expand_reruns = 0;          // batches rerun because the overflow segment was full
    u64 expand_leaves = 0;          // leaves expand_kernel wrote for shard72_kernel
    u64 expand_overflow_leaves = 0; // of which in the overflow segment
#endif
    // Whole-batch and sampled-prefix spot-check selection.
    std::mt19937 gen{41439u};
    std::uniform_int_distribution<> dis{1, (int)SPOTCHECKFREQUENCY};
    std::mt19937 prefix_rng{196608u};
    // Task-collection mode (no GPU): stop at sigfig >= splitdepth and record the call.
    std::vector<Task>* tasks = nullptr;
    u32 splitdepth = 0;
    // Stream mode (stream_mode.hpp): cutoff starts go here as {lo, mid, hi} words
    // instead of to stdout, and stream_prefixes counts the depth-(N-10) prefixes
    // (GPU and CPU) this worker has retired since its last unit flush.
    std::vector<u32>* cutoff_sink = nullptr;
    u64 stream_prefixes = 0;
#if ARU_CERTIFY
    cert::Buffer cert; // this worker's certificate records (certify.hpp)
#endif
    // The unit that batches submitted now belong to; each batch credits its own unit
    // when it retires, so a worker never waits for its pipeline at a unit boundary.
    StreamUnit* stream_owner = nullptr;
};
// Prefixes retired by every worker, for stream mode's progress lines.
static std::atomic<u64> STREAM_PROGRESS{0};

static void check_cuda(cudaError_t result, const char* operation) {
    if (result != cudaSuccess) {
        fprintf(stderr, "%s failed: %s\n", operation, cudaGetErrorString(result));
        std::exit(EXIT_FAILURE);
    }
}

#define CUDA_CHECK(call) check_cuda((call), #call)

// Function declarations
void precompute(PrecomputedData* data, u32* d_flat);
u64 search1(u128 base, u32 sigfig, u32 threepower, PrefixValue number,
            u32 doubleeven, u32 numevens, PrecomputedData* data,
            u32* d_flat, u32* d_flatmod9sieve);
Hash search2(u128 base, u32 threepower, u128 number, PrecomputedData* data, u32 bigindex,
             std::vector<u32>* survivors = nullptr);
Hash search3(u128 base, Wide number, PrecomputedData* data, u32* steps_out = nullptr, u32* exit_out = nullptr);
u64 launchkernel(PrecomputedData* data, u32 bigindex, u32* d_flat,
                 u32* d_flatmod9sieve, u32 threepower);

#if ARU_STREAM_CAPABLE
static void stream_batch_opened(StreamUnit* unit);
static void stream_batch_retired(StreamUnit* unit, Hash hash, u64 prefixes, const std::vector<u32>& cutoffs,
                                 u64 queued_checks);
#endif
#if ARU_SHARD_WORDS
#include "shard72_batch.hpp"
#endif

static bool parse_state(const std::string& text, u128& result) {
    if (text.empty()) return false;
    result = 0;
    for (const char digit : text) {
        if (digit < '0' || digit > '9' || result > (~u128(0) - u32(digit - '0')) / 10) {
            return false;
        }
        result = 10 * result + u32(digit - '0');
    }
    return true;
}

// Parse the six fields of a case line ("base k odd value doubleeven evens").
static bool parse_case(const std::string& line, Task& task) {
    std::istringstream input(line);
    u64 base, k, odd_steps, doubleeven, even_steps;
    u128 value;
    std::string value_text, extra;
    if (!(input >> base >> k >> odd_steps >> value_text >> doubleeven >> even_steps) ||
        (input >> extra) || k < 2 || k > MAXBITSINITIAL ||
        odd_steps > k || doubleeven > 2 || even_steps > k ||
        !parse_state(value_text, value) || value == 0 || value > THREEPOWERS[odd_steps] ||
        (ARU_SHARD_WORDS == 4 && k + 32 < MAXBITSINITIAL) ||
        (k < 64 && base >= (u64(1) << k))) {
        return false;
    }
    task = {base, u32(k), u32(odd_steps), value, u32(doubleeven), u32(even_steps)};
    return true;
}

// Launch every partial batch of one worker and wait for all of its GPU work.
static u64 finish_worker(PrecomputedData& w, u32* d_flat, u32* d_flatmod9sieve) {
    u64 launches = 0;
#if ARU_GPU_EXPAND
    launches += submit_expand_batch(&w, d_flat, d_flatmod9sieve);
#endif
    for (u32 group = 0; group < 16; ++group) {
        launches += launchkernel(&w, group, d_flat, d_flatmod9sieve, THREEPOWEROFFSET + group);
    }
#if ARU_SHARD_WORDS
    finish_shard_case(&w);
#endif
    return launches;
}

static void release_worker(PrecomputedData& w) {
#if ARU_REUSE_BUFFERS
    if (w.batch_input) CUDA_CHECK(cudaFree(w.batch_input));
    if (w.batch_hash) CUDA_CHECK(cudaFree(w.batch_hash));
    w.batch_input = nullptr; w.batch_hash = nullptr;
#endif
#if ARU_SHARD_WORDS
    destroy_shard_pipeline(&w);
#endif
}

#if ARU_STREAM_CAPABLE
#include "stream_mode.hpp"
#endif

int main() {
    // More hardware queues, so kernels from many streams do not falsely serialise.
    setenv("CUDA_DEVICE_MAX_CONNECTIONS", "32", 0);
    using Clock = std::chrono::steady_clock;
    const auto setup_start = Clock::now();
    read_start();
    // We initialise THREEPOWERS. There is probably a way to do it at compile time.
    u128 a = 1; THREEPOWERS[0] = a;
    for (isize i = 1; i < 80; i++) { a *= 3; THREEPOWERS[i] = a; }

    PrecomputedData data {};

    TABLES.mod9sieve.assign(PREIMAGE_MOD, std::vector<u32>(LASTBITSTEPS));

    u64 magicnumber = 1;
    for (isize i = 1; i < 128; i++) {
        magicnumber *= ONETHIRD64;
        if (i >= THREEPOWEROFFSET && i - THREEPOWEROFFSET < 16) {
            TABLES.magicnumbers[i - THREEPOWEROFFSET] = magicnumber;
        }
    }

    CUDA_CHECK(cudaSetDeviceFlags(cudaDeviceScheduleBlockingSync));
    CUDA_CHECK(cudaFree(0));
#if ARU_SHARD_WORDS
    CUDA_CHECK(cudaMemcpyToSymbol(SHARD_HIGH, &START_HIGH, sizeof(START_HIGH)));
#endif
    if (START != 0) {
        fprintf(stderr, "Window: [0x%s, 0x%s + 2^%u), assuming every n < 0x%s converges.\n",
                u128_hex(START).c_str(), u128_hex(START).c_str(), MAXBITS, u128_hex(START).c_str());
    }
#if ARU_SHARD_WORDS == 6
    {   // Per-group constants for records that carry their group.
        uint3 power[16];
        for (u32 g = 0; g < 16; ++g) {
            const u128 p = THREEPOWERS[THREEPOWEROFFSET + g];
            power[g] = make_uint3(u32(p), u32(p >> 32), u32(p >> 64));
        }
        CUDA_CHECK(cudaMemcpyToSymbol(SHARD_GROUP_MAGIC, TABLES.magicnumbers.data(), sizeof(SHARD_GROUP_MAGIC)));
        CUDA_CHECK(cudaMemcpyToSymbol(SHARD_GROUP_POWER, power, sizeof(power)));
    }
#endif
#if ARU_GPU_EXPAND
    CUDA_CHECK(cudaMemcpyToSymbol(EXPAND_POW3, THREEPOWERS, sizeof(EXPAND_POW3)));
    fprintf(stderr, "GPU expand: the last %u levels of step 1 (from depth %u) run on the GPU, "
                    "%u nodes per batch.\n", EXPAND_LEVELS, EXPAND_DEPTH, EXPAND_NODES);
#endif
    // The lookahead bitvectors are built on the GPU (precompute) and copied back for
    // the CPU mirror (search2).
    u32* d_flat;
    CUDA_CHECK(cudaMalloc(&d_flat, LOOKAHEAD_TOTAL_WORDS * sizeof(u32)));
    precompute(&data, d_flat);

    // Put the preimage sieve on the GPU:
    std::vector<u32> flatmod9sieve(size_t(PREIMAGE_MOD) * LASTBITSTEPS);
    for (u32 r = 0; r < PREIMAGE_MOD; ++r) {
        std::memcpy(&flatmod9sieve[size_t(r) * LASTBITSTEPS], TABLES.mod9sieve[r].data(),
                    LASTBITSTEPS * sizeof(u32));
    }
    u32* d_flatmod9sieve;
    CUDA_CHECK(cudaMalloc(&d_flatmod9sieve, flatmod9sieve.size() * sizeof(u32)));
    CUDA_CHECK(cudaMemcpy(d_flatmod9sieve, flatmod9sieve.data(), flatmod9sieve.size() * sizeof(u32), cudaMemcpyHostToDevice));

#if ARU_JUMP_BITS
    TABLES.jump = build_jump_table();
    JumpEntry* d_jump;
    CUDA_CHECK(cudaMalloc(&d_jump, TABLES.jump.size() * sizeof(JumpEntry)));
    CUDA_CHECK(cudaMemcpy(d_jump, TABLES.jump.data(), TABLES.jump.size() * sizeof(JumpEntry), cudaMemcpyHostToDevice));
    D_JUMP = d_jump;
#endif
    fprintf(stderr, "Pruning: lookahead B=%u (groups >= %u: B=%u, %.2f GiB), jump K=%u, merge exits %d, "
            "preimage mod %u.\n", STEPSIZEINITIAL, ARU_LOOKAHEAD_WIDE_GROUPS, ARU_LOOKAHEAD_NARROW_BITS,
            LOOKAHEAD_TOTAL_WORDS * 4.0 / double(u64(1) << 30), ARU_JUMP_BITS, ARU_MERGE_EXITS, PREIMAGE_MOD);

    const double setup_seconds = std::chrono::duration<double>(Clock::now() - setup_start).count();
    fprintf(stderr, "Setup seconds = %.6f.\n", setup_seconds);

    const bool stream_mode = std::getenv("COLLATZ_STREAM") && atoi(std::getenv("COLLATZ_STREAM"));
#if ARU_SHARD_WORDS
    if (const char* slots = std::getenv("COLLATZ_SLOTS")) {
        SHARD_SLOT_COUNT = size_t(std::max(1, atoi(slots)));
    } else if (stream_mode) {
        SHARD_SLOT_COUNT = ARU_SHARD_SLOTS + 16;
    }
#endif
    if (stream_mode) {
#if ARU_STREAM_CAPABLE
        const char* threads_env = std::getenv("COLLATZ_THREADS");
        const int status = run_stream(d_flat, d_flatmod9sieve,
                                      threads_env ? u32(std::max(1, atoi(threads_env))) : 1, setup_seconds);
        CUDA_CHECK(cudaFree(d_flat));
        CUDA_CHECK(cudaFree(d_flatmod9sieve));
        return status;
#else
        fprintf(stderr, "COLLATZ_STREAM needs 5- or 6-word shard records (ARU_SHARD_WORDS)\n");
        return EXIT_FAILURE;
#endif
    }

#if ARU_CERTIFY
    if (stream_mode) { fprintf(stderr, "ARU_CERTIFY does not support COLLATZ_STREAM\n"); return EXIT_FAILURE; }
    cert::open(START);
    {   // The case line "3 2 2 9 1 0" starts at n = 3 mod 4. The classes it leaves out
        // close at once: n even gives T(n) = n/2 < n, n = 1 mod 4 gives T^2(n) = (3n+1)/4 < n.
        const char* root = std::getenv("COLLATZ_CERT_ROOT");
        if (!root || std::strcmp(root, "0") != 0) {
            data.cert.leaf(1, 0, cert::RULE_DESCENT);
            data.cert.leaf(2, 1, cert::RULE_DESCENT);
        }
    }
#endif
    const bool report_cases = std::getenv("ARU_CASE_REPORT") != nullptr;
    // Root-local records require the root to remain fixed until retirement.
    const bool flush_cases = report_cases || ARU_SHARD_WORDS == 4;

    // Read and check every case first.
    std::vector<Task> cases;
    std::string line;
    while (std::getline(std::cin, line)) {
        if (line.find_first_not_of(" \t\r") == std::string::npos) continue;
        Task c;
        if (!parse_case(line, c)) {
            fprintf(stderr, "Invalid input on case line %zu\n", cases.size() + 1);
            return EXIT_FAILURE;
        }
        cases.push_back(c);
    }

    // COLLATZ_THREADS host threads (default 1) each run search1 and feed the GPU through
    // their own pipeline and streams, so their kernels also run on the GPU concurrently.
    // With more than one, the cases are first split into subtrees at depth
    // COLLATZ_SPLITDEPTH, which the threads take from a shared counter.
    const char* env = std::getenv("COLLATZ_THREADS");
    const u32 nthreads = env ? u32(std::max(1, atoi(env))) : 1;
    if (nthreads > 1 && flush_cases) {
        fprintf(stderr, "COLLATZ_THREADS > 1 needs root-independent records and no ARU_CASE_REPORT\n");
        return EXIT_FAILURE;
    }

    u64 total_launches = 0;
    u64 total_spot_checks = 0;
    u64 total_expand_reruns = 0, total_overflow_leaves = 0, total_expand_leaves = 0;
    Hash total_hash = 0;
    if (nthreads == 1) {
        size_t case_index = 0;
        for (const Task& c : cases) {
            const auto case_start = Clock::now();
            if (flush_cases) {
                data.complete_hash = 0;
                data.spot_check_count = 0;
                data.prefix_check_count = 0;
                data.batch_ordinal = 0;
            }
            data.shard_base = u64(c.base);
            data.shard_depth = c.sigfig;
            data.shard_gpu_prefixes = 0;
            data.shard_cpu_prefixes = 0;
            data.shard_retries = 0;
            u64 launches = search1(c.base, c.sigfig, c.threepower, PrefixValue(c.number),
                                   c.doubleeven, c.numevens, &data, d_flat, d_flatmod9sieve);
            ++case_index;
            if (flush_cases) {
                launches += finish_worker(data, d_flat, d_flatmod9sieve);
                total_spot_checks += data.spot_check_count;
                total_hash ^= data.complete_hash;
                if (report_cases) {
                    if constexpr (MAXBITS == 72) {
                        fprintf(stderr, "Shard case %zu GPU prefixes=%" PRIu64 " CPU prefixes=%" PRIu64
                                        " cutoff retries=%u\n",
                                case_index, data.shard_gpu_prefixes, data.shard_cpu_prefixes, data.shard_retries);
                    }
                    fprintf(stderr, "Case %zu launches=%" PRIu64 " spot_checks=%u prefix_checks=%" PRIu64
                                    " hash=%08X seconds=%.6f hash64=%016llX\n",
                            case_index, launches, data.spot_check_count, data.prefix_check_count,
                            u32(data.complete_hash), std::chrono::duration<double>(Clock::now() - case_start).count(),
                            (unsigned long long)data.complete_hash);
                }
            }
            total_launches += launches;
        }
        if (!flush_cases) {
            total_launches += finish_worker(data, d_flat, d_flatmod9sieve);
            total_spot_checks = data.spot_check_count;
            total_hash = data.complete_hash;
        }
#if ARU_CERTIFY
        data.cert.flush();
#endif
#if ARU_GPU_EXPAND
        total_expand_reruns = data.expand_reruns;
        total_overflow_leaves = data.expand_overflow_leaves;
        total_expand_leaves = data.expand_leaves;
#endif
        release_worker(data);
    } else {
        std::vector<Task> tasks;
        PrecomputedData collector {};
        collector.tasks = &tasks;
        // Split each case at least 8 levels below its own depth (up to 256 subtrees,
        // fewer after sieving), and the whole range at depth 22. COLLATZ_SPLITDEPTH
        // sets an absolute depth instead.
        env = std::getenv("COLLATZ_SPLITDEPTH");
        for (const Task& c : cases) {
            collector.splitdepth = env ? u32(atoi(env))
                                       : std::min<u32>(MAXBITSINITIAL, std::max<u32>(22, c.sigfig + 8));
            search1(c.base, c.sigfig, c.threepower, PrefixValue(c.number),
                    c.doubleeven, c.numevens, &collector, d_flat, d_flatmod9sieve);
        }
        fprintf(stderr, "Threads = %u. Tasks = %zu.\n", nthreads, tasks.size());
#if ARU_CERTIFY
        collector.cert.flush(); // the classes closed above the split depth
        data.cert.flush();      // the root classes
#endif

        std::vector<PrecomputedData> workers(nthreads);
        std::vector<u64> launches(nthreads, 0);
        std::atomic<size_t> next_task{0};
        std::vector<std::thread> threads;
        for (u32 i = 0; i < nthreads; ++i) {
            workers[i].gen.seed(41439u + i);
            workers[i].prefix_rng.seed(196608u + i);
            threads.emplace_back([&, i] {
                PrecomputedData& w = workers[i];
                for (size_t k; (k = next_task.fetch_add(1)) < tasks.size(); ) {
                    const Task& t = tasks[k];
                    w.shard_base = u64(t.base);
                    w.shard_depth = t.sigfig;
                    launches[i] += search1(t.base, t.sigfig, t.threepower, PrefixValue(t.number),
                                           t.doubleeven, t.numevens, &w, d_flat, d_flatmod9sieve);
                }
                launches[i] += finish_worker(w, d_flat, d_flatmod9sieve);
                release_worker(w);
#if ARU_CERTIFY
                w.cert.flush();
#endif
            });
        }
        for (auto& t : threads) t.join();
        for (u32 i = 0; i < nthreads; ++i) {
            total_launches += launches[i];
            total_spot_checks += workers[i].spot_check_count;
            total_hash ^= workers[i].complete_hash;
#if ARU_GPU_EXPAND
            total_expand_reruns += workers[i].expand_reruns;
            total_overflow_leaves += workers[i].expand_overflow_leaves;
            total_expand_leaves += workers[i].expand_leaves;
#endif
        }
    }

#if ARU_SHARD_WORDS
    // Spot checks still running in the background must pass before the hash is reported.
    if (SPOT_CHECKER.finish() != total_spot_checks) {
        fprintf(stderr, "Not every queued spot check completed\n");
        return EXIT_FAILURE;
    }
#endif
    if (!cases.empty()) {
        fprintf(stderr, "Number of kernel launches = %" PRIu64 ". Spot checks = %" PRIu64
                        ". Complete hash = %X.\n", total_launches, total_spot_checks, u32(total_hash));
        fprintf(stderr, "Complete hash64 = %016llX.\n", (unsigned long long)total_hash);
#if ARU_GPU_EXPAND
        fprintf(stderr, "Expanded leaves = %" PRIu64 ", of which in the overflow segment = %" PRIu64
                        ". Expand batches rerun for room = %" PRIu64 ".\n",
                total_expand_leaves, total_overflow_leaves, total_expand_reruns);
#endif
    }

    bool certificate_ok = true;
#if ARU_CERTIFY
    certificate_ok = cert::close();
#endif
    CUDA_CHECK(cudaFree(d_flat));
    CUDA_CHECK(cudaFree(d_flatmod9sieve));
    return cases.empty() || !certificate_ok ? EXIT_FAILURE : EXIT_SUCCESS;
}

#if ARU_STREAM_MASKS
#include "mask_cursor.cuh"
#endif
#if ARU_NARROW96
#include "narrow_pair.cuh"
#endif
#if ARU_LOOKAHEAD_ORDER
#include "lookahead_order.hpp"
#endif

__global__
#if ARU_MIN_BLOCKS
__launch_bounds__(ARU_THREADS, ARU_MIN_BLOCKS)
#endif
void compute_kernel(const u32* ARU_RESTRICT flat,
                    const u32* ARU_RESTRICT flatmod9sieve,
                    const u32* ARU_RESTRICT d_pairs,
                               u32 bigindex,
                               u32 threads_launched,
                               u32 magic,
                               u32 tp_0, u32 tp_1, u32 tp_2, u32 tp_3,
                               u32* ARU_RESTRICT hash, u32 sample_first, u32 sample_count) {

    u32 idx = blockIdx.x * blockDim.x + threadIdx.x;

    if (idx >= threads_launched) return;

#if ARU_COMPACT_PREFIX
    const uint4 prefix = reinterpret_cast<const uint4*>(d_pairs)[idx];
    const u32 base0_0 = prefix.x;
    const u32 base0_1 = prefix.y & COMPACT_BASE_MASK;
    const u32 base0_2 = 0;
    const u32 number0_0 = prefix.z;
    const u32 number0_1 = prefix.w;
    const u32 number0_2 = PREFIX_DEPTH > 40 ? prefix.y >> COMPACT_HIGH_BIT : 0;
    const u32 number0_3 = 0;
    if constexpr (PREFIX_DEPTH <= 40) tp_2 = 0;
    tp_3 = 0;
#else
    u32 base0_0 = d_pairs[8 * idx];
    u32 base0_1 = d_pairs[8 * idx + 1];
    u32 base0_2 = d_pairs[8 * idx + 2];
    // u32 base0_3 = d_pairs[8 * idx + 3]; // We assume base fits in 96 bits.
    u32 number0_0 = d_pairs[8 * idx + 4];
    u32 number0_1 = d_pairs[8 * idx + 5];
    u32 number0_2 = d_pairs[8 * idx + 6];
    u32 number0_3 = d_pairs[8 * idx + 7];

#endif
    u32 rolling_hash = 0, rolling_hash_hi = 0;

    u32 redmod9 = (base0_0 & 0x3FFFF) + (base0_0 >> 18)
              + 4 * (base0_1 & 0x3FFFF) + 4 * (base0_1 >> 18)
              + 7 * (base0_2 & 0x3FFFF) + 7 * (base0_2 >> 18);
              // We assume base0 fits in 96 bits. Otherwise add
              // (base0_3 & 0x3FFFF) + (base0_3 >> 18) as well
    redmod9 = redmod9 % 9;

    static_assert(ARU_SHARD_WORDS || (ARU_LOOKAHEAD_BITS <= 32 && ARU_LOOKAHEAD_WIDE_GROUPS == 16),
                  "the legacy kernel indexes the lookahead with 32 bits");
    u32 index = (magic * number0_0) & u32(lookahead_mask(bigindex));
    u32 offset = index % 32;
#if ARU_STREAM_MASKS
    SurvivorCursor candidates{
        flatmod9sieve + LASTBITSTEPS * redmod9,
        flat + lookahead_offset(bigindex) + index / 32,
        offset,
    };
    const int first = candidates.next();
    if (first < 0) { return; }
    u16 aval = static_cast<u16>(first);
#else
    u16 avalues[(1 << LASTBITS) * 5 / 9 + 2];
    u32 alength = 0;

    for (u32 a = 0; a < LASTBITSTEPS; a++) {
        // Mod 9 Preimage Sieve:
        u32 temp = flatmod9sieve[(1 << (LASTBITS - 5)) * redmod9 + a]
                 & __funnelshift_r(flat[lookahead_offset(bigindex) + index/32 + a],
                                   flat[lookahead_offset(bigindex) + index/32 + a + 1], offset);

        u32 revtemp = __brev(temp);
        while (revtemp != 0) {
            u32 lz = __clz(revtemp);
            revtemp &= ~(0x80000000u >> lz);
            avalues[alength] = (u16)(32 * a + lz);
            alength += 1;
        }
    }

    if (alength == 0) { return; }
    u32 pos = 0;
    u16 aval = avalues[pos];
#endif

    u32 base_0 = base0_0;
    u32 base_1 = base0_1;
    u32 base_2 = base0_2;
    // We're assuming base, represented by base_0, base_1, base_2 fits in 96 bits.

    // NVCC warns about shift count >= 32, but MAXBITSINITIAL is guaranteed 1..31
    if constexpr (MAXBITSINITIAL > 0 && MAXBITSINITIAL < 32) {
        base_0 |= (u32)aval << (MAXBITSINITIAL & 31);
        base_1 |= (u32)aval >> ((32 - MAXBITSINITIAL) & 31);
    }
    if constexpr (MAXBITSINITIAL == 32) {
        base_1 = (u32) aval;
    }
    if constexpr (MAXBITSINITIAL > 32 && MAXBITSINITIAL < 64) {
        base_1 |= ((u32)aval << (MAXBITSINITIAL - 32));
        base_2 = (u32)aval >> (64 - MAXBITSINITIAL);
    }
    if constexpr (MAXBITSINITIAL >= 64 && MAXBITSINITIAL < 96) {
        base_2 |= (u32)aval << ((MAXBITSINITIAL - 64) & 31);
    }

    // We compute the limbs of num = number0 + aval * threepowervalue
    u32 carry;

    u64 p0 = (u64)aval * tp_0 + number0_0;
    u64 p1 = (u64)aval * tp_1 + number0_1;
    u64 p2 = (u64)aval * tp_2 + number0_2;
    u32 p3 = (u32)aval * tp_3 + number0_3;

    u32 num_0 = (u32)p0; carry = p0 >> 32;

    u64 t = p1 + carry;
    u32 num_1 = (u32)t; carry = t >> 32;

    t = p2 + carry;
    u32 num_2 = (u32)t; carry = t >> 32;

    u32 num_3 = p3 + carry;

    while (true) {
#if ARU_NARROW96
        // When the guard fails, start the original wide sequence at this
        // unchanged checkpoint, before mixing any hash or testing descent.
        if (fits_narrow_checkpoint<ARU_NARROW_MAX_BITS>(num_0, num_1, num_2, num_3)) {
            odd_even_pair96(num_0, num_1, num_2);
            odd_even_pair96(num_0, num_1, num_2);
        } else {
#endif
        // First odd iterations:
        u32 a = __ffs(num_0 | (1u << 8)) - 1; //We don't have a ctz, so use ffs - 1 instead.
        u32 m = THREEPOWERSU16[a];
        u32 t0 = __funnelshift_r(num_0, num_1, a);
        u64 t = (u64)t0 * m;
        num_0 = (u32)t; carry = t >> 32;
        t0 = __funnelshift_r(num_1, num_2, a);
        t = (u64)t0 * m + carry;
        num_1 = (u32)t; carry = t >> 32;
        t0 = __funnelshift_r(num_2, num_3, a);
        t = (u64)t0 * m + carry;
        num_2 = (u32)t; carry = t >> 32;
        num_3 = (num_3 >> a) * m + carry;

        bool overflow = (num_3 >= U32LARGENUMBERCUTOFF);
#if !ARU_NARROW96 && !ARU_LANE_CUTOFF
        if (__any_sync(0xFFFFFFFF, overflow)) {
#endif
            if (overflow) {
                printf("%X%08X%08X\n", base_2, base_1, base_0);
                num_0 = 2; num_1 = 0; num_2 = 0; num_3 = 0;
            }
#if !ARU_NARROW96 && !ARU_LANE_CUTOFF
        }
#endif

        // First even iterations:
        num_0 -= 1;
        u32 b = __ffs(num_0 | (1u << 31)) - 1;
        num_0 = __funnelshift_r(num_0, num_1, b) + 1;
        num_1 = __funnelshift_r(num_1, num_2, b);
        num_2 = __funnelshift_r(num_2, num_3, b);
        num_3 = num_3 >> b;
        if (num_0 == 0 && b > 0) {
            num_1 += 1;
            if (num_1 == 0) {
                num_2 += 1;
                if (num_2 == 0) {
                    num_3 += 1;
                }
            }
        }

        // Second odd iteration:
        a = __ffs(num_0 | (1u << 8)) - 1; //We don't have a ctz, so use ffs - 1 instead.
        m = THREEPOWERSU16[a];
        t0 = __funnelshift_r(num_0, num_1, a);
        t = (u64)t0 * m;
        num_0 = (u32)t; carry = t >> 32;
        t0 = __funnelshift_r(num_1, num_2, a);
        t = (u64)t0 * m + carry;
        num_1 = (u32)t; carry = t >> 32;
        t0 = __funnelshift_r(num_2, num_3, a);
        t = (u64)t0 * m + carry;
        num_2 = (u32)t; carry = t >> 32;
        num_3 = (num_3 >> a) * m + carry;

        overflow = (num_3 >= U32LARGENUMBERCUTOFF);
#if !ARU_NARROW96 && !ARU_LANE_CUTOFF
        if (__any_sync(0xFFFFFFFF, overflow)) {
#endif
            if (overflow) {
                printf("%X%08X%08X\n", base_2, base_1, base_0);
                num_0 = 2; num_1 = 0; num_2 = 0; num_3 = 0;
            }
#if !ARU_NARROW96 && !ARU_LANE_CUTOFF
        }
#endif

        // Second even iteration:
        num_0 -= 1;
        b = __ffs(num_0 | (1u << 31)) - 1;
        num_0 = __funnelshift_r(num_0, num_1, b) + 1;
        num_1 = __funnelshift_r(num_1, num_2, b);
        num_2 = __funnelshift_r(num_2, num_3, b);
        num_3 = num_3 >> b;
        if (num_0 == 0 && b > 0) {
            num_1 += 1;
            if (num_1 == 0) {
                num_2 += 1;
                if (num_2 == 0) {
                    num_3 += 1;
                }
            }
        }

#if ARU_NARROW96
        }
#endif
        rolling_hash ^= num_0;
        rolling_hash_hi ^= num_1;

        // Check if num < base (Descent Sieve):
        bool number_lt_base =
        (num_3 == 0 && num_2 < base_2)
        | (num_3 == 0 && num_2 == base_2 && num_1 < base_1)
        | (num_3 == 0 && num_2 == base_2 && num_1 == base_1 && num_0 < base_0);
        if (number_lt_base) {
#if ARU_STREAM_MASKS
            const int next = candidates.next();
            if (next < 0) { goto exit_sequence; }
            aval = static_cast<u16>(next);
#else
            pos += 1;
            if (pos == alength) { goto exit_sequence; }
            aval = avalues[pos];
#endif

            // NVCC warns about shift count >= 32, but MAXBITSINITIAL is guaranteed 1..31
            // Some code repetition here. There's probably a way to avoid it.
            if constexpr (MAXBITSINITIAL > 0 && MAXBITSINITIAL < 32) {
                base_0 = base0_0 | (u32)aval << (MAXBITSINITIAL & 31);
                base_1 = (u32)aval >> ((32 - MAXBITSINITIAL) & 31);
            }
            if constexpr (MAXBITSINITIAL == 32) {
                base_1 = (u32) aval;
            }
            if constexpr (MAXBITSINITIAL > 32 && MAXBITSINITIAL < 64) {
                base_1 = base0_1 | ((u32)aval << (MAXBITSINITIAL - 32));
                base_2 = (u32)aval >> (64 - MAXBITSINITIAL);
            }
            if constexpr (MAXBITSINITIAL >= 64 && MAXBITSINITIAL < 96) {
                base_2 = base0_2 | (u32)aval << ((MAXBITSINITIAL - 64) & 31);
            }

            u32 carry;

            p0 = (u64)aval * tp_0 + number0_0;
            p1 = (u64)aval * tp_1 + number0_1;
            p2 = (u64)aval * tp_2 + number0_2;
            p3 = (u32)aval * tp_3 + number0_3;

            num_0 = (u32)p0; carry = p0 >> 32;

            u64 t = p1 + carry;
            num_1 = (u32)t; carry = t >> 32;

            t = p2 + carry;
            num_2 = (u32)t; carry = t >> 32;

            num_3 = p3 + carry;
        }
    }

    exit_sequence:
    u32 slot = idx % HASHTABLESIZE;
    atomicXor(&hash[slot], rolling_hash);
    atomicXor(&hash[HASH_HI + slot], rolling_hash_hi);
#if ARU_PREFIX_CHECK_EVERY
    // Unsampled lanes skip this write. Empty sampled prefixes retain zero.
    const u32 sample_slot = idx - sample_first;
    if (sample_slot < sample_count) {
        hash[HASHTABLESIZE + sample_slot] = rolling_hash;
        hash[HASH_HI + HASHTABLESIZE + sample_slot] = rolling_hash_hi;
    }
#endif

}

// Check if there is a string of 1's followed by two 0's, starting from position i of upordown,
// within the first B steps. This is for the Odd-Even-Even sieve.
static bool doubleeven(u64 upordown, u64 i, u32 B) {
    u32 a = u32(__builtin_ctzll((upordown >> i) + 1));
    if (i + a + 2 > B) { return false; }
    if (((upordown >> (i + a)) & 0b11) == 0) { return true; }

    return false;
}

// The original CPU construction of the lookahead bitvectors (a scatter over n0, where the
// GPU gathers over bit positions), kept as a reference: with COLLATZ_CHECK_PRECOMPUTE set,
// precompute() compares the GPU tables with it. It takes 2^B steps per group, so use it
// at small B only.
static void precompute_cpu_reference(std::vector<u32>& out) {
    out.assign(LOOKAHEAD_TOTAL_WORDS, 0);
    const u32 nthreads = std::max(1u, std::thread::hardware_concurrency());
    auto build = [&](u32 g) {
        const u32 B = lookahead_bits(g);
        const u64 wraparoundcutoff = ((1 << LASTBITS) + 31)/32;
        const u64 wraparoundadd    = u64(1) << (B - 5);
        const u64 count = u64(1) << B;
        const u64 magic = TABLES.magicnumbers[g];
        u32* bv = out.data() + lookahead_offset(g);
        for (u64 n0 = 0; n0 < count; n0++) {
            u64 upordown = 0;
            u64 n = n0;
            for (u32 i = 0; i < B; i++) {
                if (n % 2 == 0) { n = n + n/2; upordown |= u64(1) << i; } else { n = n/2 + 1; }
            }
            i32 curval = 0, maxval = 0;
            u32 numevens = 0;
            bool seen_odd = false;
            for (u32 i = 0; i < B; i++) {
                if ((upordown >> i) & 1) {
                    if (curval + (i32)NUMERATOR > maxval) {
                        if (doubleeven(upordown, i, B) == true) { maxval = curval + NUMERATOR; }
                    }
                    curval -= (DENOMINATOR - NUMERATOR);
                    numevens = 0;
                    seen_odd = true;
                } else {
                    curval += NUMERATOR;
                    numevens += 1;
                    if (seen_odd && numevens % 2 == 0) {
                        if (curval + ((i32)DENOMINATOR - (i32)NUMERATOR) > maxval) {
                            maxval = curval + (DENOMINATOR - NUMERATOR);
                        }
                    }
                }
                if (curval > maxval) { maxval = curval; }
            }
            if (maxval > lookahead_cutoff(g)) { continue; }
            const u64 index = (n0 * magic) & (count - 1);
            bv[index/32] |= (u32)1 << (index % 32);
            if (index/32 < wraparoundcutoff) { bv[index/32 + wraparoundadd] |= (u32)1 << (index % 32); }
        }
    };
    std::vector<std::thread> ts;
    std::atomic<u32> next{0};
    for (u32 t = 0; t < std::min(nthreads, 16u); t++)
        ts.emplace_back([&] { for (u32 g; (g = next.fetch_add(1)) < 16; ) build(g); });
    for (auto& t : ts) t.join();
}

void precompute(PrecomputedData* data, u32* d_flat) {
    (void)data;
    // Lookahead bitvectors on the GPU, one group at a time, then a host copy for search2.
    for (u32 g = 0; g < 16; g++) {
        const u64 words = lookahead_words(g);
        lookahead_bits_kernel<<<u32((words + 255) / 256), 256>>>(
            d_flat + lookahead_offset(g), g, u64(THREEPOWERS[THREEPOWEROFFSET + g]));
        CUDA_CHECK(cudaGetLastError());
    }
    CUDA_CHECK(cudaDeviceSynchronize());
    TABLES.lookahead.resize(LOOKAHEAD_TOTAL_WORDS);
    CUDA_CHECK(cudaMemcpy(TABLES.lookahead.data(), d_flat, TABLES.lookahead.size() * sizeof(u32),
                          cudaMemcpyDeviceToHost));
    const char* check = std::getenv("COLLATZ_CHECK_PRECOMPUTE");
    if (check && *check && std::strcmp(check, "0") != 0) {
        std::vector<u32> reference;
        precompute_cpu_reference(reference);
        if (reference != TABLES.lookahead) {
            fprintf(stderr, "Lookahead bitvectors differ between the GPU and the CPU reference\n");
            std::exit(EXIT_FAILURE);
        }
        fprintf(stderr, "Lookahead bitvectors match the CPU reference.\n");
    }

    // The preimage sieve: row r, bit i keeps start = base + START + i 2^MAXBITSINITIAL for
    // base = r mod PREIMAGE_MOD.
    const u32 step = u32(((u128)1 << MAXBITSINITIAL) % PREIMAGE_MOD);
    for (u32 r = 0; r < PREIMAGE_MOD; r++) {
        u32 residue = u32((r + START % PREIMAGE_MOD) % PREIMAGE_MOD);
        for (u32 i = 0; i < (1u << LASTBITS); i++) {
            if (preimage_kept(residue)) TABLES.mod9sieve[r][i/32] |= (u32)1 << (i % 32);
            residue = (residue + step) % PREIMAGE_MOD;
        }
        u32 kept = 0;
        for (u32 w : TABLES.mod9sieve[r]) kept += u32(__builtin_popcount(w));
        if (kept > SURVIVOR_CAPACITY) {
            fprintf(stderr, "Preimage sieve row %u keeps %u suffixes, more than %u\n", r, kept, SURVIVOR_CAPACITY);
            std::exit(EXIT_FAILURE);
        }
    }
}

u64 search1(u128 base, //n0
            u32 sigfig, //k, with n0 < 2^k
            u32 threepower, //f_k(n_0)
            PrefixValue number, // T^k(base)
            u32 doubleeven, // For Odd-Even-Even Sieve
            u32 numevens, // For mod 3 calculation needed for Path-Merging Sieve.
            PrecomputedData* data, // Needed later
            u32* d_flat, // Reference to the BV_i bitvectors on the GPU
            u32* d_flatmod9sieve) { // Reference to the Mod 9 Preimage Sieve on the GPU
    // Induction sieve:
    if (DENOMINATOR * threepower <= NUMERATOR * sigfig) {
#if ARU_CERTIFY
        data->cert.leaf(sigfig, u64(base), cert::RULE_DESCENT);
#endif
        return 0;
    }
    // Mod 3 Preimage Sieve:
    if (numevens >= 2 && numevens % 2 == 0) {
        if (NUMERATOR * (sigfig - 1) >= DENOMINATOR * (threepower - 1)) {
#if ARU_CERTIFY
            data->cert.leaf(sigfig, u64(base), cert::RULE_PM);
#endif
            return 0;
        }
    }

    // In task-collection mode, record this subtree for a worker thread instead.
    if (data->tasks && sigfig >= data->splitdepth) {
        data->tasks->push_back({base, sigfig, threepower, u128(number), doubleeven, numevens});
        return 0;
    }

#if ARU_GPU_EXPAND
    // Hand the last EXPAND_LEVELS levels to the GPU (expand_kernel). Not while collecting
    // tasks: a task deeper than EXPAND_DEPTH takes the host path below to its leaves.
    if (sigfig == EXPAND_DEPTH && !data->tasks) {
        u32*& fill = data->expand_fill;
        if (fill == nullptr) {
            CUDA_CHECK(cudaMallocHost(&fill, size_t(EXPAND_NODES) * EXPAND_NODE_WORDS * sizeof(u32)));
        }
        u32* record = fill + size_t(data->expand_count) * EXPAND_NODE_WORDS;
        const u128 n = u128(number);
        record[0] = u32(base); record[1] = u32(base >> 32);
        record[2] = u32(n); record[3] = u32(n >> 32); record[4] = u32(n >> 64); record[5] = u32(n >> 96);
        record[6] = threepower | (doubleeven << 8) | (numevens << 16);
        record[7] = 0;
        if (++data->expand_count == EXPAND_NODES) {
            return submit_expand_batch(data, d_flat, d_flatmod9sieve);
        }
        return 0;
    }
#endif

    // If we've reached k == N - A we're done. We either store the result for batch
    // processing on the GPU or, in rare cases, process the case on the CPU.
    if (sigfig == MAXBITSINITIAL) {
        u32 bigindex = threepower - THREEPOWEROFFSET;
        if (bigindex >= 16) {
            if constexpr (MAXBITS == 72) ++data->shard_cpu_prefixes;
#if ARU_CERTIFY
            std::vector<u32> survivors;
            data->complete_hash ^= search2(base, threepower, number, data, bigindex, &survivors);
            data->cert.prefix(bigindex, u64(base), survivors.data(), u32(survivors.size()));
#else
            data->complete_hash ^= search2(base, threepower, number, data, bigindex);
#endif
            ++data->stream_prefixes;
            STREAM_PROGRESS.fetch_add(1, std::memory_order_relaxed);
            return 0;
        }
        if constexpr (MAXBITS == 72) ++data->shard_gpu_prefixes;
#if ARU_SHARD_WORDS
        // Write the record straight into this group's pinned buffer.
        u32*& fill = data->fill[bigindex];
        if (fill == nullptr) fill = alloc_shard_buffer();
        u32* record = fill + data->fill_words[bigindex];
#if ARU_SHARD_WORDS == 4
        record[0] = u32(base >> data->shard_depth);
        record[1] = u32(number); record[2] = u32(number >> 32); record[3] = u32(number >> 64);
#elif ARU_SHARD_WORDS == 5 || ARU_SHARD_WORDS == 6
        record[0] = u32(base); record[1] = u32(base >> 32);
        record[2] = u32(number); record[3] = u32(number >> 32); record[4] = u32(number >> 64);
        if constexpr (ARU_SHARD_WORDS == 6) record[5] = bigindex;
#else
        record[0] = u32(base); record[1] = u32(base >> 32);
        record[2] = u32(base >> 64); record[3] = u32(base >> 96);
        record[4] = u32(number); record[5] = u32(number >> 32);
        record[6] = u32(u128(number) >> 64); record[7] = u32(u128(number) >> 96);
#endif
        data->fill_words[bigindex] += ARU_SHARD_WORDS;
        if (data->fill_words[bigindex] == SHARD_BUFFER_WORDS) {
            return launchkernel(data, bigindex, d_flat, d_flatmod9sieve, threepower);
        }
#elif ARU_COMPACT_PREFIX
        const u32 high_number_bit = u32(u128(number) >> 64) << COMPACT_HIGH_BIT;
        const u32 record[] = {
            u32(base), u32(base >> 32) | high_number_bit, u32(number), u32(number >> 32),
        };
        auto& batch = data->bigpairvector2[bigindex];
        batch.insert(batch.end(), record, record + PREFIX_WORDS);
        if (batch.size() == size_t(PREFIX_WORDS) * BATCHSIZE) {
            return launchkernel(data, bigindex, d_flat, d_flatmod9sieve, threepower);
        }
#else
        data->bigpairvector2[bigindex].push_back((u32)(base));
        data->bigpairvector2[bigindex].push_back((u32)(base >> 32));
        data->bigpairvector2[bigindex].push_back((u32)(base >> 64));
        data->bigpairvector2[bigindex].push_back((u32)(base >> 96));
        data->bigpairvector2[bigindex].push_back((u32)(number));
        data->bigpairvector2[bigindex].push_back((u32)(number >> 32));
        data->bigpairvector2[bigindex].push_back((u32)(number >> 64));
        data->bigpairvector2[bigindex].push_back((u32)(number >> 96));
        if (data->bigpairvector2[bigindex].size() == size_t(PREFIX_WORDS) * BATCHSIZE) {
            return launchkernel(data, bigindex, d_flat, d_flatmod9sieve, threepower);
        }
#endif
        return 0;
    }

    // Check if the Odd-Even-Even Sieve is in play. If so, pass doubleeven = 1 to
    // the odd branch. If doubleeven is already 1, we also pass doubleeven = 1 to
    // the odd branch and pass doubleeven = 2 to the even branch.
    // If doubleeven = 2 we don't take the even branch.
    u32 doubleinplay = 0;
    if (NUMERATOR * (sigfig + 1) >= DENOMINATOR * threepower) { doubleinplay = 1; }

    PrefixValue numberA = number;
    PrefixValue numberB = number + static_cast<PrefixValue>(THREEPOWERS[threepower]);

    if (number % 2 == 0) {
        u64 resL = search1(base,                       sigfig + 1, threepower + 1,
                           numberA + numberA/2, (doubleeven | doubleinplay) & (~2), 0, data, d_flat, d_flatmod9sieve);
        u64 resR = 0;
        if (doubleeven < 2) { resR = search1(base | ((u128)1 << sigfig), sigfig + 1, threepower,
                           numberB/2 + 1,  doubleeven << 1, numevens + 1,      data, d_flat, d_flatmod9sieve); }
#if ARU_CERTIFY
        else data->cert.leaf(sigfig + 1, u64(base | ((u128)1 << sigfig)), cert::RULE_OEE);
#endif
        return resL + resR;
    } else {
        u64 resL = 0;
        if (doubleeven < 2) { resL = search1(base,                       sigfig + 1, threepower,
                           numberA/2 + 1, doubleeven << 1, numevens + 1,       data, d_flat, d_flatmod9sieve); }
#if ARU_CERTIFY
        else data->cert.leaf(sigfig + 1, u64(base), cert::RULE_OEE);
#endif
        u64 resR = search1(base | ((u128)1 << sigfig), sigfig + 1, threepower + 1,
                           numberB + numberB/2 ,(doubleeven | doubleinplay) & (~2), 0, data, d_flat, d_flatmod9sieve);
        return resL + resR;
    }
}

#if !ARU_SHARD_WORDS
static Hash reference_prefix(PrecomputedData* data, u32 bigindex, u32 threepower, u32 index) {
    const u32* record = data->bigpairvector2[bigindex].data() + size_t(index) * PREFIX_WORDS;
#if ARU_COMPACT_PREFIX
    const u128 base = u64(record[0]) | (u64(record[1] & COMPACT_BASE_MASK) << 32);
    const u128 number = u128(record[2]) | (u128(record[3]) << 32)
                      | (u128(record[1] >> COMPACT_HIGH_BIT) << 64);
#else
    const u128 base = u128(record[0]) | (u128(record[1]) << 32)
                    | (u128(record[2]) << 64) | (u128(record[3]) << 96);
    const u128 number = u128(record[4]) | (u128(record[5]) << 32)
                      | (u128(record[6]) << 64) | (u128(record[7]) << 96);
#endif
    const bool report_cutoffs = data->report_cutoffs;
    data->report_cutoffs = false;
    const Hash hash = search2(base, threepower, number, data, bigindex);
    data->report_cutoffs = report_cutoffs;
    return hash;
}

#endif

u64 launchkernel(PrecomputedData* data,
                 u32 bigindex,
                 u32* d_flat,
                 u32* d_flatmod9sieve,
                 u32 threepower) {
#if ARU_SHARD_WORDS
    return submit_shard_batch(data, bigindex, d_flat, d_flatmod9sieve, threepower);
#else
    u32 magic = u32(TABLES.magicnumbers[bigindex]);
    u128 threepowervalue = THREEPOWERS[threepower];

    const u32 n = data->bigpairvector2[bigindex].size();
    if (n == 0) { return 0; }
#if ARU_LOOKAHEAD_ORDER
    order_by_lookahead(data->bigpairvector2[bigindex], data->ordered_batch, magic);
#endif

    u32* d_input = nullptr;
    u32* d_hash = nullptr;
#if ARU_REUSE_BUFFERS
    if (data->batch_input == nullptr) {
        CUDA_CHECK(cudaMalloc(&data->batch_input, size_t(PREFIX_WORDS) * BATCHSIZE * sizeof(u32)));
        CUDA_CHECK(cudaMalloc(&data->batch_hash, HASH_WORDS * sizeof(u32)));
    }
    d_input = data->batch_input;
    d_hash = data->batch_hash;
#else
    CUDA_CHECK(cudaMalloc(&d_input, n * sizeof(u32)));
    CUDA_CHECK(cudaMalloc(&d_hash, HASH_WORDS * sizeof(u32)));
#endif
    u32 h_hash[HASH_WORDS] = {};
    CUDA_CHECK(cudaMemcpy(d_input, data->bigpairvector2[bigindex].data(),
                          n * sizeof(u32), cudaMemcpyHostToDevice));
    CUDA_CHECK(cudaMemcpy(d_hash, h_hash, sizeof(h_hash), cudaMemcpyHostToDevice));

    const u32 threads_needed = n / PREFIX_WORDS;
    u32 sample_first = 0;
    u32 sample_count = 0;
#if ARU_PREFIX_CHECK_EVERY
    if (data->batch_ordinal++ % ARU_PREFIX_CHECK_EVERY == 0) {
        sample_count = std::min(SAMPLED_PREFIXES, threads_needed);
        std::uniform_int_distribution<u32> first(0, threads_needed - sample_count);
        sample_first = first(data->prefix_rng);
    }
#endif

    u32 threads_per_block = ARU_THREADS;
    u32 blocks = (threads_needed + threads_per_block - 1) / threads_per_block;

    u32 tp_0 = (u32) threepowervalue;
    u32 tp_1 = (u32) (threepowervalue >> 32);
    u32 tp_2 = (u32) (threepowervalue >> 64);
    u32 tp_3 = (u32) (threepowervalue >> 96);

    compute_kernel<<<blocks, threads_per_block>>>(d_flat,
                                                  d_flatmod9sieve,
                                                  d_input,
                                                  bigindex,
                                                  threads_needed,
                                                  magic,
                                                  tp_0, tp_1, tp_2, tp_3,
                                                  d_hash, sample_first, sample_count);

    CUDA_CHECK(cudaGetLastError());

    Hash hash = 0;
    CUDA_CHECK(cudaMemcpy(h_hash, d_hash, sizeof(h_hash), cudaMemcpyDeviceToHost));
    for (u32 i = 0; i < HASHTABLESIZE; i++) {
        hash ^= hash_join(h_hash[i], h_hash[HASH_HI + i]);
    }
    data->complete_hash ^= hash;

    for (u32 sample = 0; sample < sample_count; ++sample) {
        const u32 index = sample_first + sample;
        const Hash cpu_hash = reference_prefix(data, bigindex, threepower, index);
        const Hash gpu_hash = hash_join(h_hash[HASHTABLESIZE + sample], h_hash[HASH_HI + HASHTABLESIZE + sample]);
        if (cpu_hash != gpu_hash) {
            fprintf(stderr, "Prefix spot check failed for group %u, prefix %u: CPU=%016llX GPU=%016llX\n",
                    bigindex, index, (unsigned long long)cpu_hash, (unsigned long long)gpu_hash);
            std::exit(EXIT_FAILURE);
        }
    }
    data->prefix_check_count += sample_count;

    if ((ARU_FORCE_SPOTCHECK && data->spot_check_count == 0) || data->dis(data->gen) == 1) {
        Hash cpu_hash = 0;
        for (u32 i = 0; i < threads_needed; ++i) {
            cpu_hash ^= reference_prefix(data, bigindex, threepower, i);
        }
        if (hash != cpu_hash) {
            fprintf(stderr, "Whole-batch spot check failed: CPU=%016llX GPU=%016llX\n",
                    (unsigned long long)cpu_hash, (unsigned long long)hash);
            std::exit(EXIT_FAILURE);
        }
        data->spot_check_count += 1;
    }

    CUDA_CHECK(cudaDeviceSynchronize());
#if !ARU_REUSE_BUFFERS
    CUDA_CHECK(cudaFree(d_input));
    CUDA_CHECK(cudaFree(d_hash));
#endif

    data->bigpairvector2[bigindex].clear();
    return 1;
#endif
}

// A cutoff start found on the CPU: to the stream sink, or as hex on stdout.
static void report_cpu_cutoff(PrecomputedData* data, u128 base) {
    if (data->cutoff_sink) {
#if ARU_WIDE
        data->cutoff_sink->insert(data->cutoff_sink->end(), {u32(base), u32(base >> 32), u32(base >> 64), u32(base >> 96)});
#else
        data->cutoff_sink->insert(data->cutoff_sink->end(), {u32(base), u32(base >> 32), u32(base >> 64)});
#endif
    } else {
        printf("%lX%016lX\n", (u64)(base >> 64), (u64)base);
    }
}

// search2 and search3 do the same as compute_kernel in the case where
// threepower is too big for our 16 precomputed bitvectors. This case
// is rare. We also use these for spot checking the hash.
Hash search2(u128 base, u32 threepower, u128 number, PrecomputedData* data, u32 bigindex,
             std::vector<u32>* survivors) {
    Hash hash = 0;
    isize redmod9 = u64(base % PREIMAGE_MOD); // the rows already allow for START


    for (isize a = 0; a < LASTBITSTEPS; a++) {
        u32 temp = TABLES.mod9sieve[redmod9][a];
        if (bigindex < 16) {
            const u64 index = (TABLES.magicnumbers[bigindex] * u64(number) + u64(START_HIGH)) & lookahead_mask(bigindex);
            const u32 offset = index % 32;
            const u32* bv = TABLES.bv(bigindex);
            if (offset == 0) {
                temp &= bv[index/32 + a];
            } else {
                temp &= (bv[index/32 + a] >> offset) | (bv[index/32 + a + 1] << (32 - offset));
            }
        }
        while (temp != 0) {
            u128 highbits = 32 * a + ctzu32(temp) + START_HIGH;
            temp &= temp-1;
            // Pair p = { base + (highbits << MAXBITSINITIAL), number + (highbits * THREEPOWERS[threepower]), };
            if (survivors) {
                u32 steps = 0, code = 0;
                hash ^= search3(base + (highbits << MAXBITSINITIAL),
                                Wide(number) + Wide(highbits) * Wide(THREEPOWERS[threepower]), data, &steps, &code);
                survivors->push_back(u32(highbits - START_HIGH) | (code << 10)
                                     | (std::min(steps, (1u << 19) - 1) << 13));
                continue;
            }
            hash ^= search3(base + (highbits << MAXBITSINITIAL),
                            Wide(number) + Wide(highbits) * Wide(THREEPOWERS[threepower]), data);
        }
    }

    return hash;
}

#if ARU_JUMP_BITS
// Step 3 with K-step jumps; the GPU's shard_round does the same. base is the start s
// and number is n + 1. The specification, per round, from n = T^62(s):
//  - if n >= 2^JUMP_GUARD_BITS: two odd/even pairs exactly as without jumps (with the
//    2^100 cutoff test), mix n + 1 into the hash, and stop if n + 1 < s;
//  - otherwise n = T^K(n) by the table, mix n + 1 into the hash, and stop if n + 1 < s,
//    or (merge exits, s >= 64) if n = 8 mod 9 after a window with >= 2 odd steps and
//    n + 1 <= 9 floor(s / 4), or if an odd run and then two even steps follow n within
//    the next K steps and n <= 2 s.
// For s >= 64 the three limits are ordered s - 1 < 2 s + 1 < 9 floor(s / 4), so taking
// the largest one that applies is the same as testing each. With window pruning, the
// next residue also certifies dips inside the upcoming jump (see build_jump_table).
Hash search3(u128 base, Wide number, PrecomputedData* data, u32* steps_out, u32* exit_out) {
    Hash hash = 0;
    u32 steps = 0, code = 0; // the certificate's step count and exit (certify.hpp)
    auto finish = [&] {
        if (steps_out) *steps_out = steps;
        if (exit_out) *exit_out = code;
        return hash;
    };
    Wide n = number - 1;
    const Wide descent = Wide(base - 1);
    const bool merge = ARU_MERGE_EXITS && base >= 64;
#if !ARU_WINDOW_SHIFT
    const Wide oee_limit = merge ? Wide(2 * base + 1) : descent;
    const Wide j2_limit = merge ? Wide(9 * (base >> 2)) : descent;
#endif
    u32 e = TABLES.jump[u32(n) & JUMP_MASK];
    while (true) {
        if (n >> JUMP_GUARD_BITS) {
            for (int pair = 0; pair < 2; pair++) {
                u32 a = ctzu32(~(u32)n | (1u << 8));
                n = THREEPOWERSU32[a] * (n >> a) + THREEPOWERSU32[a] - 1;
                if (n + 1 >= LARGENUMBERCUTOFF) {
                    if (data->report_cutoffs) report_cpu_cutoff(data, base);
                    n = 1;
                    code = 4; // cert::EXIT_CUTOFF
                }
                u32 b = ctzu32((u32)n | (1ul << 31));
                n >>= b;
                steps += a + b;
            }
            hash ^= Hash(n + 1);
            e = TABLES.jump[u32(n) & JUMP_MASK];
            if (n < descent) return finish();
            continue;
        }
        n = (n >> JUMP_K) * THREEPOWERSU32[jump_odd(e)] + jump_value(e);
        steps += JUMP_K;
        hash ^= Hash(n + 1);
        const u32 next = TABLES.jump[u32(n) & JUMP_MASK];
#if ARU_WINDOW_SHIFT
        const u32 q = merge ? window_shift(e, next) : 0;
        e = next;
        if ((n >> q) < descent) { if (code != 4) code = q ? 3 : 0; return finish(); }
#else
        Wide limit = descent;
        u32 kind = 0;
        if (next & JUMP_OEE) { limit = oee_limit; kind = merge ? 2 : 0; }
        if (e & JUMP_J2) { limit = j2_limit; kind = merge ? 1 : 0; }
        e = next;
        if (n < limit) { if (code != 4) code = kind; return finish(); }
#endif
    }
}
#else
Hash search3(u128 base, Wide number, PrecomputedData* data, u32*, u32*) {
    Hash hash = 0;
    while (true) {
        u32 a = ctzu32((u32)number | (1u << 8));
        number = THREEPOWERSU32[a] * (number >> a);

        if (number >= LARGENUMBERCUTOFF) {
            if (data->report_cutoffs) report_cpu_cutoff(data, base);
            number = 2;
        }

        number -= 1;
        u32 b = ctzu32((u32)number | (1ul << 31));
        number = (number >> b) + 1;

        a = ctzu32((u32)number | (1u << 8));
        number = THREEPOWERSU32[a] * (number >> a);

        if (number >= LARGENUMBERCUTOFF) {
            if (data->report_cutoffs) report_cpu_cutoff(data, base);
            number = 2;
        }

        number -= 1;
        b = ctzu32((u32)number | (1ul << 31));
        number = (number >> b) + 1;

        hash ^= Hash(number);

        if (number < base) { return hash; }
    }
}
#endif
