#pragma once

// Reorder whole input records within a single odd-count group and batch.
// On B=24, one bucket spans a 512-byte region of the lookahead bitvector.
static void order_by_lookahead(std::vector<u32>& records, std::vector<u32>& scratch, u32 magic) {
    constexpr size_t record_words = 8;
    constexpr unsigned bucket_bits = 12;
    constexpr size_t bucket_count = 1u << bucket_bits;
    constexpr u32 index_mask = (1u << STEPSIZEINITIAL) - 1;
    constexpr unsigned bucket_shift = STEPSIZEINITIAL - bucket_bits;
    if (records.size() < 1024 * record_words) {
        return;
    }

    const auto key = [magic](u32 number_low) {
        return ((magic * number_low) & index_mask) >> bucket_shift;
    };
    std::array<size_t, bucket_count> offsets{};
    for (size_t source = 0; source < records.size(); source += record_words) {
        ++offsets[key(records[source + 4])];
    }
    size_t offset = 0;
    for (auto& count : offsets) {
        const size_t size = count;
        count = offset;
        offset += size;
    }
    scratch.resize(records.size());
    for (size_t source = 0; source < records.size(); source += record_words) {
        const size_t target = offsets[key(records[source + 4])]++ * record_words;
        std::copy_n(records.data() + source, record_words, scratch.data() + target);
    }
    records.swap(scratch);
}
