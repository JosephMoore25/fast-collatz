#pragma once

#include "shard72_gpu.cuh"

constexpr size_t SHARD_BUFFER_WORDS = size_t(ARU_SHARD_WORDS) * BATCHSIZE;

// Whole-batch spot checks replay an entire batch on the CPU (about 2 s for 1M
// prefixes). They run on a background thread, so the worker that retired the batch
// keeps the GPU fed. A mismatch still stops the program with exit code 1.
struct SpotCheckJob {
    std::vector<u32> records;
    ShardRoot root;
    u32 group, threepower, gpu_hash;
};

struct SpotChecker {
    std::mutex mutex;
    std::condition_variable ready;
    std::deque<SpotCheckJob> jobs;
    std::thread thread;
    bool stopping = false;
    std::atomic<u64> completed{0};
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
            u32 reference = 0;
            for (size_t i = 0; i < job.records.size() / ARU_SHARD_WORDS; ++i) {
                const ShardPrefix prefix = decode_shard_prefix(job.records.data() + i * ARU_SHARD_WORDS, job.root);
                const u128 number = u128(prefix.lo) | (u128(prefix.mid) << 32) | (u128(prefix.hi) << 64);
                reference ^= search2(prefix.base, job.threepower, number, &scratch, job.group);
            }
            if (reference != job.gpu_hash) {
                fprintf(stderr, "Shard whole-batch spot check failed: group %u, CPU %08X, GPU %08X\n",
                        job.group, reference, job.gpu_hash);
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
    std::array<u32, HASH_WORDS + 1> pageable_output{};
    // Pinned records of the batch on the GPU, taken from PrecomputedData::fill on submit.
    u32* records = nullptr;
    size_t words = 0;
    u32 group = 0;
    u32 threepower = 0;
    u32 sample_first = 0;
    u32 sample_count = 0;
    bool whole_check = false;

    u32* host_output() {
        return pinned_output ? pinned_output : pageable_output.data();
    }

    void initialize() {
        if (stream) return;
        CUDA_CHECK(cudaStreamCreateWithFlags(&stream, cudaStreamNonBlocking));
        CUDA_CHECK(cudaMalloc(&input, SHARD_BUFFER_WORDS * sizeof(u32)));
        CUDA_CHECK(cudaMalloc(&output, sizeof(pageable_output)));
        CUDA_CHECK(cudaMalloc(&cutoffs, size_t(capacity) * sizeof(ShardStart)));
        if constexpr (ARU_SHARD_SLOTS > 1) {
            CUDA_CHECK(cudaMallocHost(&pinned_output, sizeof(pageable_output)));
        }
    }

    ~ShardBatch() {
        if (!stream) return;
        CUDA_CHECK(cudaStreamDestroy(stream));
        if (records) CUDA_CHECK(cudaFreeHost(records));
        if (pinned_output) CUDA_CHECK(cudaFreeHost(pinned_output));
        CUDA_CHECK(cudaFree(cutoffs));
        CUDA_CHECK(cudaFree(output));
        CUDA_CHECK(cudaFree(input));
    }
};

struct ShardPipeline {
    std::array<ShardBatch, ARU_SHARD_SLOTS> slots;
    size_t next = 0;
    u32* flat;
    u32* mod9;
};

#ifndef ARU_SHARD_WAVES
#define ARU_SHARD_WAVES 1 // persistent blocks per launch, in units of a full GPU
#endif
// Blocks that fit on the GPU at once, times ARU_SHARD_WAVES. Every block loads the jump
// table into shared memory once and then loops over prefixes.
static u32 shard_grid_limit() {
    static const u32 limit = [] {
        CUDA_CHECK(cudaFuncSetAttribute(shard72_kernel, cudaFuncAttributeMaxDynamicSharedMemorySize,
                                        int(SHARD_DYNAMIC_SMEM)));
        int device = 0, sms = 0, per_sm = 0;
        CUDA_CHECK(cudaGetDevice(&device));
        CUDA_CHECK(cudaDeviceGetAttribute(&sms, cudaDevAttrMultiProcessorCount, device));
        CUDA_CHECK(cudaOccupancyMaxActiveBlocksPerMultiprocessor(&per_sm, shard72_kernel, ARU_THREADS,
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
    const u128 power = THREEPOWERS[batch.threepower];
    CUDA_CHECK(cudaMemsetAsync(batch.output, 0, sizeof(batch.pageable_output), batch.stream));
    shard72_kernel<<<blocks, ARU_THREADS, SHARD_DYNAMIC_SMEM, batch.stream>>>(
        pipeline.flat, pipeline.mod9, batch.input, {data->shard_base, data->shard_depth},
        batch.group, prefixes, TABLES.magicnumbers[batch.group],
        make_uint3(u32(power), u32(power >> 32), u32(power >> 64)), batch.output,
        batch.sample_first, batch.sample_count, batch.cutoffs, batch.capacity, D_JUMP);
    CUDA_CHECK(cudaGetLastError());
    CUDA_CHECK(cudaMemcpyAsync(batch.host_output(), batch.output, sizeof(batch.pageable_output),
                               cudaMemcpyDeviceToHost, batch.stream));
}

static u32 shard_reference(PrecomputedData* data, const ShardBatch& batch, u32 index) {
    const ShardPrefix prefix = decode_shard_prefix(batch.records + size_t(index) * ARU_SHARD_WORDS,
                                                   {data->shard_base, data->shard_depth});
    const u128 number = u128(prefix.lo) | (u128(prefix.mid) << 32) | (u128(prefix.hi) << 64);
    data->report_cutoffs = false;
    const u32 result = search2(prefix.base, batch.threepower, number, data, batch.group);
    data->report_cutoffs = true;
    return result;
}

static void retire_shard_batch(ShardPipeline& pipeline, ShardBatch& batch, PrecomputedData* data) {
    if (batch.words == 0) return;
    CUDA_CHECK(cudaStreamSynchronize(batch.stream));
    const u32* output = batch.host_output();
    u32 cutoff_count = output[HASH_WORDS];
    if (cutoff_count > batch.capacity) {
        // The counter survives saturation. Commit only after the same input
        // has been rerun with enough room for every record.
        const u32 expected = cutoff_count;
        CUDA_CHECK(cudaFree(batch.cutoffs));
        batch.capacity = cutoff_count;
        CUDA_CHECK(cudaMalloc(&batch.cutoffs, size_t(batch.capacity) * sizeof(ShardStart)));
        enqueue_shard_kernel(pipeline, batch, data);
        CUDA_CHECK(cudaStreamSynchronize(batch.stream));
        cutoff_count = output[HASH_WORDS];
        if (cutoff_count != expected) {
            fprintf(stderr, "Shard cutoff count changed on retry\n");
            std::exit(EXIT_FAILURE);
        }
        ++data->shard_retries;
    }
    u32 hash = 0;
    for (u32 i = 0; i < HASHTABLESIZE; ++i) hash ^= output[i];

    for (u32 i = 0; i < batch.sample_count; ++i) {
        const u32 index = batch.sample_first + i;
        const u32 cpu = shard_reference(data, batch, index);
        if (cpu != output[HASHTABLESIZE + i]) {
            fprintf(stderr, "Shard prefix spot check failed: group %u, index %u, CPU %08X, GPU %08X\n",
                    batch.group, index, cpu, output[HASHTABLESIZE + i]);
            std::exit(EXIT_FAILURE);
        }
    }
    if (batch.whole_check) {
        // Copy the records (the pinned buffer is about to be reused) and check later.
        SPOT_CHECKER.submit({std::vector<u32>(batch.records, batch.records + batch.words),
                             {data->shard_base, data->shard_depth},
                             batch.group, batch.threepower, hash});
        ++data->spot_check_count;
    }
    data->prefix_check_count += batch.sample_count;

    if (cutoff_count) {
        std::vector<ShardStart> starts(cutoff_count);
        CUDA_CHECK(cudaMemcpy(starts.data(), batch.cutoffs, starts.size() * sizeof(ShardStart),
                              cudaMemcpyDeviceToHost));
        for (ShardStart start : starts) printf("%X%08X%08X\n", start.hi, start.mid, start.lo);
    }
    data->complete_hash ^= hash;
    batch.words = 0;
}

static u64 submit_shard_batch(PrecomputedData* data, u32 group, u32* flat, u32* mod9, u32 threepower) {
    if (data->fill_words[group] == 0) return 0;
    if (!data->shard_pipeline) data->shard_pipeline = new ShardPipeline{{}, 0, flat, mod9};
    auto& pipeline = *data->shard_pipeline;
    auto& batch = pipeline.slots[pipeline.next];
    retire_shard_batch(pipeline, batch, data);
    batch.initialize();
    // Hand the filled buffer to the slot; search1 allocates a fresh one when needed.
    std::swap(batch.records, data->fill[group]);
    batch.words = data->fill_words[group];
    data->fill_words[group] = 0;
    batch.group = group;
    batch.threepower = threepower;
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
    batch.whole_check = (ARU_FORCE_SPOTCHECK && data->batch_ordinal == 0) || data->dis(data->gen) == 1;
    ++data->batch_ordinal;
    CUDA_CHECK(cudaMemcpyAsync(batch.input, batch.records, batch.words * sizeof(u32),
                               cudaMemcpyHostToDevice, batch.stream));
    enqueue_shard_kernel(pipeline, batch, data);
    pipeline.next = (pipeline.next + 1) % pipeline.slots.size();
    if constexpr (ARU_SHARD_SLOTS == 1) retire_shard_batch(pipeline, batch, data);
    return 1;
}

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
}
