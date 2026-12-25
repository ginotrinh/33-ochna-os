"""OCHNA-D: three taskbar looks over the real ochna-aero wallpaper, rendered by headless Chromium."""

import pathlib
import base64
import subprocess

OUT = pathlib.Path(__file__).resolve().parents[2] / "tmp" / "dock"
OUT.mkdir(parents=True, exist_ok=True)
I = pathlib.Path("/usr/share/icons/WhiteSur-light/apps/scalable")
ICONS = ["mozilla-firefox", "utilities-terminal", "system-file-manager", "io.elementary.code", "preferences-system"]
RUNNING = {"mozilla-firefox": True, "utilities-terminal": True}


def data(path, mime):
    return f"data:{mime};base64," + base64.b64encode(pathlib.Path(path).read_bytes()).decode()


WALL = data("/usr/share/backgrounds/ochna/ochna-aero.png", "image/png")

# name, bar background, text colour, gloss strength, blur px
STYLES = [
    ("A. Aero kính trong", "linear-gradient(rgba(190,220,250,.42), rgba(120,170,225,.34))", "#0b2a4a", ".55", 14),
    ("B. Aero xanh đậm (Windows 7)", "linear-gradient(rgba(62,103,150,.62), rgba(18,44,78,.72))", "#fff", ".34", 14),
    ("C. Kính trắng kiểu macOS 26", "linear-gradient(rgba(255,255,255,.38), rgba(255,255,255,.22))", "#0b2a4a", ".30", 26),
]


def bar(bg, ink, gloss, blur):
    icons = "".join(
        f'<div class="tile{" run" if n in RUNNING else ""}"><img src="{data(I / (n + '.svg'), 'image/svg+xml')}"></div>' for n in ICONS
    )
    return (
        f'<div class="bar" style="background:{bg};color:{ink};backdrop-filter:blur({blur}px) saturate(1.5)">'
        f'<div class="gloss" style="background:linear-gradient(rgba(255,255,255,{gloss}), rgba(255,255,255,.06))"></div>'
        f'<div class="orb">✿</div>{icons}'
        f'<div class="tray"><span>EN</span><span>Wi-Fi</span><span>78%</span><span class="clock">22:14<br>14/12</span></div>'
        "</div>"
    )


def scene(dark):
    window = '<div class="win"><b>~/projects</b><br>$ git log --oneline<br>a19b91b OCHNA-A011 guarded trial<br>$ _</div>'
    return f'<div class="scene">{window if dark else ""}BAR</div>'


rows = []
for name, bg, ink, gloss, blur in STYLES:
    b = bar(bg, ink, gloss, blur)
    rows.append(f"<h2>{name}</h2><div class='pair'>{scene(False).replace('BAR', b)}{scene(True).replace('BAR', b)}</div>")

html = f"""<!doctype html><meta charset="utf-8"><style>
body{{margin:0;padding:12px 20px;width:1880px;background:#14181f;font-family:'Roboto Condensed',sans-serif;color:#fff}}
h2{{margin:10px 0 8px;font-size:30px}}
.pair{{display:flex;gap:20px}}
.scene{{position:relative;width:930px;height:200px;overflow:hidden;
  background:url({WALL}) bottom center/1900px}}
.win{{position:absolute;left:40px;top:20px;width:520px;height:200px;background:#10151c;border-radius:10px 10px 0 0;
  color:#7fe3a1;font:20px/1.6 monospace;padding:14px 18px}}
.bar{{position:absolute;left:0;right:0;bottom:0;height:80px;display:flex;align-items:center;gap:8px;padding:0 12px;
  border-top:1px solid rgba(255,255,255,.85);box-shadow:0 -1px 0 rgba(10,30,60,.45), 0 -6px 18px rgba(10,30,60,.18)}}
.gloss{{position:absolute;left:0;right:0;top:0;height:46%;pointer-events:none}}
.orb{{position:relative;width:60px;height:60px;border-radius:50%;display:grid;place-items:center;font-size:34px;color:#ffe27a;
  background:radial-gradient(circle at 50% 28%, #bfe4ff, #2b76c8 55%, #0d3a70);
  box-shadow:0 0 0 2px rgba(255,255,255,.6), 0 0 14px rgba(90,180,255,.8)}}
.tile{{position:relative;width:66px;height:68px;display:grid;place-items:center;border-radius:8px}}
.tile img{{width:50px;height:50px}}
.tile.run{{background:linear-gradient(rgba(255,255,255,.62), rgba(255,255,255,.18) 50%, rgba(255,255,255,.34));
  box-shadow:inset 0 0 0 1px rgba(255,255,255,.75), 0 0 0 1px rgba(10,40,80,.28)}}
.tile.run:after{{content:'';position:absolute;bottom:2px;width:46px;height:4px;border-radius:2px;
  background:linear-gradient(90deg, transparent, #fff, transparent);box-shadow:0 0 8px 1px rgba(140,210,255,.9)}}
.tray{{position:relative;margin-left:auto;display:flex;gap:22px;align-items:center;font-size:22px}}
.clock{{text-align:center;line-height:1.15}}
</style>{''.join(rows)}"""

page = OUT / "mock.html"
page.write_text(html, encoding="utf-8")
subprocess.run(
    ["chromium", "--headless", "--disable-gpu", "--hide-scrollbars", "--window-size=1920,790",
     f"--screenshot={OUT / 'dock-styles.png'}", page.as_uri()],
    check=True, timeout=90, capture_output=True,
)
print("ok")
