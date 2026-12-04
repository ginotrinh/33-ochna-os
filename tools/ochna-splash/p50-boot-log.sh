#!/usr/bin/env bash
# OCHNA-D6: from Ubuntu on the P50, save the logs of the newest OchnaOS boot whose kernel command line
# has drm.debug (a test boot made with E at the menu), so a later normal boot cannot hide it (as -b 0 did in run 6).
# Usage: sudo tools/ochna-splash/p50-boot-log.sh [NAME]   (NAME defaults to "latest")
# Writes build/p50-NAME-boots.txt (all boots), build/p50-NAME-kernel.log (kernel log of that boot) and
# build/p50-NAME-journal.log (whole journal of that boot), and prints the boot id, its start time and a summary
# of the i915 lines that decide the panel flash. Mounts the OchnaOS root read-only; changes nothing on it.
set -euo pipefail
H=$(cd "$(dirname "$0")" && pwd)
BUILD=$(cd "$H/../.." && pwd)/build
NAME=${1:-latest}
ROOT_PARTUUID=010f6b19-4387-4627-b4c6-e2ae25fd29dc
DEV=/dev/disk/by-partuuid/$ROOT_PARTUUID
MNT=/mnt/ochna

[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
[ -e "$DEV" ] || { echo "OchnaOS root $DEV not found" >&2; exit 1; }
findmnt -rn -S "$DEV" >/dev/null && { echo "$DEV is already mounted; unmount it first" >&2; exit 1; }
mkdir -p "$MNT" "$BUILD"
mount -o ro "$DEV" "$MNT"
trap 'umount "$MNT"' EXIT
J="$MNT/var/log/journal"

journalctl -D "$J" --list-boots --no-pager > "$BUILD/p50-$NAME-boots.txt"
B=""
# Newest first: column 2 of --list-boots is the boot id.
for id in $(awk 'NR > 1 {print $2}' "$BUILD/p50-$NAME-boots.txt" | tac); do
    # grep -c with || true: grep -q under pipefail can kill journalctl with SIGPIPE and read as no match.
    n=$(journalctl -D "$J" -b "$id" -k --no-pager -g 'Command line:' 2>/dev/null | grep -c 'drm\.debug' || true)
    if [ "$n" -gt 0 ]; then
        B=$id; break
    fi
done
[ -n "$B" ] || { echo "no boot with drm.debug on its command line in $J" >&2; exit 1; }

journalctl -D "$J" -b "$B" -k -o short-monotonic --no-pager > "$BUILD/p50-$NAME-kernel.log"
journalctl -D "$J" -b "$B" -o short-monotonic --no-pager > "$BUILD/p50-$NAME-journal.log"
# Trace of the patched cosmic-comp (render/ochna.rs dlog), all boots since p50-login.sh install cleared it.
# Greeter compositor (home /var/lib/cosmic-greeter) and user sessions (/home/*), merged in uptime order.
cat "$MNT/var/lib/cosmic-greeter/ochna-comp.log" "$MNT"/home/*/ochna-comp.log 2>/dev/null | sort -n > "$BUILD/p50-$NAME-comp.log" || true
[ -s "$BUILD/p50-$NAME-comp.log" ] || rm -f "$BUILD/p50-$NAME-comp.log"
chown "${SUDO_UID:-0}:${SUDO_GID:-0}" "$BUILD"/p50-"$NAME"-*

echo "boot $B: $(grep -F "$B" "$BUILD/p50-$NAME-boots.txt" | awk '{print $3, $4, $5}')"
echo "kept firmware eDP link:  $(grep -c 'kept firmware eDP link' "$BUILD/p50-$NAME-kernel.log" || true)"
echo "forcing full modeset:    $(grep -c 'forcing full modeset' "$BUILD/p50-$NAME-kernel.log" || true)"
echo "turn panel power off:    $(grep -c 'turn panel power off' "$BUILD/p50-$NAME-kernel.log" || true)"
echo "pipe state mismatch:     $(grep -c -E "pipe state doesn't match|mismatch in" "$BUILD/p50-$NAME-kernel.log" || true)"
echo "WARNING lines:           $(grep -c 'WARNING:' "$BUILD/p50-$NAME-kernel.log" || true)"
# kernel/patches/0002: the firmware FB must be kept and the primary plane left on at i915 probe.
echo "initial FB discarded:    $(grep -c 'exceeds half of stolen, discarding' "$BUILD/p50-$NAME-kernel.log" || true)"
echo "initial FB not prealloc: $(grep -c 'Failed to preallocate initial FB' "$BUILD/p50-$NAME-kernel.log" || true)"
echo "plane 1A disabled:       $(grep -c 'Disabling \[PLANE:33' "$BUILD/p50-$NAME-kernel.log" || true)"
echo "logs: $BUILD/p50-$NAME-kernel.log, $BUILD/p50-$NAME-journal.log"
if [ -f "$BUILD/p50-$NAME-comp.log" ]; then echo "cosmic-comp trace:"; cat "$BUILD/p50-$NAME-comp.log"; fi
