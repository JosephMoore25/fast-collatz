#pragma once

#include "shard72_gpu.cuh"

struct ShardBatch {
    cudaStream_t stream = nullptr;
    u32* input = nullptr;
    u32* output = nullptr;
    ShardStart* cutoffs = nullptr;
    u32* pinned_input = nullptr;
    u32* pinned_output = nullptr;
    u32 capacity = ARU_SHARD_CUTOFF_CAPACITY;
    std::array<u32, HASH_WORDS + 1> pageable_output{};
    std::vector<u32> records;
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
        constexpr size_t input_bytes = size_t(ARU_SHARD_WORDS) * BATCHSIZE * sizeof(u32);
        CUDA_CHECK(cudaMalloc(&input, input_bytes));
        CUDA_CHECK(cudaMalloc(&output, sizeof(pageable_output)));
        CUDA_CHECK(cudaMalloc(&cutoffs, size_t(capacity) * sizeof(ShardStart)));
        if constexpr (ARU_SHARD_SLOTS > 1) {
            CUDA_CHECK(cudaMallocHost(&pinned_input, input_bytes));
            CUDA_CHECK(cudaMallocHost(&pinned_output, sizeof(pageable_output)));
        }
    }

    ~ShardBatch() {
        if (!stream) return;
        CUDA_CHECK(cudaStreamDestroy(stream));
        if (pinned_input) CUDA_CHECK(cudaFreeHost(pinned_input));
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

static void enqueue_shard_kernel(ShardPipeline& pipeline, ShardBatch& batch, PrecomputedData* data) {
    const u32 prefixes = batch.records.size() / ARU_SHARD_WORDS;
    const u32 threads = prefixes * (ARU_SHARD_KERNEL ? 32 : 1);
    const u32 blocks = (threads + ARU_THREADS - 1) / ARU_THREADS;
    const u128 power = THREEPOWERS[batch.threepower];
    CUDA_CHECK(cudaMemsetAsync(batch.output, 0, sizeof(batch.pageable_output), batch.stream));
    shard72_kernel<<<blocks, ARU_THREADS, 0, batch.stream>>>(
        pipeline.flat, pipeline.mod9, batch.input, {data->shard_base, data->shard_depth},
        batch.group, prefixes, data->magicnumbers[batch.group],
        make_uint3(u32(power), u32(power >> 32), u32(power >> 64)), batch.output,
        batch.sample_first, batch.sample_count, batch.cutoffs, batch.capacity);
    CUDA_CHECK(cudaGetLastError());
    CUDA_CHECK(cudaMemcpyAsync(batch.host_output(), batch.output, sizeof(batch.pageable_output),
                               cudaMemcpyDeviceToHost, batch.stream));
}

static u32 shard_reference(PrecomputedData* data, const ShardBatch& batch, u32 index) {
    const ShardPrefix prefix = decode_shard_prefix(batch.records.data() + size_t(index) * ARU_SHARD_WORDS,
                                                   {data->shard_base, data->shard_depth});
    const u128 number = u128(prefix.lo) | (u128(prefix.mid) << 32) | (u128(prefix.hi) << 64);
    data->report_cutoffs = false;
    const u32 result = search2(prefix.base, batch.threepower, number, data, batch.group);
    data->report_cutoffs = true;
    return result;
}

static void retire_shard_batch(ShardPipeline& pipeline, ShardBatch& batch, PrecomputedData* data) {
    if (batch.records.empty()) return;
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
        u32 reference = 0;
        for (size_t i = 0; i < batch.records.size() / ARU_SHARD_WORDS; ++i) {
            reference ^= shard_reference(data, batch, i);
        }
        if (reference != hash) {
            fprintf(stderr, "Shard whole-batch spot check failed\n");
            std::exit(EXIT_FAILURE);
        }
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
    batch.records.clear();
}

static u64 submit_shard_batch(PrecomputedData* data, u32 group, u32* flat, u32* mod9, u32 threepower) {
    auto& records = data->bigpairvector2[group];
    if (records.empty()) return 0;
    if (!data->shard_pipeline) data->shard_pipeline = new ShardPipeline{{}, 0, flat, mod9};
    auto& pipeline = *data->shard_pipeline;
    auto& batch = pipeline.slots[pipeline.next];
    retire_shard_batch(pipeline, batch, data);
    batch.initialize();
    records.swap(batch.records);
    batch.group = group;
    batch.threepower = threepower;
    batch.sample_first = 0;
    batch.sample_count = 0;
    const u32 prefixes = batch.records.size() / ARU_SHARD_WORDS;
#if ARU_PREFIX_CHECK_EVERY
    if (data->batch_ordinal % ARU_PREFIX_CHECK_EVERY == 0) {
        static std::mt19937 prefix_rng(196608u);
        batch.sample_count = std::min(SAMPLED_PREFIXES, prefixes);
        std::uniform_int_distribution<u32> first(0, prefixes - batch.sample_count);
        batch.sample_first = first(prefix_rng);
    }
#endif
    batch.whole_check = (ARU_FORCE_SPOTCHECK && data->batch_ordinal == 0) || dis(gen) == 1;
    ++data->batch_ordinal;
    const size_t bytes = batch.records.size() * sizeof(u32);
    const u32* source = batch.records.data();
    if (batch.pinned_input) {
        std::memcpy(batch.pinned_input, source, bytes);
        source = batch.pinned_input;
    }
    CUDA_CHECK(cudaMemcpyAsync(batch.input, source, bytes, cudaMemcpyHostToDevice, batch.stream));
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
}
