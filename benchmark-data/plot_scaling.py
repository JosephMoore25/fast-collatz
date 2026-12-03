#!/usr/bin/env python3
"""Draw scaling.svg: relative cost per number checked vs N, on a log scale.

Usage: python3 benchmark-data/plot_scaling.py benchmark-data/sweep-step-kernel.txt \
           benchmark-data/sweep-fast.txt > scaling.svg
Sweep lines are "N=<n> T=<threads> [pruned|fast] rc=0 Complete hash = <hex> WALL <s> [SETUP <s>] ...";
other lines are ignored. The files are the step kernel (original rules) and one sweep of
the pruned build (ARU_PRUNED=1) with and without the fast kernel flags, from the same
tree. Times are plotted without the fixed setup (about 6.6 s for the B=32 bitvectors).
"""
import math
import re
import sys

# Original main (8da6e56): one process, and six processes with run_parallel.sh.
OLD_1 = {45: 7.8, 46: 12.1, 47: 20.8, 48: 37.2, 49: 68.8, 50: 126, 52: 446}
OLD_6 = {45: 6.0, 46: 7.9, 47: 11.7, 48: 19.1, 49: 32.9, 50: 61.1, 52: 208}


def load(path, tag=""):
    runs = {}
    for line in open(path):
        m = re.match(rf"N=(\d+) T=(\d+) {tag}rc=0 .*WALL ([\d.]+)(?: SETUP ([\d.]+))?", line)
        if m:
            runs.setdefault(int(m[2]), {})[int(m[1])] = float(m[3]) - float(m[4] or 0)
    return runs


kernel = load(sys.argv[1])
pruned = load(sys.argv[2], "pruned ")
fast = load(sys.argv[2], "fast ")

ref = OLD_1[45]  # normalised to the original single process at N=45
def rel(n, t):
    return t / 2 ** (n - 45) / ref

# (label, data, colour, dashed). Colours are categorical slots 1-4 of the
# validated default palette, in order; the original builds are grey context.
# Fast at 8 threads is within 1% of 4 threads (GPU-bound), so it is not drawn.
series = [("Fast, 4 threads", fast[4], "#257de0", False),
          ("Pruned, 4 threads", pruned[4], "#f47230", False),
          ("Step kernel, 4 threads", kernel[4], "#00b894", False),
          ("Original main, 6 processes", OLD_6, "#a0a0a0", True),
          ("Original main, 1 process", OLD_1, "#c8c8c8", True)]

W, H, L, R, T, B = 760, 480, 70, 600, 124, 404
LO, HI = 0.02, 1.2
xs = list(range(45, 53))
X = lambda n: L + 25.6 + (n - 45) * (R - L - 51.2) / 7
Y = lambda v: B - (math.log10(v) - math.log10(LO)) / (math.log10(HI) - math.log10(LO)) * (B - T)
out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" '
       'font-family="-apple-system,Segoe UI,Helvetica,Arial,sans-serif">',
       f'<rect width="{W}" height="{H}" fill="#ffffff"/>',
       '<text x="70" y="24" font-size="15" font-weight="600" fill="#1f1f1f">'
       'Relative cost per number checked, as N grows (RTX 5070 Ti)</text>',
       '<text x="70" y="42" font-size="12" fill="#6b6b6b">Wall time ÷ 2^(N−45), normalised to the original '
       '1 process at N=45, log scale. Flat = time doubles</text>',
       '<text x="70" y="58" font-size="12" fill="#6b6b6b">per extra bit; lower is better. '
       'Pruned and fast runs exclude their fixed ~6.6 s setup. Step kernel: N=45, 49, 52.</text>']
# Legend: the current builds on the first row, older builds on the second.
for row, items in enumerate((series[:3], series[3:])):
    lx, ly = L, 80 + 18 * row
    for label, _, colour, dashed in items:
        dash = ' stroke-dasharray="5 4"' if dashed else ""
        out.append(f'<line x1="{lx}" x2="{lx+18}" y1="{ly}" y2="{ly}" stroke="{colour}" stroke-width="2"{dash}/>')
        out.append(f'<text x="{lx+23}" y="{ly+4}" font-size="11" fill="#1f1f1f">{label}</text>')
        lx += 23 + len(label) * 5.6 + 18
for v in (0.02, 0.05, 0.1, 0.2, 0.5, 1.0):
    out.append(f'<line x1="{L}" x2="{R}" y1="{Y(v):.1f}" y2="{Y(v):.1f}" stroke="#e7e7e7" stroke-width="1"/>')
    out.append(f'<text x="{L-8}" y="{Y(v)+4:.1f}" font-size="12" fill="#6b6b6b" text-anchor="end">{v:g}</text>')
for n in xs:
    out.append(f'<text x="{X(n):.1f}" y="{B+18}" font-size="12" fill="#6b6b6b" text-anchor="middle">{n}</text>')
out.append(f'<text x="{(L+R)/2:.1f}" y="{B+42}" font-size="12" fill="#6b6b6b" text-anchor="middle">N (verified up to 2^N)</text>')
ends = []
for label, data, colour, dashed in series:
    pts = [(n, data[n]) for n in xs if n in data]
    d = " ".join(f"{'M' if i == 0 else 'L'}{X(n):.1f},{Y(rel(n, t)):.1f}" for i, (n, t) in enumerate(pts))
    dash = ' stroke-dasharray="5 4"' if dashed else ""
    out.append(f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="2" stroke-linejoin="round"{dash}/>')
    for n, t in pts:
        out.append(f'<circle cx="{X(n):.1f}" cy="{Y(rel(n, t)):.1f}" r="4" fill="{colour}" stroke="#ffffff" '
                   f'stroke-width="2"><title>{label}, N={n}: {t:g} s, relative cost {rel(n, t):.3f}</title></circle>')
    n, t = pts[-1]
    ends.append([Y(rel(n, t)) + 4, X(n) + 10, label])
# End labels in text ink, pushed apart so none overlap.
ends.sort()
for i in range(1, len(ends)):
    ends[i][0] = max(ends[i][0], ends[i - 1][0] + 14)
for y, x, label in ends:
    out.append(f'<text x="{x:.1f}" y="{y:.1f}" font-size="11" fill="#3d3d3d">{label}</text>')
out.append("</svg>")
print("\n".join(out))
