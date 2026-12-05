#!/usr/bin/env bash
# OCHNA-D6: fast test build of hand-patched COSMIC components in build/src/<component>, into target-quick/.
# Usage: desktop/quick-build.sh <component> [<component> ...]   then OCHNA_TARGET=target-quick desktop/anim-test.sh
# Release profile without LTO, with incremental compilation and 16 codegen units: cosmic-comp rebuilds in about
# 12 s after a one-file change instead of about 9 min (lto = "fat" in its Cargo.toml). Frame times from this
# build are not final; confirm with the real release build (cargo build --release, target/).
set -euo pipefail
R="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[ "$#" -gt 0 ] || { echo "usage: $0 <component> ..." >&2; exit 2; }
for c in "$@"; do
    src="$R/build/src/$c"
    [ -d "$src/.git" ] || { echo "quick-build: no tree $src" >&2; exit 2; }
    # Keep target-quick out of `git status`, so patch-refresh.sh never takes it for a changed file.
    grep -qx 'target-quick/' "$src/.git/info/exclude" 2>/dev/null || echo 'target-quick/' >> "$src/.git/info/exclude"
    (cd "$src" && env CARGO_PROFILE_RELEASE_LTO=off CARGO_PROFILE_RELEASE_INCREMENTAL=true \
        CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16 CARGO_TARGET_DIR=target-quick cargo build --release 2>&1 |
        grep -E '^(warning|error)|-->|Finished')
done
