#pragma once

template <unsigned LimitBits>
__device__ __forceinline__ bool fits_narrow_checkpoint(u32 lo, u32 mid, u32 hi, u32 wide) {
    static_assert(LimitBits > 0 && LimitBits <= 86);
    if constexpr (LimitBits < 32) {
        return wide == 0 && hi == 0 && mid == 0 && lo < (1u << LimitBits);
    } else if constexpr (LimitBits < 64) {
        return wide == 0 && hi == 0 && mid < (1u << (LimitBits - 32));
    } else {
        return wide == 0 && hi < (1u << (LimitBits - 64));
    }
}

// The caller only enters at a two-pair checkpoint with at most 86 significant
// bits. The two odd batches grow the state by at most (3/2)^16; even batches
// cannot increase the shifted state. Both pairs therefore fit in 96 bits.
__device__ __forceinline__ void odd_even_pair96(u32& lo, u32& mid, u32& hi) {
    const u32 alpha = __ffs(static_cast<int>(lo | (1u << 8))) - 1;
    const u32 multiplier = THREEPOWERSU16[alpha];
    u64 product = u64(__funnelshift_r(lo, mid, alpha)) * multiplier;
    lo = static_cast<u32>(product);
    product = u64(__funnelshift_r(mid, hi, alpha)) * multiplier + (product >> 32);
    mid = static_cast<u32>(product);
    hi = (hi >> alpha) * multiplier + static_cast<u32>(product >> 32);

    // The working value is n + 1. A zero low word makes n odd, so beta is
    // zero and the subtract/add on that word cancel without a wide borrow.
    --lo;
    const u32 beta = __ffs(static_cast<int>(lo | (1u << 31))) - 1;
    lo = __funnelshift_r(lo, mid, beta) + 1;
    mid = __funnelshift_r(mid, hi, beta);
    hi >>= beta;
    if (beta != 0 && lo == 0) {
        ++mid;
        if (mid == 0) {
            ++hi;
        }
    }
}
