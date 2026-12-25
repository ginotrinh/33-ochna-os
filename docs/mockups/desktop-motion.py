"""OCHNA-A018, OCHNA-A019: put the wallpaper and a font into desktop-motion.html, so one file opens on a phone.

Usage: python3 docs/mockups/desktop-motion.py <font.woff2> <out.html>   (needs Pillow and the ochna-aero wallpaper)
"""
import base64
import io
import pathlib
import sys

from PIL import Image

HERE = pathlib.Path(__file__).resolve().parent
font, target = sys.argv[1:]


def uri(mime, data):
    return f"data:{mime};base64," + base64.b64encode(data).decode()


wall = io.BytesIO()
Image.open("/usr/share/backgrounds/ochna/ochna-aero.png").convert("RGB").resize((1280, 720)).save(wall, "JPEG", quality=82)
out = (HERE / "desktop-motion.html").read_text(encoding="utf-8")
out = out.replace("__WALL__", uri("image/jpeg", wall.getvalue()))
out = out.replace("__FONT__", uri("font/woff2", pathlib.Path(font).read_bytes()))
pathlib.Path(target).write_text(out, encoding="utf-8")
print(target, len(out) // 1024, "KB")
