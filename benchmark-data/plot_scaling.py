#!/usr/bin/env python3
"""Draw scaling.svg: relative cost per number checked vs N, as on the original main README.

Usage: python3 benchmark-data/plot_scaling.py benchmark-data/sweep-45-52.txt > scaling.svg
The sweep file has lines "N=<n> T=<threads> rc=0 Complete hash = <hex> WALL <s> USER <s> cutoffs=<k>".
"""
import re
import sys

# Original main (8da6e56): one process, and six processes with run_parallel.sh.
OLD_1 = {45: 7.8, 46: 12.1, 47: 20.8, 48: 37.2, 49: 68.8, 50: 126, 52: 446}
OLD_6 = {45: 6.0, 46: 7.9, 47: 11.7, 48: 19.1, 49: 32.9, 50: 61.1, 52: 208}

new = {}
for line in open(sys.argv[1]):
    m = re.match(r"N=(\d+) T=(\d+) rc=0 .*WALL ([\d.]+)", line)
    if m:
        new.setdefault(int(m[2]), {})[int(m[1])] = float(m[3])
threads = sorted(new, reverse=True)

ref = OLD_1[45]  # normalised to the original single process at N=45
def rel(n, t):
    return t / 2 ** (n - 45) / ref

# (label, data, colour, dashed, label offset in px so end labels don't collide)
series = [(f"1 process, {t} thread{'s' if t > 1 else ''} (now)", new[t], c, False, dy)
          for t, c, dy in zip(threads, ["#257de0", "#7fb3ef"], [10, -8])]
series += [("Original main, 6 processes", OLD_6, "#a0a0a0", True, 0),
           ("Original main, 1 process", OLD_1, "#c8c8c8", True, 0)]

W, H, L, R, T, B = 760, 440, 70, 600, 84, 364
xs = list(range(45, 53))
X = lambda n: L + 25.6 + (n - 45) * (R - L - 51.2) / 7
Y = lambda v: B - v * (B - T)
out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" '
       'font-family="-apple-system,Segoe UI,Helvetica,Arial,sans-serif">',
       f'<rect width="{W}" height="{H}" fill="#ffffff"/>',
       '<text x="70" y="24" font-size="15" font-weight="600" fill="#1f1f1f">'
       'Relative cost per number checked, as N grows (RTX 5070 Ti)</text>',
       '<text x="70" y="42" font-size="12" fill="#6b6b6b">Wall time ÷ 2^(N−45), normalised to the original '
       '1 process at N=45. Flat = time doubles per extra bit; lower is better.</text>']
for i in range(6):
    v = i * 0.2
    out.append(f'<line x1="{L}" x2="{R}" y1="{Y(v):.1f}" y2="{Y(v):.1f}" stroke="#e6e6e6" stroke-width="1"/>')
    out.append(f'<text x="{L-8}" y="{Y(v)+4:.1f}" font-size="12" fill="#6b6b6b" text-anchor="end">{v:.1f}</text>')
for n in xs:
    out.append(f'<text x="{X(n):.1f}" y="382" font-size="12" fill="#6b6b6b" text-anchor="middle">{n}</text>')
out.append(f'<text x="{(L+R)/2:.1f}" y="406" font-size="12" fill="#6b6b6b" text-anchor="middle">N (verified up to 2^N)</text>')
for label, data, colour, dashed, dy in series:
    pts = [(n, data[n]) for n in xs if n in data]
    d = " ".join(f"{'M' if i == 0 else 'L'}{X(n):.1f},{Y(rel(n, t)):.1f}" for i, (n, t) in enumerate(pts))
    dash = ' stroke-dasharray="5 4"' if dashed else ""
    out.append(f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="2" stroke-linejoin="round"{dash}/>')
    for n, t in pts:
        out.append(f'<circle cx="{X(n):.1f}" cy="{Y(rel(n, t)):.1f}" r="4" fill="{colour}" stroke="#ffffff" '
                   f'stroke-width="2"><title>{label}, N={n}: {t:g} s, relative cost {rel(n, t):.2f}</title></circle>')
    n, t = pts[-1]
    out.append(f'<text x="{X(n)+10:.1f}" y="{Y(rel(n, t))+4+dy:.1f}" font-size="12" fill="{colour if not dashed else "#8a8a8a"}">{label}</text>')
out.append("</svg>")
print("\n".join(out))
