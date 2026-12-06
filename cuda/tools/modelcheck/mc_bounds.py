"""Property 4: the magnitude claims in collatz_cudav7.cu / shard72_gpu.cuh / prune_tables.cuh,
in exact integer arithmetic (Python big ints) plus one z3 induction step."""
import math
from common import *
from z3 import Int, Ints
from solver_model import jump_narrow_bits

NUM, DEN = 306, 485


def lg(v):
    return math.log2(v) if v > 0 else float("-inf")


def seed_bound():
    """n at step-3 entry = T^M(start) = 3^f h + T^M(base) <= 3^f (h + 1) - 1, start = base + h 2^M.
    read_start (cu:314-315) accepts S with (S >> N) <= 2^(86-N) - 2 and (S >> M) < 2^28 - 2^10, so
    every start is <= S + 2^N - 1 <= 2^86 - 2^N - 1 and h = start >> M <= min(2^28 - 1, (2^86 - 2^N - 1) >> M).
    GPU groups: f = THREEPOWEROFFSET + g, g < 16, f <= M."""
    rows = []
    worst = (0, None)
    for M in range(2, 63):
        N = M + 10
        off = M * NUM // DEN + 1
        fmax = min(off + 15, M)
        hmax = min((1 << 28) - 1, ((1 << 86) - (1 << N) - 1) >> M)
        nmax = 3 ** fmax * (hmax + 1) - 1
        # without a window (S = 0): h < 2^10
        nmax0 = 3 ** fmax * (1 << 10) - 1
        rows.append((M, fmax, hmax, nmax, nmax0))
        if nmax > worst[0]:
            worst = (nmax, M)
    return rows, worst


def main():
    reset_results()
    rows, (nmax, Mw) = seed_bound()
    with open(os.path.join(HERE, "logs", "seed_bound_table.txt"), "w") as f:
        f.write("M  N  fmax  log2(hmax+1)  log2(nmax) window  log2(nmax) S=0\n")
        for M, fmax, hmax, nm, nm0 in rows:
            f.write(f"{M:2d} {M+10:2d} {fmax:3d} {lg(hmax+1):8.3f} {lg(nm+1):10.3f} {lg(nm0+1):10.3f}\n")
    print(f"max seed n over M = 2..62: 2^{lg(nmax + 1):.3f} at M = {Mw}")
    note_result(f"4 START_MAX_BITS claim: step-3 entry values < 2^(86+36) = 2^122. Exact bound: n < 2^{lg(nmax+1):.3f} (M={Mw})",
                "PROVED" if nmax < 2 ** 122 else "COUNTEREXAMPLE", func="collatz_cudav7.cu:248",
                pre_text="read_start accepted S, GPU groups f <= THREEPOWEROFFSET+15",
                pre_src="cu:314-315, cu:332, shard72_gpu.cuh L4", note="see logs/seed_bound_table.txt")
    # T^M(base) <= 3^f - 1 for base < 2^M: induction on y = x + 1 <= 3^f 2^(K-i)
    y, E = Ints("y E")
    prove("4 T^K(r) <= 3^f - 1 (r < 2^K), induction step on y = x+1 <= 2E (= 3^f 2^(K-i), K-i >= 1)",
          [y >= 1, E >= 1, y <= 2 * E],
          And(Implies(y % 2 == 0, 3 * (y / 2) <= 3 * E), Implies(y % 2 == 1, (y + 1) / 2 <= E)),
          func="seed bound", pre_text="y >= 1", pre_src="-", logic=None)
    # pair domain
    dom = (1 << 136) // 3 ** 8
    note_result(f"4 CUTOFFPOWER <= 123 argument: pair<true> is exact for n + 1 <= floor(2^136/3^8) = 2^{lg(dom):.4f}; "
                f"callers give n + 1 <= 2^C (C <= 123) or seed n < 2^{lg(nmax+1):.2f}",
                "PROVED" if (1 << 123) <= dom and nmax + 1 <= dom else "COUNTEREXAMPLE", func="collatz_cudav7.cu:193-195",
                note=f"(3/2)^8 = 2^{lg(1.5**8):.4f}; C = 124 would allow n+1 = 2^124 > 2^{lg(dom):.3f} (see mc_pair tightness)")
    # checkpoint comment: 657 * 2^(C-10) < 2^C
    note_result(f"4 shard_checkpoint comment: (3/2)^16 = {1.5**16:.2f} <= 657 and 657 < 2^10",
                "PROVED" if 1.5 ** 16 <= 657 < 1024 else "COUNTEREXAMPLE", func="shard72_gpu.cuh L198-199")
    # JUMP_GUARD comment: (3/2)^17 2^(C-10) < 2^(C-0.05)
    note_result(f"4 JUMP_GUARD comment: (3/2)^17 = 2^{lg(1.5**17):.4f} < 2^9.95", "PROVED" if 3 ** 17 * 2 ** 0.05 < 2 ** 27 else "COUNTEREXAMPLE",
                func="prune_tables.cuh L143-145", note="exact: 3^17 * 2^(-17) * 2^(-10) < 2^(-0.05)")
    # narrow claim per K: 3^K (2^(G-K) + 1) <= 2^96 at G = JUMP_NARROW_BITS
    ok = all(3 ** K * (2 ** (jump_narrow_bits(K) - K) + 1) <= 2 ** 96 for K in range(1, 16))
    note_result("4 jump_narrow_bits comment: 3^K (2^(G-K) + 1) <= 2^96 for K = 1..15 (G = 96 + K - width(3^K))",
                "PROVED" if ok else "COUNTEREXAMPLE", func="shard72_gpu.cuh L330-340",
                note=", ".join(f"K={K}:G={jump_narrow_bits(K)}" for K in (8, 13, 14, 15)))
    # comment at shard72_gpu.cuh L3-4: odd counts 40..55 at depth 62, 3^55 fits in 88 bits
    note_result(f"4 shard72_gpu.cuh L3-4: THREEPOWEROFFSET(62) = {62*NUM//DEN+1}, 3^55 = 2^{lg(3**55):.3f} < 2^88",
                "PROVED" if 62 * NUM // DEN + 1 == 40 and 3 ** 55 < 2 ** 88 else "COUNTEREXAMPLE", func="shard72_gpu.cuh L3-4")
    # where the 4-word guard and the narrow guard are exact on reachable states (n <= max(2^C - 2, seed))
    lines = []
    for C in range(97, 124):
        reach = max((1 << C) - 2, nmax)
        G = C - 10
        g4 = "exact" if (G > 96 or (G < 96 and reach < 1 << (G + 32))) else "WRONG (G=96: tests n.hi == 0)"
        nar = []
        for K in range(8, 16):
            GN = jump_narrow_bits(K)
            if GN > G:
                nar.append(f"K{K}:no-build")
            else:
                nar.append(f"K{K}:" + ("exact" if reach < 1 << (GN + 32) else f"misses n>=2^{GN+32}"))
        lines.append(f"C={C}: guard<{G}> {g4}; narrow " + " ".join(nar))
    with open(os.path.join(HERE, "logs", "guard_reachability.txt"), "w") as f:
        f.write("\n".join(lines) + "\n")
    print("\n".join(lines))


if __name__ == "__main__":
    main()
