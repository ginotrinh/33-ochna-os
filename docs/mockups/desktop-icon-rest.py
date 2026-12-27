#!/usr/bin/env python3
"""OCHNA-A026: mockup of a desktop item in rest without a background behind its name: today, style A, style B.

Usage: python3 desktop-icon-rest.py <out.html>     then take the picture with a browser at 1200x900
The halo is made of 16 faint copies of the text, which is how cosmic-files can draw it (its toolkit has no text shadow).
"""
import importlib.util
import math
import pathlib
import sys

spec = importlib.util.spec_from_file_location("select", pathlib.Path(__file__).with_name("desktop-icon-select.py"))
base = importlib.util.module_from_spec(spec)
argv, sys.argv = sys.argv, [sys.argv[0], "/dev/null"]
spec.loader.exec_module(base)
sys.argv = argv


def halo(rgb, near, far):
    ring = [(r, a, k * math.pi / 4) for r, a in ((1.2, near), (2.6, far)) for k in range(8)]
    return ",".join(f"{r * math.cos(t):.2f}px {r * math.sin(t):.2f}px 0 rgba({rgb},{a})" for r, a, t in ring)


ROWS = [
    ("Phần trên ảnh nền", f"url({base.WALL}) 0 0/1200px 800px"),
    ("Phần dưới ảnh nền", f"url({base.WALL}) 0 100%/1200px 800px"),
    ("Ảnh nền tối, nhiều chi tiết", "repeating-linear-gradient(115deg,#1d2b22 0 26px,#3f5a3a 26px 40px,#12201c 40px 70px,#7b6a45 70px 78px)"),
]
COLS = [("now", "Đang chạy: có nền"), ("a", "A. Chữ tối, quầng sáng"), ("b", "B. Chữ trắng, bóng tối")]
CSS = f"""*{{box-sizing:border-box}}body{{margin:0;width:1200px;font:20px 'Roboto Condensed',sans-serif}}
.row{{height:300px;position:relative;display:flex;border-bottom:3px solid #fff}}.col{{flex:1;padding-top:52px;display:flex;gap:26px;justify-content:center}}
.row>b{{position:absolute;left:16px;bottom:12px}}.t{{position:absolute;top:10px;width:400px;text-align:center}}
.row>b,.t{{color:#0b2a4a}}.row>b span,.t span{{background:rgba(255,255,255,.85);border-radius:8px;padding:2px 12px;font-size:19px;font-weight:700}}
.it{{width:150px;text-align:center}}.it img{{width:104px;height:104px;display:block;margin:0 auto 10px}}.it span{{line-height:1.25;padding:1px 8px;border-radius:6px}}
.now span{{background:#dcebf8;color:#0b1b2b}}.a .it span{{color:#0b1b2b;text-shadow:{halo('255,255,255', .30, .16)}}}
.b .it span{{color:#fff;text-shadow:{halo('8,24,48', .30, .16)}}}"""


def cell(kind):
    return f'<div class="col {kind}">' + "".join(
        f'<div class="it"><img src="{img}"><span>{name}</span></div>' for img, name in ((base.FOLDER, "projects"), (base.TEXT, "step.txt"))) + "</div>"


html = "".join(
    f'<div class="row" style="background:{bg}"><b><span>{label}</span></b>'
    + ("".join(f'<div class="t" style="left:{i * 400}px"><span>{t}</span></div>' for i, (_, t) in enumerate(COLS)) if not n else "")
    + "".join(cell(k) for k, _ in COLS) + "</div>"
    for n, (label, bg) in enumerate(ROWS))
pathlib.Path(sys.argv[1]).write_text(f'<!doctype html><meta charset="utf-8"><style>{CSS}</style>{html}', encoding="utf-8")
