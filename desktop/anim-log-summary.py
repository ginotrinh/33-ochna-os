#!/usr/bin/env python3
"""OCHNA-D6: summarise an ochna-comp.log (P50 build/p50-runN-comp.log or QEMU build/anim-*.log).

Usage: desktop/anim-log-summary.py <log> [<log> ...]
For each animation: number of logged steps, time span, mean and largest gap between steps (ms); for each
`render` tag: frames, mean and largest render time, and how many frames took over 16 ms (SPEC phase 6 round 3
criterion 9), and for each `flip` tag how many page flips came one vblank after the previous one. Then prints
every other line.
"""
import re
import sys

STEP = re.compile(r"\+(\d+) (greeter in|greeter out|slide \w+|close) p=([0-9.]+)")
RENDER = re.compile(r" render (.+) ([0-9.]+) ms$")
FLIP = re.compile(r" flip (.+) \+(\d+)$")


def summarise(path: str) -> None:
    try:
        lines = open(path, encoding="utf-8").read().splitlines()
    except OSError as e:
        print(f"{path}: {e}")
        return
    stamps: dict[str, list[int]] = {}
    times: dict[str, list[float]] = {}
    flips: dict[str, list[int]] = {}
    other = []
    for line in lines:
        if m := STEP.search(line):
            stamps.setdefault(m.group(2), []).append(int(m.group(1)))
        elif m := RENDER.search(line):
            times.setdefault(m.group(1), []).append(float(m.group(2)))
        elif m := FLIP.search(line):
            flips.setdefault(m.group(1), []).append(int(m.group(2)))
        else:
            other.append(line)
    name = path.rsplit("/", 1)[-1]
    for anim, t in stamps.items():
        gaps = [b - a for a, b in zip(t, t[1:])]
        mean = sum(gaps) / len(gaps) if gaps else 0
        print(f"{name}: {anim}: {len(t)} steps, span {t[-1] - t[0]} ms, mean gap {mean:.1f} ms, max gap {max(gaps, default=0)} ms")
    for tag, t in times.items():
        slow = sum(1 for x in t if x > 16)
        print(f"{name}: render {tag}: {len(t)} frames, mean {sum(t) / len(t):.1f} ms, max {max(t):.1f} ms, over 16 ms: {slow}")
    # vblanks between page flips: 1 is on time at 60 Hz, more is a missed vblank.
    for tag, d in flips.items():
        late = sum(1 for x in d if x > 1)
        print(f"{name}: flip {tag}: {len(d)} flips, on time {len(d) - late}, missed a vblank {late}")
    for line in other:
        print("  " + line)


for p in sys.argv[1:]:
    summarise(p)
