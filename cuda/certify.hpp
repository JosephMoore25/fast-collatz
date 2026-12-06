#pragma once
// ARU_CERTIFY=1: the program writes a certificate stream that tools/cert_check.cpp checks
// without trusting this program's sieves, tables or kernels. CERTIFY.md has the format
// and the statement being certified. Included by collatz_cudav7.cu after PrecomputedData.
//
// COLLATZ_CERT=path writes the stream to path; without it the stream is only counted and
// digested (to measure the cost of producing it without the cost of storing it).
// COLLATZ_CERT_ROOT=0 leaves out the two root classes (0 mod 2, 1 mod 4) that the case
// line "3 2 2 9 1 0" does not cover; only whole-range case files should include them.
// COLLATZ_CERT_OFF=1 turns emission off in a certify build (to time the kernel changes alone).
// ARU_CERTIFY_STEPS=0: the GPU does not count steps; each step-3 start is listed without a
// step count (STEP_MAX) and the checker searches its path for the first closing relation.
// COLLATZ_CERT_GPU=1: tools/cert_gpu.cuh checks every start of every GPU prefix in device
// memory after each batch, and the stream keeps only the structural layer (class records,
// and one 3-word REC_PREFIX_GPU record per GPU prefix, for coverage). COLLATZ_CERT_GPU=2
// checks on the GPU and also writes the full per-start stream (to compare with cert_check).
// The program exits with code 1 if the GPU check rejects anything.

#include <mutex>

// A wide build's windows reach 2^118, so its on-device checker works in 192 bits.
#if ARU_WIDE && !defined(CERT_WIDE)
#define CERT_WIDE 1
#endif
#include "tools/cert_gpu.cuh"

#ifndef ARU_CERTIFY_STEPS
#define ARU_CERTIFY_STEPS 1
#endif
// ARU_CERT_SEGMENTS=1 (default): each persistent warp writes into its own segment of the
// batch's certificate buffer, with no atomics. 0: one atomic per prefix on a shared counter.
#ifndef ARU_CERT_SEGMENTS
#define ARU_CERT_SEGMENTS 1
#endif

namespace cert {

constexpr u32 VERSION = 1;
constexpr u32 REC_LEAF = 1;   // a class n = r mod 2^k closed by a rule
constexpr u32 REC_PREFIX = 2; // a depth-M class, its 2^10 starts closed one by one
constexpr u32 REC_PREFIX_GPU = 3; // a depth-M class whose starts the GPU checker checked
constexpr u32 RULE_DESCENT = 1, RULE_PM = 2, RULE_OEE = 3;
// Exit codes of a start that ran in step 3.
constexpr u32 EXIT_DESCENT = 0, EXIT_J2 = 1, EXIT_OEE = 2, EXIT_WINDOW = 3, EXIT_CUTOFF = 4;
constexpr u32 STEP_BITS = 19;
constexpr u32 STEP_MAX = (1u << STEP_BITS) - 1;

__host__ __device__ inline u32 pack(u32 suffix, u32 code, u32 steps) {
    return suffix | (code << 10) | ((steps < STEP_MAX ? steps : STEP_MAX) << 13);
}

// SHA-256 of the stream, so a run can commit to exactly what it wrote.
struct Sha256 {
    u32 h[8] = {0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19};
    unsigned char buf[64];
    u64 total = 0;
    static u32 rotr(u32 x, u32 n) { return (x >> n) | (x << (32 - n)); }
    void block(const unsigned char* p) {
        static const u32 k[64] = {
            0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
            0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
            0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
            0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
            0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
            0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
            0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
            0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2};
        u32 w[64];
        for (int i = 0; i < 16; i++) w[i] = u32(p[4 * i]) << 24 | u32(p[4 * i + 1]) << 16 | u32(p[4 * i + 2]) << 8 | p[4 * i + 3];
        for (int i = 16; i < 64; i++) {
            const u32 s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
            const u32 s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
            w[i] = w[i - 16] + s0 + w[i - 7] + s1;
        }
        u32 a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
        for (int i = 0; i < 64; i++) {
            const u32 t1 = hh + (rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25)) + ((e & f) ^ (~e & g)) + k[i] + w[i];
            const u32 t2 = (rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22)) + ((a & b) ^ (a & c) ^ (b & c));
            hh = g; g = f; f = e; e = d + t1; d = c; c = b; b = a; a = t1 + t2;
        }
        h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e; h[5] += f; h[6] += g; h[7] += hh;
    }
    void update(const void* data, size_t n) {
        const unsigned char* p = static_cast<const unsigned char*>(data);
        while (n > 0) {
            const size_t used = total % 64, take = std::min(n, 64 - used);
            std::memcpy(buf + used, p, take);
            total += take; p += take; n -= take;
            if (total % 64 == 0) block(buf);
        }
    }
    void digest(unsigned char out[32]) const {
        Sha256 c = *this;
        const u64 bits = c.total * 8;
        const unsigned char pad = 0x80, zero = 0;
        c.update(&pad, 1);
        while (c.total % 64 != 56) c.update(&zero, 1);
        unsigned char len[8];
        for (int i = 0; i < 8; i++) len[i] = u8(bits >> (56 - 8 * i));
        c.update(len, 8);
        for (int i = 0; i < 8; i++)
            for (int j = 0; j < 4; j++) out[4 * i + j] = u8(c.h[i] >> (24 - 8 * j));
    }
    std::string hex() {
        Sha256 c = *this;
        const u64 bits = c.total * 8;
        const unsigned char pad = 0x80, zero = 0;
        c.update(&pad, 1);
        while (c.total % 64 != 56) c.update(&zero, 1);
        unsigned char len[8];
        for (int i = 0; i < 8; i++) len[i] = u8(bits >> (56 - 8 * i));
        c.update(len, 8);
        char out[65];
        for (int i = 0; i < 8; i++) snprintf(out + 8 * i, 9, "%08x", c.h[i]);
        return out;
    }
};

struct Stats {
    u64 leaves[4] = {};    // by rule
    u64 prefixes = 0, cpu_prefixes = 0, survivors = 0, exits[8] = {};
    u64 words = 0;
};

// The stream's digest has two levels: each chunk (its word count, then its words) has its
// own SHA-256, which the worker computes outside the lock, and the stream digest is the
// SHA-256 of the chunk digests in file order (the header first).
static void chunk_digest(const u32* words, u32 count, unsigned char out[32]) {
    Sha256 s;
    s.update(&count, 4);
    s.update(words, size_t(count) * 4);
    s.digest(out);
}

struct Sink {
    std::mutex mutex;
    FILE* file = nullptr;
    Sha256 sha; // over the chunk digests
    Stats stats;
    bool enabled = false;
    bool discard = false; // COLLATZ_CERT_DISCARD=1: the GPU writes every word, the host drops them
    // Takes a worker's buffered records (a chunk: word count, then the words).
    void flush(std::vector<u32>& words, const Stats& local) {
        if (words.empty() && local.words == 0) return;
        const u32 count = u32(words.size());
        unsigned char d[32];
        if (count) chunk_digest(words.data(), count, d);
        std::lock_guard<std::mutex> lock(mutex);
        if (count) {
            sha.update(d, 32);
            if (file && (fwrite(&count, 4, 1, file) != 1 || fwrite(words.data(), 4, count, file) != count)) {
                fprintf(stderr, "Writing the certificate failed\n");
                std::exit(EXIT_FAILURE);
            }
        }
        for (int i = 0; i < 4; i++) stats.leaves[i] += local.leaves[i];
        for (int i = 0; i < 8; i++) stats.exits[i] += local.exits[i];
        stats.prefixes += local.prefixes;
        stats.cpu_prefixes += local.cpu_prefixes;
        stats.survivors += local.survivors;
        stats.words += local.words + (count ? 1 : 0);
        words.clear();
    }
};
static Sink SINK;
static int GPU_CHECK = 0;      // COLLATZ_CERT_GPU
static certgpu::Spec GPU_SPEC; // the claim's parameters, for the GPU checker

// Per worker: records waiting for the sink.
struct Buffer {
    std::vector<u32> words;
    Stats stats;
    void maybe_flush() {
        if (words.size() >= (1u << 20)) { stats.words = words.size(); SINK.flush(words, stats); stats = Stats{}; }
    }
    void flush() { stats.words = words.size(); SINK.flush(words, stats); stats = Stats{}; }
    void leaf(u32 k, u64 r, u32 rule) {
        if (!SINK.enabled) return;
        words.insert(words.end(), {REC_LEAF | (k << 8) | (rule << 16), u32(r), u32(r >> 32)});
        ++stats.leaves[rule];
        maybe_flush();
    }
    // A GPU prefix whose starts tools/cert_gpu.cuh checked in device memory.
    void prefix_checked(u32 group, u64 base) {
        if (!SINK.enabled) return;
        words.insert(words.end(), {REC_PREFIX_GPU | (group << 8), u32(base), u32(base >> 32)});
        ++stats.prefixes;
        maybe_flush();
    }
    // survivors: packed (suffix, exit, steps) of the starts that ran in step 3.
    void prefix(u32 group, u64 base, const u32* survivors, u32 count) {
        if (!SINK.enabled) return;
        words.insert(words.end(), {REC_PREFIX | (group << 8) | (count << 16), u32(base), u32(base >> 32)});
        words.insert(words.end(), survivors, survivors + count);
        ++stats.prefixes;
        if (group >= 16) ++stats.cpu_prefixes;
        stats.survivors += count;
        for (u32 i = 0; i < count; ++i) ++stats.exits[(survivors[i] >> 10) & 7];
        maybe_flush();
    }
};

// The header: what is claimed and under which parameters (CERTIFY.md).
static void open(u128 start) {
    if (!std::getenv("COLLATZ_CERT_OFF")) SINK.enabled = true;
    SINK.discard = std::getenv("COLLATZ_CERT_DISCARD") != nullptr;
    if (const char* g = std::getenv("COLLATZ_CERT_GPU")) GPU_CHECK = atoi(g);
    GPU_SPEC = certgpu::Spec{};
    GPU_SPEC.S = start;
    GPU_SPEC.M = MAXBITSINITIAL;
    GPU_SPEC.K = ARU_JUMP_BITS;
    GPU_SPEC.wshift = ARU_WINDOW_SHIFT;
    GPU_SPEC.offset = THREEPOWEROFFSET;
    for (u32 g = 0; g < 16; ++g) GPU_SPEC.B[g] = lookahead_bits(g);
    if (const char* path = std::getenv("COLLATZ_CERT")) {
        SINK.file = std::fopen(path, "wb");
        if (!SINK.file) { fprintf(stderr, "COLLATZ_CERT=%s: cannot open\n", path); std::exit(EXIT_FAILURE); }
    }
    std::vector<u32> h = {0x4c4c4f43u, 0x54524543u /* "COLLCERT" */, VERSION, MAXBITS, MAXBITSINITIAL,
                          ARU_JUMP_BITS, CUTOFFPOWER, PREIMAGE_MOD, ARU_MERGE_EXITS, ARU_WINDOW_SHIFT,
                          THREEPOWEROFFSET, u32(start), u32(start >> 32), u32(start >> 64), u32(start >> 96)};
    for (u32 g = 0; g < 16; ++g) h.push_back(lookahead_bits(g));
    const u32 count = u32(h.size());
    unsigned char d[32];
    chunk_digest(h.data(), count, d);
    SINK.sha.update(d, 32);
    if (SINK.file) { fwrite(&count, 4, 1, SINK.file); fwrite(h.data(), 4, h.size(), SINK.file); }
}

// Returns false if the GPU check rejected anything.
static bool close() {
    if (SINK.file) std::fclose(SINK.file);
    const Stats& s = SINK.stats;
    fprintf(stderr, "Certificate: %" PRIu64 " words (%.1f MiB), %" PRIu64 " leaves (descent %" PRIu64 ", PM %" PRIu64
                    ", OEE %" PRIu64 "), %" PRIu64 " prefixes (%" PRIu64 " CPU), %" PRIu64 " step-3 starts "
                    "(descent %" PRIu64 ", J2 %" PRIu64 ", OEE %" PRIu64 ", window %" PRIu64 ", cutoff %" PRIu64 ").\n",
            s.words, s.words * 4.0 / (1 << 20), s.leaves[1] + s.leaves[2] + s.leaves[3], s.leaves[1], s.leaves[2],
            s.leaves[3], s.prefixes, s.cpu_prefixes, s.survivors, s.exits[0], s.exits[1], s.exits[2], s.exits[3],
            s.exits[4]);
    fprintf(stderr, "Certificate SHA-256 = %s.\n", SINK.sha.hex().c_str());
    return GPU_CHECK && SINK.enabled ? certgpu::report() : true;
}

} // namespace cert
