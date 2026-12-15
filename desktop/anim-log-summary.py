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

STEP = re.compile(r"\+(\d+) (greeter in|greeter out|greeter dim|slide \w+|close|open) p=([0-9.]+)")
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


SLIDE_Y = re.compile(r" slide (Panel|Dock) p=[0-9.]+ y=(-?\d+)$")


def check(path: str, expect_close: bool) -> list[str]:
    """Return the failed checks for one log (empty when all pass).

    Greeter log: no "(timeout)"; every "greeter fade-out start" reaches "greeter out p=1.000" before its
    "exit: CLOSEFB". Session log: Panel and Dock each start their slide away from 0 (QEMU and P50 runs 18 and 19
    logged y=0 for every frame) and end within 3 px of 0; every "fade to black" start reaches "close p=1.000"
    before "fade to black done, stopping" (P50 runs 18 and 19 stopped at once); with expect_close, at least one
    fade to black and its "done" line must be there (a missing "done" is also what a hung compositor leaves).
    """
    try:
        lines = open(path, encoding="utf-8").read().splitlines()
    except OSError as e:
        return [f"{path}: {e}"]
    fails = []
    name = path.rsplit("/", 1)[-1]
    if any("(timeout)" in line for line in lines):
        fails.append(f"{name}: a surface hit the content-ready timeout")
    leaving = done = False
    closing = closed = False
    close_starts = close_dones = 0
    for line in lines:
        if "greeter fade-out start" in line:
            leaving, done = True, False
        elif "greeter out p=1.000" in line:
            done = True
        # OCHNA-A016: with login_through_black the greeter darkens instead and leaves the screen blank.
        elif "greeter darkening start" in line:
            leaving, done = True, False
        elif "greeter dim p=1.000" in line:
            done = True
        elif "exit: screen darkened" in line and leaving:
            if not done:
                fails.append(f"{name}: greeter exited before the screen was black")
            leaving = False
        elif "exit: CLOSEFB" in line and leaving:
            if not done:
                fails.append(f"{name}: greeter exited before its fade-out reached 1.0")
            leaving = False
        elif re.search(r"(SIGTERM|SIGHUP), fade to black$", line):
            closing, closed = True, False
            close_starts += 1
        elif "close p=1.000" in line:
            closed = True
        elif "fade to black done, stopping" in line and closing:
            close_dones += 1
            if not closed:
                fails.append(f"{name}: compositor stopped before the fade to black reached 1.0")
            closing = False
        elif "again, stopping now" in line:
            fails.append(f"{name}: a repeated signal stopped the compositor at once")
    if expect_close and "session" in name and (close_starts == 0 or close_dones < close_starts):
        fails.append(f"{name}: fade to black started {close_starts} times, finished {close_dones} times")
    # OCHNA-A016: a log file can hold several compositor runs; the bars are judged on the last one only, so an
    # older build's slide is not compared with the new build's distance. "tunables:" is written once per run.
    run = lines[max((i for i, x in enumerate(lines) if "tunables:" in x), default=0):]
    ys: dict[str, list[int]] = {}
    for line in run:
        if m := SLIDE_Y.search(line):
            ys.setdefault(m.group(1), []).append(int(m.group(2)))
    fails += check_flips(name, lines)
    if "session" in name:
        # OCHNA-A016: only the bars this layout has; one bar at the bottom is a "Panel" without a "Dock".
        for bar in [b for b in ("Panel", "Dock") if any(f"{b} content ready" in x for x in run)] or ["Panel"]:
            y = ys.get(bar, [])
            # OCHNA-A016: the distance the compositor chose from the bar's anchor: negative comes down, positive
            # rises, 0 only fades (side bar or *_slide_px = 0). Older builds do not log it.
            chosen = [int(m.group(1)) for x in run if (m := re.search(rf"slide {bar}: anchor .*distance (-?\d+)", x))]
            if not y:
                fails.append(f"{name}: no {bar} slide logged")
            elif chosen and y[0] != chosen[-1]:
                fails.append(f"{name}: {bar} slide starts at y={y[0]}, its anchor asks for {chosen[-1]}")
            elif not chosen and y[0] == 0:
                fails.append(f"{name}: {bar} slide starts at y=0, it does not move")
            elif abs(y[-1]) > 3:
                fails.append(f"{name}: {bar} slide ends at y={y[-1]}, not at its place")
    return fails


def check_flips(name: str, lines: list[str]) -> list[str]:
    """SPEC phase 6 round 3 criterion 9: per effect, at least 85 % of the flips one vblank after the previous one
    and none more than 2 vblanks after it. Not counted: "before <effect>" (the first flip of an effect counts the
    idle time before it), "backdrop load" (a texture upload while the picture is still), and the fade to black of
    an ochna-replay, which systemd starts while it stops every app of the session at once (not a user path:
    criterion 10 covers Log Out, Restart and Power Off). Effects with fewer than 5 flips are skipped."""
    marker = -1e9
    replay_close = black = False
    flips: dict[str, list[int]] = {}
    for line in lines:
        uptime = float(line.split()[0]) if line[:1].isdigit() else None
        if "ochna-replay ###" in line and uptime is not None:
            marker = uptime
        elif re.search(r"(SIGTERM|SIGHUP), fade to black$", line) and uptime is not None:
            replay_close, black = uptime - marker < 3.0, False
        elif "close p=1.000" in line:
            # The screen is black and still from here until the compositor stops; later flips are not the fade.
            black = True
        elif m := FLIP.search(line):
            tag, n = m.group(1), int(m.group(2))
            if tag.startswith("before ") or tag == "backdrop load" or (tag == "close" and (replay_close or black)):
                continue
            flips.setdefault(tag, []).append(n)
    fails = []
    for tag, ns in flips.items():
        if len(ns) < 5:
            continue
        on_time = sum(1 for n in ns if n == 1) / len(ns)
        if on_time < 0.85 or max(ns) > 2:
            fails.append(f"{name}: {tag} on time {on_time:.0%} of {len(ns)} flips, longest +{max(ns)} (criterion 9: 85 %, +2)")
    return fails


args = sys.argv[1:]
if args and args[0] == "--check":
    # Usage: anim-log-summary.py --check [--expect-close] <log> ...; exit 1 and print FAIL lines on failure.
    args = args[1:]
    expect_close = bool(args) and args[0] == "--expect-close"
    if expect_close:
        args = args[1:]
    failed = [f for p in args for f in check(p, expect_close)]
    for f in failed:
        print("FAIL " + f)
    print("check: " + ("FAIL" if failed else "PASS") + f" ({len(args)} logs)")
    sys.exit(1 if failed else 0)
for p in args:
    summarise(p)
