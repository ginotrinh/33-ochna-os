"""OCHNA-D6: take QEMU screendumps at a fixed interval through the monitor socket (slice 1 test of ochna-splash).

Usage: python3 vm-frames.py <monitor socket> <out dir> <seconds> <interval> [serial log]
Writes <out dir>/f-<ms>.png and prints one line per frame: elapsed seconds, mean brightness (0-255), the
fraction of pixels that are near black (all channels < 16), so black frames between drivers stand out, and the
last kernel timestamp seen on the serial console, to line frames up with the guest journal.
"""
import os
import re
import socket
import sys
import time

from PIL import Image, ImageStat

sock_path, out, total, step = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4])
serial = sys.argv[5] if len(sys.argv) > 5 else None
serial_pos = os.path.getsize(serial) if serial and os.path.exists(serial) else 0
last_kt = "-"
stamp = re.compile(rb"\[\s*(\d+\.\d+)\]")


def kernel_time():
    """Last `[ seconds.micro]` kernel timestamp written to the serial log since this script started."""
    global serial_pos, last_kt
    if not serial or not os.path.exists(serial):
        return last_kt
    with open(serial, "rb") as f:
        f.seek(serial_pos)
        data = f.read()
        serial_pos += len(data)
    found = stamp.findall(data)
    if found:
        last_kt = found[-1].decode()
    return last_kt


start = time.monotonic()
while time.monotonic() - start < total:
    t = time.monotonic() - start
    ppm = os.path.join(out, f"f-{int(t * 1000):06d}.ppm")
    try:
        s = socket.socket(socket.AF_UNIX)
        s.connect(sock_path)
        s.sendall(f"screendump {ppm}\n".encode())
        time.sleep(0.12)
        s.close()
        img = Image.open(ppm).convert("RGB")
    except (OSError, ValueError) as e:
        print(f"{t:6.2f} error {e}")
        time.sleep(step)
        continue
    small = img.resize((160, 90))
    mean = sum(ImageStat.Stat(small).mean) / 3
    dark = sum(1 for p in small.getdata() if max(p) < 16) / (160 * 90)
    img.save(ppm[:-4] + ".png")
    os.remove(ppm)
    print(f"{t:6.2f} {img.width}x{img.height} mean={mean:5.1f} dark={dark:4.2f} kt={kernel_time()}", flush=True)
    time.sleep(max(0.0, step - 0.12))
