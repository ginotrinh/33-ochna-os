#!/usr/bin/env python3
# OCHNA-D6: build the OchnaOS blossom logo (logo.svg, logo-mono.svg) from prof.json.
"""Build the OchnaOS blossom logo as SVG from the top-petal profile of ChatGPT v1 (prof.json).

Petal outline = measured half-width profile (symmetric, smoothed), base point extrapolated, tip pointed; 5 copies at
72 degrees; a hub under the stamens; 5 stamens on the petal axes; blue centre disc.
Writes logo.svg (colour) and logo-mono.svg (white) in the current directory.
Usage: python3 build.py prof.json
"""
import json
import sys

C = 512.0
SRC_TIP = 531.0
SCALE = 410.0 / SRC_TIP  # tip radius 410 on a 1024 canvas, flower ~80% of the frame
BASE_D = 72.0  # petal base point, measured profile reaches 0 here

prof = [(d, (l + r) / 2.0) for d, l, r in json.load(open(sys.argv[1])) if d >= 88]
# smooth the half-width with a 5-point moving average, then pin base and tip to 0
hw = [p[1] for p in prof]
sm = [sum(hw[max(0, i - 2):i + 3]) / len(hw[max(0, i - 2):i + 3]) for i in range(len(hw))]
pts = [(BASE_D, 0.0)] + [(d, w) for (d, _), w in zip(prof, sm)] + [(SRC_TIP, 0.0)]
pts = pts[::2] if len(pts) > 60 else pts


def xy(d, w):
    """Profile point to canvas coords for the top petal (axis pointing up)."""
    return C + w * SCALE, C - d * SCALE


right = [xy(d, w) for d, w in pts]
left = [xy(d, -w) for d, w in reversed(pts[1:-1])]
ring = right + left  # closed outline, base -> right side -> tip -> left side


def catmull_rom(points):
    """Closed Catmull-Rom spline through points, as SVG cubic Bezier path data."""
    n = len(points)
    out = ["M%.2f %.2f" % points[0]]
    for i in range(n):
        p0, p1, p2, p3 = points[i - 1], points[i], points[(i + 1) % n], points[(i + 2) % n]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        out.append("C%.2f %.2f %.2f %.2f %.2f %.2f" % (c1 + c2 + p2))
    return " ".join(out) + " Z"


petal_d = catmull_rom(ring)
tip_y = C - SRC_TIP * SCALE
base_y = C - BASE_D * SCALE
ray_w, ball_y, ball_r, disc_r = 30 * SCALE, C - 151 * SCALE, 26 * SCALE, 54 * SCALE
hub_r = 2.9 * disc_r  # covers the petal gaps up to the stamen tips


def svg(mono):
    petal_fill = "#FFFFFF" if mono else "url(#petal-grad)"
    defs = "" if mono else (
        '<defs><linearGradient id="petal-grad" gradientUnits="userSpaceOnUse" x1="%d" y1="%.1f" x2="%d" y2="%.1f">'
        '<stop offset="0" stop-color="#F7B500"/><stop offset="1" stop-color="#FFD24A"/></linearGradient></defs>'
        % (C, C - hub_r, C, tip_y))
    petals = "".join('<path id="petal-%d" d="%s" fill="%s" transform="rotate(%d %d %d)"/>'
                     % (i + 1, petal_d, petal_fill, 72 * i, C, C) for i in range(5))
    if mono:  # small sizes: silhouette only, centre punched out so the five petals still read
        inner = '<circle id="disc" cx="%d" cy="%d" r="%.1f" fill="#FFFFFF"/>' % (C, C, hub_r)
    else:
        stamen = ('<line x1="%d" y1="%d" x2="%d" y2="%.1f" stroke="#E07A00" stroke-width="%.1f" stroke-linecap="round"/>'
                  '<circle cx="%d" cy="%.1f" r="%.1f" fill="#E07A00"/>' % (C, C, C, ball_y, ray_w, C, ball_y, ball_r))
        # hub under the stamens: the petal bases taper to points before the disc, which left a background star
        hub = '<circle id="hub" cx="%d" cy="%d" r="%.1f" fill="#F7B500"/>' % (C, C, hub_r)
        inner = hub + ('<g id="stamens">' + "".join('<g transform="rotate(%d %d %d)">%s</g>' % (72 * i, C, C, stamen)
                                              for i in range(5)) + "</g>"
                 + '<circle id="disc" cx="%d" cy="%d" r="%.1f" fill="#1559A8"/>' % (C, C, disc_r))
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">'
            '<title>OchnaOS</title>%s<g id="petals">%s</g>%s</svg>\n' % (defs, petals, inner))


open("logo.svg", "w", encoding="utf-8", newline="\n").write(svg(False))
open("logo-mono.svg", "w", encoding="utf-8", newline="\n").write(svg(True))
print("points per side", len(pts), "tip y %.1f base y %.1f disc r %.1f" % (tip_y, base_y, disc_r))
