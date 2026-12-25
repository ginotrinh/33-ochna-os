"""OCHNA-A016: check how the bottom bar entered, from a compositor trace log.

Usage: python3 desktop/vm/bar-check.py <session.log>
PASS when the bar starts 12 px below its place, never goes above it (no drop from the top, no bounce) and ends on it.
"""
import re
import sys

sys.stdout.reconfigure(encoding="utf-8")

with open(sys.argv[1], encoding="utf-8", errors="replace") as handle:
    steps = [(float(p), int(y)) for p, y in re.findall(r"slide Panel p=([\d.]+) y=(-?\d+)", handle.read())]

if not steps:
    print("FAIL: no 'slide Panel' step in the log")
    sys.exit(1)
ys = [y for _, y in steps]
problems = []
if ys[0] != 12:
    problems.append(f"starts at y={ys[0]}, expected 12")
if min(ys) < 0:
    problems.append(f"goes above its place, lowest y={min(ys)}")
if any(later > earlier for earlier, later in zip(ys, ys[1:])):
    problems.append("moves back down on the way up (bounce or second entrance)")
if ys[-1] != 0:
    problems.append(f"ends at y={ys[-1]}, expected 0")
span = f"{len(ys)} steps, y {ys[0]} -> {ys[-1]}, p up to {steps[-1][0]:.3f}"
print(("FAIL: " + "; ".join(problems) + f" ({span})") if problems else f"PASS: {span}")
sys.exit(1 if problems else 0)
