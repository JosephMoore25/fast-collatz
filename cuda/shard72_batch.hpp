#pragma once

#include "shard72_gpu.cuh"
#if ARU_GPU_EXPAND
#include <cooperative_groups.h>
#include "shard72_expand.cuh"
#endif

constexpr size_t SHARD_BUFFER_WORDS = size_t(ARU_SHARD_WORDS) * BATCHSIZE;
// Pipeline slots per host thread: ARU_SHARD_SLOTS, or COLLATZ_SLOTS. Stream mode adds 16,
// so that at a unit boundary a thread hands over its (up to 16) partial batches without
// waiting for its own earlier batches.
static size_t SHARD_SLOT_COUNT = ARU_SHARD_SLOTS;

// Whole-batch spot checks replay an entire batch on the CPU (about 2 s for 1M
// prefixes). They run on a background thread, so the worker that retired the batch
// keeps the GPU fed. A mismatch still stops the program with exit code 1.
struct SpotCheckJob {
    std::vector<u32> records;
    ShardRoot root;
    u32 group, threepower;
    Hash gpu_hash;
};

struct SpotChecker {
    std::mutex mutex;
    std::condition_variable ready;
    std::deque<SpotCheckJob> jobs;
    std::thread thread;
    bool stopping = false;
    std::atomic<u64> completed{0};
    std::atomic<u64> submitted{0}; // jobs queued so far; checks run in this order
    PrecomputedData scratch{}; // search2 only needs report_cutoffs from it

    void run() {
        scratch.report_cutoffs = false;
        for (;;) {
            SpotCheckJob job;
            {
                std::unique_lock<std::mutex> lock(mutex);
                ready.wait(lock, [&] { return stopping || !jobs.empty(); });
                if (jobs.empty()) return;
                job = std::move(jobs.front());
                jobs.pop_front();
            }
            Hash reference = 0;
            for (size_t i = 0; i < job.records.size() / ARU_SHARD_WORDS; ++i) {
                const u32* record = job.records.data() + i * ARU_SHARD_WORDS;
                const ShardPrefix prefix = decode_shard_prefix(record, job.root);
                const u128 number = u128(prefix.lo) | (u128(prefix.mid) << 32) | (u128(prefix.hi) << 64);
                const u32 group = ARU_SHARD_WORDS == 6 ? record[5] : job.group;
                reference ^= search2(prefix.base, THREEPOWEROFFSET + group, number, &scratch, group);
            }
            if (reference != job.gpu_hash) {
                fprintf(stderr, "Shard whole-batch spot check failed: group %u, CPU %016llX, GPU %016llX\n",
                        job.group, (unsigned long long)reference, (unsigned long long)job.gpu_hash);
                // Exit at once from this thread: std::exit would destroy SPOT_CHECKER,
                // whose thread (this one) is still joinable, and abort instead.
                std::fflush(nullptr);
                std::_Exit(EXIT_FAILURE);
            }
            ++completed;
        }
    }
    void submit(SpotCheckJob&& job) {
        {
            std::lock_guard<std::mutex> lock(mutex);
            if (!thread.joinable()) thread = std::thread([this] { run(); });
            jobs.push_back(std::move(job));
            ++submitted;
        }
        ready.notify_one();
    }
    // If another thread calls std::exit (a failed CUDA call or prefix check) while a
    // check is running, let the process end instead of aborting in ~thread.
    ~SpotChecker() { if (thread.joinable()) thread.detach(); }
    // Wait for every queued check; returns how many passed.
    u64 finish() {
        {
            std::lock_guard<std::mutex> lock(mutex);
            stopping = true;
        }
        ready.notify_all();
        if (thread.joinable()) thread.join();
        return completed;
    }
};
static SpotChecker SPOT_CHECKER;

static u32* alloc_shard_buffer() {
    u32* buffer = nullptr;
    CUDA_CHECK(cudaMallocHost(&buffer, SHARD_BUFFER_WORDS * sizeof(u32)));
    return buffer;
}

struct ShardBatch {
    cudaStream_t stream = nullptr;
    u32* input = nullptr;
    u32* output = nullptr;
    ShardStart* cutoffs = nullptr;
    u32* pinned_output = nullptr;
    u32 capacity = ARU_SHARD_CUTOFF_CAPACITY;
    // Hash buckets and sample hashes, the cutoff count, then (ARU_GPU_EXPAND) the leaf
    // count of each group, the overflow segment's count and the CPU-leaf count.
    std::array<u32, HASH_WORDS + 2 + SHARD_SEGMENTS> pageable_output{};
    // Pinned records of the batch on the GPU, taken from PrecomputedData::fill on submit.
    u32* records = nullptr;
    size_t words = 0;
    u32 group = 0;
    u32 threepower = 0;
    u32 sample_first = 0;
    u32 sample_count = 0;
    bool whole_check = false;
    StreamUnit* owner = nullptr; // stream mode: the unit this batch's records belong to
    u32* cert = nullptr;         // ARU_CERTIFY: the batch's certificate words (shard72_gpu.cuh)
    u32 cert_capacity = 0;
    u32 cert_warps = 0;          // warps of the last launch (ARU_CERT_SEGMENTS)
#if ARU_CERTIFY
    certgpu::Context gpu_check;  // COLLATZ_CERT_GPU: the on-device checker's scratch
#endif
#if ARU_GPU_EXPAND
    // An expand batch: nodes for expand_kernel, whose leaves stay on the GPU.
    bool expanded = false;
    u32 nodes = 0;
    u32* node_records = nullptr; // pinned, taken from PrecomputedData::expand_fill on submit
    u32* d_nodes = nullptr;
    u32* d_leaves = nullptr;     // EXPAND_LEAF_CAPACITY 6-word records, in 17 segments
    ShardSegments segments{};
    u32* d_cpu = nullptr;        // leaves for search2
    u32 cpu_capacity = 4096;
#endif

    u32* host_output() {
        return pinned_output ? pinned_output : pageable_output.data();
    }

    void initialize() {
        if (stream) return;
        CUDA_CHECK(cudaStreamCreateWithFlags(&stream, cudaStreamNonBlocking));
        CUDA_CHECK(cudaMalloc(&input, SHARD_BUFFER_WORDS * sizeof(u32)));
        CUDA_CHECK(cudaMalloc(&output, sizeof(pageable_output)));
        CUDA_CHECK(cudaMalloc(&cutoffs, size_t(capacity) * sizeof(ShardStart)));
#if ARU_CERTIFY
        // COLLATZ_CERT_WORDS: the initial room per slot (default 8M words); the buffer
        // grows when a batch needs more.
        cert_capacity = std::getenv("COLLATZ_CERT_WORDS") ? u32(atoll(std::getenv("COLLATZ_CERT_WORDS"))) : 8u << 20;
        CUDA_CHECK(cudaMalloc(&cert, size_t(cert_capacity) * sizeof(u32)));
#endif
        if (SHARD_SLOT_COUNT > 1) {
            CUDA_CHECK(cudaMallocHost(&pinned_output, sizeof(pageable_output)));
        }
    }

#if ARU_GPU_EXPAND
    void initialize_expand() {
        if (d_nodes) return;
        CUDA_CHECK(cudaMalloc(&d_nodes, size_t(EXPAND_NODES) * EXPAND_NODE_WORDS * sizeof(u32)));
        CUDA_CHECK(cudaMalloc(&d_leaves, EXPAND_LEAF_CAPACITY * 6 * sizeof(u32)));
        CUDA_CHECK(cudaMalloc(&d_cpu, size_t(cpu_capacity) * EXPAND_CPU_WORDS * sizeof(u32)));
    }
#endif

    ~ShardBatch() {
        if (!stream) return;
        CUDA_CHECK(cudaStreamDestroy(stream));
        if (records) CUDA_CHECK(cudaFreeHost(records));
#if ARU_GPU_EXPAND
        if (node_records) CUDA_CHECK(cudaFreeHost(node_records));
        if (d_nodes) {
            CUDA_CHECK(cudaFree(d_nodes));
            CUDA_CHECK(cudaFree(d_leaves));
            CUDA_CHECK(cudaFree(d_cpu));
        }
#endif
        if (pinned_output) CUDA_CHECK(cudaFreeHost(pinned_output));
        if (cert) CUDA_CHECK(cudaFree(cert));
#if ARU_CERTIFY
        gpu_check.release();
#endif
        CUDA_CHECK(cudaFree(cutoffs));
        CUDA_CHECK(cudaFree(output));
        CUDA_CHECK(cudaFree(input));
    }
};

struct ShardPipeline {
    std::vector<ShardBatch> slots; // never resized after construction (ShardBatch owns CUDA resources)
    size_t next = 0;
    u32* flat;
    u32* mod9;
    ShardPipeline(u32* flat, u32* mod9) : slots(SHARD_SLOT_COUNT), flat(flat), mod9(mod9) {}
};

#ifndef ARU_SHARD_WAVES
#define ARU_SHARD_WAVES 1 // persistent blocks per launch, in units of a full GPU
#endif
// Blocks that fit on the GPU at once, times ARU_SHARD_WAVES. Every block loads the jump
// table into shared memory once and then loops over prefixes.
static u32 shard_grid_limit() {
    static const u32 limit = [] {
        CUDA_CHECK(cudaFuncSetAttribute(shard72_kernel<false>, cudaFuncAttributeMaxDynamicSharedMemorySize,
                                        int(SHARD_DYNAMIC_SMEM)));
        CUDA_CHECK(cudaFuncSetAttribute(shard72_kernel<true>, cudaFuncAttributeMaxDynamicSharedMemorySize,
                                        int(SHARD_DYNAMIC_SMEM)));
        int device = 0, sms = 0, per_sm = 0;
        CUDA_CHECK(cudaGetDevice(&device));
        CUDA_CHECK(cudaDeviceGetAttribute(&sms, cudaDevAttrMultiProcessorCount, device));
        CUDA_CHECK(cudaOccupancyMaxActiveBlocksPerMultiprocessor(&per_sm, shard72_kernel<false>, ARU_THREADS,
                                                                 SHARD_DYNAMIC_SMEM));
        if (per_sm == 0) { fprintf(stderr, "shard72_kernel does not fit on an SM\n"); std::exit(EXIT_FAILURE); }
        fprintf(stderr, "Shard kernel: %d SMs x %d blocks of %d threads, %zu bytes shared memory.\n",
                sms, per_sm, ARU_THREADS, SHARD_DYNAMIC_SMEM);
        return u32(sms * per_sm * ARU_SHARD_WAVES);
    }();
    return limit;
}

static void enqueue_shard_kernel(ShardPipeline& pipeline, ShardBatch& batch, PrecomputedData* data) {
    const u32 prefixes = batch.words / ARU_SHARD_WORDS;
    const u32 threads = prefixes * (ARU_SHARD_KERNEL ? 32 : 1);
    const u32 blocks = std::min((threads + ARU_THREADS - 1) / ARU_THREADS, shard_grid_limit());
    batch.cert_warps = blocks * (ARU_THREADS / 32);
    const u128 power = THREEPOWERS[batch.threepower];
    CUDA_CHECK(cudaMemsetAsync(batch.output, 0, sizeof(batch.pageable_output), batch.stream));
    shard72_kernel<false><<<blocks, ARU_THREADS, SHARD_DYNAMIC_SMEM, batch.stream>>>(
        pipeline.flat, pipeline.mod9, batch.input, {data->shard_base, data->shard_depth},
        batch.group, prefixes, TABLES.magicnumbers[batch.group],
        make_uint3(u32(power), u32(power >> 32), u32(power >> 64)), batch.output,
        batch.sample_first, batch.sample_count, batch.cutoffs, batch.capacity, D_JUMP,
        ShardSegments{}, nullptr, batch.cert, batch.cert_capacity);
    CUDA_CHECK(cudaGetLastError());
    CUDA_CHECK(cudaMemcpyAsync(batch.host_output(), batch.output, sizeof(batch.pageable_output),
                               cudaMemcpyDeviceToHost, batch.stream));
}

#if ARU_GPU_EXPAND
// expand_kernel, then shard72_kernel on the leaves it wrote (their count stays on the GPU).
static void enqueue_expand_batch(ShardPipeline& pipeline, ShardBatch& batch, PrecomputedData* data) {
    CUDA_CHECK(cudaMemsetAsync(batch.output, 0, sizeof(batch.pageable_output), batch.stream));
    const u64 threads = u64(batch.nodes) << EXPAND_PATH;
    expand_kernel<<<u32((threads + EXPAND_BLOCK - 1) / EXPAND_BLOCK), EXPAND_BLOCK, 0, batch.stream>>>(
        batch.d_nodes, batch.nodes, batch.d_leaves, batch.segments, batch.d_cpu, batch.cpu_capacity,
        batch.output);
    CUDA_CHECK(cudaGetLastError());
    shard72_kernel<true><<<shard_grid_limit(), ARU_THREADS, SHARD_DYNAMIC_SMEM, batch.stream>>>(
        pipeline.flat, pipeline.mod9, batch.d_leaves, {data->shard_base, data->shard_depth},
        0, 0, 0, make_uint3(0, 0, 0), batch.output,
        batch.sample_first, batch.sample_count, batch.cutoffs, batch.capacity, D_JUMP,
        batch.segments, batch.output + EXPAND_GROUP_COUNTS, nullptr, 0);
    CUDA_CHECK(cudaGetLastError());
    CUDA_CHECK(cudaMemcpyAsync(batch.host_output(), batch.output, sizeof(batch.pageable_output),
                               cudaMemcpyDeviceToHost, batch.stream));
}
#endif

static void enqueue_batch(ShardPipeline& pipeline, ShardBatch& batch, PrecomputedData* data) {
#if ARU_GPU_EXPAND
    if (batch.expanded) return enqueue_expand_batch(pipeline, batch, data);
#endif
    enqueue_shard_kernel(pipeline, batch, data);
}

// The CPU hash of one record (search2 without reporting cutoffs).
static Hash shard_reference(PrecomputedData* data, const u32* record, u32 group) {
    const ShardPrefix prefix = decode_shard_prefix(record, {data->shard_base, data->shard_depth});
    const u128 number = u128(prefix.lo) | (u128(prefix.mid) << 32) | (u128(prefix.hi) << 64);
    if constexpr (ARU_SHARD_WORDS == 6) group = record[5];
    data->report_cutoffs = false;
    const Hash result = search2(prefix.base, THREEPOWEROFFSET + group, number, data, group);
    data->report_cutoffs = true;
    return result;
}

static void retire_shard_batch(ShardPipeline& pipeline, ShardBatch& batch, PrecomputedData* data) {
    if (batch.words == 0) return;
#if ARU_STREAM_CAPABLE
    // Stream mode: everything this batch yields, including the hashes and cutoffs of an
    // expand batch's CPU leaves, belongs to batch.owner, which the worker may have left by
    // now. Collect it apart from the worker's own running totals.
    StreamUnit* const owner = batch.owner;
    batch.owner = nullptr;
    std::vector<u32> owned_cutoffs;
    std::vector<u32>* const worker_sink = data->cutoff_sink;
    const Hash worker_hash = data->complete_hash;
    if (owner) {
        data->cutoff_sink = &owned_cutoffs;
        data->complete_hash = 0;
    }
#endif
#if ARU_HOST_ONLY
    // Measurement build: the GPU did nothing, so there is no hash, check or cutoff to read.
    batch.words = 0;
#if ARU_STREAM_CAPABLE
    if (owner) {
        data->cutoff_sink = worker_sink;
        data->complete_hash = worker_hash;
        stream_batch_retired(owner, 0, 0, owned_cutoffs, 0);
    }
#endif
    return;
#endif
    CUDA_CHECK(cudaStreamSynchronize(batch.stream));
    const u32* output = batch.host_output();
    u32 cutoff_count = output[HASH_WORDS];
#if ARU_GPU_EXPAND
    const bool expanded = batch.expanded;
    u32 cpu_count = expanded ? output[EXPAND_CPU_COUNT] : 0;
    std::array<u32, 16> group_count{};  // every leaf of each group
    std::array<u32, SHARD_SEGMENTS> seg_count{}; // records in each segment
    auto read_counts = [&] {
        cpu_count = output[EXPAND_CPU_COUNT];
        for (u32 g = 0; g < 16; ++g) {
            group_count[g] = output[EXPAND_GROUP_COUNTS + g];
            seg_count[g] = std::min(group_count[g], batch.segments.cap[g]);
        }
        seg_count[16] = output[EXPAND_GROUP_COUNTS + 16];
    };
    if (expanded) {
        read_counts();
        if (seg_count[16] > batch.segments.cap[16] || cpu_count > batch.cpu_capacity) {
            // Even the overflow segment (or the CPU-leaf buffer) was too small, so
            // shard72_kernel did nothing. Rerun the batch with each group's segment sized to
            // its count (they add up to at most EXPAND_MAX_LEAVES) and room for every CPU leaf.
            const auto expected = group_count;
            const u32 expected_cpu = cpu_count;
            u32 offset = 0;
            for (u32 g = 0; g < 16; ++g) {
                batch.segments.offset[g] = offset;
                batch.segments.cap[g] = group_count[g];
                offset += group_count[g];
            }
            batch.segments.offset[16] = offset;
            batch.segments.cap[16] = u32(EXPAND_LEAF_CAPACITY - offset);
            if (cpu_count > batch.cpu_capacity) {
                CUDA_CHECK(cudaFree(batch.d_cpu));
                batch.cpu_capacity = cpu_count;
                CUDA_CHECK(cudaMalloc(&batch.d_cpu, size_t(batch.cpu_capacity) * EXPAND_CPU_WORDS * sizeof(u32)));
            }
            enqueue_batch(pipeline, batch, data);
            CUDA_CHECK(cudaStreamSynchronize(batch.stream));
            read_counts();
            cutoff_count = output[HASH_WORDS];
            if (group_count != expected || cpu_count != expected_cpu || seg_count[16] != 0) {
                fprintf(stderr, "Expand leaf counts changed on rerun\n");
                std::exit(EXIT_FAILURE);
            }
            ++data->expand_reruns;
        }
        data->expand_overflow_leaves += seg_count[16];
        // Follow the groups' shares of the leaves, to size the next batches' segments.
        u64 total = 0;
        for (u32 n : group_count) total += n;
        if (total) {
            for (u32 g = 0; g < 16; ++g) {
                data->expand_share[g] = 0.75 * data->expand_share[g] + 0.25 * double(group_count[g]) / double(total);
            }
        }
    }
#else
    constexpr bool expanded = false;
#endif
    if (cutoff_count > batch.capacity) {
        // The counter survives saturation. Commit only after the same input
        // has been rerun with enough room for every record.
        const u32 expected = cutoff_count;
        CUDA_CHECK(cudaFree(batch.cutoffs));
        batch.capacity = cutoff_count;
        CUDA_CHECK(cudaMalloc(&batch.cutoffs, size_t(batch.capacity) * sizeof(ShardStart)));
        enqueue_batch(pipeline, batch, data);
        CUDA_CHECK(cudaStreamSynchronize(batch.stream));
        cutoff_count = output[HASH_WORDS];
        if (cutoff_count != expected) {
            fprintf(stderr, "Shard cutoff count changed on retry\n");
            std::exit(EXIT_FAILURE);
        }
        ++data->shard_retries;
    }
#if ARU_CERTIFY
    if (cert::SINK.enabled) {
        u32 words = output[CERT_COUNT_WORD];
#if ARU_CERT_SEGMENTS
        // words is the largest need of one warp; the room is per warp.
        const u32 W = batch.cert_warps;
        const auto room = [&] { return batch.cert_capacity > W ? (batch.cert_capacity - W) / W : 0u; };
        if (words > room()) {
            const u32 expected = words, expected_cutoffs = cutoff_count;
            CUDA_CHECK(cudaFree(batch.cert));
            batch.cert_capacity = u32(std::min<u64>(u64(W) * (1 + words + words / 4), 0xffffffffu));
#else
        if (words > batch.cert_capacity) {
            // Rerun with room for every word, as for the cutoffs above.
            const u32 expected = words, expected_cutoffs = cutoff_count;
            CUDA_CHECK(cudaFree(batch.cert));
            batch.cert_capacity = words + words / 4;
#endif
            if (std::getenv("COLLATZ_CERT_DEBUG")) {
                size_t free_bytes = 0, total_bytes = 0;
                cudaMemGetInfo(&free_bytes, &total_bytes);
                fprintf(stderr, "Certificate buffer: need %u words, new capacity %u words, prefixes %zu, "
                                "%.2f GiB free\n", words, batch.cert_capacity, batch.words / ARU_SHARD_WORDS,
                        free_bytes / double(1u << 30));
            }
            CUDA_CHECK(cudaMalloc(&batch.cert, size_t(batch.cert_capacity) * sizeof(u32)));
            enqueue_batch(pipeline, batch, data);
            CUDA_CHECK(cudaStreamSynchronize(batch.stream));
            words = output[CERT_COUNT_WORD];
            if (words != expected || output[HASH_WORDS] != expected_cutoffs) {
                fprintf(stderr, "Certificate word count changed on rerun\n");
                std::exit(EXIT_FAILURE);
            }
        }
    }
#if ARU_CERT_SEGMENTS
    if (cert::SINK.enabled && cert::GPU_CHECK) {
        // The independent checker reads the words where they are (tools/cert_gpu.cuh).
        const u32 W = batch.cert_warps, seg = (batch.cert_capacity - W) / W;
        batch.gpu_check.init(cert::GPU_SPEC);
        batch.gpu_check.check(batch.stream, batch.input, ARU_SHARD_WORDS, u32(batch.words / ARU_SHARD_WORDS),
                              batch.cert, W, seg);
    }
    if (cert::SINK.enabled && cert::GPU_CHECK == 1 && !cert::SINK.discard) {
        const u32 count = u32(batch.words / ARU_SHARD_WORDS);
        for (u32 i = 0; i < count; ++i) {
            const u32* record = batch.records + size_t(i) * ARU_SHARD_WORDS;
            data->cert.prefix_checked(batch.group, u64(record[0]) | (u64(record[1]) << 32));
        }
    } else
#else
    if (cert::GPU_CHECK) { fprintf(stderr, "COLLATZ_CERT_GPU needs ARU_CERT_SEGMENTS=1\n"); std::exit(EXIT_FAILURE); }
#endif
    if (cert::SINK.enabled && !cert::SINK.discard) { // discard (timing): the GPU wrote every word
        const u32 count = u32(batch.words / ARU_SHARD_WORDS);
        std::vector<u32> at(count, ~0u);
        auto index = [&](const std::vector<u32>& buffer, u32 from, u32 to) {
            for (u32 pos = from; pos < to; pos += buffer[pos + 1] + 2) {
                if (pos + 1 >= to || buffer[pos] >= count || at[buffer[pos]] != ~0u) {
                    fprintf(stderr, "Malformed certificate words in a batch\n");
                    std::exit(EXIT_FAILURE);
                }
                at[buffer[pos]] = pos;
            }
        };
#if ARU_CERT_SEGMENTS
        const u32 W = batch.cert_warps, seg = (batch.cert_capacity - W) / W;
        std::vector<u32> buffer(size_t(W) + size_t(W) * seg);
        CUDA_CHECK(cudaMemcpy(buffer.data(), batch.cert, buffer.size() * sizeof(u32), cudaMemcpyDeviceToHost));
        for (u32 w = 0; w < W; ++w) index(buffer, W + w * seg, W + w * seg + buffer[w]);
#else
        const u32 words = output[CERT_COUNT_WORD];
        std::vector<u32> buffer(words);
        if (words) CUDA_CHECK(cudaMemcpy(buffer.data(), batch.cert, size_t(words) * sizeof(u32), cudaMemcpyDeviceToHost));
        index(buffer, 0, words);
#endif
        for (u32 i = 0; i < count; ++i) {
            const u32* record = batch.records + size_t(i) * ARU_SHARD_WORDS;
            const u64 base = u64(record[0]) | (u64(record[1]) << 32);
            if (at[i] == ~0u) data->cert.prefix(batch.group, base, nullptr, 0);
            else data->cert.prefix(batch.group, base, buffer.data() + at[i] + 2, buffer[at[i] + 1]);
        }
    }
#endif
    Hash hash = 0;
    for (u32 i = 0; i < HASHTABLESIZE; ++i) hash ^= hash_join(output[i], output[HASH_HI + i]);

    // The batch's records: host-written ones are in the pinned buffer, expanded leaves
    // only on the GPU (copied back only for the checks that need them).
    const u32* records = batch.records;
    u32 prefixes = u32(batch.words / ARU_SHARD_WORDS);
    u64 retired = prefixes; // prefixes of this batch, including CPU leaves of an expand batch
    std::vector<u32> fetched;
#if ARU_GPU_EXPAND
    if (expanded) {
        prefixes = 0;
        for (u32 n : seg_count) prefixes += n;
        data->shard_gpu_prefixes += prefixes;
        data->expand_leaves += prefixes;
        retired = u64(prefixes) + cpu_count;
        // Samples past the end of the leaves were not taken.
        batch.sample_count = batch.sample_first < prefixes
                           ? std::min(batch.sample_count, prefixes - batch.sample_first) : 0;
        // Copy back, in launch order (segment by segment), the records the checks need:
        // all of them for a whole-batch check, else just the sampled ones.
        const u32 first = batch.whole_check ? 0 : batch.sample_first;
        const u32 last = batch.whole_check ? prefixes : batch.sample_first + batch.sample_count;
        fetched.resize(size_t(last) * ARU_SHARD_WORDS);
        u32 start = 0;
        for (u32 g = 0; g < SHARD_SEGMENTS; ++g) {
            const u32 lo = std::max(first, start), hi = std::min(last, start + seg_count[g]);
            if (lo < hi) {
                CUDA_CHECK(cudaMemcpy(fetched.data() + size_t(lo) * ARU_SHARD_WORDS,
                                      batch.d_leaves + size_t(batch.segments.offset[g] + lo - start) * ARU_SHARD_WORDS,
                                      size_t(hi - lo) * ARU_SHARD_WORDS * sizeof(u32), cudaMemcpyDeviceToHost));
            }
            start += seg_count[g];
        }
        records = fetched.data();
        if (cpu_count) {
            std::vector<u32> cpu(size_t(cpu_count) * EXPAND_CPU_WORDS);
            CUDA_CHECK(cudaMemcpy(cpu.data(), batch.d_cpu, cpu.size() * sizeof(u32), cudaMemcpyDeviceToHost));
            for (u32 i = 0; i < cpu_count; ++i) {
                const u32* r = cpu.data() + size_t(i) * EXPAND_CPU_WORDS;
                const u64 base = u64(r[0]) | (u64(r[1]) << 32);
                const u128 number = u128(r[2]) | (u128(r[3]) << 32) | (u128(r[4]) << 64) | (u128(r[5]) << 96);
                data->complete_hash ^= search2(base, r[6], number, data, r[6] - THREEPOWEROFFSET);
            }
            data->shard_cpu_prefixes += cpu_count;
        }
    }
#endif

    for (u32 i = 0; i < batch.sample_count; ++i) {
        const u32 index = batch.sample_first + i;
        const Hash cpu = shard_reference(data, records + size_t(index) * ARU_SHARD_WORDS, batch.group);
        const Hash gpu = hash_join(output[HASHTABLESIZE + i], output[HASH_HI + HASHTABLESIZE + i]);
        if (cpu != gpu) {
            fprintf(stderr, "Shard prefix spot check failed: group %u, index %u, CPU %016llX, GPU %016llX\n",
                    batch.group, index, (unsigned long long)cpu, (unsigned long long)gpu);
            std::exit(EXIT_FAILURE);
        }
    }
    if (batch.whole_check) {
        // Copy the records (the pinned buffer is about to be reused) and check later.
        SPOT_CHECKER.submit({std::vector<u32>(records, records + size_t(prefixes) * ARU_SHARD_WORDS),
                             {data->shard_base, data->shard_depth},
                             batch.group, batch.threepower, hash});
        ++data->spot_check_count;
    }
    data->prefix_check_count += batch.sample_count;

    if (cutoff_count) {
        std::vector<ShardStart> starts(cutoff_count);
        CUDA_CHECK(cudaMemcpy(starts.data(), batch.cutoffs, starts.size() * sizeof(ShardStart),
                              cudaMemcpyDeviceToHost));
        if (data->cutoff_sink) {
#if ARU_WIDE
            for (ShardStart start : starts)
                data->cutoff_sink->insert(data->cutoff_sink->end(), {start.lo, start.mid, start.hi, start.top});
        } else {
            for (ShardStart start : starts) {
                if (start.top) printf("%X%08X%08X%08X\n", start.top, start.hi, start.mid, start.lo);
                else printf("%X%08X%08X\n", start.hi, start.mid, start.lo);
            }
#else
            for (ShardStart start : starts) data->cutoff_sink->insert(data->cutoff_sink->end(), {start.lo, start.mid, start.hi});
        } else {
            for (ShardStart start : starts) printf("%X%08X%08X\n", start.hi, start.mid, start.lo);
#endif
        }
    }
    data->complete_hash ^= hash;
    STREAM_PROGRESS.fetch_add(retired, std::memory_order_relaxed);
#if ARU_STREAM_CAPABLE
    if (owner) {
        const Hash owned_hash = data->complete_hash;
        data->cutoff_sink = worker_sink;
        data->complete_hash = worker_hash;
        // After any whole-batch check of this batch was queued, so the unit waits for it.
        stream_batch_retired(owner, owned_hash, retired, owned_cutoffs, SPOT_CHECKER.submitted.load());
    } else {
        data->stream_prefixes += retired;
    }
#else
    data->stream_prefixes += retired;
#endif
    batch.words = 0;
#if ARU_GPU_EXPAND
    batch.expanded = false;
#endif
}

static u64 submit_shard_batch(PrecomputedData* data, u32 group, u32* flat, u32* mod9, u32 threepower) {
    if (data->fill_words[group] == 0) return 0;
    if (!data->shard_pipeline) data->shard_pipeline = new ShardPipeline(flat, mod9);
    auto& pipeline = *data->shard_pipeline;
    auto& batch = pipeline.slots[pipeline.next];
    retire_shard_batch(pipeline, batch, data);
    batch.initialize();
#if ARU_STREAM_CAPABLE
    batch.owner = data->stream_owner;
    if (batch.owner) stream_batch_opened(batch.owner);
#endif
    // Hand the filled buffer to the slot; search1 allocates a fresh one when needed.
    std::swap(batch.records, data->fill[group]);
    batch.words = data->fill_words[group];
    data->fill_words[group] = 0;
    batch.group = group;
    batch.threepower = threepower;
#if ARU_GPU_EXPAND
    batch.expanded = false;
#endif
    batch.sample_first = 0;
    batch.sample_count = 0;
    const u32 prefixes = batch.words / ARU_SHARD_WORDS;
#if ARU_PREFIX_CHECK_EVERY
    if (data->batch_ordinal % ARU_PREFIX_CHECK_EVERY == 0) {
        batch.sample_count = std::min(SAMPLED_PREFIXES, prefixes);
        std::uniform_int_distribution<u32> first(0, prefixes - batch.sample_count);
        batch.sample_first = first(data->prefix_rng);
    }
#endif
    batch.whole_check = (ARU_FORCE_SPOTCHECK && (data->batch_ordinal == 0 || ARU_FORCE_SPOTCHECK >= 2)) || data->dis(data->gen) == 1;
    ++data->batch_ordinal;
#if ARU_HOST_ONLY
    pipeline.next = (pipeline.next + 1) % pipeline.slots.size();
    return 1;
#endif
    CUDA_CHECK(cudaMemcpyAsync(batch.input, batch.records, batch.words * sizeof(u32),
                               cudaMemcpyHostToDevice, batch.stream));
    enqueue_shard_kernel(pipeline, batch, data);
    pipeline.next = (pipeline.next + 1) % pipeline.slots.size();
    if (pipeline.slots.size() == 1) retire_shard_batch(pipeline, batch, data);
    return 1;
}

#if ARU_GPU_EXPAND
// Hands the filled node buffer (data->expand_fill) to the next pipeline slot.
static u64 submit_expand_batch(PrecomputedData* data, u32* flat, u32* mod9) {
    if (data->expand_count == 0) return 0;
    if (!data->shard_pipeline) data->shard_pipeline = new ShardPipeline(flat, mod9);
    auto& pipeline = *data->shard_pipeline;
    auto& batch = pipeline.slots[pipeline.next];
    retire_shard_batch(pipeline, batch, data);
    batch.initialize();
    batch.initialize_expand();
#if ARU_STREAM_CAPABLE
    batch.owner = data->stream_owner;
    if (batch.owner) stream_batch_opened(batch.owner);
#endif
    std::swap(batch.node_records, data->expand_fill);
    batch.expanded = true;
    batch.nodes = data->expand_count;
    {   // The group segments share EXPAND_MAX_LEAVES records in proportion to the groups'
        // recent shares (at least 1/512 each), and the overflow segment takes the rest.
        // A batch has about half EXPAND_MAX_LEAVES leaves on average.
        double weight[16], sum = 0;
        for (u32 g = 0; g < 16; ++g) sum += weight[g] = std::max(data->expand_share[g], 1.0 / 512);
        u32 offset = 0;
        for (u32 g = 0; g < 16; ++g) {
            batch.segments.offset[g] = offset;
            batch.segments.cap[g] = u32(double(EXPAND_MAX_LEAVES) * weight[g] / sum);
            offset += batch.segments.cap[g];
        }
        batch.segments.offset[16] = offset;
        batch.segments.cap[16] = u32(EXPAND_LEAF_CAPACITY - offset);
    }
    batch.words = size_t(batch.nodes) * EXPAND_NODE_WORDS; // nonzero: the slot is in use
    data->expand_count = 0;
    batch.group = 0;
    batch.threepower = THREEPOWEROFFSET;
    batch.sample_first = 0;
    batch.sample_count = 0;
#if ARU_PREFIX_CHECK_EVERY
    if (data->batch_ordinal % ARU_PREFIX_CHECK_EVERY == 0) {
        // The leaf count is not known yet; about half the paths become leaves.
        batch.sample_count = SAMPLED_PREFIXES;
        std::uniform_int_distribution<u32> first(0, u32((u64(batch.nodes) << EXPAND_LEVELS) / 4));
        batch.sample_first = first(data->prefix_rng);
    }
#endif
    batch.whole_check = (ARU_FORCE_SPOTCHECK && (data->batch_ordinal == 0 || ARU_FORCE_SPOTCHECK >= 2)) || data->dis(data->gen) == 1;
    ++data->batch_ordinal;
    CUDA_CHECK(cudaMemcpyAsync(batch.d_nodes, batch.node_records, batch.words * sizeof(u32),
                               cudaMemcpyHostToDevice, batch.stream));
    enqueue_expand_batch(pipeline, batch, data);
    pipeline.next = (pipeline.next + 1) % pipeline.slots.size();
    if (pipeline.slots.size() == 1) retire_shard_batch(pipeline, batch, data);
    return 1;
}
#endif

static void finish_shard_case(PrecomputedData* data) {
    if (!data->shard_pipeline) return;
    auto& pipeline = *data->shard_pipeline;
    for (size_t i = 0; i < pipeline.slots.size(); ++i) {
        retire_shard_batch(pipeline, pipeline.slots[(pipeline.next + i) % pipeline.slots.size()], data);
    }
}

static void destroy_shard_pipeline(PrecomputedData* data) {
    delete data->shard_pipeline;
    data->shard_pipeline = nullptr;
    for (u32*& buffer : data->fill) {
        if (buffer) CUDA_CHECK(cudaFreeHost(buffer));
        buffer = nullptr;
    }
#if ARU_GPU_EXPAND
    if (data->expand_fill) CUDA_CHECK(cudaFreeHost(data->expand_fill));
    data->expand_fill = nullptr;
#endif
}
