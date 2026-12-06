# Certified Collatz runs: method, GPU checker and storage tiers

The work tree is `~/aru_answer_to_collatz/certify-20261206` on crambor-desktop (RTX 5070 Ti,
8 cores), branch `research/certify` from main `0b228f8` (committed, ported onto the `cuda/` layout, as `feat/certify-192`). The
earlier certificate format and CPU checker are described in `CERTIFY.md` and
`certify-report.md` there. This report adds:
- the GPU checker;
- an order-independent certificate digest;
- the receipt archive;
- the storage model;
- what each storage step gives up.

## 1. What a run proves

Take T(x) = x/2 for even x and (3x+1)/2 for odd x. A start n is **Good** if its path meets the
path of a smaller start: there are m, u and w with 1 <= m < n and T^u(n) = T^w(m). In
descent, the path drops below n (w = 0). In the merge rules (PM, J2, OEE, the preimage
sieve), it meets the path of an explicit smaller m (w > 0).

A run claims that every n in its window [S, S + 2^N), apart from 1, is Good. By strong
induction, "every n < S reaches 1" then gives "every n < S + 2^N reaches 1". Since m < n is
strict, the argument is not circular. A frontier, "every n < X is verified", is a chain of
such windows from a known base.

## 2. How the evidence is produced and checked

| Layer | Produced by | Size | Checked by |
|---|---|---|---|
| **Class records** (k, r, rule) | The CPU tree search prunes the branch r mod 2^k when its first k parities prove every member Good (descent, PM, OEE). | About 0.12 per prefix, 3 words each. At N=36, 103k records cover 99.07% of starts. | `cert_check`: an affine identity for each record, tested at both ends of its q range. |
| **Prefix list** | Each branch that reaches depth M = N−10 becomes a prefix of 1024 starts and goes to the GPU. | 3 words per prefix. | `cert_check`: coverage. All records together must tile the window's 2-adic classes, with no gaps or overlaps. |
| **Per-start words** | The GPU removes about 90% of each prefix's starts with the preimage sieve and the lookahead table. The rest (about 100 per prefix) are jumped until they close. Each one leaves a word: its suffix and its step count. | About 100 words per prefix. That is 97% of the certificate. | **New:** `cert_gpu.cuh` on the GPU, or `cert_check` on the CPU. |

Both checkers test every start against Good(n) with exact arithmetic:
- a listed start must close at step M + t;
- an unlisted start must have an explicit smaller preimage, or close within the lookahead.

Neither checker shares code with the program. A wrong sieve, table entry or kernel shows up as
a start that does not close, or as a gap in coverage.

## 3. The GPU checker (new): `tools/cert_gpu.cuh`, `COLLATZ_CERT_GPU=1`

After each batch, an independent kernel reads that batch's per-start words in GPU memory. It
uses one warp per prefix, its own 128-bit arithmetic, and no program tables or sieves. Starts
it cannot finish (cutoffs, and paths above 128 bits) go to the host, which follows them with
arbitrary precision until they descend.

Only the structural stream (class records, plus 3-word prefix records) reaches the host, and
`cert_check` checks it. `COLLATZ_CERT_GPU=2` also writes the full stream, so the GPU's
start-by-start counts can be compared with the CPU's. A rejection makes the program exit
with code 1.

### Validation

| Test | Result |
|---|---|
| 12 configurations | All accepted by both checkers, with the same hash and cutoffs as the plain build. The GPU's preimage, lookahead and listed counts equal the CPU checker's exactly. The configurations: N=32; N=36 (also at S=2^53, with window shift 7, and without step counts); N=40; four 56-bit units at S=0 and S=2^70; the 72-bit edge unit, with a CPU-fallback prefix and states above 2^64, at S=0 and S=2^80. The optimised v2 kernel passed the same set again. |
| Deliberately broken program builds (N=36, B=28) | Each program exits with code 0 or 1 and a plausible hash. The GPU check rejects: preimage sieve bug, 10.5M failures; lookahead margin, 620,588; one wrong jump-table entry, 17,156; J2 limit 10/9, 2,057,302. These equal the CPU checker's counts. The tree OEE bug lives in the class records: the GPU layer passes, and `cert_check` rejects 40,451 records of the structural stream. |
| Cutoff starts (C=100, 8 shards of a 72-bit sample, 101M prefixes) | The GPU accepted and handed 8,429 starts to the host. The host resolved all 8,429 by descent, and that equals the program's own cutoff count. In comparison mode (v2, one slot), the GPU and CPU counts agree exactly: preimage 47,272,242,608; lookahead 43,791,455,101; listed 12,424,187,603; cutoffs 8,429. |
| GPU memory | Both GPU-check modes keep full per-start buffers on the GPU, about 1.2 GB per batch in flight. At 72 bits, a 16 GB card fits only one or two slots (12 batches ran out of memory). The program then aborts and its stream is rejected, rather than passing. A B200 (180 GB) is not limited. |

### Cost (RTX 5070 Ti, 1 slot, 4 threads)

| N | Plain | Certify kernel only | Certify + GPU check |
|---|---:|---:|---:|
| 40 | 1.03 s | 1.01 s | 3.0 s |
| 44 | 1.37 s | — | 26.2 s |
| 52 | 43.6 s | 47.1 s (+8%) | not run; about 1 hour by extrapolation |
| 70-bit hero sample from 2^73 (B=32, 2 threads, 1.14×10^9 prefixes) | 13.1 s (6.7 s setup) | — | 363 s, accepted, same hash 2AF4F20A |

The checker is correct but slow. It is saturated at about 3.2–3.6×10^6 prefixes/s
(3×10^10 exact steps/s), which is roughly 40–90× the cost of the solve; on the 70-bit hero
sample it is 56×.

The reason is the work asymmetry. The solver removes about 900 starts per prefix with one
table lookup and moves survivors 13 steps per jump. The checker re-derives each of those facts
one step at a time, about 8,850 steps per prefix.

The way out is the checker's own tables, which it builds and verifies at startup. A K-step
jump table is an exact identity that the checker can check for all 2^K residues. Runs of odd
steps also have an exact closed form, and warp work can be compacted. That is the next piece
of work. Until then, the GPU check is practical for sampled units, not for every unit of a
hero run.

## 4. Storage

All figures come from the exact tree counts (`tools/tree_counts.py`). These match the measured
certificates exactly at N = 32, 36 and 40. They also assume about 100 survivors per prefix
(measured: 89–116 depending on B at N ≤ 40, and 93.3 on the 70-bit hero sample with B=32),
and the B200 config: 6×10^8 prefixes/s and 1-minute units.

### The receipt archive (new): `tools/receipt_archive.py`

- **`cert_check` now prints a canonical digest:** the sum mod 2^256 of the SHA-256 of every
  record. It does not depend on record order. The existing stream digest does: re-running the
  same unit with a different thread count changes it every time.
- **A leaf (about 0.9 kB) is the reproducible part of a unit's evidence:** the claim, build
  parameters, verdicts, counts, the canonical digest, the trajectory hash, and the GPU-check
  counts. In the demo, re-running units with 2 threads instead of 4 gave byte-identical
  leaves.
- **An entry replaces all the leaves of a contiguous range of windows.** It holds:
  - the Merkle root over the leaves;
  - totals, and the XOR of unit hashes (the range's hash however it was split);
  - S leaves chosen by Fiat–Shamir from the root, each with its Merkle path.
- **`fold-entries`** folds entries into a group (for example an octave), with one root and
  totals.
- **Tested on 16 real 2^32 windows (`tools/archive_demo.sh`, `tools/archive_reverify.sh`):**
  - a re-run of a sampled unit matches its stored leaf, and its path reaches the root;
  - an unsampled unit reports "not retained";
  - rebuilding an entry from regenerated leaves reproduces its root exactly;
  - changing one count by one, or one hex digit of a digest, is detected.

### What each step keeps

| Step | Kept | [2^71, 2^72) | Everything to 2^100 |
|---|---|---:|---:|
| 0 Full certificate | every record and every per-start word | ~1 EB | ~10^26 B |
| 1 GPU check | class records + 3 words per prefix | ~32 PB | ~10^24 B |
| 2 Leaves | 0.9 kB per 1-minute unit | 60 MB | 8 PB |
| 3 Entries | 4,096 entries per octave, 8 sampled leaves each | 45 MB | **2.2 GB** |
| 3' Entries, smaller | 64 entries per octave, 4 samples each | <1 MB | 21 MB |
| 4 Groups + chain | one root per octave, plus the chain digest | 0.3 kB | ~10 kB |

Step 3 grows only with the number of octaves: about 50–110 MB per octave at 4,096 entries,
whatever the octave. The two knobs are entries per octave and samples per entry.

## 5. What each step gives up

The mathematical claim is the same at every step. Each window's claim was established by
checks that ran **before** its evidence was folded away. What the steps give up is
**independence** (step 1) and **later auditability** (steps 2–4): what someone can re-check
afterwards, at what cost, and with what chance of catching an error.

**Step 0 → 1: per-start words checked on the GPU instead of stored for the CPU.**
- *Lost:* an independent CPU re-check of the per-start layer after the fact.
- *Trust changes:*
  - Before, the trust base was `cert_check`, its compiler and the checking machine.
  - Now it also includes `cert_gpu.cuh` (independent code, about 350 lines) and the worker's
    GPU running it correctly.
- *Failure modes:*
  - A fault that corrupts only the solve, or only the check, causes a rejection.
  - A fault that corrupts both consistently, in the same batch, would pass. That is unlikely,
    because the two kernels use different arithmetic and different code paths.
  - A dishonest worker could skip the check entirely. Step 1 cannot detect that; replication
    must (see below).
- *Kept:* the structural layer, checked in full by the CPU.

**Step 1 → 2: the structural stream is checked and discarded. One leaf per unit is kept.**
- *Lost:*
  - Re-checking a unit's class records and coverage later means re-running the unit, which
    regenerates the same records: about 1 GPU-minute plus the CPU check.
  - The canonical digest in the leaf proves that the re-run produced the same records.
- *A limit at hero scale:*
  - `cert_check` checks about 25×10^6 records/s on 8 cores. A B200 emits about 6.7×10^8
    records/s, so a full online check would need about 200 cores per GPU (the nodes have 12).
  - A 1-minute unit (3.6×10^10 prefixes) is also too large for the in-memory coverage sort.
  - So, at that scale, every unit needs a cheap **exact count check**: emitted prefixes and
    class records against the independent tree DP (`tree_counts.py`). That catches dropped or
    duplicated subtrees.
  - On top of that, a random fraction of units gets the **full structural check**. That
    catches systematic rule bugs, like the tree-OEE bug.
  - What can then slip through: an isolated fault that changes a class record of an unsampled
    unit while keeping every count the same.
- *Kept:* everything needed to show that a re-run reproduces the original exactly.

**Step 2 → 3: leaves folded into entries (Merkle root + totals + sampled leaves).**
- *Lost:*
  - **Cheap audits of individual units.** A sampled unit can still be audited for 1
    GPU-minute: re-run it, then compare its leaf and Merkle path with the root. Any other unit
    needs every leaf of its entry regenerated (`verify-window`), which means re-running the
    whole entry.
  - **Detection power of later audits.** A later audit of the samples catches a problem
    affecting a fraction f of units with probability 1−(1−f)^S. With S=8 that is about 8f for
    a single bad unit, which is close to nothing.
  - **The ability to point at a single unit** ("this unit was done by worker X with build
    Y") without recomputation.
- *Kept:* totals, the range's hash, and a root that any full recomputation must match bit for
  bit. The samples are chosen by the root, so the producer could not pick which units stay
  auditable.

**Step 3 → 4: entries folded into one root per octave plus the chain.**
- *Lost:*
  - Per-range results and samples. Any later audit means recomputing an octave.
  - All that is left is "this octave was accepted, and here is the hash a full recomputation
    must reproduce".
- Not recommended: step 3 already costs only about 2 GB to 2^100.

### Online validation must happen before folding

Folding is only safe if each unit's evidence was challenged while it was still available:
1. **Per unit:** the GPU check is accepted; the structural stream is accepted (all of it while
   that is affordable, otherwise the count check plus sampled full checks); and cutoffs are
   resolved.
2. **Replication:** a random fraction p of units is re-run on a different GPU or worker, and
   its leaf is compared with the original. Leaves are deterministic, so they must be equal.
   This is the only defence against a dishonest worker and against faults that a worker's own
   checks share. A unit is folded only after its replication, if it had one, agreed.

## 6. Not done yet

- **GPU checker speed:** its own verified jump tables, closed-form odd runs, and work
  compaction.
- **The per-unit count check** against `tree_counts.py`. The DP exists; it is not yet wired
  to the program's per-unit counts.
- **Replication scheduling and leaf comparison in `hero_run.py`.** Certificates also do not
  cover stream mode or GPU expand yet, and hero units are case-line groups whose claims need
  wiring into leaves.
- **The canonical digest** is a sum of hashes. It is fine for detecting accidental
  differences, but not collision-resistant against a forger with a huge choice of records.
  For adversarial settings, use a lattice-based homomorphic hash (LtHash) or a sorted Merkle
  tree.
- **The 2^86 limit:** windows must end at or below 2^86 (128-bit arithmetic in the solver and
  both checkers).

## 7. A 1 TB plan, dual execution, overhead and adversarial analysis

### Fitting [1, 2^100) into 1 TB (`analysis/budget_1tb.py`)

| Plan | Size (JSON) |
|---|---:|
| Every leaf up to 2^84; above that, 65,536 entries per octave with 64 sampled leaves each | 424 GB |
| Every leaf up to 2^85; above that, 262,144 entries × 16 samples | 645 GB |
| Every leaf up to 2^86 (as far as 128-bit code reaches; about 2,000 B200-years of compute) | 953 GB |

A binary leaf would be about 3× smaller than the JSON one, so with binary leaves every leaf to
2^86 plus sampled entries above it also fits. With dual execution, the two replicas' leaves are
identical, so one copy is stored.

### Probability that an error survives dual execution

Let q be the chance that a 1-minute unit run suffers a silent hardware fault. U = 8.85×10^12
units to 2^100 (1.06×10^9 to 2^86). Each unit covers 3.7×10^13 starts. The numbers below are
expected escapes over the whole range.

| Error class | Two replicas compare | Expected escapes |
|---|---|---|
| Independent faults, no certificate | 32-bit trajectory hash and cutoffs | U·q·2^-32: **2.1 at q=10^-3**, 0.2 at 10^-4 (to 2^100); 2.5×10^-4 at 10^-3 to 2^86 |
| Same, with a 64-bit hash | 64-bit hash | 5×10^-10 at q=10^-3 |
| Independent faults, GPU check on every unit | leaf (counts + canonical digest + hash), and every start checked | needs a solver fault and a checker fault on the same start: U·q²/(3.7×10^13) ≈ 2×10^-7 at q=10^-3 |
| Deterministic program bug | identical in both replicas | **dual execution cannot see it.** Only the independent checkers can (every unit, or a sample p: escape ≈ (1−p)^(units affected)) |
| Common-mode fault (same GPU model, compiler or erratum in both replicas) | identical | as above; also run replicas on different architectures |
| Colluding workers (an adversary holds a fraction f of identities) | the adversary sees when both replicas are theirs and submits matching fakes | a fraction f² of units can be faked; with trusted re-execution of a fraction p, about (1−p)/p fakes are accepted before the first is caught. Then purge and re-run everything that identity touched |

### Overhead at 2^52 on the RTX 5070 Ti

| Configuration | Time | × plain |
|---|---:|---:|
| Plain (3 slots / 1 slot) | 35.4 s / 43.6 s | 1 |
| Certify kernel (step counts, buffers) | 38.5 s (2 slots) / 47.1 s (1 slot) | 1.08 |
| + GPU check on every unit (extrapolated: 1.39×10^10 prefixes at the measured 3.2–3.6×10^6/s) | 65–72 min | ~90–120 |
| + CPU check of the structural layer (1.55×10^10 records at 25×10^6/s on 8 cores; overlaps with the GPU) | ~10 min of CPU | — |
| The full CPU checker instead | ~32 h on 8 cores | ~2,700 |
| Dual execution | 2× any row | |
| Dual + certify + GPU check on a fraction p of units | 2·(1.08 + ~100p) | p = 1%: ~4.2; p = 0.1%: ~2.4 |

## 8. Adversarial analysis

**Caught, and demonstrated:**
- solver rule bugs (preimage, lookahead, jump table, J2);
- tree rule bugs (OEE), caught by the class-record check;
- truncated streams (an out-of-memory run gave coverage gaps and was rejected);
- tampered certificates;
- cutoff starts and states above 128 bits (handed to the host);
- reruns that are not reproducible (leaves differ);
- edited leaves (the Merkle root changes).

**On the edge:**
1. **The 32-bit trajectory hash** is the weakest fingerprint at 2^100 scale. Widen it to 64 or
   128 bits. That is a small kernel change, but it changes the reference hashes.
2. **The structural layer at hero scale** is protected only by the exact count check plus
   sampled full checks. An isolated fault that changes a class record but keeps every count
   passes in an unsampled unit. (The tree-OEE bug changes counts, so the DP check would catch
   it.)
3. **Arithmetic ranges** are argued, not machine-checked. For example, A·h + V stays below
   2^128 only because windows end at or below 2^86: at N = 80 the bound is 2^126.9. The
   guards for 2^64 carries and overflow are the most likely places for a subtle bug.
4. **The canonical digest** is a sum of hashes. It is forgeable by a party who can choose
   records freely. That does not matter between honest replicas, but an adversarial archive
   needs LtHash or a sorted Merkle tree.
5. **Correlated design errors.** A checker bug that wrongly accepts exactly what a program bug
   produces. Two independent code bases make this unlikely, but not impossible.
6. **The statement layer.** The definition of Good, the induction over windows, the base
   ("every n < S0 converges", taken from earlier work), contiguity in the ledger, and claims
   matching units. The n = 0 issue found earlier was in this layer.
7. **Collusion,** as in the table above. Trusted re-execution and identity costs are the only
   defences.

**Still out of reach:**
- statistical assurance about GPU execution only, never proof;
- a dishonest coordinator or archive owner (publish the chain digest so others can hold it);
- whether everything below 2^71 is correct, which comes from earlier work.

## 9. Formal verification

- **What can be proven is soundness:** "the checker accepts ⟹ every n in the window is Good".
  The converse cannot be guaranteed, because the checker searches only so far (B steps, 2^20
  saturated steps, 2^32 big-number steps). If it gives up on a true start, that is a
  rejection, which is loud. It never becomes a silent acceptance.
- **Theorem prover.** Lean 4 with Mathlib, or Isabelle or Coq. The parts to prove:
  - T and Good;
  - window induction: Good on [S, S+2^N) and convergence below S give convergence below
    S+2^N;
  - each relation (descent, PM, J2, OEE, preimage rules mod 3, 9 and 81), all elementary;
  - the parity-vector affine lemma T^j(2^k q + r) = A_j q + B_j for j ≤ k, which is standard;
  - dyadic tiling for coverage.

  Then either write the CPU checker in Lean and prove it sound (weeks of work), or prove the
  C++ checker's logic against those lemmas.
- **Bit-vector model checking** (CBMC, ESBMC, or Z3/Bitwuzla on the extracted functions) for
  the 128-bit helpers: step and its overflow guard, mod_const, the inverses, far_bound, and
  each merge function, which must imply its relation for all 2^128 inputs. This takes days,
  and it targets the most likely bug class. Making the GPU helpers `__host__ __device__` means
  the verified source is the one compiled for the GPU.
- **Residual trust** after both: the proof kernel, the compiler (a verified compiler such as
  CompCert or CakeML could remove it), the hardware the checker runs on (handled by
  replication), and whether the formal statement matches "Collatz" (a few lines to review).

## 10. Follow-up (2026-12-06, second session): wider hash, sorted digest, faster GPU checker

Work tree: `~/aru_answer_to_collatz/certify2-20261206` on crambor (a copy of the tree above, so
the first session's results stay as they were).

### 64-bit trajectory hash

- The hash is now the XOR of (n + 1) mod 2^64 over every checkpoint of every candidate
  (`Hash = u64` in `collatz_cudav7.cu`). Its **low 32 bits are exactly the old hash**, so the
  README reference hashes, old journals and old leaves still compare on those bits.
- The program prints `Complete hash64 = …` after the unchanged `Complete hash = …` line; case
  lines get `hash64=…` at the end; stream mode's `D` lines carry 16 hex digits
  (`hero_run.py` XORs them as integers, so it needs no change).
- GPU buckets and samples are two words each (low halves, then high halves from `HASH_HI`);
  every spot check (sampled prefixes and forced whole batches) now compares all 64 bits.
- Escape estimate from section 7: U·q·2^-64, about 5×10^-10 at q = 10^-3 over everything up
  to 2^100, instead of about 2.
- Cost, plain N=52 on the 5070 Ti (4 threads, two runs each, nothing else on the GPU): 35.4 s
  → 38.1 s with 3 slots (+7.6%) and 43.5 s → 45.5 s with 1 slot (+4.6%).
- Checked: N=45 and 49 give the README hashes in the low half (67ADD238 original rules,
  514C342E and B53548AB pruned); the legacy kernel, kernel 1 and the carry kernel agree on
  all 64 bits; forced whole-batch CPU replays pass on all 64 bits.

### Order-independent digest

Options, from weakest to strongest:

| Digest | Order-independent | Collision-resistant | Cost | Where it fits |
|---|---|---|---|---|
| Sum mod 2^256 of record SHA-256 (`canonical`, first session) | yes | **no**: with many records to choose from, Wagner's generalised-birthday attack finds a record set with a chosen sum | 1 SHA-256 per record, streaming | accidental differences between honest replicas only |
| **Sorted digest (`canonical2`, new)** | yes | yes (as SHA-256) | 1 SHA-256 per record + 1 block per 2 records, and the sort the coverage check already does | everywhere `cert_check` runs |
| LtHash (sum of 1024 16-bit lanes of a 2 KB XOF output per record) | yes | yes (lattice/SIS assumption) | 2 KB of XOF per record, roughly 10–30× the per-record cost above | streaming over units too large to sort, and combining partial digests (it is additive) |
| Deterministic chunking at the producer (chunk index → SHA-256, Merkle over indices) | yes | yes | as cheap as the stream digest | needs the work split into numbered pieces that do not depend on thread count |

`canonical2` is the SHA-256 of the records' SHA-256 values in the order of their classes
(r mod 2^k as the dyadic interval starting at rev(r), ties by k then by hash). Every record
names its class and an accepted certificate's classes tile the window, so the order does not
depend on how the stream was written. `cert_check` prints it as `canonical2` and writes it
to the receipt; `receipt_archive.py leaf` copies it into the leaf (leaf format
`collatz-leaf-2`, which also drops the checker's "GPU steps" work counter from the leaf:
it depends on the checker version, not on the unit).

At hero scale a 1-minute unit is too large for `cert_check`'s in-memory sort (section 5),
so there the choice is an external sort by class, or LtHash computed by whatever streams
the records. Inside the archive nothing changes: entries are Merkle roots over leaves in
window order, which is already canonical and collision-resistant.

Tested (`out/digest`, N=36): `canonical2` is the same for 1, 2 and 4 producer threads in
both stream modes while the stream SHA-256 differs; flipping one bit of one record changes
`canonical`, `canonical2` and the verdict (REJECTED); the same edited records with the data
chunks in reverse order give the same `canonical2` as in file order.

### Faster GPU checker (`tools/cert_gpu_fast.inc`, the default; `COLLATZ_CERT_GPU_PLAIN=1` for the old kernel)

It accepts the same starts by the same exact relations. What changed, by what the profile
(Nsight Compute, `-lineinfo`) showed:

1. **Descent first for unlisted starts.** Each unlisted, non-preimage start was removed by
   the program's lookahead, which certifies descents, so the scan first looks for a descent
   alone: one comparison and one branch-free step, (x >> 1) + (x odd ? x + 1 : 0), per
   iteration. Starts without one (3.5% at N=40: the program's criterion is not exactly
   "below n") are collected and scanned 32 at a time with the merges.
2. **Lanes refill.** A lane whose start is settled takes the next queued start at once
   (as the solver's carry kernel does), instead of every round waiting for its slowest lane.
3. **Merge filters.** merge_pm, merge_j2 and merge_oee run only where they can succeed:
   x ≤ floor(3n/2) with x = 2 mod 3; x < 9 floor(n/4) with x = 8 mod 9; x < 2n + 1 with x
   odd and T^l(x) = 0 mod 4, read off the bits as y = (l even ? 1 : 3) mod 4 where
   x + 1 = 2^l y. The full functions still decide.
4. **Preimages:** n mod 81 from small residues, and only the first matching rule is
   verified (the others only if it fails); A h + V as a 128 × 64 product.
5. **The checker's own 11-step jump table** (built on the host by stepping every r < 2^11;
   x < 2^121 keeps 3^c (x >> 11) + T^11(r) below 2^128) for listed starts' t steps. For the
   descent scan the jumps did not pay (`COLLATZ_CERT_GPU_JUMPSCAN=1` keeps them as an option).
6. **A host self-test before the first batch**, on the same source compiled for the host:
   jumps against single steps, `advance` against stepping, the filters against the plain
   merges near and far from n, the carried residues, the first-rule preimage, the 128 × 64
   product, and both scans against the plain loop (200,000 + 20,000 random and boundary
   cases). A failure stops the program before it checks anything.

| | Plain kernel | Fast kernel | Solve alone |
|---|---:|---:|---:|
| N=44, kernel time (1 thread, events) | 25.4 s | 6.5 s (3.9×) | — |
| N=44, wall (4 threads, 1 slot) | 26.4 s | 8.0 s | 1.37 s |
| N=52, wall (4 threads, 1 slot) | ~65–72 min (extrapolated, section 3) | 1,077 s (18 min) | 45.3 s |
| 70-bit hero sample from 2^73 (B=32, 2 threads, 1 slot; 6.7 s of setup in each) | 363 s | 100.8 s, accepted, hash 2AF4F20A | 13.1 s |

So the GPU check now costs about 6× the solve at N=44, about 24× at N=52 and about 15× on
the hero sample once setup is left out (94 s against 6.4 s; it was 40–90×, 56× there). The
C=100 72-bit sample also passes now with the GPU check and the structural stream in one slot
(`SLOTS1=1`; three slots run out of memory on a 16 GB card, as in the first session).
The remaining cost is the descent scan itself (about 12 steps per unlisted start, 44% of all
starts), which the program settles with one table lookup. Doing much better needs the
checker to stop re-deriving those descents one step at a time, e.g. its own lookahead table
built and verified at startup, which is a larger change.

Validation (`out/gpucheck2`, `out/matrix2.log`, `out/rerun.log`): the first session's whole
matrix passes with the fast kernel, the 64-bit hash equal across the plain build and both
GPU-check modes, and the GPU's preimage, lookahead, listed and hand-off counts equal to
`cert_check`'s in every configuration (N=32, 36, 36 at S=2^53, 36 with window shift 7, 40,
56 at S=0 and 2^70, the 72-bit edge unit at S=0 and 2^80, 36 without step counts, and the
C=100 72-bit sample: preimage 47,272,242,608, lookahead 43,791,455,101, listed
12,424,187,603, 8,429 cutoffs, the same as the first session). The deliberate bugs are
rejected with the same counts as before: preimage 10,507,000, lookahead margin 620,588,
jump table 17,156, J2 limit 2,057,302; the GPU-only J2 bug by the program's own spot check;
the tree OEE bug by `cert_check` (40,451).

### Bit-precise model check (z3, `tools/modelcheck/`)

885 z3 queries (about 50 min) plus differential tests (1.49 M solver cases against Python
big integers through a host copy of the word code, 2.1 M checker cases), no unexpected
mismatch. Proved: `shard_pair` (both forms, C ∈ {97, 100, 106, 110, 123}, exact steps and
exact cutoff), the jump table and the affine lemma (every r at K = 8, 13, 15), the 4-word
and narrow jumps, `shard_less`, `window_exit`, the start and limit helpers, the seed; for
the checker: `step`'s overflow guard, `ctz128`, `trailing_ones`, `mod_const`, the inverses,
`far_bound`, and "returns true ⟹ the relation holds" for `merge_pm`, `merge_j2`,
`preimage_ok` (all u128) and `merge_oee` (by unrolling to l = 11, then by composition);
the lemmas the fast checker relies on (residue updates, the OEE closed form and its mod-4
test, the exact filter bounds). The comment bounds hold: values entering step 3 are at most
2^111.17 (not just 2^122), and C ≤ 123 is tight.

**It found two real solver bugs, both in `shard_below<G>` (`shard72_gpu.cuh`), now fixed:**
- For 64 < G < 96 it tested only bits G..G+31. With `ARU_JUMP_NARROW=1` and C ≥ 121 (the
  production flags use C = 123), a state in [2^120, 2^123) whose bits 88..119 are zero
  passed the narrow guard; the 3-word jump then dropped the top word and could report a
  false descent (z3 and the differential test give n = 2^120 + 12345). About 2^-32 per
  checkpoint in that range: rare, invisible to a plain run, caught by the certificate check
  or a CPU spot check.
- For G = 96 (C = 106) the funnel shift's 5-bit mask made it test n.hi alone: states in
  [2^64, 2^96) took pairs instead of jumps (a different hash from `search3`), and some
  states skipped a cutoff test.
- Minor: the documented C range 97..123 does not compile for small C with jumps (a
  static_assert); for N ≤ 15 the GPU and `search3` switch merge exits on at slightly
  different starts (not unsound); `ctz128(0)` returns 63 (never called with 0);
  `far_bound` wraps above n ≈ 2^124.8 (starts are below 2^86).

Not covered: the intrinsics' and PTX semantics, the compiler and the hardware (assumed);
control flow across rounds beyond the per-round invariants; warp and atomics code;
search1, the lookahead and sieve tables, `cert_check.cpp` and `big_descent`.
Completeness of `preimage_ok` for the mod 9 and mod 81 rules timed out (its soundness is
proved).

Hash cost, more closely (plain N=52, 3 slots, samples off, two runs each): full 64-bit mix
38.15 s; the high half without the carry from n + 1, 37.50 s; 32-bit mixing in the same
64-bit accumulators, 37.40 s; the old build, 35.4 s. Almost all of the cost is carrying a
64-bit per-lane hash (registers, two atomics and two reductions per warp), not the mixing,
so the definition stays (n + 1) mod 2^64.

### 160-bit solver (`ARU_WIDE=1`, `wide_int.hpp`)

`ARU_WIDE=1` lets the fast shard kernel verify windows that end above 2^86, up to 2^118
(`START_MAX_BITS`), with the cutoff C anywhere in 97..155. The default build is unchanged:
its PTX is byte-identical to the build without the option.

- **GPU:** the step-3 state has a fifth word and the descent and cutoff limits a fourth;
  `SHARD_HIGH` (the window offset) is 128-bit, and the seed is a 3 × 3-word product into 5
  words (h 3^f < 2^144). Jumps are 3-word below 2^88, 4-word below 2^120, and 5-word up to
  the guard 2^(C-10); `shard_below` tests every word above bit G.
- **Host:** the CPU paths (`search2`, `search3`, spot checks, cutoff reports) use a 192-bit
  `WideInt` (values stay below 2^160). Cutoff records are 4 words (16 bytes in stream mode;
  stream mode's rules string ends in `-WIDE`).
- **Not in wide mode yet:** certificates and both checkers (`cert_check`, `cert_gpu.cuh`,
  still 128-bit, windows to 2^86); GPU expand; window shift; the older kernels; N < 32;
  `hero_run.py` (still `START_MAX_BITS = 86`, 12-byte cutoff records).

Validation:
- Below 2^86 the wide and normal builds give the same 64-bit hash and the same cutoff
  list, with forced CPU replays, for N=40 (C=123 and 100), N=44 at S=2^61, N=56 cases at
  S=2^70 and the 72-bit edge unit at S=0 and 2^80.
- Above 2^86, N=40 and 44 at S = 2^90, 2^100 and 2^110 with C=155 and with C = 125, 135, 145
  (so that cutoffs and the 5-word jump occur): every batch replayed on the CPU's 192-bit
  path agrees on all 64 hash bits, and every reported cutoff start was checked in Python
  big integers to reach n + 1 ≥ 2^C before descending (2 to 73 per run).
- The merged tree reproduces both sets: 74510A8BA2DED3FE at N=40 in both builds, and
  546D80132CD4648D with 59 cutoffs for N=44 at S=2^100, C=135.

Cost (idle GPU, B=32, C=123): plain N=52 40.1 s normal, 46.7 s wide (+16%); the 70-bit hero
sample from 2^73, 13.1 s normal, 13.5 s wide (+2.6%). So the wide build is for windows above
2^86 only. Below that the normal build is the faster choice and gives the same hash.

### Where things stand

- Every leaf to 2^86, then sampled entries to 2^100 (section 7), now has a solver that
  reaches 2^100. **The certified path above 2^86 still needs the checkers widened.** The
  GPU checker's arithmetic is written against u128 helpers and would take a 192-bit type the
  same way; `cert_check` likewise.
- The GPU check is 3.6–3.9× faster: about 6× the solve at N=44, 15× on the hero sample,
  24× at N=52. Checking every unit is still expensive; sampled units are cheap.
- The model check found two real bugs in the solver's guard (fixed) and proved the rest of
  the 128-bit word code it covered; `tools/modelcheck/run_all.sh` re-runs it in about 30–40 min.

## 11. Follow-up (third session): 192-bit solver and checkers, hero_run wide, outliers

Goal: verify windows up to 2^100 end to end, certificates included, leaving only a small
number of outlier starts to settle separately.

### What changed

- **Solver width 192 (`ARU_WIDE_BITS`, default 192; 160 still builds).** The step-3 state
  is `lo, mid, hi, top` plus `WIDE_EXT` extra words; the descent and cutoff tests, the pair
  step and the jump (`wide_jump<WORDS>`) are generic over the word count. The cutoff C may
  be 97..`ARU_WIDE_BITS` − 5 (187 at 192 bits), the guard stays C − 10. The default (normal)
  build's PTX is byte-identical to the build before (n72 at C=123 and C=100, c36).
- **Host `WideInt` is 256-bit** (values stay below 2^192).
- **Certificates in wide builds.** `ARU_CERTIFY` now compiles with `ARU_WIDE`; the
  in-process GPU checker is built with `CERT_WIDE=1` automatically.
- **192-bit checkers.** `tools/cert_u192.hpp` is a small 192-bit integer for host and
  device (+ − × mod 2^192, shifts, comparisons, divmod with power-of-two and 32-bit fast
  paths, `mul_u64_add`). `cert_gpu.cuh`/`cert_gpu_fast.inc` and `cert_check.cpp` take it
  through a `ux` typedef when built with `-DCERT_WIDE=1`; the jump guard becomes
  UX_BITS + K − bits(3^K) (185 at 192 bits). Wide checkers accept windows ending at or below
  2^118; the 128-bit checker still refuses anything above 2^86 (rc = 2, a clear message,
  no longer an abort while its thread pool runs).
- **`hero_run.py`:** `build.wide = 1` builds the wide binary (rules string ends in
  `-WIDE`), allows starts to 2^118, validates the cutoff range, reads 16-byte cutoff
  records, and refuses to mix a wide plan with a normal build (and the reverse).
- **`tools/replay_cutoffs.py`** settles the outliers: it follows each reported start in
  Python integers until it drops below itself, and checks it lies in the window and really
  reaches 2^C.
- **`tools/test_u192.cu`/`.py`:** a differential test of `u192` on the GPU and the host
  against Python integers (1,000,000 random and edge cases, 0 mismatches). It found two
  shift bugs in the first version (an out-of-range index), which had crashed the first wide
  certificate run.
- `ARU_FORCE_SPOTCHECK=2` replays every batch on the CPU (1 keeps the first batch only).

### Why 192 bits, and the outliers

A start whose path passes 2^C is cut off and must be followed separately. Measured at
2^100 the rate is about 2^-(k+3) per start for a k-bit climb above the start:

| N | start | C | k = C − 100 | cutoffs | model 2^(N−k−3) |
|---|---|---|---|---|---|
| 44 | 2^100 | 125 | 25 | 67,862 | 65,536 |
| 40 | 2^100 | 125 | 25 | 4,269 | 4,096 |
| 44 | 2^100 | 135 | 35 | 59 | 64 |
| 44 | 2^100 | 145, 155 | 45, 55 | 0, 0 | 0.5, 0.0005 |

Summed over every start below 2^100 this is about 2^(195 − C): some 2^40 at C = 155 (the
160-bit limit, too many to replay), but some 300 at C = 187. Each replays in well under a
millisecond (4,269 in 0.11 s). Some starts reach 2^C only after a first drop below
themselves (6 of 4,269; 54 of 67,862): the drop happens inside a K-step jump, where the
program does not test for descent, so it carries on. They descend; it is not an error.
C = 187 costs nothing measurable over C = 155 (timings below), so 187 is the setting to use.

### Validation (crambor, RTX 5070 Ti)

- **Below 2^86 the builds agree:** N=40 at 0, normal, 160 and 192 all 74510A8BA2DED3FE;
  N=52 at 0, all 9B596ECB4777B5DC.
- **At 2^100:** 160 = 192 for N=44 C=135 (546D80132CD4648D, the same 59 cutoffs), N=44
  C=155 (E5FC9427FDE4BF27) and N=52 C=155 (C59869B0395622D8). N=52 C=187:
  042FA55DAC1F3CFD, 0 cutoffs.
- **Near the top (S = 2^117 − 2^40, N=40, every batch replayed on the CPU):** C=155,
  160 = 192 = 9D4C33EBE331A7A8, 3 cutoffs; C=170, 9DBCFABDE52D9E8F; C=187,
  8F08D359DD6D1A3F, 1 cutoff (2^117 − 1, peak 2^188.14). No replay failures.
- **Certificates:**
  - wc36 at 0 equals the normal c36 (578821198A940398, 641,561,600 starts, same GPU steps).
  - wc36 at 2^100 (C=187): GPU and `cert_check192` ACCEPTED with equal counts (preimage
    293,058,831, lookahead 292,974,989, listed 55,527,780). `cert_check128` refuses (rc 2).
  - wc40 at 2^117 − 2^40 (C=150): GPU ACCEPTED, 21 cutoffs handed to the host and
    resolved; `cert_check192` ACCEPTED, counts equal.
  - wc40b at 2^100 (C=125): 4,269 cutoffs, all handed to the host and resolved; GPU and
    `cert_check192` ACCEPTED, counts equal; the replay agrees.
  - wc44 at 0 equals c44 (A8388B74DD730238); wc44 at 2^100: 46300C9438395A09, GPU ACCEPTED
    (91,877,350,400 starts).
  - The normal c36 certificate through `cert_check128` and `cert_check192`: identical
    reports apart from the time.
  - Tamper trials with `cert_check192` on wc36 at 2^100 (6 per mode): every structural
    change rejected (drop-class, dup-class, drop-prefix, sibling, move-pair, unlist,
    swap-suffix); the accepted edits leave the certificate true (rule 1 -> 2 where both hold; more-steps and exit, which the checker re-derives; one fewer-steps where a merge relation already holds one jump earlier: the start is not below itself there, at step 26 + 91, so the checker found PM, J2 or OEE). On the normal c36 certificate `cert_check128` and `cert_check192` give the same verdict trial by trial (3 per mode, 33 trials).

### Cost (idle GPU, 4 threads, two runs each within 0.1 s)

| run | normal | 160 | 192 |
|---|---|---|---|
| plain N=52 at 0, C=123 | 38.1 s | 46.1 s (+21%) | 45.4 s (+19%) |
| plain N=52 at 2^100, C=155 | — | 52.1 s | 53.0 s |
| plain N=52 at 2^100, C=187 | — | — | 53.2 s |
| certify N=44 at 0, emission and GPU check | 8.0 s | — | 12.6 s |
| certify N=44 at 2^100, emission and GPU check | — | — | 13.0 s |
| certify N=44, emission only | 1.31 s (at 0) | — | 1.38 s (at 2^100) |
| `cert_check` CPU, c36 certificate, 8 threads | 4.6 s | — | 20.7 s (4.5×) |

So: the 192-bit solver costs about a fifth more than the normal one where both work, and is
for windows above 2^86 only; at 2^100 it runs 40% longer than the normal build at 0 (more
of the state is wide). The GPU check is 1.7× slower at 192 bits (11.3 s against 6.7 s
over the emission); emission is barely affected (+5%). The CPU checker is 4.5× slower;
it is the sampled, independent second check, so that is acceptable, but it is the next
thing to speed up (its 192-bit multiply and divide are generic).

### hero_run end to end

On crambor (RTX 5070 Ti), `build.wide = 1`, N = 40 windows from 2^100, C = 125:

- `plan` with a normal build refuses the 2^100 window (and names `build.wide = 1`).
- `check`: 2^32 reference PASS (DF50075B, 166 s, against a C = 123 reference, as no
  reference path comes near either cutoff); the 2^70 sample at 2^100 PASS with 4 forced CPU
  spot checks (hash 464BA911, 1,544,031 cutoffs).
- `run`: 26 windows of 2^40 in 44.5 s of GPU work (1.7 s per window, stream mode); the
  frontier reads "every n < 2^100 + 26 * 2^40 verified".
- `finalize` window 0: 1 unit, 7,227,826 prefixes as planned, 4,269 cutoffs, no conflicts,
  hash 8CB6C39504BC5108; the same binary run directly gives the same hash and the same 4,269
  cutoffs, and so did the certify build (wc40b above). Window 1: 4,227 cutoffs,
  9A9232979A37713F. `replay_cutoffs.py` settles both lists (all descend, all in the window,
  all reach 2^125; 0.25 s and 0.11 s).

A first attempt failed at once because crambor still had the old `hero_run.py`
("unknown key build.wide"); its log is kept as `out/hero_attempt1_stale_hero_run.log`.

### Where things stand

- Windows from 2^86 to 2^118 can be solved, certified, checked on the GPU and the CPU, and
  run through `hero_run.py`, with C = 187 leaving a few hundred outliers below 2^100 in
  total, settled by `replay_cutoffs.py`.
- Not wide yet: stream mode certificates, GPU expand, window shift, the older kernels.
- The model check (section 9) covers the 128-bit word code, not the 192-bit paths; those are
  covered by the differential `u192` test and the CPU replays above.
