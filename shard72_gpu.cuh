#pragma once

// The 72-bit run enumerates prefixes to depth 62. Its GPU accepts odd
// counts 40..55, so the transformed prefix is <= 3^55 and fits in 88 bits.
static_assert(MAXBITS >= 12 && MAXBITS <= 72 && LASTBITSTEPS == 32);
static_assert(THREEPOWEROFFSET <= 40 && ARU_THREADS % 32 == 0);

struct ShardRoot {
    u64 base;
    u32 depth;
};

struct ShardPrefix {
    u64 base;
    u32 lo, mid, hi;
};

struct ShardStart {
    u32 lo, mid, hi;
};

__host__ __device__ inline ShardPrefix decode_shard_prefix(const u32* words, ShardRoot root) {
    if constexpr (ARU_SHARD_WORDS == 4) {
        return {root.base | (u64(words[0]) << root.depth), words[1], words[2], words[3]};
    } else if constexpr (ARU_SHARD_WORDS == 5) {
        return {u64(words[0]) | (u64(words[1]) << 32), words[2], words[3], words[4]};
    } else {
        return {u64(words[0]) | (u64(words[1]) << 32), words[4], words[5], words[6]};
    }
}

__device__ __forceinline__ ShardPrefix load_shard_prefix(const u32* words, u32 idx, ShardRoot root) {
    if constexpr (ARU_SHARD_WORDS == 4) {
        const uint4 record = reinterpret_cast<const uint4*>(words)[idx];
        return {root.base | (u64(record.x) << root.depth), record.y, record.z, record.w};
    }
    return decode_shard_prefix(words + size_t(idx) * ARU_SHARD_WORDS, root);
}

// The trajectory holds n itself, though the prefix records hold n + 1 (see
// shard_minus_one).
struct ShardTrajectory {
    u32 lo, mid, hi, top;
};

#ifndef ARU_SHARD_POW3
#define ARU_SHARD_POW3 1 // 0: constant memory, 1: shared memory
#endif
#ifndef ARU_SHARD_CTZ
#define ARU_SHARD_CTZ 0 // 0: brev+flo, 1: isolate lowest bit then flo
#endif
#ifndef ARU_SHARD_UNROLL
#define ARU_SHARD_UNROLL 2 // checkpoints per refill round of the cooperative kernel
#endif

#if ARU_SHARD_POW3
__shared__ u32 shard_pow3[16];
#endif

__device__ __forceinline__ u32 shard_three_power(u32 a) {
#if ARU_SHARD_POW3
    return shard_pow3[a];
#else
    return THREEPOWERSU16[a];
#endif
}

__device__ __forceinline__ u32 shard_ctz(u32 x) { // x != 0
#if ARU_SHARD_CTZ == 1
    return 31 - __clz(x & (0u - x));
#else
    return __ffs(x) - 1;
#endif
}

__device__ __forceinline__ ShardStart make_shard_start(ShardPrefix prefix, u32 suffix) {
    const u64 low = prefix.base | (u64(suffix) << MAXBITSINITIAL);
    u32 high = 0;
    if constexpr (MAXBITS > 64) high = suffix >> (64 - MAXBITSINITIAL);
    return {u32(low), u32(low >> 32), high};
}

// The kernel works on n, while records hold n + 1 and the descent test stops
// at n + 1 < start. shard_minus_one turns a prefix into one that gives n and
// limit = start - 1 directly. Every start and n + 1 is at least 1, and start
// = base | suffix << MAXBITSINITIAL with 1 <= base < 2^MAXBITSINITIAL, so
// neither subtraction borrows past the fields it changes.
__device__ __forceinline__ ShardPrefix shard_minus_one(ShardPrefix p) {
    const u32 borrow_mid = p.lo == 0;
    const u32 borrow_hi = borrow_mid && p.mid == 0;
    return {p.base - 1, p.lo - 1, p.mid - borrow_mid, p.hi - borrow_hi};
}

__device__ __forceinline__ ShardTrajectory seed_shard_trajectory(ShardPrefix p, u32 a, uint3 power) {
    const u64 lo = u64(a) * power.x + p.lo;
    const u64 mid = u64(a) * power.y + p.mid + (lo >> 32);
    const u64 hi = u64(a) * power.z + p.hi + (mid >> 32);
    return {u32(lo), u32(mid), u32(hi), u32(hi >> 32)};
}

__device__ __noinline__ void record_shard_cutoff(ShardStart start, u32* count,
                                               ShardStart* output, u32 capacity) {
    const u32 index = atomicAdd(count, 1);
    if (index < capacity) output[index] = start;
}

// One run of odd steps, then one run of even steps. CHECK tests for the cutoff.
template <bool CHECK>
__device__ __forceinline__ void shard_pair(ShardTrajectory& n, u32& cutoff) {
    // a odd steps, a = trailing ones of n, at most 8. With n + 1 = 2^a k they
    // give 3^a k - 1 = 3^a (n >> a) + 3^a - 1, because the low a bits of n are ones.
    const u32 a = shard_ctz(~n.lo | (1u << 8));
    const u32 m = shard_three_power(a);
    const u32 x0 = __funnelshift_r(n.lo, n.mid, a);
    const u32 x1 = __funnelshift_r(n.mid, n.hi, a);
    const u32 x2 = __funnelshift_r(n.hi, n.top, a);
    const u32 x3 = n.top >> a;
    const u64 lo = u64(x0) * m + (m - 1);
    const u64 mid = u64(x1) * m + (lo >> 32);
    const u64 hi = u64(x2) * m + (mid >> 32);
    n = {u32(lo), u32(mid), u32(hi), x3 * m + u32(hi >> 32)};
    // Cut off once n + 1 >= 2^CUTOFFPOWER. The candidate restarts from 1 and
    // descends at this checkpoint; the caller records it then.
    if (CHECK && n.top >= U32LARGENUMBERCUTOFF - 1) {
        if (n.top >= U32LARGENUMBERCUTOFF || (n.lo & n.mid & n.hi) == ~0u) {
            cutoff = 1;
            n = {1, 0, 0, 0};
        }
    }

    // b even steps, b = trailing zeros of n, at most 31.
    const u32 b = shard_ctz(n.lo | (1u << 31));
    n.lo = __funnelshift_r(n.lo, n.mid, b);
    n.mid = __funnelshift_r(n.mid, n.hi, b);
    n.hi = __funnelshift_r(n.hi, n.top, b);
    n.top >>= b;
}

// Two pairs, then mix n + 1 into the hash and test for descent.
__device__ __forceinline__ bool shard_checkpoint(ShardTrajectory& n, ShardStart limit,
                                               u32& hash, u32& cutoff) {
    // Each pair multiplies n + 1 by at most (3/2)^8 before its even steps, so
    // from n < 2^90 two pairs stay below the cutoff: 657 * 2^90 < 2^100.
    static_assert(CUTOFFPOWER == 100 && U32LARGENUMBERCUTOFF == 16);
    if (__funnelshift_r(n.hi, n.top, 26) == 0) {
        shard_pair<false>(n, cutoff);
        shard_pair<false>(n, cutoff);
    } else {
        shard_pair<true>(n, cutoff);
        shard_pair<true>(n, cutoff);
    }
    hash ^= n.lo + 1;
    // n < limit, as the borrow out of the four-word n - limit.
    u32 borrow;
    asm("{\n\t.reg .u32 t;\n\t"
        "sub.cc.u32 t, %1, %5;\n\t"
        "subc.cc.u32 t, %2, %6;\n\t"
        "subc.cc.u32 t, %3, %7;\n\t"
        "subc.cc.u32 t, %4, 0;\n\t"
        "subc.u32 %0, 0, 0;\n\t}"
        : "=r"(borrow)
        : "r"(n.lo), "r"(n.mid), "r"(n.hi), "r"(n.top),
          "r"(limit.lo), "r"(limit.mid), "r"(limit.hi));
    return borrow != 0;
}

// Runs one candidate to its descent. less is shard_minus_one(prefix).
__device__ __forceinline__ void shard_run(ShardPrefix prefix, ShardPrefix less, u32 a, uint3 power,
                                          u32& hash, u32* count, ShardStart* cutoffs, u32 capacity) {
    const ShardStart limit = make_shard_start(less, a);
    auto n = seed_shard_trajectory(less, a, power);
    u32 cutoff = 0;
    while (!shard_checkpoint(n, limit, hash, cutoff)) {}
    if (cutoff) record_shard_cutoff(make_shard_start(prefix, a), count, cutoffs, capacity);
}

__device__ __forceinline__ void shard_finish_prefix(u32 idx, u32 hash, u32* results,
                                                    u32 sample_first, u32 sample_count) {
    if (hash != 0) atomicXor(results + idx % HASHTABLESIZE, hash);
    if (idx - sample_first < sample_count) results[HASHTABLESIZE + idx - sample_first] = hash;
}

__global__
#if ARU_MIN_BLOCKS
__launch_bounds__(ARU_THREADS, ARU_MIN_BLOCKS)
#endif
void shard72_kernel(const u32* ARU_RESTRICT flat, const u32* ARU_RESTRICT mod9,
                    const u32* ARU_RESTRICT input, ShardRoot root, u32 group, u32 prefixes,
                    u32 magic, uint3 power, u32* ARU_RESTRICT results,
                    u32 sample_first, u32 sample_count, ShardStart* ARU_RESTRICT cutoffs,
                    u32 capacity) {
#if ARU_SHARD_POW3
    if (threadIdx.x < 9) shard_pow3[threadIdx.x] = THREEPOWERSU16[threadIdx.x];
    __syncthreads();
#endif
    const u32 tid = blockIdx.x * blockDim.x + threadIdx.x;
    const u32 idx = ARU_SHARD_KERNEL ? tid / 32 : tid;
    if (idx >= prefixes) return; // Warp-uniform for cooperative kernels.
    const ShardPrefix prefix = load_shard_prefix(input, idx, root);
    const ShardPrefix less = shard_minus_one(prefix);
    const u32 lower = u32(prefix.base);
    const u32 upper = u32(prefix.base >> 32);
    const u32 mod = ((lower & 0x3FFFF) + (lower >> 18)
                   + 4 * (upper & 0x3FFFF) + 4 * (upper >> 18)) % 9;
    const u32 index = (magic * prefix.lo) & ((1u << STEPSIZEINITIAL) - 1);
    const u32* ARU_RESTRICT lookahead = flat + INITIALBITARRAYSIZE * group + index / 32;
    const u32* ARU_RESTRICT residue = mod9 + LASTBITSTEPS * mod;
    u32* const cutoff_count = results + HASH_WORDS;
    u32 hash = 0;

    if constexpr (ARU_SHARD_KERNEL == 0) {
#if ARU_SHARD_CURSOR_REUSE
        u32 low = lookahead[0];
#endif
        for (u32 word = 0; word < LASTBITSTEPS; ++word) {
            const u32 high = lookahead[word + 1];
#if !ARU_SHARD_CURSOR_REUSE
            const u32 low = lookahead[word];
#endif
            u32 mask = residue[word] & __funnelshift_r(low, high, index % 32);
#if ARU_SHARD_CURSOR_REUSE
            low = high;
#endif
            while (mask != 0) {
                const u32 a = 32 * word + __ffs(mask) - 1;
                mask &= mask - 1;
                shard_run(prefix, less, a, power, hash, cutoff_count, cutoffs, capacity);
            }
        }
        shard_finish_prefix(idx, hash, results, sample_first, sample_count);
    } else {
        constexpr u32 full = 0xffffffffu;
        const u32 lane = threadIdx.x % 32;
        __shared__ u16 survivors[ARU_THREADS / 32][1 << LASTBITS];
        u16* const list = survivors[threadIdx.x / 32];
        const u32 low = lookahead[lane];
        u32 high = __shfl_down_sync(full, low, 1);
        if (lane == 31) high = lookahead[32];
        u32 bits = residue[lane] & __funnelshift_r(low, high, index % 32);
        const u32 count = __popc(bits);
        u32 through = count;
        for (u32 step = 1; step < 32; step *= 2) {
            const u32 prior = __shfl_up_sync(full, through, step);
            if (lane >= step) through += prior;
        }
        const u32 total = __shfl_sync(full, through, 31);
        u32 write = through - count;
        while (bits != 0) {
            list[write++] = 32 * lane + __ffs(bits) - 1;
            bits &= bits - 1;
        }
        __syncwarp(full);

        if constexpr (ARU_SHARD_KERNEL == 1) {
            for (u32 item = lane; item < total; item += 32) {
                shard_run(prefix, less, list[item], power, hash, cutoff_count, cutoffs, capacity);
            }
        } else {
            u32 next = 0;
            bool active = false;
            u32 cutoff = 0;
            u32 suffix = 0;
            ShardStart limit{};
            ShardTrajectory n{};
            for (;;) {
                // Every lane stays here until the entire warp drains its queue.
                const u32 parked = __ballot_sync(full, !active);
                if (parked == full && next >= total) break;
                if (parked != 0 && next < total) {
                    const u32 item = next + __popc(parked & ((1u << lane) - 1));
                    if (!active && item < total) {
                        suffix = list[item];
                        limit = make_shard_start(less, suffix);
                        n = seed_shard_trajectory(less, suffix, power);
                        active = true;
                    }
                    next += __popc(parked);
                }
                // ARU_SHARD_UNROLL checkpoints per refill round. A lane that
                // finishes early waits for the round to end.
                bool done = !active;
#pragma unroll
                for (u32 k = 0; k < ARU_SHARD_UNROLL; ++k)
                    if (!done) done = shard_checkpoint(n, limit, hash, cutoff);
                done = active && done;
                if (done) {
                    active = false;
                    if (cutoff) record_shard_cutoff(make_shard_start(prefix, suffix), cutoff_count,
                                                    cutoffs, capacity);
                    cutoff = 0;
                }
            }
        }
        const u32 prefix_hash = __reduce_xor_sync(full, hash);
        if (lane == 0) shard_finish_prefix(idx, prefix_hash, results, sample_first, sample_count);
    }
}
