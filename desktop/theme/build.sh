#!/usr/bin/env bash
# OCHNA-D7: build the ochna-aero-theme .deb (COSMIC defaults, wallpaper) into out/desktop/ochna-aero-theme/
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
THEME="${1:-ochna-aero}"
PKG="$THEME-theme"
# OCHNA-U5: run-based revision, same counter as the desktop packages
VERSION="0.1.0+ochna${OCHNA_BUILD:-0}"
WORK="$ROOT/build/theme/$PKG"
OUT="$ROOT/out/desktop/$PKG"

cargo build --release --locked --manifest-path "$HERE/ochna-theme/Cargo.toml"
rm -rf "$WORK"
mkdir -p "$WORK/usr" "$WORK/DEBIAN" "$OUT"
"$HERE/ochna-theme/target/release/ochna-theme" "$HERE/$THEME" "$WORK/usr"
# OCHNA-D10: static files of the theme (GTK settings, gsettings override); /etc files are conffiles
if [ -d "$HERE/$THEME/files" ]; then
    cp -r "$HERE/$THEME/files/." "$WORK/"
    (cd "$WORK" && find etc -type f 2>/dev/null | sed "s|^|/|") > "$WORK/DEBIAN/conffiles"
fi
find "$WORK/usr" "$WORK/etc" -type d -exec chmod 0755 {} + 2>/dev/null || true
find "$WORK/usr" "$WORK/etc" -type f -exec chmod 0644 {} + 2>/dev/null || true

# OCHNA-D7: divert every shipped file so packages that own the same path keep their copy as <file>.cosmic
FILES="$(cd "$WORK" && find usr -type f | sort | sed 's|^|/|')"
{
    echo '#!/bin/sh'
    echo 'set -e'
    echo 'if [ "$1" = install ] || [ "$1" = upgrade ]; then'
    for f in $FILES; do echo "    dpkg-divert --package $PKG --add --rename --divert '$f.cosmic' '$f'"; done
    echo 'fi'
} > "$WORK/DEBIAN/preinst"
{
    echo '#!/bin/sh'
    echo 'set -e'
    echo 'if [ "$1" = remove ] || [ "$1" = abort-install ] || [ "$1" = disappear ]; then'
    for f in $FILES; do echo "    dpkg-divert --package $PKG --remove --rename --divert '$f.cosmic' '$f'"; done
    echo 'fi'
} > "$WORK/DEBIAN/postrm"
chmod 0755 "$WORK/DEBIAN/preinst" "$WORK/DEBIAN/postrm"

# OCHNA-D13: machine-readable copyright; the wallpaper is drawn by ochna-theme from theme.ron
mkdir -p "$WORK/usr/share/doc/$PKG"
printf 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\nUpstream-Name: %s\nSource: https://github.com/ginotrinh/33-ochna-os\n\nFiles: *\nCopyright: OchnaOS contributors\nLicense: GPL-3.0\n On Debian systems the full text is in /usr/share/common-licenses/GPL-3.\n' "$PKG" > "$WORK/usr/share/doc/$PKG/copyright"
# OCHNA-U8: only desktop machines have this theme, so it is what brings ochna-desktop to installed ones
CARRIES=""
[ "$THEME" = ochna-aero ] && CARRIES=", ochna-desktop"
cat > "$WORK/DEBIAN/control" <<EOF
Package: $PKG
Version: $VERSION
Architecture: all
Maintainer: OchnaOS <ochna@localhost>
Depends: cosmic-settings, cosmic-bg, fonts-roboto-unhinted, ochna-icons-whitesur$CARRIES
Section: x11
Priority: optional
Description: $THEME theme for the ochna-aero desktop
 Default colours, corner radii, interface font, icon theme and wallpaper.
EOF
dpkg-deb --root-owner-group --build "$WORK" "$OUT/${PKG}_${VERSION}_all.deb"
