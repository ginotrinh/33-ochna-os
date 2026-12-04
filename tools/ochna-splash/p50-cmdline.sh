#!/usr/bin/env bash
# OCHNA-D6: put the splash kernel parameters on the OchnaOS disk of the P50 from Ubuntu, or take them off again.
# Usage (from Ubuntu on the P50): sudo tools/ochna-splash/p50-cmdline.sh install | remove
# install: mounts the OchnaOS root and ESP (same PARTUUIDs and checks as p50-install.sh), installs this repo's
# esp-sync (the one that reads /etc/kernel/cmdline.d) and kernel-cmdline.conf as /etc/kernel/cmdline.d/ochna-splash.conf,
# runs esp-sync inside a chroot, then fails unless every OchnaOS entry on the ESP has the parameters.
# remove: deletes the drop-in, runs esp-sync, fails unless no entry has them; the newer esp-sync stays (harmless).
# ponytail: until the ochna-boot package is rebuilt by CI with this esp-sync, `apt upgrade` of ochna-boot copies the
# old esp-sync back and the next kernel update writes entries without the parameters (fbdev back on, no harm);
# upgrade path: the ochna-splash package (PLAN phase 6 round 2 step 6) owns the drop-in, ochna-boot ships esp-sync.
set -euo pipefail
H=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$H/../.." && pwd)
# Same disk constants and mount checks as p50-install.sh (second copy; merge into a shared file at the third).
ROOT_PARTUUID=010f6b19-4387-4627-b4c6-e2ae25fd29dc
ESP_PARTUUID=bca0cfa9-2194-42b8-8edf-657a01fd3ae1
DEV=/dev/disk/by-partuuid/$ROOT_PARTUUID
ESP_DEV=/dev/disk/by-partuuid/$ESP_PARTUUID
MNT=/mnt/ochna
DROPIN=etc/kernel/cmdline.d/ochna-splash.conf
PROBE=drm_kms_helper.fbdev_emulation=0

[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
[ -e "$DEV" ] || { echo "OchnaOS root $DEV not found" >&2; exit 1; }
[ -e "$ESP_DEV" ] || { echo "OchnaOS ESP $ESP_DEV not found" >&2; exit 1; }
for d in "$DEV" "$ESP_DEV"; do
    findmnt -rn -S "$d" >/dev/null && { echo "$d is already mounted; unmount it first" >&2; exit 1; }
done
mkdir -p "$MNT"
mount "$DEV" "$MNT"
trap 'umount -R "$MNT"' EXIT
grep -q '^ID=' "$MNT/etc/os-release" || { echo "$MNT does not look like a root filesystem" >&2; exit 1; }
grep -Eq "^PARTUUID=$ESP_PARTUUID[[:space:]]+/boot/efi[[:space:]]" "$MNT/etc/fstab" \
    || { echo "OchnaOS fstab does not mount $ESP_PARTUUID on /boot/efi" >&2; exit 1; }
mount "$ESP_DEV" "$MNT/boot/efi"

# esp-sync checks `mountpoint -q /boot/efi`, which needs /proc inside the chroot; it silently skips otherwise,
# so the entries are checked below instead of trusting its exit code.
run_esp_sync() {
    mount -t proc proc "$MNT/proc"
    chroot "$MNT" /usr/lib/ochna/esp-sync
    umount "$MNT/proc"
}

# want=present: every ochna-*.conf entry has the probe parameter; want=absent: none has it.
check_entries() {
    local want=$1 e n=0
    for e in "$MNT"/boot/efi/loader/entries/ochna-*.conf; do
        [ -e "$e" ] || continue
        n=$((n + 1))
        echo "$(basename "$e"): $(grep '^options' "$e")"
        if [ "$want" = present ] && ! grep -q "^options .*$PROBE" "$e"; then echo "parameters missing in $e" >&2; exit 1; fi
        if [ "$want" = absent ] && grep -q "$PROBE" "$e"; then echo "parameters still in $e" >&2; exit 1; fi
    done
    [ "$n" -gt 0 ] || { echo "no OchnaOS entry on the ESP" >&2; exit 1; }
}

case "${1:-}" in
install)
    install -m 0755 "$REPO/base/rootfs/usr/lib/ochna/esp-sync" "$MNT/usr/lib/ochna/esp-sync"
    install -D -m 0644 "$H/kernel-cmdline.conf" "$MNT/$DROPIN"
    run_esp_sync
    check_entries present
    echo "installed; next OchnaOS boot uses: $(grep -v '^#' "$H/kernel-cmdline.conf" | tr '\n' ' ')" ;;
remove)
    rm -f -- "$MNT/$DROPIN"
    rmdir --ignore-fail-on-non-empty "$MNT/$(dirname "$DROPIN")" 2>/dev/null || true
    run_esp_sync
    check_entries absent
    echo "removed $DROPIN" ;;
*)
    echo "usage: sudo $0 install | remove" >&2; exit 2 ;;
esac
