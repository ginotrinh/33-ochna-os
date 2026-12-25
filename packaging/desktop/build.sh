#!/usr/bin/env bash
# OCHNA-U8: build ochna-desktop, the metapackage that carries new desktop packages to installed machines.
# Usage: packaging/desktop/build.sh   (output: out/desktop/ochna-desktop/)
# Depends = desktop/packages.txt plus the list below; files/ holds the system-wide input method and audio defaults.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
PKG=ochna-desktop
VERSION="0.1.0+ochna${OCHNA_BUILD:-0}"
WORK="$ROOT/build/packaging/$PKG"
OUT="$ROOT/out/desktop/$PKG"

# The desktop built here, then Vietnamese Telex input; the Ubuntu packages come from desktop/packages.txt.
OWN=(cosmic-app-library cosmic-applets cosmic-bg cosmic-comp cosmic-files cosmic-greeter cosmic-greeter-daemon cosmic-icons)
OWN+=(cosmic-idle cosmic-launcher cosmic-notifications cosmic-osd cosmic-osk cosmic-panel cosmic-randr cosmic-screenshot)
OWN+=(cosmic-session cosmic-settings cosmic-settings-daemon cosmic-term cosmic-wallpapers cosmic-workspaces pop-launcher)
# ochna-aero-theme is not listed: it depends on this package.
OWN+=(xdg-desktop-portal-cosmic adw-gtk3 ochna-icons-whitesur ochna-cursors-whitesur)
OWN+=(fcitx5 fcitx5-unikey fcitx5-config-qt fcitx5-frontend-gtk3 fcitx5-frontend-gtk4 fcitx5-frontend-qt5 fcitx5-frontend-qt6)
# OCHNA-G7: carry xrdb to installed machines.
# BUG: no desktop package pulled xrdb, so cosmic-comp logged "`xrdb` not found, cannot update Xresources" and XWayland
#      apps never received the Xresources settings.
# FIX: depend on x11-xserver-utils, the Ubuntu package that ships xrdb.
# WHY: here and not in a manual apt install, so every installed machine gets it through ochna-update.
OWN+=(x11-xserver-utils)
# OCHNA-G8: carry pkexec to installed machines; without it the FortiClient unlock button does nothing.
OWN+=(pkexec)
DEPENDS="$( { grep -vE '^[[:space:]]*(#|$)' "$ROOT/desktop/packages.txt"; printf '%s\n' "${OWN[@]}"; } | sort -u | paste -sd, - | sed 's/,/, /g')"

rm -rf "$WORK" "$OUT"
mkdir -p "$WORK/usr/share/doc/$PKG" "$WORK/DEBIAN" "$OUT"
cp -r "$HERE/files/." "$WORK/"
find "$WORK" -type d -exec chmod 0755 {} +
find "$WORK" -type f -exec chmod 0644 {} +
(cd "$WORK" && find etc -type f | sort | sed 's|^|/|') > "$WORK/DEBIAN/conffiles"
printf '%s\n' 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/' "Upstream-Name: $PKG" \
    'Source: https://github.com/ginotrinh/33-ochna-os' '' 'Files: *' 'Copyright: OchnaOS contributors' 'License: GPL-3.0' \
    ' On Debian systems the full text is in /usr/share/common-licenses/GPL-3.' > "$WORK/usr/share/doc/$PKG/copyright"
printf '%s\n' "Package: $PKG" "Version: $VERSION" 'Architecture: all' 'Maintainer: OchnaOS <ochna@localhost>' \
    "Depends: $DEPENDS" 'Section: metapackages' 'Priority: optional' 'Description: the ochna-aero desktop of OchnaOS' \
    ' Depends on every desktop package, so that a package added to OchnaOS reaches installed machines.' \
    ' Ships Vietnamese Telex input (fcitx5 with Unikey, Ctrl+Space switches) for new users.' > "$WORK/DEBIAN/control"
dpkg-deb --root-owner-group --build "$WORK" "$OUT/${PKG}_${VERSION}_all.deb"
