#!/usr/bin/env bash
# OCHNA-D6: build the ochna-boot .deb into out/desktop/ochna-boot/ (the OchnaOS boot menu, SPEC stage 6 round 1).
# Needs a Rust toolchain with the x86_64-unknown-uefi target (rustup); distro cargo has no UEFI std.
# Package: /usr/lib/ochna/ochna-boot.efi, plus the esp-sync that knows the menu at /usr/share/ochna-boot/esp-sync.
# postinst copies that esp-sync over /usr/lib/ochna/esp-sync and runs it (menu becomes the systemd-boot default);
# postrm runs esp-sync again, which removes the menu files and restores the kernel default.
# ponytail: esp-sync ships in the base image without an owning package, so this package refreshes it in postinst;
# upgrade path: move esp-sync and the kernel hooks into their own package and depend on it.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
PKG=ochna-boot
VERSION="$(sed -n 's/^version = "\(.*\)"/\1/p' "$HERE/Cargo.toml" | head -1)+ochna${OCHNA_BUILD:-0}"
WORK="$ROOT/build/tools/$PKG"
OUT="$ROOT/out/desktop/$PKG"

bash "$HERE/cmdline-test.sh"
cargo build --release --locked --manifest-path "$HERE/Cargo.toml" --target x86_64-unknown-uefi --bin ochna-boot
bash "$ROOT/base/esp-sync-test.sh"
rm -rf "$WORK"
mkdir -p "$WORK/usr/lib/ochna" "$WORK/usr/share/$PKG" "$WORK/usr/share/doc/$PKG" "$WORK/DEBIAN" "$OUT"
install -m 0644 "$HERE/target/x86_64-unknown-uefi/release/ochna-boot.efi" "$WORK/usr/lib/ochna/ochna-boot.efi"
install -m 0755 "$ROOT/base/rootfs/usr/lib/ochna/esp-sync" "$WORK/usr/share/$PKG/esp-sync"
# OCHNA-D6: the fonts are embedded in the .efi, so their licence texts ship with the package, not only in the repo
install -m 0644 "$HERE"/assets/fonts/*-OFL.txt "$HERE/assets/fonts/DejaVu-copyright.txt" "$WORK/usr/share/doc/$PKG/"
printf 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\nUpstream-Name: %s\nSource: https://github.com/ginotrinh/33-ochna-os\n\nFiles: *\nCopyright: OchnaOS contributors\nLicense: GPL-2.0\n On Debian systems the full text is in /usr/share/common-licenses/GPL-2.\n\nFiles: fonts embedded in usr/lib/ochna/ochna-boot.efi\nCopyright: Lora and Roboto Condensed authors (OFL-1.1); DejaVu fonts (Bitstream Vera license)\nLicense: OFL-1.1 and Bitstream-Vera\n Full texts: Lora-OFL.txt, RobotoCondensed-OFL.txt and DejaVu-copyright.txt in this directory.\n' "$PKG" > "$WORK/usr/share/doc/$PKG/copyright"
printf 'Package: %s\nVersion: %s\nArchitecture: amd64\nMaintainer: OchnaOS <ochna@localhost>\nDepends: systemd-boot-efi\nSection: admin\nPriority: optional\nDescription: OchnaOS graphical boot menu\n UEFI application started by systemd-boot: OchnaOS, other kernels, firmware\n settings, Ubuntu when found on another disk, reboot, power off. Hold Space at power-on\n for the plain systemd-boot menu.\n' "$PKG" "$VERSION" > "$WORK/DEBIAN/control"
printf '#!/bin/sh\nset -e\nif [ "$1" = configure ]; then\n    install -m 0755 /usr/share/ochna-boot/esp-sync /usr/lib/ochna/esp-sync\n    /usr/lib/ochna/esp-sync || echo "ochna-boot: esp-sync failed, the menu is not on the ESP yet; run /usr/lib/ochna/esp-sync as root" >&2\nfi\n' > "$WORK/DEBIAN/postinst"
printf '#!/bin/sh\nset -e\nif [ "$1" = remove ] || [ "$1" = purge ]; then\n    [ -x /usr/lib/ochna/esp-sync ] && /usr/lib/ochna/esp-sync || true\nfi\n' > "$WORK/DEBIAN/postrm"
chmod 0755 "$WORK/DEBIAN/postinst" "$WORK/DEBIAN/postrm"
dpkg-deb --root-owner-group --build "$WORK" "$OUT/${PKG}_${VERSION}_amd64.deb"
