# OCHNA-D: static mockup of the proposed login screen, drawn over the real ochna-aero wallpaper.
# Writes a.png (no card, macOS layout) and b.png (same layout on a glass panel) to tmp/login-mock/.
# Design preview only; the real greeter is drawn by cosmic-greeter.
import os
import subprocess
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tmp", "login-mock")
os.makedirs(OUT, exist_ok=True)
W, H = 3840, 2160
INK = (11, 42, 74, 255)  # dark Aero blue: readable on the pale lower half of the wallpaper
WHITE = (255, 255, 255, 255)


def font(style, size):
    path = subprocess.check_output(
        ["fc-match", "-f", "%{file}", f"Roboto Condensed:style={style}"], text=True
    )
    f = ImageFont.truetype(path, size)
    try:
        f.set_variation_by_name(style)
    except (OSError, ValueError):
        pass  # static font file: fc-match already picked the weight
    return f


def text(d, xy, s, size, fill, style="Regular", anchor="mm"):
    d.text(xy, s, font=font(style, size), fill=fill, anchor=anchor)


def avatar(img, cx, cy, r):
    d = ImageDraw.Draw(img)
    d.ellipse((cx - r - 10, cy - r - 10, cx + r + 10, cy + r + 10), fill=(255, 255, 255, 230))
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(21, 89, 168, 255))
    text(d, (cx, cy), "G", int(r * 1.2), WHITE, "Bold")


def screen(glass):
    img = Image.open("/usr/share/backgrounds/ochna/ochna-aero.png").convert("RGBA").resize((W, H))
    if glass:
        box = (1420, 1000, 2420, 1800)
        blurred = img.crop(box).filter(ImageFilter.GaussianBlur(40))
        tint = Image.alpha_composite(blurred, Image.new("RGBA", blurred.size, (255, 255, 255, 120)))
        mask = Image.new("L", blurred.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, 999, 799), 48, fill=255)
        img.paste(tint, box, mask)
        ImageDraw.Draw(img).rounded_rectangle(box, 48, outline=(255, 255, 255, 255), width=4)
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    text(d, (W // 2, 300), "Sunday, December 13", 76, WHITE, "Medium")
    text(d, (W // 2, 500), "23:06", 300, WHITE, "Bold")
    text(d, (W - 80, 70), "COSMIC     EN     Wi-Fi     78%     Accessibility", 46, WHITE, anchor="rm")
    avatar(layer, W // 2, 1230, 160)
    text(d, (W // 2, 1480), "Gino", 84, INK, "Bold")
    d.rounded_rectangle((1600, 1570, 2240, 1670), 50, fill=(255, 255, 255, 235), outline=(21, 89, 168, 255), width=4)
    text(d, (1660, 1620), "Password", 48, (90, 112, 138, 255), anchor="lm")
    d.ellipse((2148, 1582, 2224, 1658), fill=(21, 89, 168, 255))
    d.text((2186, 1620), "→", font=ImageFont.truetype("DejaVuSans.ttf", 48), fill=WHITE, anchor="mm")
    text(d, (W // 2, 1730), "Wrong password. Try again.", 44, (168, 24, 24, 255), "Medium")
    for x, sym, label in ((1620, "☾", "Sleep"), (1920, "↻", "Restart"), (2220, "", "Shut Down")):
        d.ellipse((x - 55, 1895, x + 55, 2005), fill=(255, 255, 255, 220), outline=(21, 89, 168, 255), width=3)
        if sym:
            d.text((x, 1950), sym, font=ImageFont.truetype("DejaVuSans.ttf", 58), fill=INK, anchor="mm")
        else:  # power symbol drawn by hand: the installed font has no glyph for it
            d.arc((x - 28, 1924, x + 28, 1980), -55, 235, fill=INK, width=7)
            d.line((x, 1916, x, 1950), fill=INK, width=7)
        text(d, (x, 2055), label, 42, INK)
    return Image.alpha_composite(img, layer).convert("RGB")


for name, glass in (("a", False), ("b", True)):
    screen(glass).resize((1920, 1080), Image.LANCZOS).save(os.path.join(OUT, name + ".png"))
    print(name, "ok")
