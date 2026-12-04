#!/usr/bin/env bash
# OCHNA-D6: check the package revision lookup of kernel/build.sh (the two REV= lines, run as written there).
# Exit 1 on any failed check.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOOKUP="$(grep -E '^REV=' "$HERE/build.sh")"
[ "$(printf '%s\n' "$LOOKUP" | wc -l)" = 2 ] || { echo "FAIL expected 2 REV= lines in build.sh"; exit 1; }
T=$(mktemp -d)
fail=0
rev_for() { (VERSION=$1; HERE=$T; eval "$LOOKUP"; echo "$REV"); }
check() { if [ "$(rev_for "$1")" = "$2" ]; then echo "ok   $1 -> $2"; else echo "FAIL $1 -> $(rev_for "$1"), want $2"; fail=1; fi; }

printf '6.18.65=2\n6.18.6=7\n' > "$T/revision"
check 6.18.65 2
check 6.18.66 1
check 6.18.6 7
printf '6.18.65=2\n6.18.65=3\n' > "$T/revision"
check 6.18.65 3
rm -f "$T/revision"
check 6.18.65 1
rmdir "$T"
exit $fail
