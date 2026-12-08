#!/usr/bin/env bash
# OCHNA-U5: build the ochna-update .deb into out/desktop/ochna-update/
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
PKG=ochna-update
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
Depends: apt, ochna-archive-keyring, ochna-desktop
Section: admin
Priority: optional
Description: update OchnaOS from its signed apt repository
 Runs apt-get update and full-upgrade, lists what changes, keeps local configuration files.
 --keep installs local builds and holds them; held packages are listed at every update.
EOF
dpkg-deb --root-owner-group --build "$WORK" "$OUT/${PKG}_${VERSION}_amd64.deb"
