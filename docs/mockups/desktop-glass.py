"""OCHNA-A017: three looks for menus, notifications and window frames over the ochna-aero wallpaper.

Usage: python3 docs/mockups/desktop-glass.py   (writes tmp/dock/glass-<a|b|c>.png of the main checkout, needs chromium)
"""
import base64
import pathlib
import subprocess
import sys

OUT = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parents[2] / "tmp" / "dock"
OUT.mkdir(parents=True, exist_ok=True)
APPS = pathlib.Path("/usr/share/icons/WhiteSur-light/apps/scalable")


def data(path, mime):
    return f"data:{mime};base64," + base64.b64encode(pathlib.Path(path).read_bytes()).decode()


WALL = data("/usr/share/backgrounds/ochna/ochna-aero.png", "image/png")
FOLDER = ('<svg viewBox="0 0 48 40"><defs><linearGradient id="g" y2="1" x2="0"><stop stop-color="#8fd3fb"/><stop offset="1" '
          'stop-color="#4aa9ea"/></linearGradient></defs><path d="M3 6q0-3 3-3h12l5 5h19q3 0 3 3v23q0 3-3 3H6q-3 0-3-3z" fill="url(#g)"/></svg>')
RIM = "inset 1px 1px 0 rgba(255,255,255,.95), inset -1px -1px 0 rgba(20,60,110,.28), inset 2px 0 3px rgba(255,170,220,.28), inset -2px 0 3px rgba(120,220,255,.40)"

# menu background, ink, accent, menu shadow and rim, notification background and ink, window frame css, window body
LOOKS = {
    "a": dict(name="A. Xanh đồng bộ", menu="linear-gradient(rgba(58,98,146,.74), rgba(16,40,72,.84))", ink="#fff", acc="#7cc4ff",
              edge="inset 0 1px 0 rgba(255,255,255,.75), inset 0 0 0 1px rgba(255,255,255,.22), 0 14px 34px rgba(8,28,58,.42)",
              gloss=".26", note="linear-gradient(rgba(58,98,146,.74), rgba(16,40,72,.84))", nink="#fff",
              frame="border-radius:14px;box-shadow:0 18px 44px rgba(10,34,70,.34)", over=RIM, pad="0", head="rgba(190,218,245,.55)"),
    "b": dict(name="B. Kính sáng viền iPhone", menu="linear-gradient(rgba(255,255,255,.66), rgba(226,240,253,.52))", ink="#0b2a4a", acc="#1559a8",
              edge=RIM + ", 0 14px 34px rgba(8,28,58,.30)", gloss=".40",
              note="linear-gradient(rgba(255,255,255,.66), rgba(226,240,253,.52))", nink="#0b2a4a",
              frame="border-radius:14px;box-shadow:0 18px 44px rgba(10,34,70,.34)", over=RIM, pad="0", head="rgba(255,255,255,.42)"),
    "c": dict(name="C. Khung kính dày Windows 7", menu="linear-gradient(rgba(255,255,255,.66), rgba(226,240,253,.52))", ink="#0b2a4a", acc="#1559a8",
              edge="inset 0 1px 0 rgba(255,255,255,.95), 0 0 0 1px rgba(20,60,110,.35), 0 14px 34px rgba(8,28,58,.30)", gloss=".40",
              note="linear-gradient(rgba(255,255,255,.66), rgba(226,240,253,.52))", nink="#0b2a4a",
              frame="border-radius:12px;background:linear-gradient(rgba(150,195,238,.55),rgba(90,145,205,.42));backdrop-filter:blur(14px);"
                    "box-shadow:inset 0 0 0 1px rgba(255,255,255,.75),0 0 0 1px rgba(12,40,80,.55),0 18px 44px rgba(10,34,70,.40)",
              pad="0 8px 8px", head="transparent"),
}
ROWS = [("Documents", "12 mục"), ("Pictures", "340 mục"), ("Projects", "24 mục"), ("Downloads", "58 mục"), ("Music", "9 mục")]


def page(look):
    rows = "".join(f'<div class="row{" sel" if i == 2 else ""}">{FOLDER}<div><b>{n}</b><small>{s}</small></div></div>' for i, (n, s) in enumerate(ROWS))
    icons = "".join(f'<div class="tile{" run" if i < 2 else ""}"><img src="{data(APPS / (n + ".svg"), "image/svg+xml")}"></div>'
                    for i, n in enumerate(("system-file-manager", "utilities-terminal", "mozilla-firefox", "preferences-system")))
    return f"""<!doctype html><meta charset="utf-8"><style>
*{{box-sizing:border-box}}body{{margin:0;width:1280px;height:800px;overflow:hidden;background:url({WALL}) center/cover;
 font:15px/1.35 'Roboto Condensed',sans-serif;color:#0b2a4a;position:relative}}
.tag{{position:absolute;left:24px;top:14px;color:#fff;font-size:30px;font-weight:700;text-shadow:0 1px 6px rgba(8,28,58,.6)}}
.win{{position:absolute;left:60px;top:84px;width:690px;height:470px;padding:{look['pad']};{look['frame']}}}
.win:after{{content:'';position:absolute;inset:0;border-radius:inherit;pointer-events:none;box-shadow:{look.get('over', 'none')}}}
.in{{height:100%;border-radius:inherit;overflow:hidden;display:flex;flex-direction:column}}
.head{{height:42px;display:flex;align-items:center;gap:9px;padding:0 14px;background:{look['head']};backdrop-filter:blur(18px)}}
.dot{{width:15px;height:15px;border-radius:50%;box-shadow:inset 0 1px 1px rgba(255,255,255,.7)}}.head span{{margin-left:14px}}
.body{{flex:1;display:flex;background:rgba(224,238,251,.80);backdrop-filter:blur(18px)}}
.side{{width:190px;padding:14px 18px;background:rgba(190,208,226,.45);line-height:2.3}}.list{{flex:1;padding:8px 14px}}
.row{{display:flex;gap:14px;align-items:center;height:66px;padding:0 12px;border-bottom:1px solid rgba(20,60,110,.12)}}
.row svg{{width:46px}}.row b{{display:block;font-size:17px}}.row.sel{{background:#1559a8;color:#fff;border-radius:8px}}
.menu{{position:absolute;right:26px;bottom:56px;width:350px;padding:20px 22px;border-radius:16px;color:{look['ink']};background:{look['menu']};
 backdrop-filter:blur(20px) saturate(1.4);box-shadow:{look['edge']}}}
.menu:before,.note:before{{content:'';position:absolute;left:1px;right:1px;top:1px;height:42%;border-radius:15px 15px 40% 40%/15px 15px 14px 14px;
 background:linear-gradient(rgba(255,255,255,{look['gloss']}),rgba(255,255,255,.03));pointer-events:none}}
.sl{{display:flex;align-items:center;gap:14px;margin:6px 0 16px}}.tr{{flex:1;height:5px;border-radius:3px;background:linear-gradient(90deg,{look['acc']} 68%,rgba(120,150,185,.5) 68%);position:relative}}
.tr i{{position:absolute;left:66%;top:-7px;width:19px;height:19px;border-radius:50%;background:radial-gradient(circle at 40% 30%,#fff,{look['acc']})}}
.it{{display:flex;justify-content:space-between;padding:10px 10px;border-radius:9px;margin:0 -10px}}
.it.on{{background:{look['acc']};color:{'#082440' if look['ink'] == '#fff' else '#fff'}}}.sep{{height:1px;background:currentColor;opacity:.18;margin:8px 0}}
.note{{position:absolute;right:26px;top:26px;width:350px;padding:15px 18px;border-radius:16px;color:{look['nink']};background:{look['note']};
 backdrop-filter:blur(20px) saturate(1.4);box-shadow:{look['edge']}}}.note b{{display:block;font-size:17px}}.note small{{opacity:.8}}
.bar{{position:absolute;left:0;right:0;bottom:0;height:42px;display:flex;align-items:center;gap:6px;padding:0 10px;color:#fff;
 background:linear-gradient(rgba(62,103,150,.62),rgba(18,44,78,.72));backdrop-filter:blur(14px);border-top:1px solid rgba(255,255,255,.85)}}
.bar:before{{content:'';position:absolute;inset:0 0 54% 0;background:linear-gradient(rgba(255,255,255,.34),rgba(255,255,255,.06))}}
.tile{{width:38px;height:36px;display:grid;place-items:center;border-radius:7px}}.tile img{{width:28px}}
.tile.run{{background:linear-gradient(rgba(255,255,255,.5),rgba(255,255,255,.16));box-shadow:inset 0 0 0 1px rgba(255,255,255,.6)}}
.clock{{margin-left:auto;padding-right:8px;text-shadow:0 0 3px #0d2140}}
</style><div class="tag">{look['name']}</div>
<div class="win"><div class="in"><div class="head"><i class="dot" style="background:#b3122b"></i><i class="dot" style="background:#1559a8"></i><i class="dot" style="background:#1559a8"></i><span>File</span><span>Edit</span><span>View</span></div>
<div class="body"><div class="side">Recents<br>Home<br>Trash<br>Networks</div><div class="list">{rows}</div></div></div></div>
<div class="note"><small>Updates</small><b>OchnaOS updates</b>35 packages can be updated</div>
<div class="menu"><div class="sl"><span>Volume</span><div class="tr"><i></i></div><span>68</span></div><div class="sep"></div>
<div class="it"><span>Output</span><span>L88</span></div><div class="it on"><span>Show media controls</span><span>On</span></div><div class="it"><span>Sound Settings…</span></div></div>
<div class="bar">{icons}<span class="clock">Dec 25, 14:20</span></div>"""


for key, look in LOOKS.items():
    html = OUT / f"glass-{key}.html"
    html.write_text(page(look), encoding="utf-8", newline="\n")
    subprocess.run(["chromium", "--headless", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1.5", "--window-size=1280,800",
                    f"--screenshot={OUT / f'glass-{key}.png'}", html.as_uri()], check=True, timeout=60, capture_output=True)
print("ok")
