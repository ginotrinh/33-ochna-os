"""OCHNA-D9: Grab one full frame from a QEMU VNC server (no auth, raw encoding) and save it as PNG.

Usage: python3 vnc-shot.py <host> <port> <out.png>
Needed because QEMU screendump has no surface when the guest scans out through virgl (egl-headless).
"""
import socket
import struct
import sys

from PIL import Image


def recv(s, n):
    buf = b""
    while len(buf) < n:
        chunk = s.recv(n - len(buf))
        if not chunk:
            raise ConnectionError(f"VNC closed after {len(buf)}/{n} bytes")
        buf += chunk
    return buf


def main():
    host, port, out = sys.argv[1], int(sys.argv[2]), sys.argv[3]
    s = socket.create_connection((host, port), timeout=30)
    s.sendall(recv(s, 12))  # echo the server's protocol version
    ntypes = recv(s, 1)[0]
    types = recv(s, ntypes)
    if 1 not in types:
        raise SystemExit(f"server wants auth types {list(types)}, only None (1) supported")
    s.sendall(b"\x01")
    if struct.unpack(">I", recv(s, 4))[0] != 0:
        raise SystemExit("security handshake failed")
    s.sendall(b"\x01")  # shared session
    w, h = struct.unpack(">HH", recv(s, 4))
    recv(s, 16)  # server pixel format, replaced below
    recv(s, struct.unpack(">I", recv(s, 4))[0])  # desktop name
    # 32 bpp, depth 24, little endian, true colour, max 255, shifts R16 G8 B0
    s.sendall(struct.pack(">BxxxBBBBHHHBBBxxx", 0, 32, 24, 0, 1, 255, 255, 255, 16, 8, 0))
    s.sendall(struct.pack(">BxHi", 2, 1, 0))  # encodings: raw only
    s.sendall(struct.pack(">BBHHHH", 3, 0, 0, 0, w, h))  # full, non-incremental update
    img = Image.new("RGB", (w, h))
    covered = 0
    while covered < w * h:
        mtype = recv(s, 1)[0]
        if mtype != 0:
            raise SystemExit(f"unexpected server message type {mtype}")
        recv(s, 1)
        for _ in range(struct.unpack(">H", recv(s, 2))[0]):
            x, y, rw, rh, enc = struct.unpack(">HHHHi", recv(s, 12))
            if enc != 0:
                raise SystemExit(f"unexpected encoding {enc}")
            data = recv(s, rw * rh * 4)
            img.paste(Image.frombuffer("RGB", (rw, rh), data, "raw", "BGRX"), (x, y))
            covered += rw * rh
    img.save(out)
    print(f"saved {out} {w}x{h}")


main()
