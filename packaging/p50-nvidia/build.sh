#!/usr/bin/env bash
# OCHNA-N1: build ochna-p50-nvidia, a metapackage that pulls the Ubuntu NVIDIA 580 driver for the ThinkPad P50 (Quadro M2000M)
# Usage: packaging/p50-nvidia/build.sh   (output: out/packaging/ochna-p50-nvidia_<VERSION>_all.deb)
# The package holds no NVIDIA files: the driver comes from Ubuntu's restricted component.
# It ships /usr/bin/ochna-p50-nvidia-check (files/), the desktop-session check of SPEC stage 5 round 1.
# OCHNA-G7: kbd is a dependency because nvidia-sleep.sh calls fgconsole and chvt; Ubuntu always has them, this image
# does not, and without them the script stops before telling the driver, so the kernel cannot suspend (error -5).
# OCHNA-G7: files/ also carries a systemd-suspend drop-in that keeps systemd from freezing the user session (reason in
# the file itself).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
PKG=ochna-p50-nvidia
VERSION="$(cat "$HERE/VERSION")"
WORK="$ROOT/build/packaging/$PKG"
OUT="$ROOT/out/packaging"

rm -rf "$WORK"
mkdir -p "$WORK/usr/share/doc/$PKG" "$WORK/DEBIAN" "$OUT"
cp -r "$HERE/files/." "$WORK/"
printf 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\nUpstream-Name: %s\nSource: https://github.com/ginotrinh/33-ochna-os\n\nFiles: *\nCopyright: OchnaOS contributors\nLicense: GPL-3.0\n On Debian systems the full text is in /usr/share/common-licenses/GPL-3.\n' "$PKG" > "$WORK/usr/share/doc/$PKG/copyright"
printf 'Package: %s\nVersion: %s\nArchitecture: all\nMaintainer: OchnaOS <ochna@localhost>\nDepends: nvidia-driver-580, linux-ochna, mesa-utils, kbd\nSection: metapackages\nPriority: optional\nDescription: NVIDIA driver for the ThinkPad P50 on OchnaOS\n Depends on the Ubuntu NVIDIA 580 driver (DKMS) for the Quadro M2000M.\n The laptop panel stays on the Intel GPU.\n' \
    "$PKG" "$VERSION" > "$WORK/DEBIAN/control"
dpkg-deb --root-owner-group --build "$WORK" "$OUT/${PKG}_${VERSION}_all.deb"
