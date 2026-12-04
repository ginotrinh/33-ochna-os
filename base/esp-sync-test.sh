#!/bin/bash
# OCHNA-D6: esp-sync boot-menu branch on a fake /boot and ESP (no root, no mount); exit 1 on any failed check.
set -euo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)/rootfs/usr/lib/ochna/esp-sync"
T=$(mktemp -d /tmp/esp-sync-test.XXXX)
mkdir -p "$T/boot" "$T/esp" "$T/etc"
for k in 6.18.10-ochna 6.18.65-ochna; do echo "k $k" > "$T/boot/vmlinuz-$k"; echo "i $k" > "$T/boot/initrd.img-$k"; done
echo "root=PARTUUID=x rw" > "$T/etc/cmdline"
sed -e "s#/boot/#$T/boot/#g" -e "s#/etc/kernel/cmdline#$T/etc/cmdline#" -e 's#if ! mountpoint -q "$ESP"; then#if false; then#' "$SRC" > "$T/esp-sync"
run() { ESP="$T/esp" RUNNING=6.18.65-ochna MENU_EFI="$1" bash "$T/esp-sync"; }
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

run "$T/none.efi"
check "no menu package: default newest kernel, timeout 3" 'grep -qx "default ochna-6.18.65-ochna.conf" "$T/esp/loader/loader.conf" && grep -qx "timeout 3" "$T/esp/loader/loader.conf"'
check "no menu package: no menu entry" '[ ! -e "$T/esp/loader/entries/menu.conf" ]'

echo "efi" > "$T/ochna-boot.efi"
run "$T/ochna-boot.efi"
check "menu package: default menu.conf, timeout 0" 'grep -qx "default menu.conf" "$T/esp/loader/loader.conf" && grep -qx "timeout 0" "$T/esp/loader/loader.conf"'
check "menu package: efi copied to the ESP" 'cmp -s "$T/ochna-boot.efi" "$T/esp/EFI/ochna/ochna-boot.efi"'
check "menu package: menu entry points at the efi" 'grep -qx "efi /EFI/ochna/ochna-boot.efi" "$T/esp/loader/entries/menu.conf"'
check "menu package: kernel entries kept as fallback" '[ -e "$T/esp/loader/entries/ochna-6.18.65-ochna.conf" ] && [ -e "$T/esp/loader/entries/ochna-6.18.10-ochna.conf" ]'

run "$T/ochna-boot.efi"
check "second run with the package: menu entry survives (not an ochna-*.conf)" '[ -e "$T/esp/loader/entries/menu.conf" ]'

rm "$T/ochna-boot.efi"
run "$T/ochna-boot.efi"
check "package removed: menu files gone, kernel default back" '[ ! -e "$T/esp/loader/entries/menu.conf" ] && [ ! -e "$T/esp/EFI/ochna/ochna-boot.efi" ] && grep -qx "default ochna-6.18.65-ochna.conf" "$T/esp/loader/loader.conf"'

# OCHNA-D6: kernel parameters from /etc/kernel/cmdline.d drop-ins
E="$T/esp/loader/entries/ochna-6.18.65-ochna.conf"
check "no drop-in dir: options are the machine cmdline only" 'grep -qx "options root=PARTUUID=x rw" "$E"'
mkdir -p "$T/etc/cmdline.d"
printf '# splash\nquiet loglevel=3\n\ndrm_kms_helper.fbdev_emulation=0  # no fbdev\n' > "$T/etc/cmdline.d/50-b.conf"
echo "a.first=1" > "$T/etc/cmdline.d/10-a.conf"
echo "ignored=1" > "$T/etc/cmdline.d/20-c.txt"
run "$T/none.efi"
check "drop-ins appended in name order, comments, blanks and non-.conf ignored" 'grep -qx "options root=PARTUUID=x rw a.first=1 quiet loglevel=3 drm_kms_helper.fbdev_emulation=0" "$E"'
check "every kernel entry gets the drop-ins" 'grep -q "fbdev_emulation=0" "$T/esp/loader/entries/ochna-6.18.10-ochna.conf"'
rm "$T/etc/cmdline.d/50-b.conf" "$T/etc/cmdline.d/10-a.conf"
run "$T/none.efi"
check "drop-ins removed: options back to the machine cmdline" 'grep -qx "options root=PARTUUID=x rw" "$E"'
exit $fail
