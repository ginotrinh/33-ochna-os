#!/usr/bin/env bash
# OCHNA-U5: build the signed OchnaOS apt repository from a directory of .deb files
# Usage: packaging/apt/build-repo.sh <deb dir> <site dir> <public key .asc>
#   The signing key must already be in the gpg keyring (GNUPGHOME); SIGN_KEY selects it (default: first secret key).
# Output: <site>/pool/main/*.deb, <site>/dists/stable/{InRelease,Release,Release.gpg}, <site>/ochna-archive-key.asc
set -euo pipefail
DEBS="${1:?usage: build-repo.sh <deb dir> <site dir> <public key>}"
SITE="${2:?usage: build-repo.sh <deb dir> <site dir> <public key>}"
PUB="${3:?usage: build-repo.sh <deb dir> <site dir> <public key>}"
SUITE=stable
COMP=main
ARCH=amd64

die() { echo "packaging/apt/build-repo.sh: $*" >&2; exit 1; }
for t in apt-ftparchive gpg gpgv dpkg-deb gzip xz comm; do command -v "$t" >/dev/null || die "missing tool: $t"; done
[ ! -e "$SITE" ] || die "$SITE exists"
# OCHNA-U5: absolute paths, the script changes into the site directory
[ -f "$PUB" ] || die "no public key $PUB"
PUB="$(realpath "$PUB")"; DEBS="$(realpath "$DEBS")"
SIGN_KEY="${SIGN_KEY:-$(gpg --batch --with-colons --list-secret-keys | awk -F: '$1=="fpr"{print $10; exit}')}"
[ -n "$SIGN_KEY" ] || die "no secret key in the gpg keyring"

mkdir -p "$SITE/pool/$COMP" "$SITE/dists/$SUITE/$COMP/binary-$ARCH"
find "$DEBS" -name '*.deb' -not -name '*-dbg_*' -exec cp -t "$SITE/pool/$COMP/" {} +
n="$(find "$SITE/pool/$COMP" -name '*.deb' | wc -l)"
[ "$n" -gt 0 ] || die "no .deb in $DEBS"
# OCHNA-U5: one version per package in the repository
dups="$(for f in "$SITE/pool/$COMP"/*.deb; do dpkg-deb -f "$f" Package; done | sort | uniq -d)"
[ -z "$dups" ] || die "more than one .deb for: $dups"
# OCHNA-U5: REQUIRE=<file of package or source names, one per line> fails the build when one is missing
if [ -n "${REQUIRE:-}" ]; then
    have="$(for f in "$SITE/pool/$COMP"/*.deb; do dpkg-deb -f "$f" Package Source | sed 's/^[^:]*: //; s/ .*//'; done | sort -u)"
    missing="$(grep -vE '^[[:space:]]*(#|$)' "$REQUIRE" | sort -u | comm -23 - <(echo "$have") | xargs)"
    [ -z "$missing" ] || die "missing packages: $missing"
fi

cd "$SITE"
apt-ftparchive packages "pool/$COMP" > "dists/$SUITE/$COMP/binary-$ARCH/Packages"
gzip -9nk "dists/$SUITE/$COMP/binary-$ARCH/Packages"
xz -9k "dists/$SUITE/$COMP/binary-$ARCH/Packages"
apt-ftparchive \
    -o APT::FTPArchive::Release::Origin=OchnaOS \
    -o APT::FTPArchive::Release::Label=OchnaOS \
    -o APT::FTPArchive::Release::Suite="$SUITE" \
    -o APT::FTPArchive::Release::Codename="$SUITE" \
    -o APT::FTPArchive::Release::Components="$COMP" \
    -o APT::FTPArchive::Release::Architectures="$ARCH" \
    release "dists/$SUITE" > "dists/$SUITE/Release.tmp"
mv "dists/$SUITE/Release.tmp" "dists/$SUITE/Release"
gpg --batch --yes --local-user "$SIGN_KEY" --clearsign -o "dists/$SUITE/InRelease" "dists/$SUITE/Release"
gpg --batch --yes --local-user "$SIGN_KEY" --armor --detach-sign -o "dists/$SUITE/Release.gpg" "dists/$SUITE/Release"
cp "$PUB" ochna-archive-key.asc

# OCHNA-U5: the signature must verify against the public key that ships in ochna-archive-keyring
KR="$(mktemp -d)"
gpg --batch --dearmor < "$PUB" > "$KR/k.gpg"
gpgv --keyring "$KR/k.gpg" "dists/$SUITE/InRelease" || die "InRelease does not verify with $PUB"
gpgv --keyring "$KR/k.gpg" "dists/$SUITE/Release.gpg" "dists/$SUITE/Release" || die "Release.gpg does not verify with $PUB"
rm -f "$KR/k.gpg"; rmdir "$KR"
echo "packaging/apt/build-repo.sh: $n packages, signed by $SIGN_KEY"
