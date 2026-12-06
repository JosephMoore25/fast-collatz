#pragma once
// u192: unsigned 192-bit integers for the certificate checkers (tools/cert_check.cpp and
// tools/cert_gpu.cuh) when they are built with CERT_WIDE=1, for windows that end above
// 2^86 (up to 2^118). It behaves like unsigned __int128 with 192 bits: arithmetic wraps
// mod 2^192, shifts of 192 or more give 0, conversions to narrower types keep the low bits,
// and conversion to bool is explicit. The checkers never rely on wrapping for soundness:
// step() refuses where 3x + 1 would not fit, and the bounds that keep the other values in
// range are stated where they are used. It shares no code with the program (wide_int.hpp
// is the program's own, independent type).
//
// Host and device. Division by a value below 2^32 runs on both; the host divides by any
// value, the device only by values below 2^32 (the checkers divide by 2, 3, 4, 9, 81 and,
// on the host, by powers of two up to 2^62).

#include <cstdint>
#include <cstdio>
#include <string>
#include <type_traits>

#ifdef __CUDACC__
#define U192_HD __host__ __device__ __forceinline__
#else
#define U192_HD inline
#endif

// Trailing zeros of a nonzero 64-bit word.
U192_HD unsigned u192_ctz64(std::uint64_t x) {
#ifdef __CUDA_ARCH__
    return unsigned(__ffsll((long long)x) - 1);
#else
    return unsigned(__builtin_ctzll(x));
#endif
}

struct u192 {
    using u64 = std::uint64_t;
    using u128 = unsigned __int128;
    u64 w[3]; // little-endian; uninitialised by default, like a built-in integer

    u192() = default;
    U192_HD constexpr u192(u128 v) : w{u64(v), u64(v >> 64), 0} {}
    // Every built-in integer; negative values sign-extend, as for unsigned __int128.
    template <class T>
    static constexpr bool is_builtin = std::is_integral<T>::value && !std::is_same<T, unsigned __int128>::value
                                       && !std::is_same<T, __int128>::value;
    template <class T, std::enable_if_t<is_builtin<T>, int> = 0>
    U192_HD constexpr u192(T v)
        : w{u64(v), std::is_signed<T>::value && v < 0 ? ~u64(0) : 0, std::is_signed<T>::value && v < 0 ? ~u64(0) : 0} {}
    U192_HD static constexpr u192 from_words(u64 lo, u64 mid, u64 hi) {
        u192 r(0);
        r.w[0] = lo; r.w[1] = mid; r.w[2] = hi;
        return r;
    }

    U192_HD explicit operator bool() const { return (w[0] | w[1] | w[2]) != 0; }
    U192_HD explicit operator unsigned int() const { return (unsigned int)w[0]; }
    U192_HD explicit operator unsigned long() const { return (unsigned long)w[0]; }
    U192_HD explicit operator unsigned long long() const { return (unsigned long long)w[0]; }
    U192_HD explicit operator unsigned short() const { return (unsigned short)w[0]; }
    U192_HD explicit operator int() const { return (int)w[0]; }
    U192_HD explicit operator u128() const { return u128(w[0]) | (u128(w[1]) << 64); }

    // ---- arithmetic mod 2^192
    U192_HD friend u192 operator+(const u192& a, const u192& b) {
        u192 r;
        const u128 s0 = u128(a.w[0]) + b.w[0];
        const u128 s1 = u128(a.w[1]) + b.w[1] + u64(s0 >> 64);
        r.w[0] = u64(s0);
        r.w[1] = u64(s1);
        r.w[2] = a.w[2] + b.w[2] + u64(s1 >> 64);
        return r;
    }
    U192_HD friend u192 operator-(const u192& a, const u192& b) {
        u192 r;
        const u64 b0 = a.w[0] < b.w[0];
        r.w[0] = a.w[0] - b.w[0];
        const u64 d1 = a.w[1] - b.w[1];
        const u64 b1 = (a.w[1] < b.w[1]) | (d1 < b0);
        r.w[1] = d1 - b0;
        r.w[2] = a.w[2] - b.w[2] - b1;
        return r;
    }
    U192_HD u192 operator-() const { return u192(0) - *this; }
    U192_HD friend u192 operator*(const u192& a, const u192& b) {
        u192 r;
        const u128 p00 = u128(a.w[0]) * b.w[0];
        const u128 p01 = u128(a.w[0]) * b.w[1];
        const u128 p10 = u128(a.w[1]) * b.w[0];
        r.w[0] = u64(p00);
        const u128 mid = u128(u64(p00 >> 64)) + u64(p01) + u64(p10);
        r.w[1] = u64(mid);
        r.w[2] = u64(mid >> 64) + u64(p01 >> 64) + u64(p10 >> 64)
               + a.w[0] * b.w[2] + a.w[1] * b.w[1] + a.w[2] * b.w[0];
        return r;
    }

    // ---- bits
    U192_HD u192 operator~() const { return from_words(~w[0], ~w[1], ~w[2]); }
    U192_HD friend u192 operator&(const u192& a, const u192& b) { return from_words(a.w[0] & b.w[0], a.w[1] & b.w[1], a.w[2] & b.w[2]); }
    U192_HD friend u192 operator|(const u192& a, const u192& b) { return from_words(a.w[0] | b.w[0], a.w[1] | b.w[1], a.w[2] | b.w[2]); }
    U192_HD friend u192 operator^(const u192& a, const u192& b) { return from_words(a.w[0] ^ b.w[0], a.w[1] ^ b.w[1], a.w[2] ^ b.w[2]); }
    U192_HD static u192 shr(const u192& a, unsigned s) {
        if (s >= 192) return u192(0);
        const unsigned q = s / 64, b = s % 64;
        u64 v[6] = {a.w[0], a.w[1], a.w[2], 0, 0, 0}; // i + q + 1 <= 5
        u192 r;
        for (unsigned i = 0; i < 3; ++i) {
            const u64 lo = v[i + q], hi = v[i + q + 1];
            r.w[i] = b ? (lo >> b) | (hi << (64 - b)) : lo;
        }
        return r;
    }
    U192_HD static u192 shl(const u192& a, unsigned s) {
        if (s >= 192) return u192(0);
        const unsigned q = s / 64, b = s % 64;
        // v[3 + i] = a.w[i], with zeros below, so that 2 + i - q >= 0 for every q <= 2.
        u64 v[6] = {0, 0, 0, a.w[0], a.w[1], a.w[2]};
        u192 r;
        for (unsigned i = 0; i < 3; ++i) {
            const u64 lo = v[3 + i - q], below = v[2 + i - q];
            r.w[i] = b ? (lo << b) | (below >> (64 - b)) : lo;
        }
        return r;
    }
    // Shift amounts of any built-in integer type (negative amounts are not used).
    template <class S, std::enable_if_t<is_builtin<S>, int> = 0>
    U192_HD friend u192 operator>>(const u192& a, S s) { return shr(a, unsigned(s)); }
    template <class S, std::enable_if_t<is_builtin<S>, int> = 0>
    U192_HD friend u192 operator<<(const u192& a, S s) { return shl(a, unsigned(s)); }

    // ---- comparisons
    U192_HD friend bool operator==(const u192& a, const u192& b) { return ((a.w[0] ^ b.w[0]) | (a.w[1] ^ b.w[1]) | (a.w[2] ^ b.w[2])) == 0; }
    U192_HD friend bool operator!=(const u192& a, const u192& b) { return !(a == b); }
    U192_HD friend bool operator<(const u192& a, const u192& b) {
        if (a.w[2] != b.w[2]) return a.w[2] < b.w[2];
        if (a.w[1] != b.w[1]) return a.w[1] < b.w[1];
        return a.w[0] < b.w[0];
    }
    U192_HD friend bool operator>(const u192& a, const u192& b) { return b < a; }
    U192_HD friend bool operator<=(const u192& a, const u192& b) { return !(b < a); }
    U192_HD friend bool operator>=(const u192& a, const u192& b) { return !(a < b); }

    // ---- division
    // a = q d + r for d < 2^32, by 32-bit limbs (each partial dividend is below 2^64).
    U192_HD static u192 divmod_small(const u192& a, std::uint32_t d, std::uint32_t& rem) {
        u192 q(0);
        u64 r = 0;
        for (int i = 5; i >= 0; --i) {
            const u64 limb = (a.w[i / 2] >> (32 * (i % 2))) & 0xffffffffull;
            const u64 cur = (r << 32) | limb;
            const u64 qd = cur / d;
            r = cur - qd * d;
            q.w[i / 2] |= qd << (32 * (i % 2));
        }
        rem = std::uint32_t(r);
        return q;
    }
    // a = q d + r for any d != 0 (binary long division; d < 2^32 takes the fast path).
    U192_HD static u192 divmod(const u192& a, const u192& d, u192& rem) {
        if ((d.w[1] | d.w[2]) == 0 && d.w[0] != 0 && (d.w[0] & (d.w[0] - 1)) == 0) { // 2^s, s < 64: a shift
            rem = from_words(a.w[0] & (d.w[0] - 1), 0, 0);
            return shr(a, u192_ctz64(d.w[0]));
        }
        if ((d.w[1] | d.w[2]) == 0 && (d.w[0] >> 32) == 0) {
            std::uint32_t r32;
            const u192 q = divmod_small(a, std::uint32_t(d.w[0]), r32);
            rem = u192(r32);
            return q;
        }
#ifndef __CUDA_ARCH__
        if ((d.w[1] | d.w[2]) == 0) { // d < 2^64: 128 / 64 steps
            u192 q(0);
            u128 r = 0;
            for (int i = 2; i >= 0; --i) {
                const u128 cur = (r << 64) | a.w[i];
                q.w[i] = u64(cur / d.w[0]);
                r = cur % d.w[0];
            }
            rem = u192(r);
            return q;
        }
#endif
        u192 q(0), r(0);
        for (int i = 191; i >= 0; --i) {
            r = shl(r, 1) | u192((a.w[i / 64] >> (i % 64)) & 1);
            if (r >= d) { r = r - d; q.w[i / 64] |= u64(1) << (i % 64); }
        }
        rem = r;
        return q;
    }
    U192_HD friend u192 operator/(const u192& a, const u192& d) { u192 r; return divmod(a, d, r); }
    U192_HD friend u192 operator%(const u192& a, const u192& d) { u192 r; divmod(a, d, r); return r; }

    // ---- compound
    U192_HD u192& operator+=(const u192& b) { return *this = *this + b; }
    U192_HD u192& operator-=(const u192& b) { return *this = *this - b; }
    U192_HD u192& operator*=(const u192& b) { return *this = *this * b; }
    U192_HD u192& operator/=(const u192& b) { return *this = *this / b; }
    U192_HD u192& operator%=(const u192& b) { return *this = *this % b; }
    U192_HD u192& operator&=(const u192& b) { return *this = *this & b; }
    U192_HD u192& operator|=(const u192& b) { return *this = *this | b; }
    template <class S, std::enable_if_t<is_builtin<S>, int> = 0>
    U192_HD u192& operator>>=(S s) { return *this = shr(*this, unsigned(s)); }
    template <class S, std::enable_if_t<is_builtin<S>, int> = 0>
    U192_HD u192& operator<<=(S s) { return *this = shl(*this, unsigned(s)); }
    U192_HD u192& operator++() { return *this = *this + u192(1); }
};
static_assert(std::is_trivially_copyable<u192>::value, "kernel parameters hold u192");

// Trailing zeros of x != 0.
U192_HD std::uint32_t u192_ctz(const u192& x) {
#ifdef __CUDA_ARCH__
    if (x.w[0]) return std::uint32_t(__ffsll((long long)x.w[0]) - 1);
    if (x.w[1]) return 64 + std::uint32_t(__ffsll((long long)x.w[1]) - 1);
    return 128 + std::uint32_t(__ffsll((long long)x.w[2]) - 1);
#else
    if (x.w[0]) return std::uint32_t(__builtin_ctzll(x.w[0]));
    if (x.w[1]) return 64 + std::uint32_t(__builtin_ctzll(x.w[1]));
    return 128 + std::uint32_t(__builtin_ctzll(x.w[2]));
#endif
}

// x mod m for a small constant m: the words weighted by 2^(64 i) mod m.
template <std::uint32_t m>
U192_HD std::uint32_t u192_mod(const u192& x) {
    constexpr std::uint64_t p64 = (~0ull % m + 1) % m; // 2^64 mod m
    constexpr std::uint64_t p128 = (p64 * p64) % m;    // 2^128 mod m
    return std::uint32_t(((x.w[2] % m) * p128 + (x.w[1] % m) * p64 + x.w[0] % m) % m);
}

// q m for m < 2^32, mod 2^192 (three 64 x 32 products).
U192_HD u192 u192_mul_small(const u192& q, std::uint32_t m) {
    using u128 = unsigned __int128;
    const u128 t0 = u128(q.w[0]) * m;
    const u128 t1 = u128(q.w[1]) * m + std::uint64_t(t0 >> 64);
    return u192::from_words(std::uint64_t(t0), std::uint64_t(t1), q.w[2] * m + std::uint64_t(t1 >> 64));
}

// A h + V for h < 2^64 (three 64 x 64 products).
U192_HD u192 u192_mul_u64_add(const u192& A, std::uint64_t h, const u192& V) {
    using u128 = unsigned __int128;
    const u128 t0 = u128(A.w[0]) * h + V.w[0];
    const u128 t1 = u128(A.w[1]) * h + V.w[1] + std::uint64_t(t0 >> 64);
    return u192::from_words(std::uint64_t(t0), std::uint64_t(t1), A.w[2] * h + V.w[2] + std::uint64_t(t1 >> 64));
}

// Hex, without leading zeros (host).
inline std::string u192_hex(const u192& v) {
    char t[64];
    if (v.w[2]) snprintf(t, sizeof t, "0x%llx%016llx%016llx", (unsigned long long)v.w[2], (unsigned long long)v.w[1], (unsigned long long)v.w[0]);
    else if (v.w[1]) snprintf(t, sizeof t, "0x%llx%016llx", (unsigned long long)v.w[1], (unsigned long long)v.w[0]);
    else snprintf(t, sizeof t, "0x%llx", (unsigned long long)v.w[0]);
    return t;
}
