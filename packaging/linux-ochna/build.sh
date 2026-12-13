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
# OCHNA-D6: this metapackage is on every machine, so it is the one that brings the boot splash to machines that
# already run (SPEC stage 6 round 2 criterion 8).
# BUG 1: the image sets APT::Install-Recommends "false", so a Recommends would never be installed by ochna-update:
# it has to be a Depends. BUG 2: the metapackage version was the kernel's, so a rebuild with a new Depends had the same
# version and apt saw nothing to upgrade.
# FIX: OCHNA_BUILD (the CI run number of the apt workflow) adds "+ochna<N>" to the metapackage version only (the exact
# Depends on the kernel and headers keep the kernel's own version) and adds the Depends on ochna-splash.
# WHY only with OCHNA_BUILD: the image build (base/build.sh) installs this deb from a plain directory with no
# ochna-splash deb next to it, so a Depends there would break the image; unset, the package is what it was.
# ponytail: the image does not ship the splash; upgrade path: build ochna-splash before the image, drop the condition.
META_VERSION="$VERSION${OCHNA_BUILD:++ochna$OCHNA_BUILD}"
# OCHNA-A007: every machine takes the system name through this metapackage, desktop or not.
DEPENDS="$IMAGE_PKG (= $VERSION), $HEADERS_PKG (= $VERSION)${OCHNA_BUILD:+, ochna-splash, ochna-release}"
printf 'Package: %s\nVersion: %s\nArchitecture: amd64\nMaintainer: OchnaOS <ochna@localhost>\nDepends: %s\nSection: kernel\nPriority: optional\nDescription: OchnaOS kernel (latest)\n Depends on the current OchnaOS kernel image and headers (and, in the apt repository, the boot splash).\n' \
    "$PKG" "$META_VERSION" "$DEPENDS" > "$WORK/DEBIAN/control"
dpkg-deb --root-owner-group --build "$WORK" "$OUT/${PKG}_${META_VERSION}_amd64.deb"
