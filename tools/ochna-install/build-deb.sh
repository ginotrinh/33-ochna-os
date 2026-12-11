#!/usr/bin/env bash
# OCHNA-I1: build the ochna-install .deb into out/desktop/ochna-install/
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
PKG=ochna-install
VERSION="$(sed -n 's/^version = "\(.*\)"/\1/p' "$HERE/Cargo.toml" | head -1)+ochna${OCHNA_BUILD:-0}"
WORK="$ROOT/build/tools/$PKG"
OUT="$ROOT/out/desktop/$PKG"

cargo test --release --locked --manifest-path "$HERE/Cargo.toml" -q
cargo build --release --locked --manifest-path "$HERE/Cargo.toml"
rm -rf "$WORK"
mkdir -p "$WORK/usr/bin" "$WORK/usr/share/doc/$PKG" "$WORK/DEBIAN" "$OUT"
install -m 0755 "$HERE/target/release/$PKG" "$WORK/usr/bin/$PKG"
printf 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\nUpstream-Name: %s\nSource: https://github.com/ginotrinh/33-ochna-os\n\nFiles: *\nCopyright: OchnaOS contributors\nLicense: GPL-3.0\n On Debian systems the full text is in /usr/share/common-licenses/GPL-3.\n' "$PKG" > "$WORK/usr/share/doc/$PKG/copyright"
cat > "$WORK/DEBIAN/control" <<EOF
Package: $PKG
Version: $VERSION
Architecture: amd64
Maintainer: OchnaOS <ochna@localhost>
Depends: util-linux, fdisk, e2fsprogs, zstd, coreutils
Section: admin
Priority: optional
Description: install OchnaOS onto a disk
 Writes the OchnaOS disk image to a whole disk, or in place of named partitions, and creates a user.
EOF
dpkg-deb --root-owner-group --build "$WORK" "$OUT/${PKG}_${VERSION}_amd64.deb"
