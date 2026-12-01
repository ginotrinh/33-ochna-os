"""OCHNA-D6: run the OchnaOS boot menu in QEMU/OVMF, take screenshots and send keys on a schedule.

Usage: python3 tools/ochna-boot/qemu-drive.py <work dir with esp/> <plan> [second FAT dir]
plan: comma list of steps, each `shot:<name>`, `key:<qemu key>`, `wait:<seconds>`.
Screenshots go to <work>/<name>.png; serial output to <work>/serial.log.
"""
import os
import socket
import subprocess
import sys
import time

from PIL import Image

work, plan = sys.argv[1], sys.argv[2]
vars_fd = os.path.join(work, "vars.fd")
subprocess.run(["cp", "/usr/share/OVMF/OVMF_VARS_4M.fd", vars_fd], check=True)
mon = os.path.join(work, "mon.sock")
if os.path.exists(mon):
    os.remove(mon)
serial = os.path.join(work, "serial.log")
q = subprocess.Popen([
    "qemu-system-x86_64", "-enable-kvm", "-m", "1024", "-machine", "q35",
    "-drive", "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd",
    "-drive", f"if=pflash,format=raw,file={vars_fd}",
    "-drive", f"format=raw,file=fat:rw:{os.path.join(work, 'esp')}",
    *(["-drive", f"format=raw,file=fat:rw:{sys.argv[3]}"] if len(sys.argv) > 3 else []),
    # OCHNA-D6: QEMU_RES=3840x2160 gives the std VGA enough memory and an EDID preferred mode, so OVMF starts at that
    # size and the menu draws its 2x layout (the P50 panel); default keeps OVMF's 1280x800 start and the 1x layout
    "-display", "none", "-no-reboot",
    *(["-vga", "none", "-device",
       "VGA,vgamem_mb=64,edid=on,xres={},yres={}".format(*os.environ["QEMU_RES"].split("x"))]
      if os.environ.get("QEMU_RES") else ["-vga", "std"]),
    "-serial", f"file:{serial}", "-monitor", f"unix:{mon},server,nowait",
], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
while not os.path.exists(mon):
    time.sleep(0.1)
time.sleep(0.3)
s = socket.socket(socket.AF_UNIX)
s.connect(mon)
time.sleep(0.3)
s.recv(65536)


def cmd(c):
    s.send(c.encode() + b"\n")
    time.sleep(0.4)
    try:
        s.recv(65536)
    except BlockingIOError:
        pass


t0 = time.time()
for step in plan.split(","):
    kind, arg = step.split(":", 1)
    if kind == "wait":
        time.sleep(float(arg))
    elif kind == "key":
        cmd(f"sendkey {arg}")
    elif kind == "shot":
        ppm = os.path.join(work, f"{arg}.ppm")
        cmd(f"screendump {ppm}")
        time.sleep(0.5)
        Image.open(ppm).save(os.path.join(work, f"{arg}.png"))
        os.remove(ppm)
        print(f"{time.time() - t0:5.1f}s shot {arg}")
q.terminate()
q.wait()
