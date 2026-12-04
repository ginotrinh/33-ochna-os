#!/usr/bin/env bash
# OCHNA-D6: try the patched i915 module (kernel/patches/0001-*) on the OchnaOS disk of the P50 from Ubuntu,
# without a full kernel build and without apt; or put the original module back.
# Usage (from Ubuntu on the P50): sudo kernel/p50-i915.sh install | remove
# install: takes build/linux-<ver>/drivers/gpu/drm/i915/i915.ko (built with
#   make M=drivers/gpu/drm/i915 modules after applying the patch), checks its vermagic against the OchnaOS kernel,
#   strips debug info and the .BTF section (the running kernel was built on CI, so module BTF would not match its
#   vmlinux BTF and CONFIG_MODULE_ALLOW_BTF_MISMATCH is off), compresses it like the installed one, keeps the
#   original once in build/, and replaces the installed module.
# remove: puts the kept original back byte for byte.
# Stops if the initrd holds i915 (then the initrd would need a rebuild too; not handled here).
# The module is unsigned: fine while Secure Boot is off on the P50 (kernel log: "Secure boot disabled").
# ponytail: a hand-placed module, overwritten by the next linux-image package; upgrade path: the patched kernel
# built by kernel/build.sh on CI with a new package revision.
set -euo pipefail
H=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$H/.." && pwd)
BUILD="$REPO/build"
ROOT_PARTUUID=010f6b19-4387-4627-b4c6-e2ae25fd29dc
DEV=/dev/disk/by-partuuid/$ROOT_PARTUUID
MNT=/mnt/ochna
KREL=6.18.65-ochna
TREE="$BUILD/linux-${KREL%-ochna}"
SRC="$TREE/drivers/gpu/drm/i915/i915.ko"
PROBE="kept firmware eDP link"

[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
[ -e "$DEV" ] || { echo "OchnaOS root $DEV not found" >&2; exit 1; }
findmnt -rn -S "$DEV" >/dev/null && { echo "$DEV is already mounted; unmount it first" >&2; exit 1; }
mkdir -p "$MNT"
mount "$DEV" "$MNT"
trap 'umount "$MNT"' EXIT
grep -q '^ID=' "$MNT/etc/os-release" || { echo "$MNT does not look like a root filesystem" >&2; exit 1; }

DIR="$MNT/lib/modules/$KREL/kernel/drivers/gpu/drm/i915"
if [ -f "$DIR/i915.ko.zst" ]; then DST="$DIR/i915.ko.zst"; elif [ -f "$DIR/i915.ko" ]; then DST="$DIR/i915.ko"
else echo "no i915 module under $DIR" >&2; exit 1; fi
EXT="${DST##*/i915.ko}"
ORIG="$BUILD/i915-$KREL.orig.ko$EXT"

case "${1:-}" in
install)
    [ -f "$SRC" ] || { echo "$SRC not built" >&2; exit 1; }
    # OCHNA-D6: grep -c with || true, not grep -q: under pipefail, grep -q stops at the first match, strings
    # dies of SIGPIPE (exit 141) and the pipeline reads as "not found" on the very module that has the patch.
    n=$(strings "$SRC" | grep -c "$PROBE" || true)
    [ "$n" -gt 0 ] || { echo "$SRC does not carry the patch" >&2; exit 1; }
    want=$(modinfo -F vermagic "$SRC")
    have=$(modinfo -F vermagic "$DST")
    [ "$want" = "$have" ] || { echo "vermagic differs: built '$want', installed '$have'" >&2; exit 1; }
    # vermagic does not prove the same struct layouts (no MODVERSIONS, BTF stripped): require the same .config.
    cmp "$TREE/.config" "$MNT/boot/config-$KREL" \
        || { echo ".config of the build tree differs from $MNT/boot/config-$KREL" >&2; exit 1; }
    for i in "$MNT"/boot/initrd.img-"$KREL"; do
        [ -f "$i" ] || continue
        # grep -c with || true: grep -q under pipefail can end lsinitramfs with SIGPIPE and fail the test on a match.
        n=$(lsinitramfs "$i" | grep -c '/i915\.ko' || true)
        if [ "$n" -gt 0 ]; then echo "$i holds i915; rebuild of the initrd not handled" >&2; exit 1; fi
    done
    [ -e "$ORIG" ] || { cp "$DST" "$ORIG"; chown "${SUDO_UID:-0}:${SUDO_GID:-0}" "$ORIG"; echo "original kept: $ORIG"; }
    tmp=$(mktemp -d)
    cp "$SRC" "$tmp/i915.ko"
    strip --strip-debug "$tmp/i915.ko"
    # .BTF.base is the distilled base BTF that only .BTF uses; drop both.
    objcopy --remove-section=.BTF --remove-section=.BTF.base "$tmp/i915.ko"
    if [ "$EXT" = .zst ]; then zstd -q -19 --rm "$tmp/i915.ko" -o "$tmp/i915.ko.zst"; fi
    install -m 0644 "$tmp/i915.ko$EXT" "$DST"
    rm -f "$tmp/i915.ko$EXT"; rmdir "$tmp"
    ls -l "$DST"
    echo "installed; boot OchnaOS with drm.debug=0x04 added by E at the menu; the kernel log should then have: $PROBE" ;;
remove)
    [ -f "$ORIG" ] || { echo "no kept original at $ORIG" >&2; exit 1; }
    install -m 0644 "$ORIG" "$DST"
    cmp "$ORIG" "$DST"
    echo "original i915 back: $DST" ;;
*)
    echo "usage: sudo $0 install | remove" >&2; exit 2 ;;
esac
