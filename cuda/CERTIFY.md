# Certificates (`ARU_CERTIFY=1`)

A certificate lets someone who does not trust the machine, the build or the sieves check a
run. `collatz_cudav7.cu` built with `-DARU_CERTIFY=1` writes one while it runs, and
[`tools/cert_check.cpp`](tools/cert_check.cpp) checks it. The checker shares no code with
the program, and it knows nothing about lookahead tables, jump tables or the 306/485
approximation. It checks every claim exactly against one relation.

## What is certified

The shortened map is T(x) = x/2 for even x and (3x+1)/2 for odd x. A start n is **Good**
when there are m, u and w with

    1 <= m < n   and   T^u(n) = T^w(m),

that is, the path of n reaches a state of the path of a smaller start. Descent is the case
w = 0 and m = T^u(n). The merge rules (PM, J2, OEE, the preimage sieve) are the cases w > 0.

A run over the window [S, S + 2^N) certifies:

> every positive integer n in [S, S + 2^N) other than 1 is Good.

By strong induction this means: if every n < S reaches 1, then so does every n < S + 2^N.
Because m < n is strict, there is no circular reasoning. For S = 0 the window is
[1, 2^N), and n = 1 is the base case.

## The stream

The stream is little-endian u32 words, split into chunks. Each chunk is a word count
followed by that many words. The first chunk is the header:

| Words | Content |
|---|---|
| 0-1 | magic `COLLCERT` |
| 2 | version (1) |
| 3-10 | N, M = N - 10, K (jump size), C (cutoff bits), preimage modulus, merge exits, window shift, THREEPOWEROFFSET |
| 11-14 | S, as a 128-bit number |
| 15-30 | lookahead width B of each of the 16 odd-count groups |

Every chunk after that holds whole records:

- **Class record** (3 words): `1 | k << 8 | rule << 16`, then r as 64 bits. It covers
  every n = r mod 2^k in the window and claims that each one is Good by `rule`: descent (1),
  PM (2) or OEE (3). The program's tree search writes one wherever it prunes a branch.
- **Prefix record** (3 + c words): `2 | group << 8 | c << 16`, then the depth-M residue
  `base` as 64 bits, then c survivor words. It covers the 2^10 starts n = base + h 2^M of
  the window. Each survivor word is `suffix | exit << 10 | steps << 13`, for a start that
  ran in step 3. The step count says that after M + steps steps the path closes. The exit
  field only marks cutoffs (4); the checker works out the relation itself. With
  `ARU_CERTIFY_STEPS=0` the GPU counts no steps, steps is 2^19 - 1, and the checker
  searches the path for the first closing relation. The starts that are not listed are the
  ones the program removed in step 2.

The program also writes two root classes: n even (descent at step 1) and n = 1 mod 4
(descent at step 2). The case line `3 2 2 9 1 0` leaves these out. Set
`COLLATZ_CERT_ROOT=0` when the case file is only part of the range.

On the GPU, each persistent warp appends its prefixes to its own segment of the batch's
buffer, with no atomics (`ARU_CERT_SEGMENTS=0` uses one shared atomic counter instead,
which is about 2% slower). Each candidate writes its own word when it exits, and the host
writes the records when the batch retires. If a segment is too small, the batch reruns
with more room, as the cutoff buffer already does. A batch of 2^20 prefixes needs up to
about 1.2 GB, depending on its odd-count group. `COLLATZ_CERT_WORDS` sets the starting
room. The run's hash and cutoff list are the same with and without `ARU_CERTIFY`.

`COLLATZ_CERT=path` writes the stream to a file. The program always prints the stream's
SHA-256, so a run can commit to exactly what it produced. That digest is the SHA-256 of
each chunk's SHA-256, in file order, so the worker threads can hash in parallel.
`COLLATZ_CERT_OFF=1` keeps the kernel changes but writes nothing. `COLLATZ_CERT_DISCARD=1`
writes every word on the GPU but nothing on the host. Both are for timing.

## What the checker does

1. **Coverage.** Each record covers a 2-adic class r mod 2^k. Bit-reversing r maps it to a
   dyadic interval. The checker sorts the intervals and requires them to tile each claimed
   class exactly, with no gaps, no overlaps and nothing outside. The default claim is
   everything; `--claim k:r` sets one per case line of a work unit. The number of window
   members of the records must equal the claim's member count (2^N - 1 for the whole window
   from 0). Comparing counts alone would not be enough: a gap and an overlap can cancel out.
2. **Class records.** For n = 2^k q + r, the first k parities are fixed by r, so
   T^j(n) = A_j q + B_j for j <= k. For the claimed rule, the checker looks for a step j
   where the smaller start m is also affine in q:
   - descent: m = A_j q + B_j;
   - PM: m = (2 T^j(n) - 1)/3;
   - OEE: m = (T^j(n) - 1)/2, with T^(l+1)(m) = T^(j+l+2)(n) checked as an identity of
     affine forms.

   m's own path must be fixed for every q. Because m < n is linear in q, testing the two ends
   of the window's q range covers every member. Small members that the class argument
   misses (at most 4096, each below 2^40) are followed to descent one at a time and counted.
3. **Prefix records.** Each of the 1024 starts is checked separately, with exact 128-bit
   arithmetic (192-bit when the checker is built with `-DCERT_WIDE=1`):
   - A listed start is stepped M + steps times. At that point x, one of these relations
     must hold:
     - descent, x < n;
     - PM, (2x-1)/3 < n;
     - J2, n1 = 4(x+1)/9 - 1 < n with T^2(n1) = x;
     - OEE, m = (x-1)/2 < n with T^(l+1)(m) = T^(l+2)(x).

     With a window shift, a descent within K more steps is also accepted.
   - An unlisted start must be a preimage of a smaller start: n = 2 mod 3, 4 mod 9 or
     10 mod 81, checked by stepping the smaller start forward. Otherwise it must close by
     descent, PM, J2 or OEE within B steps after step M, where B is the lookahead width of
     its odd count.
4. **Exceptions.** Cutoff starts, and any start whose step count saturated, are followed
   with arbitrary precision until they descend.

`--sample P` checks the starts of a random fraction P of the prefix records, as an audit.
Coverage and all class records are still checked in full.

`--receipt FILE` writes JSON with the claim, the parameters, the starts covered, the
certificate's digest (the same one the program printed) and the verdict.
[`tools/cert_ledger.py`](tools/cert_ledger.py) folds accepted, unsampled receipts into
complete windows and a frontier ("every n < X is verified, given every n < S0
converges"), with a chained digest and at most `--limit` open windows.
`tools/ledger_demo.sh` runs the whole chain on four windows of 2^32.

## What is trusted

The checker (about 650 lines), the C++ compiler, and the machine that runs the checker.
The program, its tables, its GPU and its host are not trusted. Neither is any lemma about
the 306/485 approximation, because each instance of a rule is checked exactly. A wrong
sieve, table entry or kernel shows up as a start that does not close, or as a gap.

## Limits of this version

- It covers the jump kernel with merge exits, `ARU_SHARD_CARRY=1`, and 5-word records. GPU
  expand and stream mode (`hero_run.py`) are not covered yet.
- The window must end at or below 2^86, as in the program. Windows up to 2^118 need an
  `ARU_WIDE=1` program and checkers built with `-DCERT_WIDE=1` (192-bit arithmetic, in
  `tools/cert_u192.hpp`). A 128-bit checker refuses such a certificate.
- Checking costs about as much as solving again, but on the CPU. See the measurements in
  `certify-report.md`.
