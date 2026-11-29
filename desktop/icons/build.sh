#!/usr/bin/env bash
# OCHNA-D12: build the ochna-icons-whitesur .deb (WhiteSur icon theme, GPL-3.0) into out/desktop/ochna-icons-whitesur/
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
REPO=vinceliuice/WhiteSur-icon-theme
SHA=73d8040da51a9ed74e47c7366e7e9ff437601a5c
PKG=ochna-icons-whitesur
VERSION="0.0~git${SHA:0:8}"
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
cp "$WORK/src/COPYING" "$WORK/root/usr/share/doc/$PKG/copyright"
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
