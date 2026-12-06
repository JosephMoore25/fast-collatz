// Fast path of the on-device checker (included by tools/cert_gpu.cuh, inside namespace
// certgpu). It accepts exactly the starts the plain kernel accepts, by the same exact
// relations; it only avoids work that cannot change the verdict:
//
//  - Merge filters. merge_pm, merge_j2 and merge_oee succeed exactly when cheap conditions
//    hold (a residue mod 9, a bound on x, and for OEE the parity of T^l(x)); the full merge
//    function runs only then, and still decides. See Bounds and filtered_merge.
//  - Residues by small integers. n mod 81 comes from the prefix's residues, and x mod 9 is
//    carried along the path (halving is multiplication by 5 mod 9).
//  - The checker's own K-step jump table, built on the host by stepping every residue
//    r < 2^K (build_jump_table): T^K(2^K q + r) = 3^c(r) q + T^K(r), with the guard
//    x < 2^JUMP_GUARD keeping the result below 2^UX_BITS. A listed start advances to its exit
//    state by jumps; an unlisted start jumps only when no state inside the jump can be
//    below the merge bound (then no relation can hold there), using the smallest growth
//    factor 3^c_i / 2^i over the jump's inner states.
//  - Work queues. Each warp first settles the preimage starts, queues the others, and then
//    runs the queue with every lane busy.
// The host self-test (self_test) compares the jump and the filters with direct stepping
// and the unfiltered merges on random and boundary inputs before the first batch.

constexpr u32 JUMP_K = 11;
#ifndef CERT_SCAN_BUDGET
#define CERT_SCAN_BUDGET 4
#endif
constexpr u32 SCAN_BUDGET = CERT_SCAN_BUDGET; // steps per refill round of the lookahead scan
constexpr u32 JUMP_SIZE = 1u << JUMP_K;
__host__ __device__ constexpr u32 pow3_bits(u32 k) {
    u64 p = 1;
    for (u32 i = 0; i < k; ++i) p *= 3;
    u32 w = 0;
    while (p >> w) ++w;
    return w;
}
// x < 2^G gives 3^c (x >> K) + T^K(r) <= 3^K (2^(G-K) + 1) - 1 < 2^B (B = UX_BITS) when
// 3^K < 2^(B-G+K), i.e. G = B + K - bit_width(3^K) (121 at K = 11 and B = 128, 185 at
// B = 192). The inner states T^i(x) are also below 2^B then, since they are at most
// (3/2)^i (x + 1).
constexpr u32 JUMP_GUARD = UX_BITS + JUMP_K - pow3_bits(JUMP_K);

// Table entry: x = T^K(r) (< 3^K), y = c | cmin << 8 | imin << 16, where c counts the odd
// steps of the jump and (cmin, imin) minimise 3^c_i / 2^i over the inner states 1 <= i < K.
struct JumpTable {
    uint2 e[JUMP_SIZE];
    u32 pow3[JUMP_K + 1];
};

__host__ __device__ __forceinline__ u128 mul_small(u128 q, u32 m) { // q * m, result < 2^128
    return u128(u64(q)) * m + (u128(u64(q >> 64) * m) << 64);
}
__host__ __device__ __forceinline__ u192 mul_small(const u192& q, u32 m) { return u192_mul_small(q, m); }
__host__ __device__ __forceinline__ ux jump(ux x, uint2 e, const u32* pow3) {
    return mul_small(x >> JUMP_K, pow3[e.y & 255]) + e.x;
}
// The smallest inner state of the jump from x is at least this.
__host__ __device__ __forceinline__ ux jump_floor(ux x, uint2 e, const u32* pow3) {
    return mul_small(x >> (e.y >> 16), pow3[(e.y >> 8) & 255]);
}

// x mod 9 along the path: x/2 = 5x and (3x+1)/2 = 5(3x+1) = 6x + 5 mod 9.
__host__ __device__ __forceinline__ u32 r9_even(u32 r) { return (5 * r) % 9; }
__host__ __device__ __forceinline__ u32 r9_odd(u32 r) { return (6 * r + 5) % 9; }
__host__ __device__ __forceinline__ u32 r9_shift(u32 r, u32 z) { // z halvings
    constexpr u32 p5[6] = {1, 5, 7, 8, 4, 2}; // 5^z mod 9
    return (r * p5[z % 6]) % 9;
}

// Per start n: x can satisfy a merge only below these (exact equivalences, x integer):
//  PM:  y = (2x-1)/3 < n   <=>  2x <= 3n         <=>  x < floor(3n/2) + 1
//  J2:  4(x+1)/9 - 1 < n   <=>  (x+1)/9 <= n/4   <=>  x < 9 floor(n/4)   (x = 8 mod 9)
//  OEE: (x-1)/2 < n        <=>  x < 2n + 1                              (x odd)
// n < 2^(WINDOW_MAX_BITS + 1) here, so none of these overflows.
struct Bounds {
    ux pm, j2, oee, max;
};
__host__ __device__ __forceinline__ Bounds make_bounds(ux n) {
    Bounds b;
    b.pm = ((n + (n << 1)) >> 1) + 1;
    b.j2 = 9 * (n >> 2);
    b.oee = (n << 1) + 1;
    b.max = b.pm > b.j2 ? b.pm : b.j2;
    if (b.oee > b.max) b.max = b.oee;
    return b;
}
// T^l(x) for x odd with l trailing ones is 3^l y - 1 with x + 1 = 2^l y (y odd), so
// T^l(x) = 0 mod 4 <=> 3^l y = 1 mod 4 <=> y = (l even ? 1 : 3) mod 4.
__host__ __device__ __forceinline__ bool oee_parity(ux x) {
    const u64 lo = u64(x);
    if (~lo >> 2 != 0) { // l <= 61: (x + 1) >> l from the low word alone
#ifdef __CUDA_ARCH__
        const u32 l = u32(__ffsll((long long)~lo) - 1);
#else
        const u32 l = u32(__builtin_ctzll(~lo));
#endif
        return u32((lo + 1) >> l & 3) == ((l & 1) ? 3u : 1u);
    }
    const u32 l = trailing_ones(x);
    const u32 y = u32((x + 1) >> l) & 3;
    return y == ((l & 1) ? 3u : 1u);
}
// A merge at x (x >= n), with r = x mod 9; the full merge functions decide.
__host__ __device__ __forceinline__ bool filtered_merge(const Spec& sp, ux x, u32 r, ux n, const Bounds& b) {
    if (r % 3 == 2 && x < b.pm && merge_pm(sp, x, n)) return true;
    if (r == 8 && x < b.j2 && merge_j2(sp, x, n)) return true;
    return (x & 1) && x >= 3 && x < b.oee && oee_parity(x) && merge_oee(x, n);
}

// Does the path from x (= T^u(n), x mod 9 = r) close within look more steps? Same verdict as
// the plain loop: closes_at at each of the states 0..look.
__host__ __device__ __forceinline__ bool closes_within(const Spec& sp, ux x, u32 r, ux n, u32 look,
                                                       const JumpTable& jt, ull& work) {
    const Bounds b = make_bounds(n);
    const ux guard = ux(1) << JUMP_GUARD;
    for (u32 i = 0;;) {
        if (x < n) return true;
        if (x < b.max && filtered_merge(sp, x, r, n, b)) return true;
        if (i >= look) return false;
        if (i + JUMP_K <= look && x < guard) {
            const uint2 e = jt.e[u32(x) & (JUMP_SIZE - 1)];
            if (jump_floor(x, e, jt.pow3) >= b.max) { // no inner state can close
                x = jump(x, e, jt.pow3);
                r = mod_const<9>(x);
                i += JUMP_K;
                work += JUMP_K;
                continue;
            }
        }
        if (x & 1) {
            if (!step(x)) return false;
            r = r9_odd(r);
            ++i;
            ++work;
        } else {
            u32 z = ctzx(x);
            if (z > look - i) z = look - i;
            if (z > 1 && (x >> z) >= b.max) { // the halvings stay above every bound
                x >>= z;
                r = r9_shift(r, z);
                i += z;
                work += z;
            } else {
                x >>= 1;
                r = r9_even(r);
                ++i;
                ++work;
            }
        }
    }
}

// The same verdict as closes_within, as a resumable scan of one step per iteration, so that a
// warp's lanes can each take a new start as soon as theirs is settled (see the kernel).
// (3x+1)/2 = x + (x >> 1) + 1 for odd x, so one step is (x >> 1) + (x odd ? x + 1 : 0), and
// x mod 9 follows as 5r + (x odd ? r + 5 : 0) mod 9. At the first state where a relation can
// hold (descent, or a merge whose filter passes) the exact merge functions decide; one they
// do not confirm (none, if the filters are exact) lets the scan go on. An odd x above
// (2^UX_BITS - 2)/3 is where step() refuses; the scan stops there too.
struct Scan {
    ux x, n;
    Bounds b;
    u32 r, i, look, kind; // kind: the merges whose filter passed at x (1 PM, 2 J2, 4 OEE)
};
__host__ __device__ __forceinline__ Scan scan_begin(ux x, ux n, u32 look, u32 r) { // r = x mod 9
    return {x, n, make_bounds(n), r, 0, look, 0};
}
__host__ __device__ __forceinline__ Scan scan_begin(ux x, ux n, u32 look) {
    return scan_begin(x, n, look, mod_const<9>(x));
}
// Up to budget steps. 0: not settled yet; 1: descends (closes); 2: no closing state within
// look; 3: a merge filter passes at s.x, for confirm_merge to decide.
__host__ __device__ __forceinline__ u32 scan_steps(Scan& s, u32 budget, ull& work) {
    const ux top = step_top();
    for (u32 k = 0; k < budget; ++k) {
        const ux x = s.x;
        if (x < s.n) return 1;
        const u32 odd = u32(x) & 1;
        if (x < s.b.max) {
            s.kind = (((0x124u >> s.r) & 1) && x < s.b.pm ? 1u : 0u) | (s.r == 8 && x < s.b.j2 ? 2u : 0u)
                   | (odd && x >= 3 && x < s.b.oee && oee_parity(x) ? 4u : 0u);
            if (s.kind) return 3;
        }
        if (s.i == s.look || (odd && x > top)) return 2;
        s.x = (x >> 1) + ((x + 1) & (ux(0) - odd));
        s.r = (5 * s.r + (odd ? s.r + 5 : 0)) % 9;
        ++s.i;
        ++work;
    }
    return 0;
}
__host__ __device__ __forceinline__ bool confirm_merge(const Spec& sp, ux x, ux n, u32 kind = 7) {
    return ((kind & 1) && merge_pm(sp, x, n)) || ((kind & 2) && merge_j2(sp, x, n)) || ((kind & 4) && merge_oee(x, n));
}
// The scan from a state where a merge filter passed but confirm_merge did not confirm it.
__host__ __device__ __forceinline__ bool scan_resume(const Spec& sp, Scan s, ull& work) {
    for (;;) {
        if (s.i == s.look || !step(s.x)) return false;
        s.r = mod_const<9>(s.x);
        ++s.i;
        ++work;
        u32 e;
        while ((e = scan_steps(s, 64, work)) == 0) {}
        if (e != 3) return e == 1;
        if (confirm_merge(sp, s.x, s.n, s.kind)) return true;
    }
}
// Descent only: does the path from x drop below n within look more steps? Up to budget
// steps; 0: not settled; 1: descends; 2: not within look (or a state would leave 128 bits).
// An unlisted start that is not a preimage was removed by the program's lookahead, which
// certifies descents only, so this settles it unless the program is wrong; the kernel then
// runs closes_scan, which also tries the merges, so the verdict is the plain kernel's.
struct Descent {
    ux x, n;
    u32 i, look;
};
template <bool JUMPS>
__host__ __device__ __forceinline__ u32 descent_steps(Descent& d, u32 budget, ull& work, const JumpTable& jt) {
    const ux top = step_top();
    const ux guard = ux(1) << JUMP_GUARD;
    for (u32 k = 0; k < budget; ++k) {
        const ux x = d.x;
        if (x < d.n) return 1;
        const u32 odd = u32(x) & 1;
        if (d.i == d.look || (odd && x > top)) return 2;
        if (JUMPS && d.i + JUMP_K <= d.look && x < guard) {
            const uint2 e = jt.e[u32(x) & (JUMP_SIZE - 1)];
            if (jump_floor(x, e, jt.pow3) >= d.n) { // no inner state descends
                d.x = jump(x, e, jt.pow3);
                d.i += JUMP_K;
                work += JUMP_K;
                continue;
            }
        }
        d.x = (x >> 1) + ((x + 1) & (ux(0) - odd));
        ++d.i;
        ++work;
    }
    return 0;
}

__host__ __device__ __forceinline__ bool closes_scan(const Spec& sp, ux x, ux n, u32 look, ull& work) {
    Scan s = scan_begin(x, n, look);
    u32 e;
    while ((e = scan_steps(s, 64, work)) == 0) {}
    if (e != 3) return e == 1;
    return confirm_merge(sp, s.x, s.n, s.kind) || scan_resume(sp, s, work);
}

// x = T^t(x) exactly, by jumps and runs of halvings. False where a state would leave 128 bits.
__host__ __device__ __forceinline__ bool advance(ux& x, u32 t, const JumpTable& jt, ull& work) {
    const ux guard = ux(1) << JUMP_GUARD;
    work += t;
    while (t > 0) {
        if (t >= JUMP_K && x < guard) {
            x = jump(x, jt.e[u32(x) & (JUMP_SIZE - 1)], jt.pow3);
            t -= JUMP_K;
        } else if (x & 1) {
            if (!step(x)) return false;
            --t;
        } else {
            if (x == 0) return false;
            u32 z = ctzx(x);
            z = z < t ? z : t;
            x >>= z;
            t -= z;
        }
    }
    return true;
}

// preimage_ok with n mod 81 given. preimage_ok tries the rules in order and takes the first
// one that verifies; a residue that matches a rule makes it verify (see preimage_ok), so the
// first matching rule decides, and preimage_ok runs only if it does not.
__host__ __device__ __forceinline__ bool preimage_r(const Spec& sp, ux n, u32 r81) {
    const u32 rule = r81 % 3 == 2 ? 0 : r81 % 9 == 4 ? 1 : r81 == 10 ? 2 : 3;
    if (rule == 3) return false;
    const u32 shift = rule == 0 ? 1 : rule == 1 ? 3 : 6, sub = rule == 0 ? 1 : rule == 1 ? 5 : 73;
    const ux inv = rule == 0 ? sp.inv3 : rule == 1 ? sp.inv9 : sp.inv81;
    if (n <= ((~ux(0)) - sub) >> shift) {
        const ux m = ((n << shift) - sub) * inv;
        if (m != 0 && m < n) {
            ux t = m;
            bool ok = step(t);
            for (u32 j = 1; j < shift && ok; ++j) ok = step(t); // back = shift: 1, 3, 6 steps
            if (ok && t == n) return true;
        }
    }
    return preimage_ok(sp, n, r81);
}
// A h + V (the window ends at or below 2^WINDOW_MAX_BITS and M >= 22 here, so h < 2^96;
// the wide x 64 product is used when h fits in 64 bits).
__host__ __device__ __forceinline__ ux affine_at(ux A, ux h, ux V) {
    if (h >> 64) return A * h + V;
    const u64 hl = u64(h);
#if CERT_WIDE
    return u192_mul_u64_add(A, hl, V);
#else
    return ux(u64(A)) * hl + (ux(u64(A >> 64) * hl) << 64) + V;
#endif
}

__global__ void __launch_bounds__(WARPS_PER_BLOCK * 32)
check_kernel_fast(Spec sp, const u32* records, u32 stride, u32 prefixes, const u32* cert, const u32* at, Out* out,
                  const JumpTable* table) {
    __shared__ JumpTable jt;
    __shared__ u32 listed_bits[WARPS_PER_BLOCK][32];
    __shared__ u16 queue[WARPS_PER_BLOCK][1024];
    for (u32 i = threadIdx.x; i < JUMP_SIZE; i += blockDim.x) jt.e[i] = table->e[i];
    if (threadIdx.x <= JUMP_K) jt.pow3[threadIdx.x] = table->pow3[threadIdx.x];
    __syncthreads();
    constexpr u32 full = 0xffffffffu;
    const u32 lane = threadIdx.x % 32, wib = threadIdx.x / 32;
    u32* bits = listed_bits[wib];
    u16* q = queue[wib];
    const u32 nwarps = gridDim.x * WARPS_PER_BLOCK;
    ull c[C_COUNT] = {};
    const ux H = sp.S >> sp.M;
    for (u32 p = blockIdx.x * WARPS_PER_BLOCK + wib; p < prefixes; p += nwarps) {
        const u64 base = u64(records[size_t(p) * stride]) | (u64(records[size_t(p) * stride + 1]) << 32);
        if (sp.M < 64 && (base >> sp.M) != 0) {
            if (lane == 0) report_failure(out, base, FAIL_MALFORMED);
            continue;
        }
        ux A = ux(1) << sp.M, V = base;
        u32 f = 0;
        for (u32 j = 0; j < sp.M; ++j) {
            if (V & 1) { A = (A >> 1) * 3; V = V + (V >> 1) + 1; ++f; }
            else { A >>= 1; V >>= 1; }
        }
        const u32 g = f >= sp.offset ? f - sp.offset : 99;
        const u32 look = g < 16 ? sp.B[g] : 0;
        if (lane == 0) ++c[C_PREFIXES];
        // Residues: n = base + 2^M (H + j), x0 = A (H + j) + V.
        const u32 b81 = u32(base % 81), a9 = mod_const<9>(A), v9 = mod_const<9>(V);

        const u32 pos = at[p];
        const u32 count = pos == ~0u ? 0 : cert[pos + 1];
        const u32* words = cert + pos + 2;
        bits[lane] = 0;
        __syncwarp();
        bool dup = false;
        for (u32 i = lane; i < count; i += 32) {
            const u32 s = words[i] & 1023;
            const u32 old = atomicOr(&bits[s >> 5], 1u << (s & 31));
            dup |= (old >> (s & 31)) & 1;
        }
        __syncwarp();
        if (__any_sync(full, dup)) {
            if (lane == 0) report_failure(out, base, FAIL_MALFORMED);
            continue;
        }
        // Unlisted starts: settle the preimages, queue the rest.
        u32 queued = 0;
        for (u32 j0 = 0; j0 < 1024; j0 += 32) {
            const u32 j = j0 + lane;
            const ux n = ((H + j) << sp.M) + base;
            bool need = false;
            if (n != 0) {
                ++c[C_STARTS];
                if (!(sp.skip & 1) && !((bits[j >> 5] >> (j & 31)) & 1) && n != 1) {
                    const u32 r81 = (b81 + ((sp.H81 + j) % 81) * sp.p81) % 81;
                    if (preimage_r(sp, n, r81)) ++c[C_PREIMAGE];
                    else need = true;
                }
            }
            const u32 want = __ballot_sync(full, need);
            if (need) q[queued + __popc(want & ((1u << lane) - 1))] = u16(j);
            queued += __popc(want);
        }
        __syncwarp();
        if (false) {
            for (u32 k = lane; k < queued && !(sp.skip & 2); k += 32) {
                const u32 j = q[k];
                const ux h = H + j;
                const ux n = (h << sp.M) + base;
                const u32 r = (a9 * ((sp.H9 + j) % 9) + v9) % 9;
                if (closes_within(sp, A * h + V, r, n, look, jt, c[C_STEPS])) ++c[C_LOOKAHEAD];
                else report_failure(out, n, FAIL_UNLISTED);
            }
        } else if (!(sp.skip & 2)) {
            // Each lane scans one queued start at a time and takes the next one as soon as
            // its start is settled, so the warp does not wait for its slowest lane each round.
            // Each lane follows one queued start at a time and takes the next one as soon as
            // its start is settled. A start without a descent within look goes to the full
            // scan (merges too) after the loop, all such lanes together.
            Descent st{};
            u32 mine = 0;      // this lane's queue item (a start index j)
            u32 fallback = 0;  // starts for the full scan, kept at the front of the queue (warp-uniform)
            bool active = false;
            for (u32 next = 0;;) {
                const u32 parked = __ballot_sync(full, !active);
                if (parked == full && next >= queued) break;
                if (!active) {
                    const u32 item = next + __popc(parked & ((1u << lane) - 1));
                    if (item < queued) {
                        mine = q[item];
                        const ux h = H + mine;
                        st = {affine_at(A, h, V), (h << sp.M) + base, 0, look};
                        active = true;
                    }
                }
                next += __popc(parked);
                u32 e = 0;
                if (active) {
                    e = sp.scan_jumps ? descent_steps<true>(st, SCAN_BUDGET, c[C_STEPS], jt)
                                      : descent_steps<false>(st, SCAN_BUDGET, c[C_STEPS], jt);
                    if (e == 1) ++c[C_LOOKAHEAD];
                    if (e) active = false;
                }
                // Items before next have all been read, and fallback < next.
                const u32 failed = __ballot_sync(full, e == 2);
                __syncwarp(); // this round's queue reads are done before any slot is reused
                if (e == 2) q[fallback + __popc(failed & ((1u << lane) - 1))] = u16(mine);
                fallback += __popc(failed);
            }
            __syncwarp();
            if (sp.skip & 32) c[C_SATURATED] += lane == 0 ? fallback : 0; // debug: count fallbacks
            for (u32 k = lane; k < fallback; k += 32) {
                const ux h = H + q[k];
                const ux n = (h << sp.M) + base;
                if (closes_scan(sp, A * h + V, n, look, c[C_STEPS])) ++c[C_LOOKAHEAD];
                else report_failure(out, n, FAIL_UNLISTED);
            }
        }
        __syncwarp(); // the queue is reused by the next prefix
        // Listed starts: the relation at T^(M+t)(n).
        for (u32 i = lane; i < count && !(sp.skip & 4); i += 32) {
            const u32 w = words[i];
            const u32 s = w & 1023, e = (w >> 10) & 7, t = w >> 13;
            const ux h = H + s;
            const ux n = (h << sp.M) + base;
            if (n <= 1) continue;
            ++c[C_LISTED];
            if (e == 4) { hand_to_host(out, n, EXC_CUTOFF); continue; }
            ux x = A * h + V;
            if (t == STEP_MAX) {
                ++c[C_SATURATED];
                const u32 r = (a9 * ((sp.H9 + s) % 9) + v9) % 9;
                if (!closes_within(sp, x, r, n, SEARCH_LIMIT - 1, jt, c[C_STEPS])) hand_to_host(out, n, EXC_LONG);
                continue;
            }
            if (!advance(x, t, jt, c[C_STEPS])) { hand_to_host(out, n, EXC_LONG); continue; }
            if (x < n || merge_pm(sp, x, n) || merge_j2(sp, x, n) || merge_oee(x, n)) continue;
            bool ok = false;
            if (sp.wshift) {
                for (u32 k = 0; k < sp.K && !ok; ++k) {
                    if (!step(x)) break;
                    ++c[C_STEPS];
                    ok = x < n;
                }
            }
            if (!ok) report_failure(out, n, FAIL_LISTED);
        }
    }
    for (u32 k = 0; k < C_EXCEPTIONS; ++k) {
        ull v = c[k];
        for (u32 o = 16; o > 0; o /= 2) v += __shfl_down_sync(full, v, o);
        if (lane == 0 && v) atomicAdd(&out->count[k], v);
    }
}

// ---------------------------------------------------------------------------------------
// Host: the table, and a self-test of the fast path against the plain definitions.
static void build_jump_table(JumpTable& t) {
    t.pow3[0] = 1;
    for (u32 i = 1; i <= JUMP_K; ++i) t.pow3[i] = t.pow3[i - 1] * 3;
    for (u32 r = 0; r < JUMP_SIZE; ++r) {
        u64 x = r;
        u32 c = 0, cmin = 0, imin = 0;
        for (u32 i = 1; i <= JUMP_K; ++i) {
            if (x & 1) { x = (3 * x + 1) / 2; ++c; } else x /= 2;
            // 3^c / 2^i < 3^cmin / 2^imin  <=>  3^c 2^imin < 3^cmin 2^i
            if (i < JUMP_K && (imin == 0 || u64(t.pow3[c]) << imin < u64(t.pow3[cmin]) << i)) { cmin = c; imin = i; }
        }
        t.e[r] = make_uint2(u32(x), c | (cmin << 8) | (imin << 16));
    }
}

static u64 test_rng(u64& s) { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s; }
// Random UX_BITS-bit values of every size, and values next to word and guard boundaries.
// (At 128 bits this is the same sequence as before ux existed.)
static ux test_value(u64& s) {
    const u32 kind = u32(test_rng(s) % 4), bits = 1 + u32(test_rng(s) % (UX_BITS - 1));
    ux v = 0;
    for (u32 i = 0; i < UX_BITS / 64; ++i) v = (v << 64) | ux(test_rng(s));
    if (kind == 0) v >>= UX_BITS - bits;
    else if (kind == 1) v = (ux(1) << bits) + (v % 5) - 2;
    else if (kind == 2) v = ((ux(1) << bits) - 1) ^ (v & 0xff);
    else v >>= u32(test_rng(s) % UX_BITS);
    return v;
}
static std::string test_hex(u128 v) {
    char t[40];
    snprintf(t, sizeof t, "0x%016llx%016llx", (unsigned long long)u64(v >> 64), (unsigned long long)u64(v));
    return t;
}
static std::string test_hex(const u192& v) { return u192_hex(v); }
static bool self_test_fail(const char* what, ux a, ux b) {
    fprintf(stderr, "GPU certificate check: self-test: %s (%s, %s)\n", what, test_hex(a).c_str(), test_hex(b).c_str());
    return false;
}
static bool self_test(const Spec& sp, const JumpTable& t) {
    u64 s = 0x9e3779b97f4a7c15ull;
    const ux guard = ux(1) << JUMP_GUARD;
    ull work = 0;
    for (u32 iter = 0; iter < 200000; ++iter) {
        // The jump equals JUMP_K single steps below the guard, and its floor bounds the inner states.
        ux x = test_value(s);
        if (x == 0) x = 1;
        if (x < guard) {
            const uint2 e = t.e[u32(x) & (JUMP_SIZE - 1)];
            ux y = x, lo = ~ux(0);
            bool fits = true; // step() refuses odd x > (2^UX_BITS - 2)/3 even when (3x+1)/2 fits
            for (u32 i = 1; i <= JUMP_K && fits; ++i) {
                fits = step(y);
                if (i < JUMP_K && y < lo) lo = y;
            }
            if (fits && jump(x, e, t.pow3) != y) return self_test_fail("jump", x, y);
            if (fits && jump_floor(x, e, t.pow3) > lo) return self_test_fail("jump floor", x, lo);
        }
        // advance equals stepping.
        {
            const u32 steps_t = u32(test_rng(s) % 200);
            ux a = x >> u32(test_rng(s) % UX_BITS), b = a;
            if (a == 0) a = b = 1;
            const bool okA = advance(a, steps_t, t, work);
            bool okB = true;
            for (u32 i = 0; i < steps_t && okB; ++i) okB = step(b);
            if (okB && (!okA || a != b)) return self_test_fail("advance", a, b); // okA && !okB: step() is conservative
        }
        // Filters: same verdict as the unfiltered merges, near n and far from it.
        ux n = test_value(s) >> 3;
        if (n < 2) n = 2;
        const ux off = ux(test_rng(s)) % (n << 1);
        const ux z = (test_rng(s) & 1) ? n + off : n + (test_rng(s) % 64);
        const Bounds b = make_bounds(n);
        const bool plain = merge_pm(sp, z, n) || merge_j2(sp, z, n) || merge_oee(z, n);
        const bool fast = z < b.max && filtered_merge(sp, z, mod_const<9>(z), n, b);
        if (plain != fast) return self_test_fail(plain ? "filter rejects a merge" : "filter accepts", z, n);
        // The first-rule preimage test, and the 128 x 64 start state.
        if (preimage_r(sp, n, mod_const<81>(n)) != preimage_ok(sp, n, mod_const<81>(n)))
            return self_test_fail("preimage", n, mod_const<81>(n));
        {
            const ux A = x >> 30, h = ux(test_rng(s) >> (test_rng(s) % 64)), V = ux(test_rng(s));
            if (affine_at(A, h, V) != A * h + V) return self_test_fail("affine", A, h);
        }
        // Residues carried along a path.
        ux w = x >> 2;
        u32 r = mod_const<9>(w);
        for (u32 i = 0; i < 20; ++i) {
            if (w & 1) { if (!step(w)) break; r = r9_odd(r); } else { w >>= 1; r = r9_even(r); }
            if (r != mod_const<9>(w)) return self_test_fail("residue", w, r);
        }
        const u32 zs = 1 + u32(test_rng(s) % 30);
        const ux v = (x >> (zs + 1)) << zs; // divisible by 2^zs
        if (r9_shift(mod_const<9>(v), zs) != mod_const<9>(v >> zs)) return self_test_fail("residue shift", v, zs);
    }
    // closes_within against the plain loop on small paths.
    for (u32 iter = 0; iter < 20000; ++iter) {
        const ux n = ux(3 + test_rng(s) % (u64(1) << (8 + iter % 40)));
        const ux x = n + ux(test_rng(s)) % (n << (iter % 24));
        const u32 look = u32(test_rng(s) % 40);
        bool plain = false;
        ux y = x;
        const ux far = far_bound(n);
        for (u32 i = 0; i <= look; ++i) {
            if (closes_at(sp, y, n, far)) { plain = true; break; }
            if (!step(y)) break;
        }
        if (plain != closes_within(sp, x, mod_const<9>(x), n, look, t, work)) return self_test_fail(plain ? "closes_within misses" : "closes_within extra", x, n);
        if (plain != closes_scan(sp, x, n, look, work)) return self_test_fail(plain ? "closes_scan misses" : "closes_scan extra", x, n);
    }
    return true;
}

static JumpTable* device_jump_table(const Spec& sp) {
    static std::once_flag once;
    static JumpTable* d = nullptr;
    std::call_once(once, [&] {
        JumpTable h;
        build_jump_table(h);
        if (!self_test(sp, h)) {
            fprintf(stderr, "GPU certificate check: self-test of the fast path failed\n");
            std::exit(EXIT_FAILURE);
        }
        if (cudaMalloc(&d, sizeof h) != cudaSuccess || cudaMemcpy(d, &h, sizeof h, cudaMemcpyHostToDevice) != cudaSuccess) {
            fprintf(stderr, "GPU certificate check: allocation failed\n");
            std::exit(EXIT_FAILURE);
        }
    });
    return d;
}
