#!/usr/bin/env python3
"""Check single start claims with Python integers, as a second opinion on cert_check.

  cert_witness.py N S BASE SUFFIX listed STEPS EXIT    # a start listed with (steps, exit)
  cert_witness.py N S BASE SUFFIX unlisted B           # a start closed by the sieve

The start is n = BASE + (S / 2^M + SUFFIX) 2^M with M = N - 10. Prints every relation that
holds, so an accepted tampered witness can be seen to be still true.
"""
import sys


def T(x):
    return x // 2 if x % 2 == 0 else (3 * x + 1) // 2


def Tk(x, k):
    for _ in range(k):
        x = T(x)
    return x


def relations(x, n):
    found = []
    if x < n:
        found.append("descent %d < n" % x)
    if x % 3 == 2 and (2 * x - 1) // 3 < n and T((2 * x - 1) // 3) == x:
        found.append("PM m=%d" % ((2 * x - 1) // 3))
    if x % 9 == 8:
        m = 4 * (x + 1) // 9 - 1
        if 1 <= m < n and Tk(m, 2) == x:
            found.append("J2 m=%d" % m)
    if x % 2 == 1 and x >= 3:
        l = len(bin(x)) - len(bin(x).rstrip("1"))
        m = (x - 1) // 2
        if Tk(x, l) % 4 == 0 and m < n and Tk(x, l + 2) == Tk(m, l + 1):
            found.append("OEE m=%d" % m)
    return found


def main():
    a = sys.argv[1:]
    N, S, base, suffix = int(a[0]), int(a[1], 0), int(a[2], 0), int(a[3])
    M = N - 10
    n = base + ((S >> M) + suffix) * 2 ** M
    x = Tk(n, M)
    print("n = %d" % n)
    if a[4] == "listed":
        steps, ex = int(a[5]), int(a[6])
        y = Tk(x, steps)
        print("claimed exit %d after %d steps; relations at T^(M+%d)(n): %s" % (ex, steps, steps, relations(y, n) or "none"))
    else:
        B = int(a[5])
        for i in range(B + 1):
            r = relations(x, n)
            if r:
                print("closes %d steps after M: %s" % (i, r))
                return
            x = T(x)
        print("does not close within B=%d" % B)


main()
