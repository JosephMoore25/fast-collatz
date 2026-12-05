#pragma once

#ifndef ARU_RESTRICT
#define ARU_RESTRICT __restrict__
#endif

// Read the same intersected words as the upstream kernel, in the same order.
// Keep just the unconsumed bits of the current word live inside the tail loop.
struct SurvivorCursor {
    const u32* ARU_RESTRICT mod9;
    const u32* ARU_RESTRICT lookahead;
    u32 shift;
    u32 next_word = 0;
    u32 remaining = 0;

    __device__ __forceinline__ int next() {
        while (remaining == 0) {
            if (next_word == LASTBITSTEPS) {
                return -1;
            }
            const u32 word = next_word++;
            remaining = mod9[word] & __funnelshift_r(lookahead[word], lookahead[word + 1], shift);
        }
        const int bit = __ffs(static_cast<int>(remaining)) - 1;
        remaining &= remaining - 1;
        return static_cast<int>((next_word - 1) * 32) + bit;
    }
};
