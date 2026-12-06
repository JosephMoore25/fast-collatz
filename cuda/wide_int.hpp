#pragma once
// ARU_WIDE=1: the host's step-3 values (search2, search3) as 256-bit integers. In a wide
// build the window may end at 2^118 (START_MAX_BITS), so a start entering step 3 on the
// CPU is below 2^(118 - M) 3^M + 2^99 <= 2^155 (M <= 62), the cutoff 2^CUTOFFPOWER is at
// most 2^187, and one odd run of at most 8 steps before the cutoff test multiplies by
// (3/2)^8 < 2^4.7: every value stays below 2^192, so 256 bits leave a word to spare.
// Arithmetic is mod 2^256, like u128 mod 2^128, so the same source works for both (Wide).

#include <cstdint>

struct WideInt {
    static constexpr int WORDS = 4;
    std::uint64_t w[WORDS] = {}; // little-endian

    WideInt() = default;
    WideInt(unsigned __int128 v) : w{std::uint64_t(v), std::uint64_t(v >> 64)} {}
    WideInt(std::uint64_t v) : w{v} {}
    WideInt(std::uint32_t v) : w{v} {}
    WideInt(int v) {
        w[0] = std::uint64_t(std::int64_t(v));
        for (int i = 1; i < WORDS; ++i) w[i] = v < 0 ? ~0ull : 0;
    }

    explicit operator std::uint64_t() const { return w[0]; }
    explicit operator std::uint32_t() const { return std::uint32_t(w[0]); }
    explicit operator unsigned __int128() const { return (unsigned __int128)w[0] | ((unsigned __int128)w[1] << 64); }
    explicit operator bool() const {
        std::uint64_t any = 0;
        for (int i = 0; i < WORDS; ++i) any |= w[i];
        return any != 0;
    }

    friend WideInt operator+(WideInt a, const WideInt& b) {
        unsigned __int128 c = 0;
        for (int i = 0; i < WORDS; ++i) {
            c += (unsigned __int128)a.w[i] + b.w[i];
            a.w[i] = std::uint64_t(c);
            c >>= 64;
        }
        return a;
    }
    friend WideInt operator-(WideInt a, const WideInt& b) {
        std::uint64_t borrow = 0;
        for (int i = 0; i < WORDS; ++i) {
            const std::uint64_t x = a.w[i], y = b.w[i];
            const std::uint64_t d = x - y - borrow;
            borrow = (x < y) || (x - y < borrow);
            a.w[i] = d;
        }
        return a;
    }
    friend WideInt operator*(const WideInt& a, const WideInt& b) { // mod 2^256
        WideInt r;
        for (int i = 0; i < WORDS; ++i) {
            unsigned __int128 c = 0;
            for (int j = 0; i + j < WORDS; ++j) {
                c += (unsigned __int128)a.w[i] * b.w[j] + r.w[i + j];
                r.w[i + j] = std::uint64_t(c);
                c >>= 64;
            }
        }
        return r;
    }
    friend WideInt operator>>(const WideInt& a, unsigned s) {
        WideInt r;
        if (s >= 64 * WORDS) return r;
        const unsigned q = s / 64, b = s % 64;
        for (unsigned i = 0; i + q < WORDS; ++i) {
            const std::uint64_t lo = a.w[i + q], hi = i + q + 1 < WORDS ? a.w[i + q + 1] : 0;
            r.w[i] = b ? (lo >> b) | (hi << (64 - b)) : lo;
        }
        return r;
    }
    friend WideInt operator<<(const WideInt& a, unsigned s) {
        WideInt r;
        if (s >= 64 * WORDS) return r;
        const unsigned q = s / 64, b = s % 64;
        for (unsigned i = q; i < WORDS; ++i) {
            const std::uint64_t lo = a.w[i - q], below = i - q >= 1 ? a.w[i - q - 1] : 0;
            r.w[i] = b ? (lo << b) | (below >> (64 - b)) : lo;
        }
        return r;
    }
    WideInt& operator>>=(unsigned s) { return *this = *this >> s; }
    WideInt& operator+=(const WideInt& b) { return *this = *this + b; }
    friend bool operator<(const WideInt& a, const WideInt& b) {
        for (int i = WORDS - 1; i >= 0; --i) if (a.w[i] != b.w[i]) return a.w[i] < b.w[i];
        return false;
    }
    friend bool operator>(const WideInt& a, const WideInt& b) { return b < a; }
    friend bool operator<=(const WideInt& a, const WideInt& b) { return !(b < a); }
    friend bool operator>=(const WideInt& a, const WideInt& b) { return !(a < b); }
    friend bool operator==(const WideInt& a, const WideInt& b) {
        for (int i = 0; i < WORDS; ++i) if (a.w[i] != b.w[i]) return false;
        return true;
    }
    friend bool operator!=(const WideInt& a, const WideInt& b) { return !(a == b); }
};
