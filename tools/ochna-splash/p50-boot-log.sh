#!/usr/bin/env bash
# OCHNA-D6: from Ubuntu on the P50, save the logs of one OchnaOS boot: the newest one by default, with or without
# drm.debug. A run with several boots names the one under test with BOOT, or collects right after it.
# Usage: sudo tools/ochna-splash/p50-boot-log.sh [NAME] [BOOT]   (NAME defaults to "latest"; BOOT is a journalctl
# offset such as -1, default 0 = the newest boot)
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
# OCHNA-D6: the newest boot, with or without drm.debug.
# BUG: this picked the newest boot that had drm.debug on its command line, so a run booted without it (no E at
# the menu) got the kernel log and journal of an older run: runs 26, 27 and 28 had byte-identical kernel logs.
# FIX: take the last boot of --list-boots and only report whether it had drm.debug.
# WHY not keep the drm.debug search: the boot to read is the one just tested; drm.debug is optional (SPEC phase
# 6 round 3 criterion 3 is timed without it).
# OCHNA-K2: an optional second argument picks another boot (an offset such as -1, as in journalctl -b).
# BUG: run 35 booted the new kernel and then the old one, and the collector could only read the newest, so the log of
# the boot under test (the new kernel) was left on the disk.
# FIX: $2 selects the line of --list-boots whose offset matches; without it the newest boot is read as before.
# WHY not collect every boot: one test boot is what gets read, and the journals are large.
B=$(awk -v want="${2:-0}" 'NR > 1 && $1 == want {id = $2} END {print id}' "$BUILD/p50-$NAME-boots.txt")
[ -n "$B" ] || { echo "no boot in $J" >&2; exit 1; }
# grep -c with || true: grep -q under pipefail can kill journalctl with SIGPIPE and read as no match.
n=$(journalctl -D "$J" -b "$B" -k --no-pager -g 'Command line:' 2>/dev/null | grep -c 'drm\.debug' || true)
echo "boot $B: $([ "$n" -gt 0 ] && echo "drm.debug on" || echo "no drm.debug (no modeset trace in the kernel log)")"

journalctl -D "$J" -b "$B" -k -o short-monotonic --no-pager > "$BUILD/p50-$NAME-kernel.log"
journalctl -D "$J" -b "$B" -o short-monotonic --no-pager > "$BUILD/p50-$NAME-journal.log"
# OCHNA-D6: what the user's commands wrote in OchnaOS (`ochna-update.log`, `ochna-run*.txt` in the home directory),
# and the raw trace files, kept whole next to the newest-boot cut below so a wrong cut costs nothing.
for f in "$MNT"/var/lib/ochna-splash-test/report.txt "$MNT"/home/*/ochna-update.log "$MNT"/home/*/ochna-run*.txt "$MNT/var/lib/cosmic-greeter/ochna-comp.log" "$MNT"/home/*/ochna-comp.log; do
    [ -f "$f" ] || continue
    case "$f" in
        */ochna-splash-test/report.txt) cp "$f" "$BUILD/p50-$NAME-splash-test-report.txt" || true ;;
        */ochna-comp.log) cp "$f" "$BUILD/p50-$NAME-raw-$(basename "$(dirname "$f")")-comp.log" || true ;;
        *) cp "$f" "$BUILD/p50-$NAME-$(basename "$f")" || true ;;
    esac
done
echo "kernel: $(grep -m1 'Linux version' "$BUILD/p50-$NAME-kernel.log" | cut -c1-170)"
# Trace of the patched cosmic-comp (render/ochna.rs dlog), all boots since p50-login.sh install cleared it.
# Greeter compositor (home /var/lib/cosmic-greeter) and user sessions (/home/*), merged in uptime order.
# OCHNA-D6: only the newest boot of each file: lines are appended in time order, so a boot starts where the
# uptime drops by more than 1 s (two threads writing within 10 ms can land out of order). BUG: P50 run 27 merged two OchnaOS boots by uptime (the files are only cleared by
# p50-login.sh install, and after p50-login.sh remove nothing clears them). WHY not clear the files at remove:
# the trace of the last run would be lost if the log command had not been run first.
for f in "$MNT/var/lib/cosmic-greeter/ochna-comp.log" "$MNT"/home/*/ochna-comp.log; do
    [ -f "$f" ] || continue
    awk '$1 ~ /^[0-9.]+$/ { if ($1 + 0 < last - 1.0) { n = 0 } last = $1 + 0 } { line[++n] = $0 } END { for (i = 1; i <= n; i++) print line[i] }' "$f"
done | sort -n > "$BUILD/p50-$NAME-comp.log" || true
[ -s "$BUILD/p50-$NAME-comp.log" ] || rm -f "$BUILD/p50-$NAME-comp.log"
# OCHNA-D6: evidence for SPEC phase 6 round 3 criterion 5 (the P50 got kernel, cosmic-comp and cosmic-greeter by
# apt): the installed versions, the last three apt transactions, the DKMS and kernel lines of dpkg, and the tail of
# term.log. WHY here: the update runs in an OchnaOS boot this script does not read, and its terminal text on a
# phone clip is not reliable.
APT="$BUILD/p50-$NAME-apt.txt"
# A function called with `|| true`: set -e is off inside it, so a missing package, log file or match in one of the
# commands cannot abort the script before it prints the summary below (this script runs with set -euo pipefail).
apt_evidence() {
    echo "== installed versions (dpkg database on the OchnaOS root)"
    dpkg-query --admindir="$MNT/var/lib/dpkg" -W -f '${Package} ${Version} ${Status}\n' \
        linux-image-6.18.65-ochna linux-headers-6.18.65-ochna linux-ochna cosmic-comp cosmic-greeter cosmic-session ochna-boot ochna-splash ochna-update 2>&1
    echo; echo "== apt history, last 3 transactions"
    awk 'BEGIN { RS = ""; ORS = "\n\n" } { b[NR] = $0 } END { for (i = NR - 2; i <= NR; i++) if (i > 0) print b[i] }' "$MNT/var/log/apt/history.log" 2>&1
    echo "== dpkg.log lines about the kernel, dkms, nvidia, cosmic and ochna (last 60)"
    grep -E "linux-image|linux-headers|dkms|nvidia|cosmic-|ochna" "$MNT/var/log/dpkg.log" 2>&1 | tail -60
    echo; echo "== apt term.log, last 150 lines"
    tail -150 "$MNT/var/log/apt/term.log" 2>&1
}
apt_evidence > "$APT" || true
sed -n '/== installed versions/,/^$/p' "$APT" | sed '$d' || true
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
