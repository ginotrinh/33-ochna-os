#!/usr/bin/env bash
# OCHNA-D12: build the ochna-icons-whitesur .deb (WhiteSur icon theme, GPL-3.0) into out/desktop/ochna-icons-whitesur/
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
REPO=vinceliuice/WhiteSur-icon-theme
SHA=73d8040da51a9ed74e47c7366e7e9ff437601a5c
PKG=ochna-icons-whitesur
# OCHNA-U5: run-based revision, same counter as the desktop packages
VERSION="0.0~git${SHA:0:8}+ochna${OCHNA_BUILD:-0}"
WORK="$ROOT/build/icons/$PKG"
OUT="$ROOT/out/desktop/$PKG"

rm -rf "$WORK"
mkdir -p "$WORK/src" "$WORK/root/usr/share/icons" "$WORK/root/usr/share/doc/$PKG" "$WORK/root/DEBIAN" "$OUT"
git -C "$WORK/src" init -q
git -C "$WORK/src" remote add origin "https://github.com/$REPO"
git -C "$WORK/src" fetch -q --depth 1 origin "$SHA"
git -C "$WORK/src" checkout -q FETCH_HEAD
(cd "$WORK/src" && ./install.sh -d "$WORK/root/usr/share/icons" -t default >/dev/null)
# OCHNA-D12: start-here is the Apple logo, a trademark without a free licence; themes fall back to hicolor
find "$WORK/root/usr/share/icons" \( -name 'start-here.svg' -o -name 'start-here-symbolic.svg' \) -delete
find "$WORK/root/usr/share/icons" -xtype l -delete
# OCHNA-D12: COSMIC app icon names point to WhiteSur icons (desktop/icons/aliases.txt)
APPS="$WORK/root/usr/share/icons/WhiteSur/apps/scalable"
grep -vE '^\s*(#|$)' "$HERE/aliases.txt" | while read -r alias target; do
    [ -e "$APPS/$target.svg" ] || { echo "desktop/icons/build.sh: $target.svg not in WhiteSur" >&2; exit 1; }
    ln -sf "$target.svg" "$APPS/$alias.svg"
done
# OCHNA-A018: glass rim on the folder icons; WhiteSur-light links to these files, WhiteSur-dark keeps its own
python3 "$HERE/rim.py" "$WORK/root/usr/share/icons/WhiteSur"
for t in "$WORK"/root/usr/share/icons/WhiteSur*; do gtk-update-icon-cache -q -f "$t"; done
# OCHNA-D13: machine-readable copyright, full licence text from the source
{
    echo 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/'
    echo "Upstream-Name: WhiteSur icon theme"
    echo "Source: https://github.com/$REPO"
    echo
    echo 'Files: *'
    echo 'Copyright: Vince Liuice and WhiteSur contributors'
    echo 'License: GPL-3.0'
    echo ' Apple logo icons (start-here) removed by OchnaOS. Distribution logos are trademarks of their owners.'
    echo ' On Debian systems the full text is in /usr/share/common-licenses/GPL-3.'
} > "$WORK/root/usr/share/doc/$PKG/copyright"
cat > "$WORK/root/DEBIAN/control" <<EOF
Package: $PKG
Version: $VERSION
Architecture: all
Maintainer: OchnaOS <ochna@localhost>
Depends: hicolor-icon-theme
Section: x11
Priority: optional
Homepage: https://github.com/$REPO
Description: WhiteSur icon theme for the ochna-aero desktop
 Rounded icons in the macOS style (WhiteSur, WhiteSur-light, WhiteSur-dark),
 GPL-3.0, from $REPO at commit $SHA. Apple logo icons removed.
EOF
dpkg-deb --root-owner-group -Zxz --build "$WORK/root" "$OUT/${PKG}_${VERSION}_all.deb"
