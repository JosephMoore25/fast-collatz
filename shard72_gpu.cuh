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
#ifndef ARU_SHARD_SMEM_REG
// 1: read the jump table (and the 3^f words just before it) with ld.shared from a base
// address held in a register. Otherwise ptxas rebuilds the shared-window base from
// SR_CgaCtaId with about five uniform instructions before every table load.
#define ARU_SHARD_SMEM_REG 0
#endif
#ifndef ARU_SHARD_UNROLL
// Steps (checkpoints, or jump rounds) per refill round of the cooperative kernel.
#define ARU_SHARD_UNROLL (ARU_JUMP_BITS ? 3 : 2)
#endif

#if ARU_SHARD_POW3
__shared__ u32 shard_pow3[16];
#endif

__device__ __forceinline__ u32 shard_three_power(u32 a) {
#if ARU_SHARD_POW3
    return shard_pow3[a];
#else
    return THREEPOWERS_DEV[a];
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

// n < limit, as the borrow out of the four-word n - limit.
__device__ __forceinline__ bool shard_less(const ShardTrajectory& n, ShardStart limit) {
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
    return shard_less(n, limit);
}

#ifndef ARU_JUMP_WIDE
// 1: the shared-memory table holds {entry, 3^f} pairs (8 bytes), so one 64-bit load gives
// both and the 3^f lookup is off the critical path; twice the shared memory (64 KB at K = 13).
#define ARU_JUMP_WIDE 0
#endif
using JumpSlot = std::conditional_t<ARU_JUMP_BITS && ARU_JUMP_WIDE, uint2, JumpEntry>;
__device__ __forceinline__ u32 slot_entry(uint2 s) { return s.x; }
__device__ __forceinline__ u32 slot_entry(u32 s) { return s; }

#if ARU_JUMP_BITS
// Step 3 with K-step jumps; search3 has the specification and does the same on the CPU.
struct ShardLimits {
    ShardStart descent; // s - 1: stop when n < s - 1, i.e. n + 1 < s
#if ARU_MERGE_EXITS
    ShardStart oee;     // 2 s + 1: n <= 2 s, i.e. (n - 1)/2 < s
    ShardStart j2;      // 9 floor(s / 4): n + 1 <= 9 floor(s / 4), i.e. 4(n + 1)/9 - 1 < s
#endif
};

struct ShardState {
    ShardTrajectory n;
    JumpSlot e;         // the table slot for the low K bits of n
    ShardLimits limit;
};

// Words of dynamic shared memory before the jump table: 3^0..3^15 when ARU_SHARD_SMEM_REG.
constexpr u32 SHARD_POW3_WORDS = ARU_SHARD_SMEM_REG ? 16 : 0;
static_assert(!ARU_SHARD_SMEM_REG || ARU_JUMP_BITS);

#if ARU_SHARD_SMEM_REG
__device__ __forceinline__ u32 shard_lds(u32 addr, u32) {
    u32 v;
    asm("ld.shared.u32 %0, [%1];" : "=r"(v) : "r"(addr));
    return v;
}
__device__ __forceinline__ uint2 shard_lds(u32 addr, uint2) {
    uint2 v;
    asm("ld.shared.v2.u32 {%0, %1}, [%2];" : "=r"(v.x), "=r"(v.y) : "r"(addr));
    return v;
}
__device__ __forceinline__ u32 shard_smem_addr(const void* p) { return u32(__cvta_generic_to_shared(p)); }
#endif

// jt is the block's shared-memory copy of the jump table.
__device__ __forceinline__ JumpSlot shard_jump_entry(const JumpSlot* jt, u32 lo) {
#if ARU_SHARD_SMEM_REG
    return shard_lds(shard_smem_addr(jt) + (lo & JUMP_MASK) * u32(sizeof(JumpSlot)), JumpSlot{});
#else
    return jt[lo & JUMP_MASK];
#endif
}

// 3^f for the slot's jump.
__device__ __forceinline__ u32 slot_power(uint2 s, const JumpSlot*) { return s.y; }
__device__ __forceinline__ u32 slot_power(u32 s, const JumpSlot* jt) {
#if ARU_SHARD_SMEM_REG
    return shard_lds(shard_smem_addr(jt) - 4 * SHARD_POW3_WORDS + 4 * jump_odd(s), u32{});
#else
    (void)jt;
    return shard_three_power(jump_odd(s));
#endif
}

// Per prefix: 2 base + 1 and 9 floor(base / 4). For s = base + suffix 2^D (D =
// MAXBITSINITIAL >= 2, base < 2^D <= 2^62), 2 s + 1 = (2 base + 1) + suffix 2^(D+1) and
// 9 floor(s / 4) = 9 floor(base / 4) + 9 suffix 2^(D-2); both fit in three words.
struct ShardMergeBase {
    u64 oee, j2;
    bool small; // base < 64: merge exits are off for s < 64
};

__device__ __forceinline__ ShardMergeBase make_merge_base(ShardPrefix prefix) {
    return {2 * prefix.base + 1, 9 * (prefix.base >> 2), prefix.base < 64};
}

// base + v 2^shift as three words, for v < 2^16 and shift < 64.
template <u32 SHIFT>
__device__ __forceinline__ ShardStart add_shifted(u64 base, u32 v) {
    static_assert(SHIFT < 64);
    const u64 low = u64(v) << SHIFT;
    const u64 high = SHIFT ? u64(v) >> (64 - SHIFT) % 64 : 0;
    const u64 sum = base + low;
    const u64 top = high + (sum < low);
    return {u32(sum), u32(sum >> 32), u32(top)};
}

__device__ __forceinline__ ShardState seed_shard_state(ShardPrefix prefix, ShardPrefix less, u32 suffix,
                                                       uint3 power, const JumpSlot* jt,
                                                       const ShardMergeBase& merge) {
    ShardState st;
    st.n = seed_shard_trajectory(less, suffix, power);
    st.e = shard_jump_entry(jt, st.n.lo);
    st.limit.descent = make_shard_start(less, suffix);
#if ARU_MERGE_EXITS
    static_assert(MAXBITSINITIAL >= 2 && MAXBITSINITIAL <= 62);
    if (suffix != 0 || !merge.small) {
        st.limit.oee = add_shifted<MAXBITSINITIAL + 1>(merge.oee, suffix);
        st.limit.j2 = add_shifted<MAXBITSINITIAL - 2>(merge.j2, 9 * suffix);
    } else {
        st.limit.oee = st.limit.descent;
        st.limit.j2 = st.limit.descent;
    }
#endif
    return st;
}

#ifndef ARU_JUMP_NARROW
// 1: below 2^JUMP_NARROW_BITS, jump in three words (96 bits) instead of four: one shift,
// one multiply and one borrow fewer per jump. Same values, so the same hash.
#define ARU_JUMP_NARROW 0
#endif
// n = 2^K h + r < 2^G gives T^K(n) = 3^f h + T^K(r) <= 3^K (2^(G-K) + 1) - 1, and
// 3^K (2^(G-K) + 1) <= 2^96 when 3^K < 2^(96-G+K), i.e. G = 96 + K - bit_width(3^K).
// So from n < 2^JUMP_NARROW_BITS the top word is 0 before and after the jump.
__host__ __device__ constexpr u32 jump_narrow_bits() {
    u64 p = 1;
    for (u32 i = 0; i < JUMP_K; i++) p *= 3;
    u32 width = 0;
    while (p >> width) width++;
    return 96 + JUMP_K - width;
}
constexpr u32 JUMP_NARROW_BITS = jump_narrow_bits(); // 88 at K = 13, 87 at K = 14 and 15
static_assert(JUMP_NARROW_BITS > 64 && JUMP_NARROW_BITS <= JUMP_GUARD_BITS);

// n < limit for n < 2^96 (top word 0): the borrow out of the three-word n - limit.
__device__ __forceinline__ bool shard_less3(const ShardTrajectory& n, ShardStart limit) {
    u32 borrow;
    asm("{\n\t.reg .u32 t;\n\t"
        "sub.cc.u32 t, %1, %4;\n\t"
        "subc.cc.u32 t, %2, %5;\n\t"
        "subc.cc.u32 t, %3, %6;\n\t"
        "subc.u32 %0, 0, 0;\n\t}"
        : "=r"(borrow)
        : "r"(n.lo), "r"(n.mid), "r"(n.hi),
          "r"(limit.lo), "r"(limit.mid), "r"(limit.hi));
    return borrow != 0;
}

// One round: a K-step jump, or two odd/even pairs (with the cutoff test) from
// n >= 2^JUMP_GUARD_BITS. Then mix n + 1 into the hash and test for an exit.
__device__ __forceinline__ bool shard_step(ShardState& st, const JumpSlot* jt, u32& hash, u32& cutoff) {
    ShardTrajectory& n = st.n;
    ShardStart limit = st.limit.descent;
#if ARU_JUMP_NARROW
    if (__funnelshift_r(n.hi, n.top, JUMP_NARROW_BITS - 64) == 0) {
        // n < 2^JUMP_NARROW_BITS: n.top is 0 and stays 0 (see jump_narrow_bits).
        const u32 m = slot_power(st.e, jt);
        const u32 c = jump_value(slot_entry(st.e));
        const u32 x0 = __funnelshift_r(n.lo, n.mid, JUMP_K);
        const u32 x1 = __funnelshift_r(n.mid, n.hi, JUMP_K);
        const u32 x2 = n.hi >> JUMP_K;
        const u64 lo = u64(x0) * m + c;
        const u64 mid = u64(x1) * m + (lo >> 32);
        n.lo = u32(lo);
        n.mid = u32(mid);
        n.hi = x2 * m + u32(mid >> 32);
        const JumpSlot next = shard_jump_entry(jt, n.lo);
#if ARU_MERGE_EXITS
        if (slot_entry(next) & JUMP_OEE) limit = st.limit.oee;
        if (slot_entry(st.e) & JUMP_J2) limit = st.limit.j2;
#endif
        st.e = next;
        hash ^= n.lo + 1;
        return shard_less3(n, limit);
    }
#endif
    if (__funnelshift_r(n.hi, n.top, JUMP_GUARD_BITS - 64) == 0) {
        const u32 m = slot_power(st.e, jt);
        const u32 c = jump_value(slot_entry(st.e));
        const u32 x0 = __funnelshift_r(n.lo, n.mid, JUMP_K);
        const u32 x1 = __funnelshift_r(n.mid, n.hi, JUMP_K);
        const u32 x2 = __funnelshift_r(n.hi, n.top, JUMP_K);
        const u32 x3 = n.top >> JUMP_K;
        const u64 lo = u64(x0) * m + c;
        const u64 mid = u64(x1) * m + (lo >> 32);
        const u64 hi = u64(x2) * m + (mid >> 32);
        n = {u32(lo), u32(mid), u32(hi), x3 * m + u32(hi >> 32)};
        const JumpSlot next = shard_jump_entry(jt, n.lo);
#if ARU_MERGE_EXITS
        if (slot_entry(next) & JUMP_OEE) limit = st.limit.oee;
        if (slot_entry(st.e) & JUMP_J2) limit = st.limit.j2;
#endif
        st.e = next;
    } else {
        shard_pair<true>(n, cutoff);
        shard_pair<true>(n, cutoff);
        st.e = shard_jump_entry(jt, n.lo);
    }
    hash ^= n.lo + 1;
    return shard_less(n, limit);
}
#else
struct ShardState {
    ShardTrajectory n;
    ShardStart limit;
};

struct ShardMergeBase {};
__device__ __forceinline__ ShardMergeBase make_merge_base(ShardPrefix) { return {}; }

__device__ __forceinline__ ShardState seed_shard_state(ShardPrefix, ShardPrefix less, u32 suffix,
                                                       uint3 power, const JumpSlot*, const ShardMergeBase&) {
    return {seed_shard_trajectory(less, suffix, power), make_shard_start(less, suffix)};
}

__device__ __forceinline__ bool shard_step(ShardState& st, const JumpSlot*, u32& hash, u32& cutoff) {
    return shard_checkpoint(st.n, st.limit, hash, cutoff);
}
#endif

// Runs one candidate to its exit. less is shard_minus_one(prefix).
__device__ __forceinline__ void shard_run(ShardPrefix prefix, ShardPrefix less, u32 a, uint3 power,
                                          const JumpSlot* jt,
                                          u32& hash, u32* count, ShardStart* cutoffs, u32 capacity) {
    ShardState st = seed_shard_state(prefix, less, a, power, jt, make_merge_base(prefix));
    u32 cutoff = 0;
    while (!shard_step(st, jt, hash, cutoff)) {}
    if (cutoff) record_shard_cutoff(make_shard_start(prefix, a), count, cutoffs, capacity);
}

__device__ __forceinline__ void shard_finish_prefix(u32 idx, u32 hash, u32* results,
                                                    u32 sample_first, u32 sample_count) {
    if (hash != 0) atomicXor(results + idx % HASHTABLESIZE, hash);
    if (idx - sample_first < sample_count) results[HASHTABLESIZE + idx - sample_first] = hash;
}

#ifndef ARU_SHARD_CARRY
// 1: a warp does not drain at the end of each prefix. Once a prefix's survivor list is
// used up, idle lanes start on the next prefix while the others finish their trajectories
// (without this, about 39% of rounds ran with about 10 of 32 lanes active). The host only
// XORs the HASHTABLESIZE buckets together, so each warp XORs its total into one bucket;
// candidates of the sampled prefixes are also XORed into their sample slots (zeroed before
// the launch). The batch hash, sample hashes and cutoff starts are the same as without it.
#define ARU_SHARD_CARRY 0
#endif
static_assert(!ARU_SHARD_CARRY || ARU_SHARD_KERNEL == 2);

// Start s of a running candidate, from its descent limit s - 1. That limit is
// make_shard_start(shard_minus_one(prefix), suffix), which only changes the low
// MAXBITSINITIAL bits (base - 1 >= 0), so adding 1 back does not carry past them.
__device__ __forceinline__ ShardStart shard_state_start(const ShardState& st) {
#if ARU_JUMP_BITS
    const ShardStart d = st.limit.descent;
#else
    const ShardStart d = st.limit;
#endif
    const u64 low = ((u64(d.mid) << 32) | d.lo) + 1;
    return {u32(low), u32(low >> 32), d.hi};
}

// Step 2 for one prefix, by the whole warp: writes the suffixes that pass the lookahead and
// preimage sieves to list (in increasing order) and returns how many there are.
__device__ __forceinline__ u32 shard_survivors(const u32* ARU_RESTRICT flat, const u32* ARU_RESTRICT mod9,
                                               ShardPrefix prefix, u32 group, u64 magic, u16* list,
                                               u32 lane) {
    constexpr u32 full = 0xffffffffu;
    const u32 lower = u32(prefix.base);
    const u32 upper = u32(prefix.base >> 32);
    const u32 mod = PREIMAGE_MOD == 9 ? ((lower & 0x3FFFF) + (lower >> 18)
                                         + 4 * (upper & 0x3FFFF) + 4 * (upper >> 18)) % 9
                                      : u32(prefix.base % PREIMAGE_MOD);
    u64 index;
    if constexpr (ARU_LOOKAHEAD_BITS <= 32) index = (u32(magic) * prefix.lo) & u32(lookahead_mask(group));
    else index = (magic * (u64(prefix.lo) | (u64(prefix.mid) << 32))) & lookahead_mask(group);
    const u32* ARU_RESTRICT lookahead = flat + lookahead_offset(group) + index / 32;
    const u32* ARU_RESTRICT residue = mod9 + LASTBITSTEPS * mod;
    __syncwarp(full); // every lane has read its item of the previous list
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
    u32 write = through - count;
    while (bits != 0) {
        list[write++] = 32 * lane + __ffs(bits) - 1;
        bits &= bits - 1;
    }
    __syncwarp(full);
    return __shfl_sync(full, through, 31);
}

// The ARU_SHARD_CARRY form of the warp loop: one warp, prefixes first, first + stride, ...
__device__ __forceinline__ void shard_warp_carry(const u32* ARU_RESTRICT flat, const u32* ARU_RESTRICT mod9,
                                                 const u32* ARU_RESTRICT input, ShardRoot root, u32 group,
                                                 u32 prefixes, u64 magic, uint3 power, u32* results,
                                                 u32 sample_first, u32 sample_count, ShardStart* cutoffs,
                                                 u32 capacity, const JumpSlot* jt, u16* list,
                                                 u32 first, u32 stride) {
    constexpr u32 full = 0xffffffffu;
    const u32 lane = threadIdx.x % 32;
    u32* const cutoff_count = results + HASH_WORDS;
    u32 idx = first;            // next prefix to open (warp-uniform)
    u32 total = 0, next = 0;    // the open prefix's survivor list and how much is handed out
    ShardPrefix prefix{}, less{};
    ShardMergeBase merge{};
    u32 sample = ~0u;           // this prefix's sample slot, if it is sampled
    bool active = false;
    u32 cutoff = 0;
    ShardState st{};
    u32 hash = 0;               // this lane's finished candidates
    u32 run_hash = 0;           // this lane's running candidate
    u32 run_sample = ~0u;       // its prefix's sample slot
    for (;;) {
        const u32 parked = __ballot_sync(full, !active);
        if (next >= total) {
            if (parked == full && idx >= prefixes) break;
            if (parked != 0 && idx < prefixes) { // open the next prefix
                prefix = load_shard_prefix(input, idx, root);
                less = shard_minus_one(prefix);
                merge = make_merge_base(prefix);
                sample = idx - sample_first < sample_count ? idx - sample_first : ~0u;
                total = shard_survivors(flat, mod9, prefix, group, magic, list, lane);
                next = 0;
                idx += stride;
                continue;
            }
        } else if (parked != 0) {
            const u32 item = next + __popc(parked & ((1u << lane) - 1));
            if (!active && item < total) {
                st = seed_shard_state(prefix, less, list[item], power, jt, merge);
                run_hash = 0;
                run_sample = sample;
                active = true;
            }
            next += __popc(parked);
        }
        bool done = !active;
#pragma unroll
        for (u32 k = 0; k < ARU_SHARD_UNROLL; ++k)
            if (!done) done = shard_step(st, jt, run_hash, cutoff);
        if (active && done) {
            active = false;
            hash ^= run_hash;
            if (run_sample != ~0u) atomicXor(results + HASHTABLESIZE + run_sample, run_hash);
            if (cutoff) record_shard_cutoff(shard_state_start(st), cutoff_count, cutoffs, capacity);
            cutoff = 0;
        }
    }
    const u32 warp_hash = __reduce_xor_sync(full, hash);
    if (lane == 0 && warp_hash != 0) atomicXor(results + first % HASHTABLESIZE, warp_hash);
}

__global__
#if ARU_MIN_BLOCKS
__launch_bounds__(ARU_THREADS, ARU_MIN_BLOCKS)
#endif
// flat holds the 16 lookahead bitvectors; magic = 3^-f mod 2^64 for this group's f.
void shard72_kernel(const u32* ARU_RESTRICT flat, const u32* ARU_RESTRICT mod9,
                    const u32* ARU_RESTRICT input, ShardRoot root, u32 group, u32 prefixes,
                    u64 magic, uint3 power, u32* ARU_RESTRICT results,
                    u32 sample_first, u32 sample_count, ShardStart* ARU_RESTRICT cutoffs,
                    u32 capacity, const JumpEntry* ARU_RESTRICT jump_table) {
    // Dynamic shared memory: the jump table (if any), then one survivor list per warp.
    extern __shared__ __align__(16) u32 shard_dynamic[];
#if ARU_JUMP_BITS
    JumpSlot* jt = reinterpret_cast<JumpSlot*>(shard_dynamic + SHARD_POW3_WORDS);
    if (SHARD_POW3_WORDS != 0 && threadIdx.x < 16) shard_dynamic[threadIdx.x] = THREEPOWERS_DEV[threadIdx.x];
    for (u32 i = threadIdx.x; i <= JUMP_MASK; i += blockDim.x) {
#if ARU_JUMP_WIDE
        jt[i] = make_uint2(jump_table[i], THREEPOWERS_DEV[jump_odd(jump_table[i])]);
#else
        jt[i] = jump_table[i];
#endif
    }
    u16* const survivors = reinterpret_cast<u16*>(jt + (JUMP_MASK + 1));
#if ARU_SHARD_SMEM_REG
    // A generic pointer that ptxas cannot trace back to the symbol, so the shared address
    // derived from it stays in a register.
    jt = reinterpret_cast<JumpSlot*>(__shfl_sync(0xffffffffu, reinterpret_cast<unsigned long long>(jt), 0));
#endif
#else
    const JumpSlot* const jt = jump_table;
    u16* const survivors = reinterpret_cast<u16*>(shard_dynamic);
#endif
#if ARU_SHARD_POW3
    if (threadIdx.x < 16) shard_pow3[threadIdx.x] = THREEPOWERS_DEV[threadIdx.x];
#endif
    __syncthreads();
    // Persistent blocks: each warp (or thread) takes prefixes with a grid-wide stride.
    const u32 per_block = ARU_SHARD_KERNEL ? ARU_THREADS / 32 : ARU_THREADS;
    const u32 first = blockIdx.x * per_block + (ARU_SHARD_KERNEL ? threadIdx.x / 32 : threadIdx.x);
    if constexpr (ARU_SHARD_CARRY) {
        shard_warp_carry(flat, mod9, input, root, group, prefixes, magic, power, results,
                         sample_first, sample_count, cutoffs, capacity, jt,
                         survivors + (threadIdx.x / 32) * SURVIVOR_CAPACITY, first, gridDim.x * per_block);
    } else
    for (u32 idx = first; idx < prefixes; idx += gridDim.x * per_block) { // Warp-uniform.
    const ShardPrefix prefix = load_shard_prefix(input, idx, root);
    const ShardPrefix less = shard_minus_one(prefix);
    const u32 lower = u32(prefix.base);
    const u32 upper = u32(prefix.base >> 32);
    // base mod 9 (2^18 = 1 mod 9), or base mod 81.
    const u32 mod = PREIMAGE_MOD == 9 ? ((lower & 0x3FFFF) + (lower >> 18)
                                         + 4 * (upper & 0x3FFFF) + 4 * (upper >> 18)) % 9
                                      : u32(prefix.base % PREIMAGE_MOD);
    // The low B bits of T^62(start) + 1 are those of lo | mid << 32 (B <= 40 < 64); for
    // B <= 32, lo alone (the 32-bit form keeps the B <= 32 kernel as it was).
    u64 index;
    if constexpr (ARU_LOOKAHEAD_BITS <= 32) index = (u32(magic) * prefix.lo) & u32(lookahead_mask(group));
    else index = (magic * (u64(prefix.lo) | (u64(prefix.mid) << 32))) & lookahead_mask(group);
    const u32* ARU_RESTRICT lookahead = flat + lookahead_offset(group) + index / 32;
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
            u32 kept = residue[word] & __funnelshift_r(low, high, index % 32);
#if ARU_SHARD_CURSOR_REUSE
            low = high;
#endif
            while (kept != 0) {
                const u32 a = 32 * word + __ffs(kept) - 1;
                kept &= kept - 1;
                shard_run(prefix, less, a, power, jt, hash, cutoff_count, cutoffs, capacity);
            }
        }
        shard_finish_prefix(idx, hash, results, sample_first, sample_count);
    } else {
        constexpr u32 full = 0xffffffffu;
        const u32 lane = threadIdx.x % 32;
        u16* const list = survivors + (threadIdx.x / 32) * SURVIVOR_CAPACITY;
        __syncwarp(full); // the previous prefix's readers are done with the list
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
                shard_run(prefix, less, list[item], power, jt, hash, cutoff_count, cutoffs, capacity);
            }
        } else {
            u32 next = 0;
            bool active = false;
            u32 cutoff = 0;
            u32 suffix = 0;
            ShardState st{};
            const ShardMergeBase merge = make_merge_base(prefix);
            for (;;) {
                // Every lane stays here until the entire warp drains its queue.
                const u32 parked = __ballot_sync(full, !active);
                if (parked == full && next >= total) break;
                if (parked != 0 && next < total) {
                    const u32 item = next + __popc(parked & ((1u << lane) - 1));
                    if (!active && item < total) {
                        suffix = list[item];
                        st = seed_shard_state(prefix, less, suffix, power, jt, merge);
                        active = true;
                    }
                    next += __popc(parked);
                }
                // ARU_SHARD_UNROLL checkpoints per refill round. A lane that
                // finishes early waits for the round to end.
                bool done = !active;
#pragma unroll
                for (u32 k = 0; k < ARU_SHARD_UNROLL; ++k)
                    if (!done) done = shard_step(st, jt, hash, cutoff);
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
}


// Dynamic shared memory of shard72_kernel: the jump table and the survivor lists.
constexpr size_t SHARD_DYNAMIC_SMEM = (ARU_JUMP_BITS ? (sizeof(JumpSlot) << JUMP_K) + (ARU_SHARD_SMEM_REG ? 64 : 0) : 0)
                                    + (ARU_SHARD_KERNEL ? (ARU_THREADS / 32) * SURVIVOR_CAPACITY * sizeof(u16) : 0);
