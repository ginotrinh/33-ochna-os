#!/usr/bin/env python3
"""OCHNA-A026: mockup of a selected desktop icon, today beside style 2 (one glass frame around icon and label).

Usage: python3 desktop-icon-select.py <out.html>     then take the picture with a browser at 1200x880
No blur behind the frame: cosmic-files draws the desktop and its icons in one surface, so it has nothing to blur there.
"""
import base64
import pathlib
import subprocess
import sys

THEME = pathlib.Path("/usr/share/icons/WhiteSur-light")


def uri(path):
    kind = "svg+xml" if path.suffix == ".svg" else "png"
    return f"data:image/{kind};base64," + base64.b64encode(path.read_bytes()).decode()


def icon(name):
    found = subprocess.run(["find", "-L", *map(str, pathlib.Path("/usr/share/icons").glob("WhiteSur*")), "-name", name + ".svg"],
                           capture_output=True, text=True).stdout.split()
    return uri(pathlib.Path(max(found, key=lambda p: ("scalable" in p, "@" not in p))))


FOLDER, TEXT = icon("folder"), icon("text-x-generic")
WALL = uri(pathlib.Path("/usr/share/backgrounds/ochna/ochna-aero.png"))


def item(img, name, state=""):
    return f'<div class="it {state}"><span class="ic"><img src="{img}"></span><span class="lb">{name}</span></div>'


def panel(kind, title):
    cells = [
        ("Bình thường", item(FOLDER, "projects")),
        ("Rê chuột", item(FOLDER, "projects", "hov")),
        ("Đang chọn", item(FOLDER, "projects", "sel")),
        ("Chọn nhiều", item(FOLDER, "Ảnh chụp", "sel") + item(TEXT, "step.txt", "sel")),
        ("Tên dài", item(TEXT, "Ghi chú họp quý 4 năm 2026.txt", "sel")),
    ]
    body = "".join(f'<div class="c"><div class="r">{html}</div><small>{label}</small></div>' for label, html in cells)
    return f'<section class="{kind}"><h2>{title}</h2><div class="g">{body}</div></section>'


CSS = f"""*{{box-sizing:border-box}}body{{margin:0;width:1200px;font:15px 'Roboto Condensed',sans-serif}}
section{{height:440px;padding:26px 34px;background:url({WALL}) 0 0/1200px 880px}}section+section{{border-top:3px solid #fff}}
h2{{margin:0 0 34px;color:#fff;font-size:30px;text-shadow:0 1px 6px rgba(8,28,58,.75)}}
.g{{display:flex;justify-content:space-between}}.c{{text-align:center}}.r{{display:flex;gap:14px;justify-content:center;height:220px}}
small{{font-size:19px;font-weight:700;color:#0b2a4a;background:rgba(255,255,255,.72);padding:3px 12px;border-radius:10px}}
.it{{width:150px;display:flex;flex-direction:column;align-items:center;position:relative;align-self:flex-start}}
.ic{{padding:6px;border-radius:12px;line-height:0}}.ic img{{width:104px;height:104px}}
.lb{{font-size:20px;line-height:1.25;padding:0 8px;border-radius:6px;color:#0b2a4a;background:#e6f0fa;overflow-wrap:anywhere}}
.old .hov .ic,.old .sel .ic{{background:#f4f9fe}}.old .hov .lb{{background:#f4f9fe}}.old .sel .lb{{background:#1559a8;color:#fff}}
.new .it{{padding:4px 6px 9px;border-radius:16px}}
.new .hov{{background:rgba(255,255,255,.26);box-shadow:inset 0 0 0 1px rgba(255,255,255,.55)}}
.new .sel{{background:linear-gradient(rgba(255,255,255,.50),rgba(150,200,246,.42));
 box-shadow:inset 0 0 0 1.5px rgba(255,255,255,.92),0 0 0 1px rgba(21,89,168,.38),0 6px 16px rgba(8,28,58,.20)}}
.new .hov .lb,.new .sel .lb{{background:none}}.new .sel .lb{{font-weight:700}}"""

pathlib.Path(sys.argv[1]).write_text(
    f'<!doctype html><meta charset="utf-8"><style>{CSS}</style>' + panel("old", "Hiện tại: hai nền rời nhau") + panel("new", "Kiểu 2: một khung kính chung"),
    encoding="utf-8")
