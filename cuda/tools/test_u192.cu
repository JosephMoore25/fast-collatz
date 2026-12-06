// Differential test of tools/cert_u192.hpp on the GPU and the host. Every operation runs in
// a kernel and on the host; the program prints the operands and the GPU's results, which
// tools/test_u192.py recomputes with Python integers mod 2^192, and reports on stderr how
// many results differ between GPU and host.
//   nvcc -std=c++17 -O3 -arch=sm_120 -o test_u192 tools/test_u192.cu
//   ./test_u192 1000000 | python3 tools/test_u192.py
#include "cert_u192.hpp"

#include <cuda_runtime.h>

#include <cinttypes>
#include <cstdio>
#include <cstdlib>
#include <vector>

using u64 = std::uint64_t;
using u32 = std::uint32_t;

struct Case { u192 a, b; u32 sh, m; u64 h; };
constexpr int WIDE_RESULTS = 14; // u192 results per case
constexpr int SMALL_RESULTS = 15; // u64 results per case
struct Result { u192 w[WIDE_RESULTS]; u64 s[SMALL_RESULTS]; };

__host__ __device__ void compute(const Case& c, Result& r) {
    const u192 a = c.a, b = c.b;
    r.w[0] = a + b; r.w[1] = a - b; r.w[2] = a * b; r.w[3] = -a; r.w[4] = ~a;
    r.w[5] = a & b; r.w[6] = a | b; r.w[7] = a ^ b; r.w[8] = a >> c.sh; r.w[9] = a << c.sh;
    if (b == u192(0)) { r.w[10] = u192(0); r.w[11] = u192(0); }
    else { r.w[10] = a / b; r.w[11] = a % b; }
    r.w[12] = u192_mul_small(a, c.m); r.w[13] = u192_mul_u64_add(a, c.h, b);
    r.s[0] = a < b; r.s[1] = a <= b; r.s[2] = a > b; r.s[3] = a >= b; r.s[4] = a == b; r.s[5] = a != b;
    r.s[6] = a == u192(0) ? 999u : u192_ctz(a);
    r.s[7] = u192_mod<3>(a); r.s[8] = u192_mod<9>(a); r.s[9] = u192_mod<81>(a); r.s[10] = u192_mod<5>(a);
    r.s[11] = bool(a); r.s[12] = u64(a); r.s[13] = unsigned(a);
    u192 inc = a; ++inc; r.s[14] = inc == a + u192(1);
}

__global__ void kernel(const Case* cs, Result* rs, int n) {
    const int i = blockIdx.x * blockDim.x + threadIdx.x;
    if (i < n) compute(cs[i], rs[i]);
}

static u64 rng(u64& s) { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s; }
// Every size, values next to word boundaries, all-ones patterns and small values.
static u192 value(u64& s) {
    u192 v = u192::from_words(rng(s), rng(s), rng(s));
    const unsigned kind = unsigned(rng(s) % 6), bits = unsigned(rng(s) % 193);
    if (kind == 0) v = v >> (192 - bits);
    else if (kind == 1) v = (u192(1) << bits) + u192(rng(s) % 5) - u192(2);
    else if (kind == 2) v = ((u192(1) << bits) - u192(1)) ^ (v & u192(0xff));
    else if (kind == 3) v = u192(rng(s) % 100);
    return v;
}
static void put(const u192& v) { printf(" %016" PRIx64 "%016" PRIx64 "%016" PRIx64, v.w[2], v.w[1], v.w[0]); }

int main(int argc, char** argv) {
    const int n = argc > 1 ? atoi(argv[1]) : 100000;
    u64 s = 0x2545f4914f6cdd1dull;
    std::vector<Case> cs(n);
    for (int i = 0; i < n; ++i) {
        Case& c = cs[i];
        c.a = value(s);
        c.b = value(s);
        // Divisors of every kind: small, powers of two, below 2^64, and wide.
        if (i % 4 == 0) c.b = u192(1 + rng(s) % 100);
        else if (i % 4 == 1) c.b = u192(1) << unsigned(rng(s) % 192);
        else if (i % 8 == 2) c.b = u192(1 + (rng(s) >> (rng(s) % 64)));
        c.sh = u32(rng(s) % 200);
        c.m = u32(rng(s));
        c.h = rng(s) >> (rng(s) % 64);
    }
    Case* dc; Result* dr;
    cudaMalloc(&dc, n * sizeof(Case));
    cudaMalloc(&dr, n * sizeof(Result));
    cudaMemcpy(dc, cs.data(), n * sizeof(Case), cudaMemcpyHostToDevice);
    kernel<<<(n + 127) / 128, 128>>>(dc, dr, n);
    std::vector<Result> rs(n);
    if (cudaMemcpy(rs.data(), dr, n * sizeof(Result), cudaMemcpyDeviceToHost) != cudaSuccess) {
        fprintf(stderr, "CUDA failed\n");
        return 2;
    }
    long host_diff = 0;
    for (int i = 0; i < n; ++i) {
        const Case& c = cs[i];
        const Result& r = rs[i];
        Result h;
        compute(c, h);
        for (int k = 0; k < WIDE_RESULTS; ++k) host_diff += !(h.w[k] == r.w[k]);
        for (int k = 0; k < SMALL_RESULTS; ++k) host_diff += h.s[k] != r.s[k];
        printf("T");
        put(c.a); put(c.b);
        printf(" %u %u %" PRIx64, c.sh, c.m, c.h);
        for (int k = 0; k < 12; ++k) put(r.w[k]);
        printf(" %d%d%d%d%d%d", int(r.s[0]), int(r.s[1]), int(r.s[2]), int(r.s[3]), int(r.s[4]), int(r.s[5]));
        printf(" %u %u %u %u %u", unsigned(r.s[6]), unsigned(r.s[7]), unsigned(r.s[8]), unsigned(r.s[9]), unsigned(r.s[10]));
        put(r.w[12]); put(r.w[13]);
        printf(" %d %016" PRIx64 " %08x %d\n", int(r.s[11]), r.s[12], unsigned(r.s[13]), int(r.s[14]));
    }
    fprintf(stderr, "u192 GPU vs host: %d cases, %ld differing results\n", n, host_diff);
    return host_diff ? 1 : 0;
}
