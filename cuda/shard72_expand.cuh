#pragma once
// ARU_GPU_EXPAND = L > 0: the last L levels of step 1 (search1) run on the GPU.
//
// search1 stops at depth EXPAND_DEPTH = MAXBITSINITIAL - L and packs each surviving node
// into an 8-word record. expand_kernel gives one thread to each (node, e), e < 2^(L-T),
// T = EXPAND_TAIL: the thread follows the path whose base bit EXPAND_DEPTH + i is bit
// L-T-1-i of e, then visits every leaf of the T-level subtree below it. Each step uses the
// same arithmetic and sieves as search1 (induction, mod 3 preimage, Odd-Even-Even), so the
// leaves are exactly the records search1 would have written, and the hash and cutoff
// starts are unchanged. Leaves of groups 0..15 become 6-word records for shard72_kernel;
// the rest go back to the host for search2, as in search1.
//
// The first level is the top bit of e, so neighbouring threads share their first steps
// and a path the sieves end early ends for the whole warp at once.
//
// Why: search1 to depth 62 was 97% of host time (about 5 ns per leaf on a 9800X3D core),
// and the tree still grows about 1.9x per level there, so stopping L levels early cuts
// the host's work and the PCIe traffic by about 1.9^L.

#ifndef ARU_EXPAND_NODES
// Nodes per expand batch. A batch has at most ARU_EXPAND_NODES << L leaves; on the 72-bit
// sample at L = 10 it had 0.31-0.90 of that (1.1M on average).
#define ARU_EXPAND_NODES ((2 * BATCHSIZE) >> ARU_GPU_EXPAND)
#endif
constexpr u32 EXPAND_LEVELS = ARU_GPU_EXPAND;
constexpr u32 EXPAND_DEPTH = MAXBITSINITIAL - ARU_GPU_EXPAND;
constexpr u32 EXPAND_NODES = ARU_EXPAND_NODES;
constexpr u32 EXPAND_NODE_WORDS = 8; // base lo, hi; number (4 words); f | de << 8 | ne << 16; 0
constexpr u32 EXPAND_CPU_WORDS = 8;  // base lo, hi; number (4 words); f; 0
// Leaf buffer: the 16 group segments share EXPAND_NODES << L records, in proportion to the
// groups' recent shares, and the overflow segment has half that again.
constexpr size_t EXPAND_MAX_LEAVES = size_t(EXPAND_NODES) << EXPAND_LEVELS;
constexpr size_t EXPAND_LEAF_CAPACITY = EXPAND_MAX_LEAVES + EXPAND_MAX_LEAVES / 2;
static_assert(ARU_GPU_EXPAND >= 1 && ARU_GPU_EXPAND <= 16 && EXPAND_DEPTH >= 2);
static_assert(EXPAND_NODES >= 1 && EXPAND_LEAF_CAPACITY <= (size_t(1) << 31));
static_assert(ARU_SHARD_WORDS == 6, "ARU_GPU_EXPAND writes 6-word records");
static_assert(MAXBITSINITIAL <= 64, "expanded bases are 64-bit");

__device__ u128 EXPAND_POW3[80]; // 3^i, set in main()

// Indices into the batch's output words after the hash words and the cutoff count: the
// leaf count of each group (overflowed leaves included), the overflow segment's count, then
// the count of leaves for the CPU.
constexpr u32 EXPAND_GROUP_COUNTS = HASH_WORDS + 1;
constexpr u32 EXPAND_CPU_COUNT = HASH_WORDS + 1 + SHARD_SEGMENTS;

#ifndef ARU_EXPAND_TAIL
// The last ARU_EXPAND_TAIL levels: each thread visits its whole 2^TAIL subtree (unrolled),
// so the levels above are computed once per subtree, not once per leaf.
#define ARU_EXPAND_TAIL 3
#endif
constexpr u32 EXPAND_TAIL = ARU_EXPAND_TAIL < ARU_GPU_EXPAND ? ARU_EXPAND_TAIL : ARU_GPU_EXPAND;
constexpr u32 EXPAND_PATH = EXPAND_LEVELS - EXPAND_TAIL; // levels followed as one path per thread

struct ExpandState {
    u64 base;
    u128 number;
    u32 f, de, ne;
};

// search1's step from depth S to the child with base bit S = bit, and the sieves at the
// start of search1 for that child. False if the child is not visited or is sieved out.
template <u32 S>
__device__ __forceinline__ bool expand_step(ExpandState& st, u32 bit, const u128* pow3) {
    const bool inplay = NUMERATOR * (S + 1) >= DENOMINATOR * st.f;
    const u128 v = bit ? st.number + pow3[st.f] : st.number;
    if (bit == u32(st.number & 1)) { // the child with threepower + 1
        st.number = v + (v >> 1);
        st.f += 1;
        st.de = (st.de | u32(inplay)) & ~2u;
        st.ne = 0;
    } else {                         // the child with numevens + 1, skipped at doubleeven 2
        if (st.de >= 2) return false;
        st.number = (v >> 1) + 1;
        st.de <<= 1;
        st.ne += 1;
    }
    st.base |= u64(bit) << S;
    if (DENOMINATOR * st.f <= NUMERATOR * (S + 1)) return false;
    if (st.ne >= 2 && st.ne % 2 == 0 && NUMERATOR * S >= DENOMINATOR * (st.f - 1)) return false;
    return true;
}

// A leaf (depth MAXBITSINITIAL), as in search1. Group g's leaves go to segment g of the
// leaf buffer (see ShardSegments), or to the overflow segment once segment g is full. One
// that fits in neither is only counted, and the host reruns the batch with more room.
// segments: offset[s] for the 17 segments, then cap[s].
__device__ __noinline__ void expand_leaf(const ExpandState& st, u32* ARU_RESTRICT leaves,
                                         const u32* segments,
                                         u32* ARU_RESTRICT cpu, u32 cpu_capacity, u32* ARU_RESTRICT out) {
    const u32 group = st.f - THREEPOWEROFFSET;
    namespace cg = cooperative_groups;
    cg::coalesced_group g = cg::coalesced_threads();
    if (group < 16) {
        cg::coalesced_group peers = cg::labeled_partition(g, group); // one atomic per group
        u32 slot = 0;
        if (peers.thread_rank() == 0) slot = atomicAdd(out + EXPAND_GROUP_COUNTS + group, peers.size());
        slot = peers.shfl(slot, 0) + peers.thread_rank();
        if (slot < segments[SHARD_SEGMENTS + group]) {
            slot += segments[group];
        } else {
            slot = atomicAdd(out + EXPAND_GROUP_COUNTS + 16, 1);
            if (slot >= segments[SHARD_SEGMENTS + 16]) return;
            slot += segments[16];
        }
        u32* r = leaves + size_t(slot) * 6;
        r[0] = u32(st.base); r[1] = u32(st.base >> 32);
        r[2] = u32(st.number); r[3] = u32(st.number >> 32); r[4] = u32(st.number >> 64);
        r[5] = group;
    } else {
        u32 slot = 0;
        if (g.thread_rank() == 0) slot = atomicAdd(out + EXPAND_CPU_COUNT, g.size());
        slot = g.shfl(slot, 0) + g.thread_rank();
        if (slot < cpu_capacity) {   // the host reruns the batch with more room otherwise
            u32* r = cpu + size_t(slot) * EXPAND_CPU_WORDS;
            r[0] = u32(st.base); r[1] = u32(st.base >> 32);
            r[2] = u32(st.number); r[3] = u32(st.number >> 32);
            r[4] = u32(st.number >> 64); r[5] = u32(st.number >> 96);
            r[6] = st.f; r[7] = 0;
        }
    }
}

// Every leaf of the subtree below st (at depth S), depth first: the bit-0 child, then bit 1.
template <u32 S>
__device__ __forceinline__ void expand_tail(const ExpandState& st, const u128* pow3, u32* leaves,
                                            const u32* segments, u32* cpu, u32 cpu_capacity, u32* out) {
    if constexpr (S == MAXBITSINITIAL) {
        expand_leaf(st, leaves, segments, cpu, cpu_capacity, out);
    } else {
#pragma unroll
        for (u32 bit = 0; bit < 2; ++bit) {
            ExpandState child = st;
            if (expand_step<S>(child, bit, pow3)) {
                expand_tail<S + 1>(child, pow3, leaves, segments, cpu, cpu_capacity, out);
            }
        }
    }
}

// The path part: base bit S is bit EXPAND_DEPTH + EXPAND_PATH - 1 - S of e.
template <u32 S>
__device__ __forceinline__ void expand_path(ExpandState& st, u32 e, const u128* pow3, u32* leaves,
                                            const u32* segments, u32* cpu, u32 cpu_capacity, u32* out) {
    if constexpr (S == EXPAND_DEPTH + EXPAND_PATH) {
        expand_tail<S>(st, pow3, leaves, segments, cpu, cpu_capacity, out);
    } else {
        const u32 bit = (e >> (EXPAND_DEPTH + EXPAND_PATH - 1 - S)) & 1;
        if (expand_step<S>(st, bit, pow3)) expand_path<S + 1>(st, e, pow3, leaves, segments, cpu, cpu_capacity, out);
    }
}

constexpr u32 EXPAND_BLOCK = 256;

__global__ void __launch_bounds__(EXPAND_BLOCK)
expand_kernel(const u32* ARU_RESTRICT nodes, u32 node_count,
              u32* ARU_RESTRICT leaves, ShardSegments segments, u32* ARU_RESTRICT cpu,
              u32 cpu_capacity, u32* ARU_RESTRICT out) {
    __shared__ u128 pow3[80];
    // offset[s], then cap[s] (shared, as indexing the parameter by group spills it).
    __shared__ u32 seg[2 * SHARD_SEGMENTS];
    if (threadIdx.x < 80) pow3[threadIdx.x] = EXPAND_POW3[threadIdx.x];
    if (threadIdx.x == 0) {
#pragma unroll
        for (u32 g = 0; g < SHARD_SEGMENTS; ++g) {
            seg[g] = segments.offset[g];
            seg[SHARD_SEGMENTS + g] = segments.cap[g];
        }
    }
    __syncthreads();
    const u64 t = u64(blockIdx.x) * blockDim.x + threadIdx.x;
    if (t >= (u64(node_count) << EXPAND_PATH)) return;
    const u32 e = u32(t) & ((1u << EXPAND_PATH) - 1);
    const uint4* node = reinterpret_cast<const uint4*>(nodes + (t >> EXPAND_PATH) * EXPAND_NODE_WORDS);
    const uint4 w0 = node[0], w1 = node[1];
    ExpandState st;
    st.base = u64(w0.x) | (u64(w0.y) << 32);
    st.number = u128(w0.z) | (u128(w0.w) << 32) | (u128(w1.x) << 64) | (u128(w1.y) << 96);
    st.f = w1.z & 0xff;
    st.de = (w1.z >> 8) & 0xff;
    st.ne = w1.z >> 16;
    expand_path<EXPAND_DEPTH>(st, e, pow3, leaves, seg, cpu, cpu_capacity, out);
}
