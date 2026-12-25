#!/usr/bin/env bash
# OCHNA-D6: rewrite one patch of desktop/patches/<component>/ from the hand-edited tree in build/src/<component>.
# Usage: desktop/patch-refresh.sh <component> <patch file name>
# The patch gets the difference between (pinned commit + the patches sorted before it) and the build tree.
# Then every patch is applied on a clean checkout and each changed file is compared with the build tree.
# Exit 0 when they all match, 1 when one differs (the patch file is still written), 2 on bad input.
set -euo pipefail
R="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
C="${1:?component}" P="${2:?patch file name}"
SRC="$R/build/src/$C" DIR="$R/desktop/patches/$C"
[ -d "$SRC/.git" ] || { echo "patch-refresh: no git tree at $SRC" >&2; exit 2; }
WT="$(mktemp -d /tmp/patch-refresh-XXXXXX)"
cleanup() {
    git -C "$SRC" worktree remove --force "$WT/base" 2>/dev/null || true
    git -C "$SRC" worktree remove --force "$WT/check" 2>/dev/null || true
    rmdir "$WT" 2>/dev/null || true
}
trap cleanup EXIT
# OCHNA-A016: files the index knows (changed or added to git); untracked build directories are not part of a patch.
mapfile -t FILES < <(git -C "$SRC" diff --name-only HEAD)

# Base: pinned commit plus the patches sorted before P, staged, so the diff below holds only P's part.
git -C "$SRC" worktree add -q --detach "$WT/base" HEAD
for p in "$DIR"/*.patch; do
    [[ "$(basename "$p")" < "$P" ]] && git -C "$WT/base" apply "$p"
done
git -C "$WT/base" add -A
for f in "${FILES[@]}"; do mkdir -p "$(dirname "$WT/base/$f")"; cp "$SRC/$f" "$WT/base/$f"; done
git -C "$WT/base" add -N -A
git -C "$WT/base" diff > "$DIR/$P"
echo "patch-refresh: wrote $DIR/$P ($(wc -l < "$DIR/$P") lines)"

# Check: all patches in name order rebuild the build tree file for file.
git -C "$SRC" worktree add -q --detach "$WT/check" HEAD
for p in "$DIR"/*.patch; do git -C "$WT/check" apply "$p"; done
bad=0
for f in "${FILES[@]}"; do cmp -s "$SRC/$f" "$WT/check/$f" || { echo "patch-refresh: DIFF $f"; bad=1; }; done
[ "$bad" = 0 ] && echo "patch-refresh: all patches apply and match build/src/$C (${#FILES[@]} files)"
exit "$bad"
