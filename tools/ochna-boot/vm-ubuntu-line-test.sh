#!/usr/bin/env bash
# OCHNA-G8: the Ubuntu line of the ochna-boot menu exists only when an Ubuntu loader is on another ESP (SPEC stage 8
# criterion 8). Runs the menu in QEMU/OVMF on file-backed FAT directories and saves a screenshot of each case.
# Usage: tools/ochna-boot/vm-ubuntu-line-test.sh [path to a menu .efi]   (default: the release build of this tree)
#   case A: no Ubuntu loader      -> the menu must show no "Ubuntu 26.04" row
#   case B: fake \EFI\ubuntu\shimx64.efi on a second ESP -> the row must be there
# The check is by eye on the PNGs (no OCR on this machine); a menu that always shows the row (any build from before
# OCHNA-G8, e.g. as the control) fails case A. Screenshots: out/ochna-boot-qemu/g8-*.png (out/ is not in git).
set -euo pipefail
H=$(cd "$(dirname "$0")" && pwd)
R=$(cd "$H/../.." && pwd)
EFI=${1:-$H/target/x86_64-unknown-uefi/release/ochna-boot.efi}
OUT=$R/out/ochna-boot-qemu
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
mkdir -p "$OUT" "$W/A/esp/EFI/BOOT" "$W/A/esp/loader/entries" "$W/ubuntu-esp/EFI/ubuntu"
cp "$EFI" "$W/A/esp/EFI/BOOT/BOOTX64.EFI"
printf 'title OchnaOS\nversion 6.18.67-ochna\nlinux /ochna/vmlinuz-6.18.67-ochna\ninitrd /ochna/initrd-6.18.67-ochna\noptions root=PARTUUID=x\n' > "$W/A/esp/loader/entries/ochna-6.18.67-ochna.conf"
printf 'x' > "$W/ubuntu-esp/EFI/ubuntu/shimx64.efi"
cp -r "$W/A" "$W/B"
timeout 90 python3 "$H/qemu-drive.py" "$W/A" "wait:4,shot:a"
timeout 90 python3 "$H/qemu-drive.py" "$W/B" "wait:4,shot:b" "$W/ubuntu-esp"
cp "$W/A/a.png" "$OUT/g8-no-ubuntu-loader.png"
cp "$W/B/b.png" "$OUT/g8-with-ubuntu-loader.png"
echo "screenshots: $OUT/g8-no-ubuntu-loader.png (no Ubuntu row expected), $OUT/g8-with-ubuntu-loader.png (row expected)"
