#!/usr/bin/env bash
# OCHNA-A015: build the ochna-cursors-whitesur .deb (WhiteSur cursors, GPL-3.0) into out/desktop/ochna-cursors-whitesur/
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
REPO=vinceliuice/WhiteSur-cursors
SHA=e190baf618ed95ee217d2fd45589bd309b37672b
PKG=ochna-cursors-whitesur
THEME=WhiteSur-cursors
VERSION="0.0~git${SHA:0:8}+ochna${OCHNA_BUILD:-0}"
WORK="$ROOT/build/cursors/$PKG"
OUT="$ROOT/out/desktop/$PKG"

rm -rf "$WORK"
mkdir -p "$WORK/src" "$WORK/root/usr/share/icons/$THEME" "$WORK/root/usr/share/glib-2.0/schemas" \
    "$WORK/root/usr/share/doc/$PKG" "$WORK/root/DEBIAN" "$OUT"
git -C "$WORK/src" init -q
git -C "$WORK/src" remote add origin "https://github.com/$REPO"
git -C "$WORK/src" fetch -q --depth 1 origin "$SHA"
git -C "$WORK/src" checkout -q FETCH_HEAD
# the built cursors are in the source; nothing of the source is run
cp -a "$WORK/src/dist/." "$WORK/root/usr/share/icons/$THEME/"
# what the x-cursor-theme alternative points /usr/share/icons/default/index.theme at
printf '%s\n' '[Icon Theme]' "Inherits=$THEME" >"$WORK/root/usr/share/icons/$THEME/cursor.theme"
printf '%s\n' '[org.gnome.desktop.interface]' "cursor-theme='$THEME'" \
    >"$WORK/root/usr/share/glib-2.0/schemas/90_ochna-cursor.gschema.override"
{
    echo 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/'
    echo "Upstream-Name: WhiteSur cursors"
    echo "Source: https://github.com/$REPO"
    echo
    echo 'Files: *'
    echo 'Copyright: Vince Liuice and WhiteSur contributors'
    echo 'License: GPL-3.0'
    echo ' On Debian systems the full text is in /usr/share/common-licenses/GPL-3.'
} >"$WORK/root/usr/share/doc/$PKG/copyright"
cat >"$WORK/root/DEBIAN/control" <<EOF
Package: $PKG
Version: $VERSION
Architecture: all
Maintainer: OchnaOS <ochna@localhost>
Section: x11
Priority: optional
Description: WhiteSur cursor theme for OchnaOS
 macOS-like pointer, set as the system default cursor.
EOF
# priority above Adwaita (90), so it becomes the automatic choice; an admin's manual choice stays
cat >"$WORK/root/DEBIAN/postinst" <<EOF
#!/bin/sh
set -e
if [ "\$1" = configure ]; then
    update-alternatives --install /usr/share/icons/default/index.theme x-cursor-theme /usr/share/icons/$THEME/cursor.theme 100
fi
EOF
cat >"$WORK/root/DEBIAN/prerm" <<EOF
#!/bin/sh
set -e
if [ "\$1" = remove ]; then
    update-alternatives --remove x-cursor-theme /usr/share/icons/$THEME/cursor.theme
fi
EOF
chmod 0755 "$WORK/root/DEBIAN/postinst" "$WORK/root/DEBIAN/prerm"
dpkg-deb --build --root-owner-group "$WORK/root" "$OUT/${PKG}_${VERSION}_all.deb" >/dev/null
echo "$OUT/${PKG}_${VERSION}_all.deb"
