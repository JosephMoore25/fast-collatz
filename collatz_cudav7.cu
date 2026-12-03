/*
 Compile with something like
 "nvcc -std=c++17 -O3 -arch=sm_100 -o collatz_cudav7 collatz_cudav7.cu".
 Adjust -arch according to your GPU.
 Adjust MAXBITS and CUTOFFPOWER as appropriate. As written, we need CUTOFFPOWER >= 96.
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
#define ARU_THREADS 256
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
#ifndef ARU_SHARD_WORDS
#define ARU_SHARD_WORDS 5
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
#ifndef ARU_SHARD_POWER_LUT
#define ARU_SHARD_POWER_LUT 0
#endif
const u32 MAXBITS = ARU_MAXBITS;
static_assert(!ARU_SHARD_WORDS || (!ARU_COMPACT_PREFIX && !ARU_LOOKAHEAD_ORDER));
static_assert(!ARU_SHARD_WORDS || (ARU_SHARD_WORDS == 4 || ARU_SHARD_WORDS == 5 || ARU_SHARD_WORDS == 8));
static_assert(ARU_SHARD_SLOTS > 0 && ARU_SHARD_CUTOFF_CAPACITY > 0);
const u32 CUTOFFPOWER = 100;
const u128 LARGENUMBERCUTOFF = (u128)1 << CUTOFFPOWER;
const u32 U32LARGENUMBERCUTOFF = (u32)1 << (CUTOFFPOWER - 96);
const u32 STEPSIZEINITIAL = 24;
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
const u32 HASH_WORDS = HASHTABLESIZE + SAMPLED_PREFIXES;
const u32 SPOTCHECKFREQUENCY = 10000; // How often we run a check on the CPU

constexpr u32 THREEPOWERSU32[17] = {1, 3, 9, 27, 81, 243, 729, 2187, 6561,
                                    19683, 59049, 177147, 531441, 1594323,
                                    4782969, 14348907, 43046721};

__constant__ uint16_t THREEPOWERSU16[9] = {1, 3, 9, 27, 81, 243, 729, 2187, 6561};

u128 THREEPOWERS[80]; // Initialised in main()

#define MAXBITSINITIAL (MAXBITS - LASTBITS)
#define ONETHIRD 2863311531 // Inverse to 3 in the units of Z/(2^32)
#define THREEPOWEROFFSET (MAXBITSINITIAL * NUMERATOR / DENOMINATOR + 1)
#define INITIALBITARRAYSIZE ((1 << (STEPSIZEINITIAL - 5)) + ((1 << LASTBITS) + 31)/32)
#define ctzu32 __builtin_ctz

struct ShardPipeline;

// Lookup tables, written once by main() and precompute(), then read-only and
// shared by every worker thread.
struct Tables {
    std::array<std::vector<u32>, 16> initialbitarray;
    std::array<u32, 16> magicnumbers; // Inverses of certain powers of 3
    std::array<std::vector<u32>, 9> mod9sieve;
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
    u32 complete_hash = 0;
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
    // Whole-batch and sampled-prefix spot-check selection.
    std::mt19937 gen{41439u};
    std::uniform_int_distribution<> dis{1, (int)SPOTCHECKFREQUENCY};
    std::mt19937 prefix_rng{196608u};
    // Task-collection mode (no GPU): stop at sigfig >= splitdepth and record the call.
    std::vector<Task>* tasks = nullptr;
    u32 splitdepth = 0;
};

static void check_cuda(cudaError_t result, const char* operation) {
    if (result != cudaSuccess) {
        fprintf(stderr, "%s failed: %s\n", operation, cudaGetErrorString(result));
        std::exit(EXIT_FAILURE);
    }
}

#define CUDA_CHECK(call) check_cuda((call), #call)

// Function declarations
void precompute(PrecomputedData* data);
u64 search1(u128 base, u32 sigfig, u32 threepower, PrefixValue number,
            u32 doubleeven, u32 numevens, PrecomputedData* data,
            u32* d_flat, u32* d_flatmod9sieve);
u32 search2(u128 base, u32 threepower, u128 number, PrecomputedData* data, u32 bigindex);
u32 search3(u128 base, u128 number, PrecomputedData* data);
u64 launchkernel(PrecomputedData* data, u32 bigindex, u32* d_flat,
                 u32* d_flatmod9sieve, u32 threepower);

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

int main() {
    // More hardware queues, so kernels from many streams do not falsely serialise.
    setenv("CUDA_DEVICE_MAX_CONNECTIONS", "32", 0);
    using Clock = std::chrono::steady_clock;
    const auto setup_start = Clock::now();
    // We initialise THREEPOWERS. There is probably a way to do it at compile time.
    u128 a = 1; THREEPOWERS[0] = a;
    for (isize i = 1; i < 80; i++) { a *= 3; THREEPOWERS[i] = a; }

    PrecomputedData data {};

    for (auto& v : TABLES.initialbitarray)
        v.resize(INITIALBITARRAYSIZE);

    for (auto& v : TABLES.mod9sieve)
        v.resize(LASTBITSTEPS);

    u32 magicnumber = 1;
    for (isize i = 1; i < 128; i++) {
        magicnumber *= ONETHIRD;
        if (i >= THREEPOWEROFFSET && i - THREEPOWEROFFSET < 16) {
            TABLES.magicnumbers[i - THREEPOWEROFFSET] = magicnumber;
        }
    }

    // Create the CUDA context while the CPU precomputes the lookahead bitvectors.
    std::thread cuda_init([] {
        CUDA_CHECK(cudaSetDeviceFlags(cudaDeviceScheduleBlockingSync));
        CUDA_CHECK(cudaFree(0));
    });
    precompute(&data);
    cuda_init.join();

    // Put initialbitarray on the GPU:
    isize rows = TABLES.initialbitarray.size();
    isize cols = TABLES.initialbitarray[0].size();

    // Flatten
    std::vector<u32> flat(rows * cols);
    for (isize r = 0; r < rows; ++r) {
        std::memcpy(&flat[r * cols],
                    TABLES.initialbitarray[r].data(),
                    cols * sizeof(u32));
    }

    // Allocate device memory
    u32* d_flat;
    CUDA_CHECK(cudaMalloc(&d_flat, flat.size() * sizeof(u32)));

    // Copy ONCE
    CUDA_CHECK(cudaMemcpy(d_flat, flat.data(), flat.size() * sizeof(u32), cudaMemcpyHostToDevice));

    // Put mod9sieve on the GPU:
    rows = 9;
    cols = TABLES.mod9sieve[0].size();

    // Flatten
    std::vector<u32> flatmod9sieve(rows * cols);
    for (isize r = 0; r < rows; ++r) {
        std::memcpy(&flatmod9sieve[r * cols],
                    TABLES.mod9sieve[r].data(),
                    cols * sizeof(u32));
    }

    // Allocate device memory
    u32* d_flatmod9sieve;
    CUDA_CHECK(cudaMalloc(&d_flatmod9sieve, flatmod9sieve.size() * sizeof(u32)));

    // Copy ONCE
    CUDA_CHECK(cudaMemcpy(d_flatmod9sieve, flatmod9sieve.data(), flatmod9sieve.size() * sizeof(u32), cudaMemcpyHostToDevice));

    fprintf(stderr, "Setup seconds = %.6f.\n",
            std::chrono::duration<double>(Clock::now() - setup_start).count());

    const bool report_cases = std::getenv("ARU_CASE_REPORT") != nullptr;
    // Root-local records require the root to remain fixed until retirement.
    const bool flush_cases = report_cases || ARU_SHARD_WORDS == 4;

    // Read and check every case first.
    std::vector<Task> cases;
    std::string line;
    while (std::getline(std::cin, line)) {
        if (line.find_first_not_of(" \t\r") == std::string::npos) continue;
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
            fprintf(stderr, "Invalid input on case line %zu\n", cases.size() + 1);
            return EXIT_FAILURE;
        }
        cases.push_back({base, u32(k), u32(odd_steps), value, u32(doubleeven), u32(even_steps)});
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

    // Launch every partial batch of one worker and wait for all of its GPU work.
    auto finish_worker = [&](PrecomputedData& w) {
        u64 launches = 0;
        for (u32 group = 0; group < 16; ++group) {
            launches += launchkernel(&w, group, d_flat, d_flatmod9sieve, THREEPOWEROFFSET + group);
        }
#if ARU_SHARD_WORDS
        finish_shard_case(&w);
#endif
        return launches;
    };
    auto release_worker = [&](PrecomputedData& w) {
#if ARU_REUSE_BUFFERS
        if (w.batch_input) CUDA_CHECK(cudaFree(w.batch_input));
        if (w.batch_hash) CUDA_CHECK(cudaFree(w.batch_hash));
        w.batch_input = nullptr; w.batch_hash = nullptr;
#endif
#if ARU_SHARD_WORDS
        destroy_shard_pipeline(&w);
#endif
    };

    u64 total_launches = 0;
    u64 total_spot_checks = 0;
    u32 total_hash = 0;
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
                launches += finish_worker(data);
                total_spot_checks += data.spot_check_count;
                total_hash ^= data.complete_hash;
                if (report_cases) {
                    if constexpr (MAXBITS == 72) {
                        fprintf(stderr, "Shard case %zu GPU prefixes=%" PRIu64 " CPU prefixes=%" PRIu64
                                        " cutoff retries=%u\n",
                                case_index, data.shard_gpu_prefixes, data.shard_cpu_prefixes, data.shard_retries);
                    }
                    fprintf(stderr, "Case %zu launches=%" PRIu64 " spot_checks=%u prefix_checks=%" PRIu64
                                    " hash=%08X seconds=%.6f\n",
                            case_index, launches, data.spot_check_count, data.prefix_check_count,
                            data.complete_hash, std::chrono::duration<double>(Clock::now() - case_start).count());
                }
            }
            total_launches += launches;
        }
        if (!flush_cases) {
            total_launches += finish_worker(data);
            total_spot_checks = data.spot_check_count;
            total_hash = data.complete_hash;
        }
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
                launches[i] += finish_worker(w);
                release_worker(w);
            });
        }
        for (auto& t : threads) t.join();
        for (u32 i = 0; i < nthreads; ++i) {
            total_launches += launches[i];
            total_spot_checks += workers[i].spot_check_count;
            total_hash ^= workers[i].complete_hash;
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
                        ". Complete hash = %X.\n", total_launches, total_spot_checks, total_hash);
    }

    CUDA_CHECK(cudaFree(d_flat));
    CUDA_CHECK(cudaFree(d_flatmod9sieve));
    return cases.empty() ? EXIT_FAILURE : EXIT_SUCCESS;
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
    u32 rolling_hash = 0;

    u32 redmod9 = (base0_0 & 0x3FFFF) + (base0_0 >> 18)
              + 4 * (base0_1 & 0x3FFFF) + 4 * (base0_1 >> 18)
              + 7 * (base0_2 & 0x3FFFF) + 7 * (base0_2 >> 18);
              // We assume base0 fits in 96 bits. Otherwise add
              // (base0_3 & 0x3FFFF) + (base0_3 >> 18) as well
    redmod9 = redmod9 % 9;

    u32 index = (magic * number0_0) & ((1 << STEPSIZEINITIAL) - 1);
    u32 offset = index % 32;
#if ARU_STREAM_MASKS
    SurvivorCursor candidates{
        flatmod9sieve + LASTBITSTEPS * redmod9,
        flat + INITIALBITARRAYSIZE * bigindex + index / 32,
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
                 & __funnelshift_r(flat[INITIALBITARRAYSIZE * bigindex + index/32 + a],
                                   flat[INITIALBITARRAYSIZE * bigindex + index/32 + a + 1], offset);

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
#if ARU_PREFIX_CHECK_EVERY
    // Unsampled lanes skip this write. Empty sampled prefixes retain zero.
    const u32 sample_slot = idx - sample_first;
    if (sample_slot < sample_count) {
        hash[HASHTABLESIZE + sample_slot] = rolling_hash;
    }
#endif

}

// Check if there is a string of 1's followed by two 0's, starting from position i of upordown.
// This is for the Odd-Even-Even sieve.
bool doubleeven(u32 upordown, u64 i) {
    u32 a = ctzu32((upordown >> i) + 1);
    if (i + a + 2 > STEPSIZEINITIAL) { return false; }
    if (((upordown >> (i + a)) & 0b11) == 0) { return true; }

    return false;
}

void precompute(PrecomputedData* data) {
    i32 firstcutoff = (i16)(DENOMINATOR * THREEPOWEROFFSET - NUMERATOR * MAXBITSINITIAL);
    i32 cutoffs[16];
    for (isize i = 0; i < 16; i++) { cutoffs[i] = firstcutoff + i * DENOMINATOR; }

    u64 wraparoundcutoff = ((1 << LASTBITS) + 31)/32;
    u64 wraparoundadd    = 1 << (STEPSIZEINITIAL - 5);

    // Pass 1, parallel over n0: the smallest a with maxval <= cutoffs[a] (16 if none).
    // cutoffs[] is increasing, so n0 belongs to BV_a exactly when a >= amin[n0].
    const u32 nthreads = std::max(1u, std::thread::hardware_concurrency());
    std::vector<u8> amin(1u << STEPSIZEINITIAL);
    auto pass1 = [&](u32 lo, u32 hi) {
        for (u32 n0 = lo; n0 < hi; n0++) {
            u32 upordown = 0;
            u32 n = n0;
            for (isize i = 0; i < STEPSIZEINITIAL; i++) {
                if (n % 2 == 0) {
                    n = n + n/2;
                    upordown |= 1 << i;
                } else {
                    n = n/2 + 1;
                }
            }
            i32 curval = 0;
            i32 maxval = 0;
            u32 numevens = 0;
            bool seen_odd = false;
            for (u32 i = 0; i < STEPSIZEINITIAL; i++) {

                if ((upordown & (1 << i)) != 0) {
                    // Check if the Odd-Even-Even Sieve might be in effect.
                    if (curval + (i32)NUMERATOR > maxval) {
                        if (doubleeven(upordown, i) == true) {
                            maxval = curval + NUMERATOR;
                        }
                    }
                    curval -= (DENOMINATOR - NUMERATOR);
                    numevens = 0;
                    seen_odd = true;
                } else {
                    curval += NUMERATOR;
                    numevens += 1;
                    // Check if the Path-Mergin Sieve might be in effect.
                    if (seen_odd && numevens % 2 == 0) {
                        if (curval + ((i32)DENOMINATOR - (i32)NUMERATOR) > maxval) {
                            maxval = curval + (DENOMINATOR - NUMERATOR);
                        }
                    }
                }
                if (curval > maxval) { maxval = curval; }
            }
            u8 m = 16;
            for (u32 a = 0; a < 16; a++) { if (maxval <= cutoffs[a]) { m = a; break; } }
            amin[n0] = m;
        }
    };
    // Pass 2, parallel over a: each thread owns whole bitvectors, so no write conflicts.
    auto pass2 = [&](u32 a) {
        const u32 magic = TABLES.magicnumbers[a];
        std::vector<u32>& bv = TABLES.initialbitarray[a];
        for (u32 n0 = 0; n0 < (1u << STEPSIZEINITIAL); n0++) {
            if (amin[n0] > a) { continue; }
            u64 index = (u64)(n0 * magic) & ((1 << STEPSIZEINITIAL) - 1);
            bv[index/32] |= (u32)1 << (index % 32);
            if (index/32 < wraparoundcutoff) {
                bv[index/32 + wraparoundadd] |= (u32)1 << (index % 32);
            }
        }
    };
    {
        std::vector<std::thread> ts;
        const u32 chunk = ((1u << STEPSIZEINITIAL) + nthreads - 1) / nthreads;
        for (u32 t = 0; t < nthreads; t++)
            ts.emplace_back(pass1, t * chunk, std::min<u32>((t + 1) * chunk, 1u << STEPSIZEINITIAL));
        for (auto& t : ts) t.join();
    }
    {
        std::vector<std::thread> ts;
        std::atomic<u32> next{0};
        for (u32 t = 0; t < std::min(nthreads, 16u); t++)
            ts.emplace_back([&] { for (u32 a; (a = next.fetch_add(1)) < 16; ) pass2(a); });
        for (auto& t : ts) t.join();
    }

    u64 redmod9step = u64(((u128)1 << MAXBITSINITIAL) % 9);

    // Prepare the Mod 9 Preimage Sieve
    for (isize a = 0; a < 9; a++) {
        isize redmod9 = a;
        for (isize i = 0; i < ((isize)1 << LASTBITS); i++) {
            if (redmod9 == 0 || redmod9 == 1 || redmod9 == 3 || redmod9 == 6 || redmod9 == 7) {
                TABLES.mod9sieve[a][i/32] |= (u32)1 << (i % 32);
            }
            redmod9 += redmod9step;
            if (redmod9 >= 9) { redmod9 -= 9; }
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
    if (DENOMINATOR * threepower <= NUMERATOR * sigfig) { return 0; }
    // Mod 3 Preimage Sieve:
    if (numevens >= 2 && numevens % 2 == 0) {
        if (NUMERATOR * (sigfig - 1) >= DENOMINATOR * (threepower - 1)) { return 0; }
    }

    // In task-collection mode, record this subtree for a worker thread instead.
    if (data->tasks && sigfig >= data->splitdepth) {
        data->tasks->push_back({base, sigfig, threepower, u128(number), doubleeven, numevens});
        return 0;
    }

    // If we've reached k == N - A we're done. We either store the result for batch
    // processing on the GPU or, in rare cases, process the case on the CPU.
    if (sigfig == MAXBITSINITIAL) {
        u32 bigindex = threepower - THREEPOWEROFFSET;
        if (bigindex >= 16) {
            if constexpr (MAXBITS == 72) ++data->shard_cpu_prefixes;
            data->complete_hash ^= search2(base, threepower, number, data, bigindex);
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
#elif ARU_SHARD_WORDS == 5
        record[0] = u32(base); record[1] = u32(base >> 32);
        record[2] = u32(number); record[3] = u32(number >> 32); record[4] = u32(number >> 64);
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
        return resL + resR;
    } else {
        u64 resL = 0;
        if (doubleeven < 2) { resL = search1(base,                       sigfig + 1, threepower,
                           numberA/2 + 1, doubleeven << 1, numevens + 1,       data, d_flat, d_flatmod9sieve); }
        u64 resR = search1(base | ((u128)1 << sigfig), sigfig + 1, threepower + 1,
                           numberB + numberB/2 ,(doubleeven | doubleinplay) & (~2), 0, data, d_flat, d_flatmod9sieve);
        return resL + resR;
    }
}

#if !ARU_SHARD_WORDS
static u32 reference_prefix(PrecomputedData* data, u32 bigindex, u32 threepower, u32 index) {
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
    const u32 hash = search2(base, threepower, number, data, bigindex);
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
    u32 magic = TABLES.magicnumbers[bigindex];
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

    u32 hash = 0;
    CUDA_CHECK(cudaMemcpy(h_hash, d_hash, sizeof(h_hash), cudaMemcpyDeviceToHost));
    for (int i = 0; i < 256; i++) {
        hash ^= h_hash[i];
    }
    data->complete_hash ^= hash;

    for (u32 sample = 0; sample < sample_count; ++sample) {
        const u32 index = sample_first + sample;
        const u32 cpu_hash = reference_prefix(data, bigindex, threepower, index);
        const u32 gpu_hash = h_hash[HASHTABLESIZE + sample];
        if (cpu_hash != gpu_hash) {
            fprintf(stderr, "Prefix spot check failed for group %u, prefix %u: CPU=%08X GPU=%08X\n",
                    bigindex, index, cpu_hash, gpu_hash);
            std::exit(EXIT_FAILURE);
        }
    }
    data->prefix_check_count += sample_count;

    if ((ARU_FORCE_SPOTCHECK && data->spot_check_count == 0) || data->dis(data->gen) == 1) {
        u32 cpu_hash = 0;
        for (u32 i = 0; i < threads_needed; ++i) {
            cpu_hash ^= reference_prefix(data, bigindex, threepower, i);
        }
        if (hash != cpu_hash) {
            fprintf(stderr, "Whole-batch spot check failed: CPU=%08X GPU=%08X\n", cpu_hash, hash);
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

// search2 and search3 do the same as compute_kernel in the case where
// threepower is too big for our 16 precomputed bitvectors. This case
// is rare. We also use these for spot checking the hash.
u32 search2(u128 base, u32 threepower, u128 number, PrecomputedData* data, u32 bigindex) {
    u32 hash = 0;
    isize redmod9 = u64(base % 9);


    for (isize a = 0; a < LASTBITSTEPS; a++) {
        u32 temp = TABLES.mod9sieve[redmod9][a];
        if (bigindex < 16) {
            u32 magic = TABLES.magicnumbers[bigindex];
            u32 index = (magic * (u32)number) & ((1 << STEPSIZEINITIAL) - 1);
            u32 offset = index % 32;
                // Mod 9 Preimage Sieve:
            if (offset == 0) {
                temp &= TABLES.initialbitarray[bigindex][index/32 + a];
            } else {
                temp &= (TABLES.initialbitarray[bigindex][index/32 + a] >> offset)
                      | (TABLES.initialbitarray[bigindex][index/32 + a + 1] << (32 - offset));
            }
        }
        while (temp != 0) {
            u128 highbits = 32 * a + ctzu32(temp);
            temp &= temp-1;
            // Pair p = { base + (highbits << MAXBITSINITIAL), number + (highbits * THREEPOWERS[threepower]), };
            hash ^= search3(base + (highbits << MAXBITSINITIAL), number + (highbits * THREEPOWERS[threepower]), data);
        }
    }

    return hash;
}

u32 search3(u128 base, u128 number, PrecomputedData* data) {
    u32 hash = 0;
    while (true) {
        u32 a = ctzu32((u32)number | (1u << 8));
        number = THREEPOWERSU32[a] * (number >> a);

        if (number >= LARGENUMBERCUTOFF) {
            if (data->report_cutoffs) {
                printf("%lX%016lX\n", (u64)(base >> 64), (u64)base);
            }
            number = 2;
        }

        number -= 1;
        u32 b = ctzu32((u32)number | (1ul << 31));
        number = (number >> b) + 1;

        a = ctzu32((u32)number | (1u << 8));
        number = THREEPOWERSU32[a] * (number >> a);

        if (number >= LARGENUMBERCUTOFF) {
            if (data->report_cutoffs) {
                printf("%lX%016lX\n", (u64)(base >> 64), (u64)base);
            }
            number = 2;
        }

        number -= 1;
        b = ctzu32((u32)number | (1ul << 31));
        number = (number >> b) + 1;

        hash ^= (u32)number;

        if (number < base) { return hash; }
    }
}

