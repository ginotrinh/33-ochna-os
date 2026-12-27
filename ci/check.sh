#!/usr/bin/env bash
# OCHNA-A012: the pull request checks, run the same way by CI and by hand.
# Usage: ci/check.sh syntax | patches | changed <base ref>
#   syntax   every tracked shell and Python script parses (chosen by extension or shebang)
#   patches  every desktop/patches/<component>/ series applies to the commit pinned in desktop/components.txt
#   changed  JSON list of components whose patches, pin or remove list differ from <base ref>
# Exit: 0 pass | 1 a check failed | 2 usage
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
fail=0

syntax() {
    local f first n=0
    while IFS= read -r -d '' f; do
        [ -f "$f" ] && [ ! -L "$f" ] || continue
        first="$(head -c 128 "$f" | tr -d '\0' | head -n 1 || true)"
        case "$f:$first" in
        *.py:* | *:'#!'*python*)
            python3 -c 'import sys; compile(open(sys.argv[1], "rb").read(), sys.argv[1], "exec")' "$f" || { echo "FAIL $f"; fail=1; } ;;
        *:'#!'*bash*) bash -n "$f" || { echo "FAIL $f"; fail=1; } ;;
        *:'#!'*/sh* | *:'#!'*' sh'*) sh -n "$f" || { echo "FAIL $f"; fail=1; } ;;
        *.sh:*) bash -n "$f" || { echo "FAIL $f"; fail=1; } ;;
        *) continue ;;
        esac
        n=$((n + 1))
    done < <(git ls-files -z)
    echo "syntax: $n scripts checked"
}

# fetch <dir> <owner/repo> <commit>: shallow checkout of one commit
fetch() {
    git init -q "$1"
    git -C "$1" fetch -q --depth 1 "https://github.com/$2" "$3"
    git -C "$1" checkout -q FETCH_HEAD
}

# pin <component>: prints "<commit> <owner/repo>"
pin() { awk -v n="$1" '$1==n {print $2, ($3 ? $3 : "pop-os/" n)}' desktop/components.txt; }

patches() {
    local dir name sha repo p
    for dir in desktop/patches/*/; do
        name="$(basename "$dir")"
        [ "$name" = libcosmic ] && continue
        [ "$name" = smithay ] && continue
        sha="" repo=""
        read -r sha repo <<<"$(pin "$name")" || true
        [ -n "$sha" ] || { echo "FAIL $name: has patches but is not in components.txt"; fail=1; continue; }
        fetch "$TMP/$name" "$repo" "$sha"
        for p in "$dir"*.patch; do
            if git -C "$TMP/$name" apply "$ROOT/$p" 2>"$TMP/err"; then
                echo "ok   $p"
            else
                echo "FAIL $p: $(head -n 2 "$TMP/err")"; fail=1; break
            fi
        done
    done
    libcosmic
    smithay
}

# The libcosmic patches go into every libcosmic commit the components lock (desktop/build.sh), so check each.
libcosmic() {
    local name sha repo rev revs=""
    ls desktop/patches/libcosmic/*.patch >/dev/null 2>&1 || return 0
    while read -r name sha repo _; do
        case "$name" in '' | '#'*) continue ;; esac
        repo="${repo:-pop-os/$name}"
        rev="$(curl -fsSL "https://raw.githubusercontent.com/$repo/$sha/Cargo.lock" 2>/dev/null |
            sed -n 's|^source = "git+https://github.com/pop-os/libcosmic[^#]*#\([0-9a-f]*\)"$|\1|p' | sort -u || true)"
        revs="$revs $rev"
    done <desktop/components.txt
    revs="$(tr ' ' '\n' <<<"$revs" | grep . | sort -u || true)"
    [ -n "$revs" ] || { echo "FAIL libcosmic: no locked commit found"; fail=1; return 0; }
    for rev in $revs; do
        fetch "$TMP/libcosmic-$rev" pop-os/libcosmic "$rev"
        # OCHNA-A018: apply for real, in name order, as desktop/build.sh does: 0003 builds on 0002
        for p in desktop/patches/libcosmic/*.patch; do
            if patch -d "$TMP/libcosmic-$rev" -p1 -f --no-backup-if-mismatch <"$p" >"$TMP/err" 2>&1; then
                echo "ok   $p on libcosmic ${rev:0:7}"
            else
                echo "FAIL $p on libcosmic ${rev:0:7}: $(head -n 3 "$TMP/err")"; fail=1; break
            fi
        done
    done
}

# OCHNA-A024: desktop/patches/smithay on the commit cosmic-comp locks
smithay() {
    local sha repo rev p
    ls desktop/patches/smithay/*.patch >/dev/null 2>&1 || return 0
    read -r sha repo <<<"$(pin cosmic-comp)"
    rev="$(curl -fsSL "https://raw.githubusercontent.com/$repo/$sha/Cargo.lock" 2>/dev/null |
        sed -n 's|^source = "git+https://github.com/smithay/smithay[^#]*#\([0-9a-f]*\)"$|\1|p' | sort -u | head -n 1 || true)"
    [ -n "$rev" ] || { echo "FAIL smithay: no locked commit found"; fail=1; return 0; }
    fetch "$TMP/smithay" smithay/smithay "$rev"
    for p in desktop/patches/smithay/*.patch; do
        if patch -d "$TMP/smithay" -p1 -f --no-backup-if-mismatch <"$p" >"$TMP/err" 2>&1; then
            echo "ok   $p on smithay ${rev:0:7}"
        else
            echo "FAIL $p on smithay ${rev:0:7}: $(head -n 3 "$TMP/err")"; fail=1; break
        fi
    done
}

changed() {
    local base="$1" names
    names="$({
        git diff --name-only "$base...HEAD" -- desktop/patches |
            awk -F/ '$3 == "smithay" {print "cosmic-comp"; next} $3 != "libcosmic" {print $3}'
        git diff -U0 "$base...HEAD" -- desktop/components.txt desktop/remove.txt |
            sed -n 's/^+\([a-z][a-z0-9-]*\) .*/\1/p'
        # desktop/build.sh builds every component: try two that lock different commits of the same library (smithay)
        git diff --quiet "$base...HEAD" -- desktop/build.sh || printf '%s\n' cosmic-comp cosmic-panel
    } | sort -u)"
    printf '%s\n' $names | python3 -c 'import json, sys; print(json.dumps([n.strip() for n in sys.stdin if n.strip()]))'
}

case "${1:-}" in
syntax) syntax ;;
patches) patches ;;
changed) changed "${2:?base ref}" ;;
*) echo "usage: $0 syntax | patches | changed <base ref>" >&2; exit 2 ;;
esac
exit "$fail"
