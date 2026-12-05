#!/usr/bin/env bash
# OCHNA-D6: try the boot-to-login pieces of SPEC phase 6 round 3 on the OchnaOS disk of the P50 from Ubuntu,
# without packages; or put the originals back.
# Usage (from Ubuntu on the P50): sudo tools/ochna-splash/p50-login.sh install | remove
#   sudo OCHNA_TARGET=target-quick tools/ochna-splash/p50-login.sh install   installs the quick builds (no LTO)
# install: cosmic-comp and cosmic-greeter built from build/src/<name> (patched trees, cargo build --release)
#   replace /usr/bin/<name>; ochna-splash (for --dump) and ochna-backdrop go to /usr/local/bin; the drop-in
#   ochna-backdrop.conf makes cosmic-greeter.service write /run/ochna/backdrop-WxH.ppm before greetd starts.
#   Originals are kept once in build/p50-orig/. Stops if a binary misses a shared library on the OchnaOS root.
# remove: originals back byte for byte, the added files deleted.
# ponytail: hand-placed binaries, overwritten by the next apt upgrade of cosmic-comp or cosmic-greeter;
# upgrade path: desktop/patches/cosmic-comp, desktop/patches/cosmic-greeter and the files in the packages.
set -euo pipefail
H=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$H/../.." && pwd)
BUILD="$REPO/build"
ORIG="$BUILD/p50-orig"
# Same disk constant as p50-install.sh (several copies; shared file is HANDOFF follow-up).
ROOT_PARTUUID=010f6b19-4387-4627-b4c6-e2ae25fd29dc
DEV=/dev/disk/by-partuuid/$ROOT_PARTUUID
MNT=/mnt/ochna
BINS=(cosmic-comp cosmic-greeter cosmic-session)
DROPIN=etc/systemd/system/cosmic-greeter.service.d/ochna-backdrop.conf
# OCHNA_TARGET=target-quick installs the quick builds (desktop/quick-build.sh) where they exist.
bin() { local f="$BUILD/src/$1/${OCHNA_TARGET:-target}/release/$1"; [ -x "$f" ] || f="$BUILD/src/$1/target/release/$1"; echo "$f"; }
ADDED=(usr/local/bin/ochna-splash usr/local/bin/ochna-backdrop "$DROPIN" usr/local/bin/ochna-replay usr/local/bin/ochna-anim-summary)

[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
[ -e "$DEV" ] || { echo "OchnaOS root $DEV not found" >&2; exit 1; }
findmnt -rn -S "$DEV" >/dev/null && { echo "$DEV is already mounted; unmount it first" >&2; exit 1; }
mkdir -p "$MNT"
mount "$DEV" "$MNT"
trap 'umount -R "$MNT"' EXIT
grep -q '^ID=' "$MNT/etc/os-release" || { echo "$MNT does not look like a root filesystem" >&2; exit 1; }

case "${1:-}" in
install)
    for b in "${BINS[@]}"; do
        [ -x "$(bin "$b")" ] || { echo "$b not built in build/src/$b" >&2; exit 1; }
        [ -f "$MNT/usr/bin/$b" ] || { echo "no /usr/bin/$b on OchnaOS" >&2; exit 1; }
    done
    [ -x "$H/target/release/ochna-splash" ] || { echo "ochna-splash not built" >&2; exit 1; }
    mkdir -p "$ORIG"
    for b in "${BINS[@]}"; do
        [ -e "$ORIG/$b" ] || { cp "$MNT/usr/bin/$b" "$ORIG/$b"; echo "original kept: $ORIG/$b"; }
    done
    chown -R "${SUDO_UID:-0}:${SUDO_GID:-0}" "$ORIG"
    # Shared libraries resolved against the OchnaOS root (not Ubuntu's) before anything is replaced.
    stage="$MNT/tmp/ochna-login-check"
    mkdir -p "$stage"
    for b in "${BINS[@]}"; do install -m 0755 "$(bin "$b")" "$stage/$b"; echo "using $(bin "$b")"; done
    install -m 0755 "$H/target/release/ochna-splash" "$stage/ochna-splash"
    mount --bind /dev "$MNT/dev"; mount -t proc proc "$MNT/proc"; mount -t sysfs sysfs "$MNT/sys"
    for b in "${BINS[@]}" ochna-splash; do
        missing=$(chroot "$MNT" ldd "/tmp/ochna-login-check/$b" | grep -c 'not found' || true)
        if [ "$missing" -gt 0 ]; then
            chroot "$MNT" ldd "/tmp/ochna-login-check/$b" | grep 'not found' >&2
            echo "$b misses libraries on OchnaOS; nothing replaced" >&2; exit 1
        fi
    done
    for b in "${BINS[@]}"; do install -m 0755 "$stage/$b" "$MNT/usr/bin/$b"; done
    install -m 0755 "$stage/ochna-splash" "$MNT/usr/local/bin/ochna-splash"
    # Every binary of BINS, not a fixed list: a third entry (cosmic-session) left the directory non-empty.
    for b in "${BINS[@]}" ochna-splash; do rm -f -- "${stage:?}/$b"; done; rmdir "$stage"
    # Start the cosmic-comp trace (render/ochna.rs dlog) fresh for this test.
    rm -f -- "$MNT/var/lib/cosmic-greeter/ochna-comp.log" "$MNT"/home/*/ochna-comp.log
    install -m 0755 "$H/ochna-backdrop" "$MNT/usr/local/bin/ochna-backdrop"
    install -D -m 0644 "$H/ochna-backdrop.conf" "$MNT/$DROPIN"
    # OCHNA-D6: replay without a reboot (ochna-replay) and the settings file; an edited settings file is kept.
    install -m 0755 "$H/ochna-replay" "$MNT/usr/local/bin/ochna-replay"
    install -m 0755 "$REPO/desktop/anim-log-summary.py" "$MNT/usr/local/bin/ochna-anim-summary"
    [ -f "$MNT/etc/ochna/transitions.conf" ] || install -D -m 0644 "$H/transitions.conf" "$MNT/etc/ochna/transitions.conf"
    # OCHNA-D6: the compositor writes ochna-comp.log only with `trace = on` (render/ochna.rs tracing()); the P50
    # test runs need it, a packaged install does not get it.
    grep -q '^[[:space:]]*trace[[:space:]]*=' "$MNT/etc/ochna/transitions.conf" || echo 'trace = on' >> "$MNT/etc/ochna/transitions.conf"
    ls -l "$MNT/usr/bin/cosmic-comp" "$MNT/usr/bin/cosmic-greeter" "$MNT/usr/local/bin/ochna-backdrop" "$MNT/$DROPIN"
    echo "installed; boot OchnaOS (E: add drm.debug=0x04), film from Enter to the desktop, then: sudo $0 remove" ;;
remove)
    for b in "${BINS[@]}"; do
        [ -f "$ORIG/$b" ] || { echo "no kept original $ORIG/$b" >&2; exit 1; }
        install -m 0755 "$ORIG/$b" "$MNT/usr/bin/$b"
        cmp "$ORIG/$b" "$MNT/usr/bin/$b"
    done
    for f in "${ADDED[@]}"; do rm -f -- "$MNT/$f"; done
    rmdir --ignore-fail-on-non-empty "$MNT/$(dirname "$DROPIN")" 2>/dev/null || true
    echo "originals back; removed ${ADDED[*]}" ;;
*)
    echo "usage: sudo $0 install | remove" >&2; exit 2 ;;
esac
