// Fault injection for certificate files: copies IN to OUT with one record changed, to test
// that tools/cert_check.cpp rejects it. Prints what it changed.
//
//   cert_tamper IN OUT MODE SEED
//
// MODE: drop-class      remove a class record (a gap)
//       dup-class       repeat a class record (an overlap)
//       drop-prefix     remove a prefix record (a gap of 2^10 starts)
//       sibling         move a class record to its sibling class (a gap and an overlap)
//       move-pair       sibling, and also drop the sibling's own record (counts still add up)
//       rule            give a class record another rule
//       unlist          remove one listed start from a prefix record (claims the sieve closed it)
//       fewer-steps     one listed start stops one jump (13 steps) earlier
//       more-steps      one listed start runs one jump longer
//       exit            change one listed start's exit rule
//       swap-suffix     give one listed start's witness to another start of the same prefix
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <random>
#include <string>
#include <vector>

using u32 = std::uint32_t;
using u64 = std::uint64_t;

struct Rec { size_t chunk, pos, len; };

int main(int argc, char** argv) {
    if (argc != 5) { fprintf(stderr, "usage: cert_tamper IN OUT MODE SEED\n"); return 2; }
    const std::string mode = argv[3];
    std::mt19937_64 rng(strtoull(argv[4], nullptr, 0));
    FILE* in = fopen(argv[1], "rb");
    if (!in) return 2;
    std::vector<std::vector<u32>> chunks; // chunk 0 is the header
    for (;;) {
        u32 n;
        if (fread(&n, 4, 1, in) != 1) break;
        chunks.emplace_back(n);
        if (fread(chunks.back().data(), 4, n, in) != n) return 2;
    }
    fclose(in);
    std::vector<Rec> classes, prefixes, listed_prefixes;
    for (size_t c = 1; c < chunks.size(); ++c) {
        const auto& w = chunks[c];
        for (size_t p = 0; p < w.size();) {
            const u32 type = w[p] & 0xff;
            const size_t len = type == 1 ? 3 : 3 + (w[p] >> 16);
            (type == 1 ? classes : prefixes).push_back({c, p, len});
            if (type == 2 && (w[p] >> 16) >= 2) listed_prefixes.push_back({c, p, len});
            p += len;
        }
    }
    auto pick = [&](std::vector<Rec>& v) -> Rec {
        if (v.empty()) { fprintf(stderr, "no record to change\n"); std::exit(2); }
        return v[rng() % v.size()];
    };
    auto erase = [&](const Rec& r) {
        auto& w = chunks[r.chunk];
        w.erase(w.begin() + r.pos, w.begin() + r.pos + r.len);
    };
    auto describe_class = [&](const Rec& r) {
        const auto& w = chunks[r.chunk];
        const u64 res = u64(w[r.pos + 1]) | (u64(w[r.pos + 2]) << 32);
        printf("class k=%u r=0x%llx rule=%u", (w[r.pos] >> 8) & 0xff, (unsigned long long)res, w[r.pos] >> 16);
    };
    if (mode == "drop-class" || mode == "dup-class" || mode == "sibling" || mode == "move-pair" || mode == "rule") {
        Rec r = pick(classes);
        auto& w = chunks[r.chunk];
        printf("%s: ", mode.c_str());
        describe_class(r);
        const u32 k = (w[r.pos] >> 8) & 0xff;
        if (mode == "drop-class") erase(r);
        else if (mode == "dup-class") w.insert(w.begin() + r.pos, w.begin() + r.pos, w.begin() + r.pos + 3);
        else if (mode == "rule") {
            const u32 rule = w[r.pos] >> 16, other = rule % 3 + 1;
            w[r.pos] = (w[r.pos] & 0xffff) | (other << 16);
            printf(" -> rule %u", other);
        } else {
            u64 res = u64(w[r.pos + 1]) | (u64(w[r.pos + 2]) << 32);
            const u64 sib = res ^ (u64(1) << (k - 1));
            w[r.pos + 1] = u32(sib);
            w[r.pos + 2] = u32(sib >> 32);
            printf(" -> r=0x%llx", (unsigned long long)sib);
            if (mode == "move-pair") {
                // Also remove a record that sits at or inside the sibling, so the record and
                // start counts stay plausible.
                for (const Rec& o : classes) {
                    if (o.chunk == r.chunk && o.pos == r.pos) continue;
                    const auto& v = chunks[o.chunk];
                    const u32 ko = (v[o.pos] >> 8) & 0xff;
                    const u64 ro = u64(v[o.pos + 1]) | (u64(v[o.pos + 2]) << 32);
                    if (ko >= k && (ro & ((u64(1) << k) - 1)) == sib) {
                        printf("; dropped the sibling's record k=%u r=0x%llx", ko, (unsigned long long)ro);
                        erase(o);
                        break;
                    }
                }
            }
        }
    } else if (mode == "drop-prefix") {
        Rec r = pick(prefixes);
        const auto& w = chunks[r.chunk];
        printf("drop-prefix: base=0x%llx with %u listed starts",
               (unsigned long long)(u64(w[r.pos + 1]) | (u64(w[r.pos + 2]) << 32)), w[r.pos] >> 16);
        erase(r);
    } else {
        Rec r = pick(listed_prefixes);
        auto& w = chunks[r.chunk];
        const u32 count = w[r.pos] >> 16;
        const u32 i = u32(rng() % count);
        u32& s = w[r.pos + 3 + i];
        const u32 suffix = s & 1023, exit = (s >> 10) & 7, steps = s >> 13;
        printf("%s: base=0x%llx suffix=%u exit=%u steps=%u", mode.c_str(),
               (unsigned long long)(u64(w[r.pos + 1]) | (u64(w[r.pos + 2]) << 32)), suffix, exit, steps);
        if (mode == "unlist") {
            w.erase(w.begin() + r.pos + 3 + i);
            w[r.pos] = (w[r.pos] & 0xffff) | ((count - 1) << 16);
        } else if (mode == "fewer-steps") {
            if (steps < 13) { printf(" (too few steps to change)\n"); return 3; }
            s = (s & 0x1fff) | ((steps - 13) << 13);
        } else if (mode == "more-steps") {
            s = (s & 0x1fff) | ((steps + 13) << 13);
        } else if (mode == "exit") {
            const u32 other = (exit + 1) % 3; // descent -> J2 -> OEE -> descent
            s = (s & ~(7u << 10)) | (other << 10);
            printf(" -> exit %u", other);
        } else if (mode == "swap-suffix") {
            // Find a suffix of this prefix that is not listed and hand it this witness.
            std::vector<bool> used(1024);
            for (u32 j = 0; j < count; ++j) used[w[r.pos + 3 + j] & 1023] = true;
            u32 other = suffix;
            for (u32 t = 0; t < 4096 && (other == suffix || used[other]); ++t) other = u32(rng() % 1024);
            if (used[other]) { printf(" (no free suffix)\n"); return 3; }
            s = (s & ~1023u) | other;
            printf(" -> suffix %u", other);
        } else {
            fprintf(stderr, "unknown mode %s\n", mode.c_str());
            return 2;
        }
    }
    printf("\n");
    FILE* out = fopen(argv[2], "wb");
    for (const auto& w : chunks) {
        const u32 n = u32(w.size());
        fwrite(&n, 4, 1, out);
        fwrite(w.data(), 4, n, out);
    }
    fclose(out);
    return 0;
}
