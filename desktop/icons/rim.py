#!/usr/bin/env python3
"""OCHNA-A018: draw the glass rim of OCHNA-A017 on the folder icons of the WhiteSur theme.

What: every folder icon of places/scalable has a front panel, its largest rounded rectangle. This adds a gloss over the
      upper half of that panel and a thin line inside its edge, white at the top left and dark blue at the bottom right.
Why at build time: the icon theme is fetched from upstream by build.sh, and a patch of about 200 one-line SVG files
      would break with every new upstream commit.
Result: the files are changed in place; prints how many. Exit 1 when folder.svg or user-home.svg has no front panel,
      which means that upstream changed the drawing and this script needs a look.
Usage: rim.py <theme dir, for example root/usr/share/icons/WhiteSur>
"""
import pathlib
import re
import sys

MARK = "ochna-rim"
NUMBER = r"-?\d*\.?\d+"


def attributes(tag):
    return dict(re.findall(r'([\w-]+)="([^"]*)"', tag))


def front_panel(svg):
    """The largest rounded rectangle as attributes, or None."""
    best, area = None, 0.0
    for tag in re.findall(r"<rect [^>]*>", svg):
        a = attributes(tag)
        if not {"width", "height", "rx"} <= a.keys() or not all(re.fullmatch(NUMBER, a[k]) for k in ("width", "height", "rx")):
            continue
        size = float(a["width"]) * float(a["height"])
        if size > area:
            best, area = a, size
    return best


def with_rim(svg):
    """The icon with gloss and rim on its front panel, or None when it has no front panel."""
    panel = front_panel(svg)
    if panel is None:
        return None
    x, y, w, h, r = (float(panel.get(k, 0)) for k in ("x", "y", "width", "height", "rx"))
    line = w / 57  # 1 px at 64 px, where the panel is about 57 px wide
    place = f' transform="{panel["transform"]}"' if "transform" in panel else ""
    box = f'x="{x + line / 2:.4f}" y="{y + line / 2:.4f}" width="{w - line:.4f}" height="{h - line:.4f}" rx="{max(r - line / 2, 0):.4f}"'
    extra = (
        f'<g id="{MARK}"{place}><defs>'
        f'<linearGradient id="{MARK}-g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".38"/>'
        '<stop offset=".5" stop-color="#fff" stop-opacity="0"/></linearGradient>'
        f'<linearGradient id="{MARK}-l" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".95"/>'
        '<stop offset=".5" stop-color="#fff" stop-opacity=".45"/><stop offset=".62" stop-color="#083a72" stop-opacity=".2"/>'
        '<stop offset="1" stop-color="#083a72" stop-opacity=".55"/></linearGradient></defs>'
        f'<rect {box} fill="url(#{MARK}-g)"/><rect {box} fill="none" stroke="url(#{MARK}-l)" stroke-width="{line:.4f}"/></g>'
    )
    return svg.replace("</svg>", extra + "</svg>")


def main():
    places = pathlib.Path(sys.argv[1]) / "places" / "scalable"
    done, skipped = [], []  # done also holds icons an earlier run changed
    for path in sorted(places.glob("*.svg")):
        if path.is_symlink() or not re.search(r"folder|user-home", path.name):
            continue
        svg = path.read_text(encoding="utf-8")
        if MARK in svg:
            done.append(path.name)
            continue
        new = with_rim(svg)
        if new is None:
            skipped.append(path.name)
            continue
        path.write_text(new, encoding="utf-8")
        done.append(path.name)
    print(f"desktop/icons/rim.py: rim on {len(done)} folder icons, none on {len(skipped)}: {' '.join(skipped[:8])}")
    if missing := {"folder.svg", "user-home.svg"} - set(done):
        sys.exit(f"desktop/icons/rim.py: no front panel found in {' '.join(sorted(missing))}")


if __name__ == "__main__":
    main()
