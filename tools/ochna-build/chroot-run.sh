#!/bin/sh
# OCHNA-G7: run a command inside a throwaway Ubuntu 26.04 root filesystem without sudo (user namespace).
# Usage: sh tools/ochna-build/chroot-run.sh <rootfs> <command...>    the repo is mounted at /w inside.
set -eu
ROOT=$1
shift
REPO=$(cd "$(dirname "$0")/../.." && pwd)
mkdir -p "$ROOT/w"
cp --remove-destination /etc/resolv.conf "$ROOT/etc/resolv.conf"
exec unshare --user --map-root-user --mount --pid --fork --kill-child sh -c '
    set -e
    ROOT=$1 REPO=$2
    shift 2
    mount --rbind /dev "$ROOT/dev"
    mount --rbind /sys "$ROOT/sys"
    mount -t proc proc "$ROOT/proc"
    mount --bind "$REPO" "$ROOT/w"
    exec chroot "$ROOT" /usr/bin/env -i HOME=/root PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C.UTF-8 \
        DEBIAN_FRONTEND=noninteractive "$@"
' sh "$ROOT" "$REPO" "$@"
