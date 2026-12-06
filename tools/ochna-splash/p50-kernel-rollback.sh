#!/usr/bin/env bash
# OCHNA-D6: put the OchnaOS kernel 6.18.65-1ochna (without the i915 patches) back on the P50 from Ubuntu, for the
# case that the kernel 6.18.65-2ochna from the apt repository does not boot. The two kernels carry the same
# release name (6.18.65-ochna), so the boot menu has no second entry to fall back to.
# Usage (from Ubuntu on the P50): sudo tools/ochna-splash/p50-kernel-rollback.sh
# What it does: mounts the OchnaOS root and ESP like p50-cmdline.sh, copies build/kernel-6.18.65-1ochna/*.deb (the
# files of the 6.18.65-1ochna Release, checksums verified when they were saved) into the root, runs dpkg -i inside a
# chroot (it downgrades; the kernel postinst rebuilds the initrd with the splash hooks and runs esp-sync), then
# fails unless every OchnaOS entry on the ESP still has the splash parameters.
# NOT RUN YET (written 2026-12-06 before the first apt upgrade of this kernel; only `bash -n` checked): if it
# stops half way, the OchnaOS root is left as dpkg left it; read the output and ask before running it twice.
# ponytail: the kept debs are the only copy of 6.18.65-1ochna (the Release was replaced); upgrade path: keep the
# previous kernel Release instead of deleting it in kernel.yml.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/../.." && pwd)
DEBS="$REPO/build/kernel-6.18.65-1ochna"
ROOT_PARTUUID=010f6b19-4387-4627-b4c6-e2ae25fd29dc
ESP_PARTUUID=bca0cfa9-2194-42b8-8edf-657a01fd3ae1
DEV=/dev/disk/by-partuuid/$ROOT_PARTUUID
ESP_DEV=/dev/disk/by-partuuid/$ESP_PARTUUID
MNT=/mnt/ochna
PROBE=drm_kms_helper.fbdev_emulation=0

[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
(cd "$DEBS" && sha256sum -c SHA256SUMS) || { echo "the saved debs do not match their checksums" >&2; exit 1; }
for d in "$DEV" "$ESP_DEV"; do
    [ -e "$d" ] || { echo "$d not found" >&2; exit 1; }
    findmnt -rn -S "$d" >/dev/null && { echo "$d is already mounted; unmount it first" >&2; exit 1; }
done
mkdir -p "$MNT"
mount "$DEV" "$MNT"
trap 'umount -R "$MNT"' EXIT
grep -q '^ID=' "$MNT/etc/os-release" || { echo "$MNT does not look like a root filesystem" >&2; exit 1; }
mount "$ESP_DEV" "$MNT/boot/efi"
# --make-rslave: without it the unmounts of `umount -R` in the trap can propagate back to the running Ubuntu's own
# /dev, /sys, /proc and /run (shared mounts), which would break the session this script runs in.
for p in dev sys proc run; do
    mount --rbind "/$p" "$MNT/$p"
    mount --make-rslave "$MNT/$p"
done
mkdir -p "$MNT/tmp/kernel-1ochna"
cp "$DEBS"/linux-*.deb "$MNT/tmp/kernel-1ochna/"
chroot "$MNT" sh -c 'dpkg -i /tmp/kernel-1ochna/linux-*.deb'
rm -rf "$MNT/tmp/kernel-1ochna"
n=0
for e in "$MNT"/boot/efi/loader/entries/ochna-*.conf; do
    [ -e "$e" ] || continue
    n=$((n + 1))
    echo "$(basename "$e"): $(grep '^options' "$e")"
    grep -q "^options .*$PROBE" "$e" || { echo "splash parameters missing in $e" >&2; exit 1; }
done
[ "$n" -gt 0 ] || { echo "no OchnaOS entry on the ESP" >&2; exit 1; }
chroot "$MNT" dpkg-query -W -f '${Package} ${Version}\n' linux-image-6.18.65-ochna
echo "kernel 6.18.65-1ochna back; reboot into OchnaOS"
