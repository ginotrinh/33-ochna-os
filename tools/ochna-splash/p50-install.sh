#!/usr/bin/env bash
# OCHNA-D6: put the splash test on the OchnaOS disk of the P50 from Ubuntu, or take it off again.
# Usage (from Ubuntu on the P50): sudo tools/ochna-splash/p50-install.sh install | remove
# install: mounts the OchnaOS root (PARTUUID below, read-write) on /mnt/ochna and its ESP on /mnt/ochna/boot/efi,
# copies the binary, the root test unit (enabled for sysinit.target), the cosmic-greeter drop-in and the initramfs
# hook and scripts, then rebuilds the initrd of every OchnaOS kernel inside a chroot; OchnaOS's own esp-sync hook
# copies it to the ESP. INITRAMFS=0 skips the initramfs files and the rebuild (the step 2 test from the root only).
# remove: saves the splash and kernel log of the last boot, deletes exactly the installed paths, rebuilds the initrd.
set -euo pipefail
H=$(cd "$(dirname "$0")" && pwd)
ROOT_PARTUUID=010f6b19-4387-4627-b4c6-e2ae25fd29dc
ESP_PARTUUID=bca0cfa9-2194-42b8-8edf-657a01fd3ae1
DEV=/dev/disk/by-partuuid/$ROOT_PARTUUID
ESP_DEV=/dev/disk/by-partuuid/$ESP_PARTUUID
MNT=/mnt/ochna
BUILD=$(cd "$H/../.." && pwd)/build
INITRAMFS=${INITRAMFS:-1}
BIN=usr/local/bin/ochna-splash
UNIT=etc/systemd/system/ochna-splash-test.service
WANTS=etc/systemd/system/sysinit.target.wants/ochna-splash-test.service
DROPIN=etc/systemd/system/cosmic-greeter.service.d/ochna-splash.conf
# Same three files and places as `INITRAMFS=1 vm-test.sh`, the configuration that passed in QEMU (step 3).
IR_FILES=(hooks/ochna-splash scripts/init-top/ochna-splash scripts/init-bottom/ochna-splash)

[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
[ -e "$DEV" ] || { echo "OchnaOS root $DEV not found" >&2; exit 1; }
[ -e "$ESP_DEV" ] || { echo "OchnaOS ESP $ESP_DEV not found" >&2; exit 1; }
for d in "$DEV" "$ESP_DEV"; do
    findmnt -rn -S "$d" >/dev/null && { echo "$d is already mounted; unmount it first" >&2; exit 1; }
done
mkdir -p "$MNT"
mount "$DEV" "$MNT"
# umount -R also takes down the ESP and the /dev, /proc, /sys mounts of the chroot, on success and on failure.
trap 'umount -R "$MNT"' EXIT
grep -q '^ID=' "$MNT/etc/os-release" || { echo "$MNT does not look like a root filesystem" >&2; exit 1; }
# esp-sync writes the entries systemd-boot reads only when /boot/efi is this ESP; check OchnaOS mounts it there.
grep -Eq "^PARTUUID=$ESP_PARTUUID[[:space:]]+/boot/efi[[:space:]]" "$MNT/etc/fstab" \
    || { echo "OchnaOS fstab does not mount $ESP_PARTUUID on /boot/efi" >&2; exit 1; }
mount "$ESP_DEV" "$MNT/boot/efi"

# OchnaOS kernels, same glob as esp-sync. uname -r cannot be used: under the chroot it names the Ubuntu kernel.
KERNELS=()
for v in "$MNT"/boot/vmlinuz-*-ochna; do
    [ -e "$v" ] && KERNELS+=("${v##*/vmlinuz-}")
done
[ "${#KERNELS[@]}" -gt 0 ] || { echo "no OchnaOS kernel in $MNT/boot" >&2; exit 1; }

# Rebuild the initrd of every OchnaOS kernel with OchnaOS's own initramfs-tools, modules and hooks (not Ubuntu's),
# then fail unless each initrd holds the splash (want=present: at least the 3 files) or not (want=absent: none), and
# the ESP copy esp-sync made is byte-identical. Every silent skip on the way exits 0 (the hook when the binary is
# missing, esp-sync when the ESP is not mounted), so the result is checked here instead of trusted.
rebuild_initrd() {
    local want=$1 k n
    # MODULES=dep picks drivers from the running kernel, which is Ubuntu's here: the initrd could lose the P50's.
    if grep -hqs '^MODULES=dep' "$MNT/etc/initramfs-tools/initramfs.conf" "$MNT"/etc/initramfs-tools/conf.d/*; then
        echo "OchnaOS initramfs-tools uses MODULES=dep; a rebuild from Ubuntu is unsafe, stopped" >&2; exit 1
    fi
    mount --bind /dev "$MNT/dev"
    mount -t proc proc "$MNT/proc"
    mount -t sysfs sysfs "$MNT/sys"
    for k in "${KERNELS[@]}"; do
        chroot "$MNT" update-initramfs -u -k "$k"
        n=$(chroot "$MNT" lsinitramfs "/boot/initrd.img-$k" | grep -c ochna-splash || true)
        echo "initrd.img-$k: $n ochna-splash entries"
        if [ "$want" = present ] && [ "$n" -lt 3 ]; then echo "splash missing from initrd.img-$k" >&2; exit 1; fi
        if [ "$want" = absent ] && [ "$n" -ne 0 ]; then echo "splash still in initrd.img-$k" >&2; exit 1; fi
        # esp-sync keeps only the newest kernels on the ESP; a kernel without an entry is not booted, nothing to check.
        [ -f "$MNT/boot/efi/loader/entries/ochna-$k.conf" ] || continue
        cmp "$MNT/boot/initrd.img-$k" "$MNT/boot/efi/ochna/$k/initrd.img" \
            || { echo "ESP initrd of $k differs from /boot; esp-sync did not run" >&2; exit 1; }
        echo "ESP entry ochna-$k: $(grep '^options' "$MNT/boot/efi/loader/entries/ochna-$k.conf")"
    done
}

case "${1:-}" in
install)
    install -m 0755 "$H/target/release/ochna-splash" "$MNT/$BIN"
    install -m 0644 "$H/ochna-splash-test.service" "$MNT/$UNIT"
    mkdir -p "$MNT/$(dirname "$WANTS")"
    ln -sfn "/$UNIT" "$MNT/$WANTS"
    mkdir -p "$MNT/$(dirname "$DROPIN")"
    install -m 0644 "$H/cosmic-greeter-splash.conf" "$MNT/$DROPIN"
    ls -l "$MNT/$BIN" "$MNT/$UNIT" "$MNT/$WANTS" "$MNT/$DROPIN"
    if [ "$INITRAMFS" = 1 ]; then
        for f in "${IR_FILES[@]}"; do
            install -D -m 0755 "$H/initramfs/$f" "$MNT/etc/initramfs-tools/$f"
        done
        # The ESP initrd as it was before the first splash install, kept once, never overwritten: a byte-identical way
        # back by hand if OchnaOS does not boot and `remove` cannot run for some reason.
        mkdir -p "$BUILD"
        for k in "${KERNELS[@]}"; do
            b="$BUILD/initrd.img-$k.pre-splash"
            if [ ! -e "$b" ] && [ -f "$MNT/boot/efi/ochna/$k/initrd.img" ]; then
                cp "$MNT/boot/efi/ochna/$k/initrd.img" "$b"
                chown "${SUDO_UID:-0}:${SUDO_GID:-0}" "$b"
                echo "backup of the ESP initrd: $b"
            fi
        done
        rebuild_initrd present
    fi
    echo "installed; boot OchnaOS to test, then: sudo $0 remove" ;;
remove)
    # The splash log of every boot on that disk, read before the test files go away.
    out="$BUILD/splash-p50-journal.log"
    journalctl -D "$MNT/var/log/journal" -o short-monotonic -u ochna-splash-test.service --no-pager > "$out" || true
    # Started from the initramfs, the splash logs to /dev/kmsg (the unit above is skipped), so its lines are in the
    # kernel log of the boot.
    journalctl -D "$MNT/var/log/journal" -b 0 -k -o short-monotonic --no-pager | grep "ochna-splash:" >> "$out" || true
    journalctl -D "$MNT/var/log/journal" -b 0 -k -o short-monotonic --no-pager | grep -E "simpledrm|i915|nvidia-drm|Console: switching|fbcon" >> "$out" || true
    journalctl -D "$MNT/var/log/journal" -b 0 -o short-monotonic --no-pager | grep -E "greetd|cosmic-greeter|cosmic-comp" >> "$out" || true
    # Whole kernel log of that boot (with drm.debug on the command line it shows why i915 changes the mode).
    kout="$BUILD/splash-p50-kernel.log"
    journalctl -D "$MNT/var/log/journal" -b 0 -k -o short-monotonic --no-pager > "$kout" || true
    chown "${SUDO_UID:-0}:${SUDO_GID:-0}" "$out" "$kout"
    echo "splash journal saved to $out ($(wc -l < "$out") lines), kernel log to $kout ($(wc -l < "$kout") lines)"
    # ochna-backdrop (p50-login.sh) calls this binary with --dump at every greeter start; deleting it would leave the
    # compositor without its backdrop frame, so it stays when the backdrop script is installed.
    rm -f -- "$MNT/$WANTS" "$MNT/$UNIT" "$MNT/$DROPIN"
    [ -x "$MNT/usr/local/bin/ochna-backdrop" ] || rm -f -- "$MNT/$BIN"
    rmdir --ignore-fail-on-non-empty "$MNT/$(dirname "$DROPIN")" 2>/dev/null || true
    for f in "${IR_FILES[@]}"; do rm -f -- "$MNT/etc/initramfs-tools/$f"; done
    echo "removed $BIN, $UNIT, $WANTS, $DROPIN and the initramfs hook and scripts"
    # Always rebuilt, also after an INITRAMFS=0 install: the check below proves the initrd no longer has the splash.
    rebuild_initrd absent ;;
*)
    echo "usage: sudo [INITRAMFS=0] $0 install | remove" >&2; exit 2 ;;
esac
