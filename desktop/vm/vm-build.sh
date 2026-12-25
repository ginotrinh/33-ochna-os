#!/usr/bin/env bash
# OCHNA-A016: build one component in the VM and wait until it is done, in a single call.
#
# What: starts `cargo build --release --offline` for /scratch/comp/<component> in the VM in the background (so a dropped
#       ssh connection does not kill it), then polls every 20 s until cargo exits and prints the last log lines.
# Why: an agent that polls the build itself needs one tool call, and with dsh one sandbox approval, per poll; the
#      DeepSeek session of 2026-12-16 spent 19 of its 62 approvals on that.
# Result: exit 0 when the build finished and the binary is newer than the start, 1 when cargo failed or the binary did
#         not change, 2 on bad input or a timeout (default 45 min). The log stays at /scratch/comp/build-<component>.log.
# Usage: desktop/vm/vm-build.sh <component> [--no-lto]
#   --no-lto  quicker build for trying code; a package for the owner is built without it (release profile, fat LTO).
set -uo pipefail
VM="$(dirname "${BASH_SOURCE[0]}")/vm.sh"
C="${1:?usage: vm-build.sh <component> [--no-lto]}"
case "$C" in *[!a-z0-9-]*) echo "vm-build: bad component name $C" >&2; exit 2 ;; esac
LTO=""
[ "${2:-}" = "--no-lto" ] && LTO="CARGO_PROFILE_RELEASE_LTO=false"
LIMIT="${VM_BUILD_TIMEOUT:-2700}"

start="$(bash "$VM" ssh "test -d /scratch/comp/$C || { echo missing; exit 0; }
date +%s && systemd-run --quiet --collect --unit=vm-build-$C-\$(date +%s) --working-directory=/scratch/comp/$C \
  sh -c 'CARGO_HOME=/scratch/cargo $LTO cargo build --release --offline > /scratch/comp/build-$C.log 2>&1; \
  echo \"exit=\$?\" >> /scratch/comp/build-$C.log'")" ||
    { echo "vm-build: no VM (start it with desktop/vm/vm.sh start)" >&2; exit 2; }
[ "$start" = missing ] && { echo "vm-build: no /scratch/comp/$C in the VM (is /scratch mounted?)" >&2; exit 2; }
echo "vm-build: $C started${LTO:+ without LTO}"

waited=0
while :; do
    sleep 20
    waited=$((waited + 20))
    last="$(bash "$VM" ssh "tail -1 /scratch/comp/build-$C.log" 2>/dev/null)"
    case "$last" in exit=*) break ;; esac
    if [ "$waited" -ge "$LIMIT" ]; then
        echo "vm-build: still running after $LIMIT s; log /scratch/comp/build-$C.log" >&2
        exit 2
    fi
done

bash "$VM" ssh "grep -E '^(warning|error)' /scratch/comp/build-$C.log | sort | uniq -c | head -20; tail -4 /scratch/comp/build-$C.log"
code="${last#exit=}"
fresh="$(bash "$VM" ssh "f=/scratch/comp/$C/target/release/$C; [ -f \$f ] && [ \$(stat -c %Y \$f) -ge $start ] && echo yes")"
echo "vm-build: cargo exit $code after about $waited s, binary updated: ${fresh:-no}"
[ "$code" = 0 ] && [ "$fresh" = yes ] && exit 0
exit 1
