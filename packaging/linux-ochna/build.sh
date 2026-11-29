#!/usr/bin/env bash
# OCHNA-U5: build the linux-ochna metapackage that depends on the kernel debs in <dir>
# Usage: packaging/linux-ochna/build.sh <dir with linux-image-*-ochna_*.deb>
set -euo pipefail
DIR="${1:?usage: packaging/linux-ochna/build.sh <kernel deb dir>}"
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
PKG=linux-ochna
WORK="$ROOT/build/packaging/$PKG"
OUT="$ROOT/out/packaging"

die() { echo "packaging/linux-ochna/build.sh: $*" >&2; exit 1; }
IMAGE_DEB="$(ls "$DIR"/linux-image-*-ochna_*.deb 2>/dev/null | grep -v -- '-dbg_' | head -n1)" || true
[ -n "$IMAGE_DEB" ] || die "no linux-image-*-ochna_*.deb in $DIR"
IMAGE_PKG="$(dpkg-deb -f "$IMAGE_DEB" Package)"
VERSION="$(dpkg-deb -f "$IMAGE_DEB" Version)"
HEADERS_PKG="${IMAGE_PKG/linux-image-/linux-headers-}"

rm -rf "$WORK"
mkdir -p "$WORK/usr/share/doc/$PKG" "$WORK/DEBIAN" "$OUT"
printf 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\nUpstream-Name: %s\nSource: https://github.com/ginotrinh/33-ochna-os\n\nFiles: *\nCopyright: OchnaOS contributors\nLicense: GPL-2.0\n On Debian systems the full text is in /usr/share/common-licenses/GPL-2.\n' "$PKG" > "$WORK/usr/share/doc/$PKG/copyright"
printf 'Package: %s\nVersion: %s\nArchitecture: amd64\nMaintainer: OchnaOS <ochna@localhost>\nDepends: %s (= %s), %s (= %s)\nSection: kernel\nPriority: optional\nDescription: OchnaOS kernel (latest)\n Depends on the current OchnaOS kernel image and headers.\n' \
    "$PKG" "$VERSION" "$IMAGE_PKG" "$VERSION" "$HEADERS_PKG" "$VERSION" > "$WORK/DEBIAN/control"
dpkg-deb --root-owner-group --build "$WORK" "$OUT/${PKG}_${VERSION}_amd64.deb"
