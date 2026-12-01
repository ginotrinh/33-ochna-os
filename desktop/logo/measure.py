#!/usr/bin/env python3
# OCHNA-D6: measure the top petal of the ChatGPT v1 image into prof.json for build.py.
"""Half-width profile of the top petal of the ChatGPT v1 logo, along its axis from the flower centre.

The source image (~/Pictures/ochna-logo/chatgpt-v1.png, 1254x1254, centre 627,633) is not in the repo.
Usage: python3 measure.py <image.png> prof.json
"""
import json
import math
import sys
from PIL import Image

px = Image.open(sys.argv[1]).convert("RGBA").load()
CX, CY = 627, 633
TAN = math.tan(math.radians(36))
prof = []
for d in range(40, 535, 3):
    y = CY - d
    lim = int(d * TAN)
    xs = [x for x in range(CX - lim, CX + lim + 1) if px[x, y][3] > 128]
    if not xs:
        prof.append((d, 0.0, 0.0))
        continue
    # keep the run that contains (or is nearest to) the axis: neighbours may enter the wedge near the base
    runs, start = [], xs[0]
    for a, b in zip(xs, xs[1:] + [None]):
        if b is None or b != a + 1:
            runs.append((start, a))
            if b is not None:
                start = b
    run = min(runs, key=lambda r: 0 if r[0] <= CX <= r[1] else min(abs(r[0] - CX), abs(r[1] - CX)))
    prof.append((d, CX - run[0], run[1] - CX))
json.dump(prof, open(sys.argv[2], "w"))
for d, l, r in prof[::8]:
    print(d, l, r)
