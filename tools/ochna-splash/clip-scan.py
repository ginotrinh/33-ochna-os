"""OCHNA-D6: read a slow-motion phone clip of a P50 boot and print where the screen goes dark or changes.

Usage: python3 tools/ochna-splash/clip-scan.py <clip.MOV> [--fps 20] [--jump 10] [--sheet t1,t2,...] [--out DIR]
Prints the clip length, then every sample where the mean brightness (Y average, 0-255) moves by more than --jump
from the previous sample, so a black flash, a fade or a new screen shows up as a short list of times. With --sheet,
also writes DIR/sheet.png: one labelled frame per listed time, six per row, to check what each change was.
Needs ffmpeg and ffprobe on PATH; DIR defaults to /tmp/clip-scan-<clip name>.
"""
import argparse
import os
import re
import subprocess
import sys


def brightness(clip: str, fps: int) -> list[tuple[float, int]]:
    """Mean Y per sample, through ffmpeg signalstats on a 480 px wide copy (fast, enough for a whole screen)."""
    cmd = [
        "ffmpeg", "-v", "error", "-i", clip, "-vf",
        f"fps={fps},scale=480:-1,signalstats,metadata=print:key=lavfi.signalstats.YAVG:file=-",
        "-f", "null", "-",
    ]
    out = subprocess.run(cmd, capture_output=True, text=True, check=True).stdout
    times = [float(t) for t in re.findall(r"pts_time:([0-9.]+)", out)]
    values = [round(float(v)) for v in re.findall(r"YAVG=([0-9.]+)", out)]
    return list(zip(times, values))


def sheet(clip: str, times: list[float], out_dir: str) -> str:
    """One frame per time, labelled, tiled six per row into out_dir/sheet.png."""
    frames = []
    for i, t in enumerate(times):
        path = os.path.join(out_dir, f"k_{i:03d}.png")
        label = f"drawtext=text='t={t}':x=5:y=5:fontsize=24:fontcolor=yellow:box=1:boxcolor=black"
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", str(t), "-i", clip, "-frames:v", "1",
                        "-vf", f"scale=400:-1,{label}", path], check=True)
        frames.append(path)
    rows = (len(frames) + 5) // 6
    target = os.path.join(out_dir, "sheet.png")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", os.path.join(out_dir, "k_%03d.png"),
                    "-vf", f"tile=6x{rows}:padding=3", target], check=True)
    return target


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("clip")
    ap.add_argument("--fps", type=int, default=20)
    ap.add_argument("--jump", type=int, default=10, help="brightness change that counts as an event")
    ap.add_argument("--sheet", default="", help="comma list of times in seconds for the contact sheet")
    ap.add_argument("--out", default="")
    a = ap.parse_args()
    if not os.path.exists(a.clip):
        print(f"{a.clip}: no such file", file=sys.stderr)
        return 1
    length = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", a.clip],
                            capture_output=True, text=True, check=True).stdout.strip()
    print(f"{a.clip}: {float(length):.2f} s")
    samples = brightness(a.clip, a.fps)
    prev = None
    for t, v in samples:
        if prev is None or abs(v - prev) > a.jump:
            print(f"{t:7.2f} s  brightness {v}")
        prev = v
    if a.sheet:
        out_dir = a.out or f"/tmp/clip-scan-{os.path.splitext(os.path.basename(a.clip))[0]}"
        os.makedirs(out_dir, exist_ok=True)
        times = [float(x) for x in a.sheet.split(",") if x.strip()]
        print(f"sheet: {sheet(a.clip, times, out_dir)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
