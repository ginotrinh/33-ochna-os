#!/usr/bin/env bash
# OCHNA-U5: build ochna-archive-keyring (public key, repo source, pin) into out/packaging/
# Usage: packaging/keyring/build.sh   (KEY=<armored public key>, default packaging/keyring/ochna-archive-key.asc)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
PKG=ochna-archive-keyring
VERSION="$(cat "$HERE/VERSION")"
KEY="${KEY:-$HERE/ochna-archive-key.asc}"
WORK="$ROOT/build/packaging/$PKG"
OUT="$ROOT/out/packaging"

die() { echo "packaging/keyring/build.sh: $*" >&2; exit 1; }
grep -q -- '-----BEGIN PGP PUBLIC KEY BLOCK-----' "$KEY" || die "$KEY is not an armored public key"
grep -q -- 'PRIVATE KEY' "$KEY" && die "$KEY holds a private key"

rm -rf "$WORK"
mkdir -p "$WORK/usr/share/keyrings" "$WORK/usr/share/doc/$PKG" "$WORK/DEBIAN" "$OUT"
cp -r "$HERE/files/." "$WORK/"
install -m 0644 "$KEY" "$WORK/usr/share/keyrings/ochna-archive-keyring.asc"
printf 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\nUpstream-Name: %s\nSource: https://github.com/ginotrinh/33-ochna-os\n\nFiles: *\nCopyright: OchnaOS contributors\nLicense: GPL-3.0\n On Debian systems the full text is in /usr/share/common-licenses/GPL-3.\n' "$PKG" > "$WORK/usr/share/doc/$PKG/copyright"
printf '/etc/apt/sources.list.d/ochna.sources\n/etc/apt/preferences.d/ochna\n' > "$WORK/DEBIAN/conffiles"
printf 'Package: %s\nVersion: %s\nArchitecture: all\nMaintainer: OchnaOS <ochna@localhost>\nSection: misc\nPriority: important\nDescription: OchnaOS archive key and repository source\n Public key that signs the OchnaOS apt repository, its apt source and pin.\n' \
    "$PKG" "$VERSION" > "$WORK/DEBIAN/control"
dpkg-deb --root-owner-group --build "$WORK" "$OUT/${PKG}_${VERSION}_all.deb"
