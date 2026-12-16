"""OCHNA-A016: log in through the VM's greeter while dumping the screen, then print brightness over time.

Usage: python3 -I desktop/vm/login-capture.py <qmp socket> <password> <outdir> [seconds]
"""
import json
import os
import socket
import sys
import time

from PIL import Image

sock_path, password, outdir = sys.argv[1], sys.argv[2], sys.argv[3]
seconds = float(sys.argv[4]) if len(sys.argv) > 4 else 9.0
os.makedirs(outdir, exist_ok=True)

qmp = socket.socket(socket.AF_UNIX)
qmp.connect(sock_path)
reader = qmp.makefile("r")


def run(command, **arguments):
    qmp.sendall((json.dumps({"execute": command, "arguments": arguments}) + "\n").encode())
    while True:
        reply = json.loads(reader.readline())
        if "return" in reply or "error" in reply:
            return reply


reader.readline()
run("qmp_capabilities")


def key(code):
    run("send-key", keys=[{"type": "qcode", "data": code}])
    time.sleep(0.06)


for char in password:
    key(char)

frames = []
start = time.monotonic()
pressed = False
while (now := time.monotonic() - start) < seconds:
    if not pressed and now > 0.4:
        key("ret")
        pressed = True
    path = os.path.join(outdir, "f%04d.ppm" % len(frames))
    run("screendump", filename=path)
    frames.append((time.monotonic() - start, path))
    time.sleep(0.03)

rows = []
for stamp, path in frames:
    image = Image.open(path).convert("L").resize((64, 40))
    pixels = list(image.getdata())
    rows.append((stamp, sum(pixels) / len(pixels), path))
with open(os.path.join(outdir, "brightness.tsv"), "w", encoding="utf-8", newline="\n") as fh:
    for stamp, mean, path in rows:
        fh.write("%.3f\t%.1f\t%s\n" % (stamp, mean, os.path.basename(path)))

print("frames", len(rows), "over", "%.1f s" % rows[-1][0])
last = None
for stamp, mean, _ in rows:
    if last is None or abs(mean - last) >= 4 or stamp == rows[-1][0]:
        print("  t=%.2f brightness=%.0f" % (stamp, mean))
        last = mean
