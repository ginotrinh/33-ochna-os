#!/usr/bin/env python3
"""OCHNA-A022, run 65: is the grey after the wake the light behind the panel? No root, nothing is installed.

Usage: python3 run65-backlight.py            then Suspend once and wake the machine
Follows the trace of cosmic-comp: at "black" the backlight goes to its lowest level, at "reveal" it rises to the old level
within 0.5 s. The old level always comes back: at the end, on Ctrl+C, and when no sleep happens within 5 minutes.
"""
import os
import pathlib
import subprocess
import sys
import time

B = pathlib.Path(os.environ.get("RUN65_BACKLIGHT", "/sys/class/backlight/intel_backlight"))
LOG = pathlib.Path(os.environ.get("RUN65_LOG", pathlib.Path.home() / "ochna-comp.log"))
DRY = "RUN65_LOG" in os.environ
LOW, RISE = 1, 0.5


def call(*args):
    return subprocess.run(["busctl", "call", "org.freedesktop.login1", *args], capture_output=True, text=True, check=True).stdout


def session():
    out = subprocess.run(["loginctl", "show-user", str(os.getuid()), "-p", "Display", "--value"], capture_output=True, text=True, check=True).stdout
    return call("/org/freedesktop/login1", "org.freedesktop.login1.Manager", "GetSession", "s", out.strip()).split('"')[1]


PATH = None if DRY else session()


def level(value):
    if DRY:
        print("level", value)
    else:
        call(PATH, "org.freedesktop.login1.Session", "SetBrightness", "ssu", "backlight", B.name, str(value))


old = int((B / "brightness").read_text())
level(old)  # fails here, before anything is dark, when it is not allowed
print(f"RUN 65: ready, level {old}. Now Suspend once.", flush=True)
end = time.monotonic() + 300
try:
    with open(LOG, encoding="utf-8", errors="replace") as log:
        log.seek(0, 2)
        dark = False
        while time.monotonic() < end:
            line = log.readline()
            if not line:
                time.sleep(0.004)
            elif "sleep fade: black" in line:
                level(LOW)
                dark = True
            elif "sleep fade: reveal" in line and dark:
                start = time.monotonic()
                while (t := (time.monotonic() - start) / RISE) < 1:
                    level(max(LOW, round(old * t * t)))
                    time.sleep(0.012)
                break
        else:
            print("RUN 65: no sleep seen")
finally:
    level(old)
    print(f"RUN 65: done, level {old} is back", flush=True)
sys.exit(0)
