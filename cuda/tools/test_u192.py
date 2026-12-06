"""Checks tools/test_u192.cu's output with Python integers mod 2^192 (reads stdin)."""
import sys

M = 1 << 192
MASK = M - 1


def ctz(x):
    return (x & -x).bit_length() - 1


def main():
    count = bad = 0
    for line in sys.stdin:
        f = line.split()
        if not f or f[0] != "T":
            continue
        a, b = int(f[1], 16), int(f[2], 16)
        sh, m, h = int(f[3]), int(f[4]), int(f[5], 16)
        got = f[6:]
        want = [a + b, a - b, a * b, -a, ~a, a & b, a | b, a ^ b, a >> sh, a << sh]
        want = ["%048x" % (v & MASK) for v in want]
        want += ["%048x" % (a // b), "%048x" % (a % b)] if b else ["0" * 48, "0" * 48]
        want.append("".join(str(int(c)) for c in (a < b, a <= b, a > b, a >= b, a == b, a != b)))
        want.append(str(999 if a == 0 else ctz(a)))
        want += [str(a % 3), str(a % 9), str(a % 81), str(a % 5)]
        want += ["%048x" % ((a * m) & MASK), "%048x" % ((a * h + b) & MASK)]
        want.append(str(int(a != 0)))
        want += ["%016x" % (a & (2**64 - 1)), "%08x" % (a & 0xffffffff), "1"]
        count += 1
        if got != want:
            bad += 1
            if bad <= 5:
                names = "add sub mul neg not and or xor shr shl div mod cmp ctz m3 m9 m81 m5 mulsmall muladd bool u64 u32 inc".split()
                for name, g, w in zip(names, got, want):
                    if g != w:
                        print("MISMATCH %s: a=%x b=%x sh=%d m=%d h=%x got %s want %s" % (name, a, b, sh, m, h, g, w))
    print("u192 differential test: %d cases, %d mismatches" % (count, bad))
    sys.exit(1 if bad or not count else 0)


if __name__ == "__main__":
    main()
