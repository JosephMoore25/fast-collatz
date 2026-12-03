#!/usr/bin/env python3
"""Draw b200.svg: whole-range wall time against N on one B200, log scale.

Usage: python3 benchmark-data/plot_b200.py benchmark-data/sweep-b200.txt > benchmark-data/b200.svg
Lines are "N=<n> pruned WALL <s> hash=<hex> step WALL <s>"; other lines are ignored.
"""
import math
import re
import sys

pruned, step = {}, {}
for line in open(sys.argv[1]):
    m = re.match(r"N=(\d+) pruned WALL ([\d.]+) hash=\w+ step WALL ([\d.]+)", line)
    if m:
        pruned[int(m[1])], step[int(m[1])] = float(m[2]), float(m[3])
ns = sorted(pruned)

W, H, L, R, T, B = 760, 440, 70, 640, 96, 384
LO, HI = 2.0, 4 * 3600.0
X = lambda n: L + 20 + (n - ns[0]) * (R - L - 40) / (ns[-1] - ns[0])
Y = lambda v: B - (math.log10(v) - math.log10(LO)) / (math.log10(HI) - math.log10(LO)) * (B - T)
INK, MUTED, GRID = "#1f1f1f", "#6b6b6b", "#e6e6e6"
series = [("Pruned build", pruned, "#f47230"), ("Step kernel, original rules", step, "#00b894")]  # as in scaling.svg

out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" '
       'font-family="-apple-system,Segoe UI,Helvetica,Arial,sans-serif">',
       f'<rect width="{W}" height="{H}" fill="#ffffff"/>',
       f'<text x="{L}" y="24" font-size="15" font-weight="600" fill="{INK}">'
       'Time to verify every n &lt; 2^N on one B200</text>',
       f'<text x="{L}" y="42" font-size="12" fill="{MUTED}">Whole range, one process, wall time '
       'including setup, log scale. Each extra bit costs about 1.87x; lower is better.</text>']
# Legend, one row.
x = L
for label, _, colour in series:
    out.append(f'<line x1="{x}" y1="64" x2="{x + 18}" y2="64" stroke="{colour}" stroke-width="2"/>')
    out.append(f'<circle cx="{x + 9}" cy="64" r="4" fill="{colour}" stroke="#ffffff" stroke-width="2"/>')
    out.append(f'<text x="{x + 24}" y="68" font-size="12" fill="{INK}">{label}</text>')
    x += 24 + 7 * len(label) + 28
# Grid and y labels.
for v, text in [(10, "10 s"), (60, "1 min"), (600, "10 min"), (3600, "1 h")]:
    out.append(f'<line x1="{L}" y1="{Y(v):.1f}" x2="{R}" y2="{Y(v):.1f}" stroke="{GRID}" stroke-width="1"/>')
    out.append(f'<text x="{L - 8}" y="{Y(v) + 4:.1f}" font-size="11" fill="{MUTED}" text-anchor="end">{text}</text>')
out.append(f'<line x1="{L}" y1="{B}" x2="{R}" y2="{B}" stroke="#b0b0b0" stroke-width="1"/>')
for n in ns:
    if n % 1 == 0:
        out.append(f'<text x="{X(n):.1f}" y="{B + 18}" font-size="11" fill="{MUTED}" text-anchor="middle">{n}</text>')
out.append(f'<text x="{(L + R) / 2:.0f}" y="{B + 38}" font-size="12" fill="{MUTED}" text-anchor="middle">N</text>')
# Lines, markers, and a direct label at each line's end.
for label, data, colour in series:
    pts = " ".join(f"{X(n):.1f},{Y(data[n]):.1f}" for n in ns)
    out.append(f'<polyline points="{pts}" fill="none" stroke="{colour}" stroke-width="2" '
               'stroke-linejoin="round" stroke-linecap="round"/>')
    for n in ns:
        out.append(f'<circle cx="{X(n):.1f}" cy="{Y(data[n]):.1f}" r="4" fill="{colour}" '
                   f'stroke="#ffffff" stroke-width="2"><title>{label}, N={n}: {data[n]:g} s</title></circle>')
end = ns[-1]
for label, data, colour in series:
    v = data[end]
    text = "%.2f h" % (v / 3600)
    out.append(f'<text x="{X(end) + 10:.1f}" y="{Y(v) + 4:.1f}" font-size="12" fill="{INK}">{text}</text>')
# Annotate the crossover: below N=49 the fixed setup (B=32 tables) dominates.
out.append(f'<text x="{X(45):.1f}" y="{Y(150):.1f}" font-size="11" fill="{MUTED}">Below N=49 the pruned</text>')
out.append(f'<text x="{X(45):.1f}" y="{Y(150) + 14:.1f}" font-size="11" fill="{MUTED}">build\'s ~4 s setup dominates</text>')
out.append("</svg>")
print("\n".join(out))
