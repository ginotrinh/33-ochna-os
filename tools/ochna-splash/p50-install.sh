#!/usr/bin/env bash
# OCHNA-D6: put the slice-1 splash test on the OchnaOS disk of the P50 from Ubuntu, or take it off again.
# Usage (from Ubuntu on the P50): sudo tools/ochna-splash/p50-install.sh install | remove
# Mounts the OchnaOS root (PARTUUID below, read-write) on /mnt/ochna, copies the binary and the test unit, enables it
# for sysinit.target, unmounts. `remove` deletes exactly those three paths. Nothing else on the disk changes.
set -euo pipefail
H=$(cd "$(dirname "$0")" && pwd)
ROOT_PARTUUID=010f6b19-4387-4627-b4c6-e2ae25fd29dc
DEV=/dev/disk/by-partuuid/$ROOT_PARTUUID
MNT=/mnt/ochna
BIN=usr/local/bin/ochna-splash
UNIT=etc/systemd/system/ochna-splash-test.service
WANTS=etc/systemd/system/sysinit.target.wants/ochna-splash-test.service

[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
[ -e "$DEV" ] || { echo "OchnaOS root $DEV not found" >&2; exit 1; }
findmnt -rn -S "$DEV" >/dev/null && { echo "$DEV is already mounted; unmount it first" >&2; exit 1; }
mkdir -p "$MNT"
mount "$DEV" "$MNT"
trap 'umount "$MNT"' EXIT
grep -q '^ID=' "$MNT/etc/os-release" || { echo "$MNT does not look like a root filesystem" >&2; exit 1; }

case "${1:-}" in
install)
    install -m 0755 "$H/target/release/ochna-splash" "$MNT/$BIN"
    install -m 0644 "$H/ochna-splash-test.service" "$MNT/$UNIT"
    mkdir -p "$MNT/$(dirname "$WANTS")"
    ln -sfn "/$UNIT" "$MNT/$WANTS"
    ls -l "$MNT/$BIN" "$MNT/$UNIT" "$MNT/$WANTS"
    echo "installed; boot OchnaOS to test, then: sudo $0 remove" ;;
remove)
    # The splash log of every boot on that disk, read before the test files go away.
    out="$H/../../build/splash-p50-journal.log"
    journalctl -D "$MNT/var/log/journal" -o short-monotonic -u ochna-splash-test.service --no-pager > "$out" || true
    journalctl -D "$MNT/var/log/journal" -b 0 -k -o short-monotonic --no-pager | grep -E "simpledrm|i915|nvidia-drm|Console: switching|fbcon" >> "$out" || true
    journalctl -D "$MNT/var/log/journal" -b 0 -o short-monotonic --no-pager | grep -E "greetd|cosmic-greeter|cosmic-comp" >> "$out" || true
    # Whole kernel log of that boot (with drm.debug on the command line it shows why i915 changes the mode).
    kout="$H/../../build/splash-p50-kernel.log"
    journalctl -D "$MNT/var/log/journal" -b 0 -k -o short-monotonic --no-pager > "$kout" || true
    chown "${SUDO_UID:-0}:${SUDO_GID:-0}" "$out" "$kout"
    echo "splash journal saved to $out ($(wc -l < "$out") lines), kernel log to $kout ($(wc -l < "$kout") lines)"
    rm -f -- "$MNT/$WANTS" "$MNT/$UNIT" "$MNT/$BIN"
    echo "removed $BIN, $UNIT, $WANTS" ;;
*)
    echo "usage: sudo $0 install | remove" >&2; exit 2 ;;
esac
