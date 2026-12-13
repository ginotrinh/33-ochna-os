#!/usr/bin/env bash
# OCHNA-A007: build ochna-release, which makes os-release name the system "OchnaOS (Beta 0)".
# Usage: packaging/release/build.sh   (output: out/packaging/)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
PKG=ochna-release
VERSION="1+ochna${OCHNA_BUILD:-0}"
WORK="$ROOT/build/packaging/$PKG"
OUT="$ROOT/out/packaging"

rm -rf "$WORK"
mkdir -p "$WORK/usr/share/doc/$PKG" "$WORK/DEBIAN" "$OUT"
cp -r "$HERE/files/." "$WORK/"
cp "$HERE/debian/postinst" "$HERE/debian/postrm" "$HERE/debian/triggers" "$WORK/DEBIAN/"
find "$WORK" -type d -exec chmod 0755 {} +
find "$WORK" -type f -exec chmod 0644 {} +
chmod 0755 "$WORK/usr/libexec/ochna-release" "$WORK/DEBIAN/postinst" "$WORK/DEBIAN/postrm"
printf 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\nUpstream-Name: %s\nSource: https://github.com/ginotrinh/33-ochna-os\n\nFiles: *\nCopyright: OchnaOS contributors\nLicense: GPL-3.0\n On Debian systems the full text is in /usr/share/common-licenses/GPL-3.\n' "$PKG" > "$WORK/usr/share/doc/$PKG/copyright"
printf 'Package: %s\nVersion: %s\nArchitecture: all\nMaintainer: OchnaOS <ochna@localhost>\nDepends: base-files\nSection: misc\nPriority: optional\nDescription: OchnaOS system name\n Sets PRETTY_NAME in os-release. Every other field stays as base-files ships it.\n' \
    "$PKG" "$VERSION" > "$WORK/DEBIAN/control"
dpkg-deb --root-owner-group --build "$WORK" "$OUT/${PKG}_${VERSION}_all.deb"
