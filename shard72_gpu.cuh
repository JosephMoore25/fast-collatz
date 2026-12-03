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

struct ShardTrajectory {
    u32 lo, mid, hi, top;
};

__device__ __forceinline__ ShardStart make_shard_start(ShardPrefix prefix, u32 suffix) {
    const u64 low = prefix.base | (u64(suffix) << MAXBITSINITIAL);
    u32 high = 0;
    if constexpr (MAXBITS > 64) high = suffix >> (64 - MAXBITSINITIAL);
    return {u32(low), u32(low >> 32), high};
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

__device__ __forceinline__ void shard_pair(ShardTrajectory& n, ShardStart start,
                                           u32* count, ShardStart* cutoffs, u32 capacity) {
    const u32 a = __ffs(n.lo | (1u << 8)) - 1;
#if ARU_SHARD_POWER_LUT
    const u32 m = ((0x1B090301u >> (8 * (a & 3))) & 0xFF)
                    * (a & 4 ? 81 : 1) * (a & 8 ? 6561 : 1);
#else
    const u32 m = THREEPOWERSU16[a];
#endif
    const u64 lo = u64(__funnelshift_r(n.lo, n.mid, a)) * m;
    const u64 mid = u64(__funnelshift_r(n.mid, n.hi, a)) * m + (lo >> 32);
    const u64 hi = u64(__funnelshift_r(n.hi, n.top, a)) * m + (mid >> 32);
    n = {u32(lo), u32(mid), u32(hi), (n.top >> a) * m + u32(hi >> 32)};
    if (n.top >= U32LARGENUMBERCUTOFF) {
        record_shard_cutoff(start, count, cutoffs, capacity);
        n = {2, 0, 0, 0};
    }

    // The stored state is n+1. If the low word was zero then b is zero,
    // and the decrement/increment cancel within that word.
    --n.lo;
    const u32 b = __ffs(n.lo | (1u << 31)) - 1;
    n.lo = __funnelshift_r(n.lo, n.mid, b) + 1;
    n.mid = __funnelshift_r(n.mid, n.hi, b);
    n.hi = __funnelshift_r(n.hi, n.top, b);
    n.top >>= b;
    if (n.lo == 0 && b != 0) {
        ++n.mid;
        if (n.mid == 0) {
            ++n.hi;
            if (n.hi == 0) ++n.top;
        }
    }
}

__device__ __forceinline__ bool shard_checkpoint(ShardTrajectory& n, ShardStart start,
                                               u32& hash, u32* count, ShardStart* cutoffs,
                                               u32 capacity) {
    shard_pair(n, start, count, cutoffs, capacity);
    shard_pair(n, start, count, cutoffs, capacity);
    hash ^= n.lo;
    return n.top == 0 && (n.hi < start.hi ||
           (n.hi == start.hi && (n.mid < start.mid ||
           (n.mid == start.mid && n.lo < start.lo))));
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
    const u32 tid = blockIdx.x * blockDim.x + threadIdx.x;
    const u32 idx = ARU_SHARD_KERNEL ? tid / 32 : tid;
    if (idx >= prefixes) return; // Warp-uniform for cooperative kernels.
    const ShardPrefix prefix = load_shard_prefix(input, idx, root);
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
                const ShardStart start = make_shard_start(prefix, a);
                auto n = seed_shard_trajectory(prefix, a, power);
                while (!shard_checkpoint(n, start, hash, cutoff_count, cutoffs, capacity)) {}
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
                const u32 a = list[item];
                const ShardStart start = make_shard_start(prefix, a);
                auto n = seed_shard_trajectory(prefix, a, power);
                while (!shard_checkpoint(n, start, hash, cutoff_count, cutoffs, capacity)) {}
            }
        } else {
            u32 next = 0;
            bool active = false;
            ShardStart start{};
            ShardTrajectory n{};
            for (;;) {
                // Every lane stays here until the entire warp drains its queue.
                const u32 parked = __ballot_sync(full, !active);
                if (parked == full && next >= total) break;
                if (parked != 0 && next < total) {
                    const u32 item = next + __popc(parked & ((1u << lane) - 1));
                    if (!active && item < total) {
                        const u32 a = list[item];
                        start = make_shard_start(prefix, a);
                        n = seed_shard_trajectory(prefix, a, power);
                        active = true;
                    }
                    next += __popc(parked);
                }
                if (active) active = !shard_checkpoint(n, start, hash, cutoff_count, cutoffs, capacity);
            }
        }
        const u32 prefix_hash = __reduce_xor_sync(full, hash);
        if (lane == 0) shard_finish_prefix(idx, prefix_hash, results, sample_first, sample_count);
    }
}
