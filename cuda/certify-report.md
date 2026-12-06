# Certified Collatz runs: implementation and measurements

Branch `research/certify` of `fast-collatz` from main `0b228f8` (5 Dec 2026), in
`~/aru_answer_to_collatz/certify-20261206` on crambor-desktop (RTX 5070 Ti, 8 cores).
All timings come from that machine with no other GPU jobs
running. The settings are those of the quick start, but with B = 28 and C = 123, as in
`configs/local.ini`.

## What was built

| Piece | Where | What it does |
|---|---|---|
| Certificate emission | `-DARU_CERTIFY=1`: `certify.hpp`, hooks in `collatz_cudav7.cu`, `shard72_gpu.cuh`, `shard72_batch.hpp` | The tree search writes one class record wherever it prunes. The GPU writes each step-3 start's suffix and step count into a per-warp buffer segment. The host writes a prefix record for each depth-M class and digests the stream with SHA-256. Hash and cutoffs are unchanged. |
| Independent checker | `tools/cert_check.cpp` | Checks coverage (dyadic tiling of the claims) and every class record (an affine identity with the end points of the q range). It checks every start of every prefix record with exact arithmetic against Good(n). It shares no code with the program. It writes a receipt that is bound to the certificate's digest. |
| Ledger | `tools/cert_ledger.py` | Combines receipts into complete windows and a verified frontier "every n < X", with a chained digest and bounded state. |
| Tests | `tools/cert_validate.sh`, `cert_tamper.cpp`, `tamper_trials.sh`, `bug_trials.sh`, `audit_trials.sh`, `cert_witness.py`, `test_ledger.py` | Validation matrix, certificate tampering, broken-program builds, sampled audits, a second-opinion check in Python, and ledger tests. |

`CERTIFY.md` gives the statement, the stream format and the trust base.

## Summary

- **The validation works and it is sound.** The checker accepted every honest run, from
  N = 32 to 40 over the whole range and for N = 56 and 72 work units, including windows
  starting at 2^53, 2^70 and 2^80. It rejected every structural tamper and every
  deliberately broken program build that changed an outcome. The program itself reported
  exit code 0 and a plausible hash for each of those builds. Wherever the checker accepted
  a tampered certificate, Python integers confirmed that the edited witness was still true.
- **Compression comes from the sieve tree, not from per-start data.** At N = 36,
  103,420 class records cover 99.07% of all starts. They take 0.5% of the bytes and 2% of
  the checking time. The remaining 0.93% (the depth-M prefixes) need per-start checking.
  They make up 99.5% of the certificate, at about 106 words per prefix.
- **The real costs are moving and checking the per-start part, not producing it.**
  - The kernel bookkeeping costs +8.6% at N = 52, and writing every word on the GPU costs
    +32%.
  - A full certificate is about 0.017 to 0.027 bits per start: roughly 6 TB at N = 52, or
    about 170 GB/s at 5070 Ti speed. That is too much to copy off the GPU.
  - Checking it on CPUs costs about 67 µs per prefix per core, about 20,000 cores per
    5070 Ti.
- **What that implies:** check the structural layer always (it is cheap and complete). For
  the per-start layer, either sample it (an audit, which catches systematic bugs almost
  surely and isolated faults with probability ≈ the sampled fraction) or verify it on the
  GPU with a second, independent kernel. That kernel is not built yet.

## Correctness

### Validation matrix (`tools/cert_validate.sh`)

Each configuration was built with and without `ARU_CERTIFY`. Each run had to give the same
hash and cutoffs, and the checker had to accept. These all pass on the final kernel, and
earlier versions passed the same set.

| Configuration | Hash | Certificate | Note |
|---|---|---|---|
| N=32, B=24, whole range | 6A67D0AA | 21 MiB | |
| N=36, B=28, whole range | 8A940398 | 220 MiB | also passes with `ARU_CERTIFY_STEPS=0` |
| N=36, B=24, 1 host thread | F44E5B98 | 285 MiB | earlier version |
| N=36, B=24, S = 2^53 | D43819A9 | 285 MiB | shifted window |
| N=36, B=24, window shift 7 | D96D4D69 | 285 MiB | window exits |
| N=40, B=28, whole range | 63A425C8 | 2921 MiB | 7.2M prefixes, 741M step-3 starts |
| N=56, 4 work units at depth 34, S = 0 and 2^70 | 5EB99A48 / 829ADE9C | 17 MiB | `--claim` per case line |
| N=72 edge unit at depth 61, S = 0 and 2^80 | DA64C8E9 / 993A2E2E | 4.6 KB | a CPU-fallback prefix, states above 2^64 |

The one failure found during development was in the claim itself. The window [0, 2^N)
contains n = 0, for which the root claim "n even ⇒ T(n) = n/2 < n" is false. The
statement is now the positive integers of the window.

### Tampered certificates (`tools/tamper_trials.sh`, N = 32, 8 random trials per mode, final checker)

| Change | Rejected | Accepted |
|---|---|---|
| drop a class record, duplicate one, drop a prefix record, move a class to its sibling, move it and drop the sibling's record, change a class's rule | 48 / 48 | 0 |
| stop a listed start one jump (13 steps) early | 8 / 8 | 0 |
| unlist a start (claim the sieve closed it) | 6 | 2 |
| give a start's witness to another start | 6 | 2 |
| run a listed start one jump longer | 0 | 8 |
| change the exit field | 0 | 8 |

An accepted change is only a problem if the edited certificate is false. It never was.
For each accepted case, `tools/cert_witness.py` recomputed the start with Python integers
and found the relation. For example, an unlisted start closes by OEE 23 steps after M, and
one jump later a path is still below its start. The exit field now carries no claim beyond
"cutoff", so changing it has no effect.

### Broken program builds (`tools/bug_trials.sh`)

Each bug is consistent: the CPU mirror shares it, so the program's own GPU-against-CPU spot
checks cannot see it, except in the GPU-only case. Results at N = 36 and B = 28:

| Bug | Program | Checker |
|---|---|---|
| none | rc 0, 8A940398 | accepted |
| preimage sieve also drops n = 0 mod 9 | rc 0, 1E575E55 | rejected, 10.5M starts fail |
| lookahead keeps 30/306 bit too little margin | rc 0, 56B6632C | rejected, 620,588 starts |
| one wrong jump-table value (of 8192) | rc 0, D8B6F352 | rejected, 17,156 starts |
| J2 limit 4× too generous | rc 0, A7EB1C44 | rejected, 16.1M starts |
| tree OEE rule one level early | rc 0, 8364AC12 | rejected, 40,451 class records |
| J2 limit 10/9 too generous, GPU only | rc 1 (its prefix spot check fired) | rejected (truncated stream, coverage gap) |

At N = 32, the 10/9 J2 bug (GPU and CPU, or GPU only) gave the clean hash 6A67D0AA. It
changed no outcome, so accepting that run was correct. Without a reference hash for a new
range, nothing in the program itself flags any of the consistent bugs above.

## Cost

All runs are whole range from 0, with B = 28 and 4 host threads. The minimum of 2 runs is
quoted, and setup is about 0.6 s.

### On the GPU (N = 52)

| Build | Wall time | vs plain |
|---|---|---|
| plain (3 slots) | 35.4 s | |
| certify, step count + exit code, shared atomic, nothing written to the host (first version) | 40.4 s | +14% |
| certify, step count only, shared atomic, nothing written to the host | 39.2 s | +10.5% |
| certify, step count, per-warp segments, nothing written to the host (2 slots; plain at 2 slots: 35.4 s) | 38.5 s | +8.6% |
| plain (1 slot) | 43.7 s | |
| certify, kernel changes only (1 slot) | 47.3 s | +8.2% |
| certify, every word written on the GPU, dropped on the host (1 slot) | 57.9 s | +32% |

The per-step exit-code select cost about 4 points, and the step counter itself costs about
0.3%. The rest is per prefix and per survivor (the reservation and the store) and three
more registers (52 → 55, at the same occupancy). Full buffers need up to about 1.2 GB per
in-flight batch of 2^20 prefixes. With 12 batches in flight, 16 GB was not enough, hence
the 1-slot runs.

### Size

| N | Prefixes | Step-3 starts | Words | Bits per start |
|---|---|---|---|---|
| 36 | 626,525 | 55.5M | 57.7M (220 MiB) | 0.0269 |
| 40 | 7.23M | 741M | 766M (2.9 GiB) | 0.0223 |
| 44 | about 89M (estimated) | | 9.53G (35.5 GiB) | 0.0173 |

The word count grows about 1.88× per bit. That extrapolates to about 1.5 × 10^12 words
(6 TB) at N = 52, or about 170 GB/s at the 5070 Ti's speed: more than PCIe can carry, before
counting any checker. zstd shrinks it 2.1× at level 3 and 2.9× at level 19. Producing and
storing the stream on the host ran at about 0.4 GB/s with one SHA-256 lock (N = 40: 9.0 s
against 1.0 s). Hashing each chunk in its own thread cut the N = 36 overhead by about a
fifth.

### Checking (8 cores of the same host)

| N | Check time | Exact steps | Per prefix |
|---|---|---|---|
| 32 | 0.76 s | 0.47G | |
| 36 (B=28) | 4.7 s (5.9 s without step counts) | 5.7G | |
| 40 (B=28) | 60.9 s | 72.3G | 10,000 steps, 67 µs per core |

The same N = 40 run took 1.0 s, of which about 0.4 s was GPU time. At N = 52 the GPU retires
about 3 × 10^8 prefixes per second, so a full CPU check would need about 20,000 cores per
5070 Ti. The structural layer alone (`--sample 0`: coverage and all class records) took
0.11 s at N = 36 against 4.67 s for everything.

### Audits (`--sample P`, `tools/audit_trials.sh`)

| Fault | P | Prefixes checked | Caught |
|---|---|---|---|
| wrong jump-table entry (17,156 bad starts) | 10^-4 | ~64 | 9 / 10 |
| | 10^-3 | ~628 | 10 / 10 |
| | 10^-2 | ~6,150 | 10 / 10 |
| one bad start (a witness stopped one jump early) | 10^-2 | ~6,300 | 0 / 20 |
| | 0.1 | ~62,000 | 10 / 100 |
| | 0.5 | ~313,000 | 12 / 20 |

A systematic bug touches many prefixes, so a tiny sample finds it. An isolated fault (a
flipped bit, one bad kernel launch) is found with probability about P, as in the original
design discussion.

## Bookkeeping

`tools/ledger_demo.sh` certified the windows [k 2^32, (k+1) 2^32) in the order 2, 0, 3,
1, 4. Each was checked into a receipt carrying the program's own SHA-256. The frontier went
0 → 1 → 1 → 4 windows ("every n < 2^34 is verified"). Window 4's certificate had one
prefix record removed, so the checker rejected it and the ledger refused the receipt. The
whole ledger is 208 bytes. `tools/test_ledger.py` passes 851 checks:
- arrival out of order;
- the same chain digest for any arrival order;
- refused overlaps, sampled receipts, windows beyond the limit, a different N, and starts
  off the grid;
- 200 windows with never more than 4 held.

## What to do with it

1. **Always:** check coverage and the class records. They are about 0.5% of the stream
   and about 2% of the checking time, and they catch any wrong tree rule or gap. This needs
   the class records and the prefix list, without the per-start words.
2. **Per-start layer, choose one:**
   - **On-GPU checker (not built).** An independent kernel would consume the buffer in
     device memory, so nothing crosses PCIe. The CPU checker does about 10,000 single
     steps per prefix, against about 1,000 bit tests plus a few hundred jumps on the GPU.
     A kernel using a jump table it verifies itself (each entry is an exact identity it
     can check for all 2^K residues) should cost roughly one to a few times the solve.
     That is an estimate to measure, not a result.
   - **Audits:** commit to per-prefix digests (a Merkle root per unit), open a random
     fraction, and check those with `cert_check`. This is cheap, and it is a statistical
     guarantee for isolated faults.
3. `ARU_CERTIFY_STEPS=0` saves about 0.3% on the GPU and costs about 25% more checking.
   Either setting is fine.
4. Succinct proofs are not realistic for the per-start layer. At about 10,000 checker
   steps per prefix, the work over 2^72 is far beyond any prover. They could still cover
   the ledger or sampled units.

## Not done

- Stream mode (`hero_run.py`) and GPU expand are not covered.
- B = 32 (the B200 setting) and the B200 itself were not tested.
- No hero-scale run was certified. The largest whole range certified is N = 40.
- The on-GPU checker and per-prefix Merkle commitments are designs, not code.
