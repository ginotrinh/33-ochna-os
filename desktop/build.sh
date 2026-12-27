#!/usr/bin/env bash
# OCHNA-D1: build one COSMIC component as .deb from its pinned commit, with desktop/patches/<name>/*.patch.
# Usage: desktop/build.sh <component>     (run as root in an ubuntu:26.04 container)
# Output: out/desktop/<component>/*.deb
# Exit: 0 built | 1 fetch, patch or build failure | 2 usage
set -euo pipefail
export LC_ALL=C.UTF-8 DEBIAN_FRONTEND=noninteractive

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
NAME="${1:?usage: desktop/build.sh <component>}"
SHA="$(awk -v n="$NAME" '$1==n {print $2}' "$HERE/components.txt")"
GH_REPO="$(awk -v n="$NAME" '$1==n {print $3}' "$HERE/components.txt")"
GH_REPO="${GH_REPO:-pop-os/$NAME}"
[ -n "$SHA" ] || { echo "desktop/build.sh: $NAME not in components.txt" >&2; exit 2; }
WORK="$ROOT/build/desktop/$NAME"
OUT="$ROOT/out/desktop/$NAME"

die() { echo "desktop/build.sh: $1" >&2; exit 1; }

rm -rf "$WORK" "$OUT"
mkdir -p "$WORK" "$OUT"
cd "$WORK"

# OCHNA-D1: source at the pinned commit
git init -q src
git -C src remote add origin "https://github.com/$GH_REPO"
git -C src fetch -q --depth 1 origin "$SHA" || die "fetch $NAME $SHA"
git -C src checkout -q FETCH_HEAD
[ -d src/debian ] || die "$NAME has no debian/ directory"

# OCHNA-D1: OchnaOS patches, in name order
if [ -d "$HERE/patches/$NAME" ]; then
    for p in "$HERE/patches/$NAME"/*.patch; do
        [ -e "$p" ] || continue
        git -C src apply "$p" || die "patch $(basename "$p")"
        echo "desktop/build.sh: applied $(basename "$p")"
    done
fi

# OCHNA-D13: files listed for this component in desktop/remove.txt are removed before the build
awk -v n="$NAME" '$1==n {print $2}' "$HERE/remove.txt" | while read -r f; do
    [ -e "src/$f" ] || die "remove.txt: $f not in $NAME"
    rm -f "src/$f"
    echo "desktop/build.sh: removed $f"
done

# OCHNA-D8: user-visible name ochna-aero instead of COSMIC in translations and desktop entry names;
# identifiers (DesktopNames, OnlyShowIn, Categories, X-COSMIC-*, COSMIC_*) stay
FTL_WORD='(^|[^A-Za-z0-9_])COSMIC([^A-Z0-9_]|$)'
DESKTOP_WORD='(^|[^A-Za-z0-9_-])COSMIC([^A-Za-z0-9_-]|$)'
rename_ftl() {
    find "$1" -type f -name '*.ftl' -print0 | xargs -0 -r sed -i -E ":a; s/$FTL_WORD/\1ochna-aero\2/; ta"
}
rename_left() {
    grep -rIE --include='*.ftl' "$FTL_WORD" "$1" 2>/dev/null | grep -c . || true
}
# OCHNA-D8: Rust strings and help text: COSMIC next to a space or ™ is prose; a bare "COSMIC" literal or
# a path (::COSMIC) is an identifier and stays
RS_BEFORE='(^|[^A-Za-z0-9_:])COSMIC([ ™])'
RS_AFTER='( )COSMIC(["'"'"'.,!)]|$)'
rename_rs() {
    find "$1" -type f -name '*.rs' -not -path '*/examples/*' -print0 \
        | xargs -0 -r sed -i -E ":a; s/$RS_BEFORE/\1ochna-aero\2/; ta; :b; s/$RS_AFTER/\1ochna-aero\2/; tb; s/ochna-aero™/ochna-aero/g"
}
rs_left() {
    grep -rIE --include='*.rs' "$RS_BEFORE|$RS_AFTER" "$1" 2>/dev/null | grep -vc '/examples/' || true
}
rename_ftl src
rename_rs src
echo "desktop/build.sh: COSMIC left in rs prose: $(rs_left src)"
find src -type f \( -name '*.desktop' -o -name '*.desktop.in' -o -name '*.desktop.in.in' \) -print0 \
    | xargs -0 -r sed -i -E "/^(Name|GenericName|Comment|Keywords)(\[[^]]*\])?=/ { :a; s/$DESKTOP_WORD/\1ochna-aero\2/; ta }"
# OCHNA-D8: icon theme names (index.theme) and software-centre text (metainfo, appdata)
find src -type f -name 'index.theme' -print0 \
    | xargs -0 -r sed -i -E "/^(Name|Comment)(\[[^]]*\])?=/ { :a; s/$DESKTOP_WORD/\1ochna-aero\2/; ta }"
find src -type f \( -name '*.metainfo.xml*' -o -name '*.appdata.xml*' \) -print0 \
    | xargs -0 -r sed -i -E "/<(name|summary|p|li|caption|description)[ >]/ { :a; s/$DESKTOP_WORD/\1ochna-aero\2/; ta }"
echo "desktop/build.sh: COSMIC left in ftl: $(rename_left src), desktop names: $(grep -rIE --include='*.desktop' --include='*.desktop.in' --include='*.desktop.in.in' "^(Name|GenericName|Comment|Keywords).*$DESKTOP_WORD" src 2>/dev/null | grep -c . || true)"

# OCHNA-D2: components this one build-depends on are built first in the same job and installed
for dep in $(awk -v n="$NAME" '$1==n {for (i = 2; i <= NF; i++) print $i}' "$HERE/build-deps.txt"); do
    [ -d "$ROOT/out/desktop/$dep" ] || "$HERE/build.sh" "$dep"
    apt-get install -y -qq "$ROOT/out/desktop/$dep"/*.deb >/dev/null
done

# OCHNA-D1: build dependencies from debian/control, vendored Rust crates, then the packages
cd src
# OCHNA-D2: some justfiles read SOURCE_DATE_EPOCH; use the commit time for reproducible builds
SOURCE_DATE_EPOCH="$(git log -1 --format=%ct)"
export SOURCE_DATE_EPOCH
export SOURCE_GIT_HASH="$SHA"
apt-get build-dep -y -qq . >/dev/null
# OCHNA-D8: same rename in git dependencies (libcosmic, cosmic-files...): fetch them, rename in cargo's
# checkouts; every later `cargo vendor`, ours or debian/rules', copies the renamed files with fresh checksums
if [ -f Cargo.toml ]; then
    cargo fetch >/dev/null 2>&1 || echo "desktop/build.sh: cargo fetch failed, git dependencies not renamed"
    CHECKOUTS="${CARGO_HOME:-$HOME/.cargo}/git/checkouts"
    if [ -d "$CHECKOUTS" ]; then
        # OCHNA-D10: desktop/patches/libcosmic into every libcosmic checkout, before the rename; skip if already applied
        for hb in $(find "$CHECKOUTS" -path '*/src/widget/header_bar.rs'); do
            lc="${hb%/src/widget/header_bar.rs}"
            for p in "$HERE"/patches/libcosmic/*.patch; do
                [ -e "$p" ] || continue
                patch -d "$lc" -p1 -R --dry-run -s -f < "$p" >/dev/null 2>&1 && continue
                patch -d "$lc" -p1 -s -f --no-backup-if-mismatch < "$p" || die "libcosmic patch $(basename "$p") in $lc"
                echo "desktop/build.sh: applied libcosmic $(basename "$p") to $(basename "$lc")"
            done
        done
        # OCHNA-A024: the same for desktop/patches/smithay, for cosmic-comp only
        # BUG: cosmic-panel locks another smithay commit, the patch does not fit there and its build stopped (run 63).
        # WHY only cosmic-comp: it is the program that talks to the input method; the panel draws applets.
        for ti in $([ "$NAME" = cosmic-comp ] && find "$CHECKOUTS" -path '*/src/wayland/text_input/text_input_handle.rs'); do
            sm="${ti%/src/wayland/text_input/text_input_handle.rs}"
            for p in "$HERE"/patches/smithay/*.patch; do
                [ -e "$p" ] || continue
                patch -d "$sm" -p1 -R --dry-run -s -f < "$p" >/dev/null 2>&1 && continue
                patch -d "$sm" -p1 -s -f --no-backup-if-mismatch < "$p" || die "smithay patch $(basename "$p") in $sm"
                echo "desktop/build.sh: applied smithay $(basename "$p") to $(basename "$sm")"
            done
        done
        rename_ftl "$CHECKOUTS"
        rename_rs "$CHECKOUTS"
        echo "desktop/build.sh: COSMIC left in git dependency ftl: $(rename_left "$CHECKOUTS"), rs prose: $(rs_left "$CHECKOUTS")"
    fi
fi
if [ -f justfile ] && grep -qE '^vendor' justfile; then
    just vendor >/dev/null
fi
# OCHNA-U5: OchnaOS revision so apt sees each build as newer (OCHNA_BUILD = desktop workflow run number)
UPSTREAM_VERSION="$(dpkg-parsechangelog -S Version)"
DEBEMAIL=ochna@localhost DEBFULLNAME=OchnaOS dch --newversion "${UPSTREAM_VERSION}+ochna${OCHNA_BUILD:-0}" \
    --distribution resolute --force-distribution "OchnaOS build ${OCHNA_BUILD:-0}" || die "dch $NAME"
echo "desktop/build.sh: version $(dpkg-parsechangelog -S Version)"
dpkg-buildpackage -b -uc -us >/dev/null || die "dpkg-buildpackage $NAME"
cd ..
cp ./*.deb "$OUT"/ || die "no .deb produced for $NAME"
ls -la "$OUT"
