#!/usr/bin/env bash
# OCHNA-D6: build the ochna-splash .deb into out/desktop/ochna-splash/ (the boot splash with its progress bar, SPEC
# stage 6 round 2 criterion 8: a machine gets it through apt, no reinstall of the image).
# Package contents:
#   /usr/bin/ochna-splash, /usr/bin/ochna-backdrop
#   /usr/share/initramfs-tools/{hooks,scripts/init-top,scripts/init-bottom}/ochna-splash
#   /usr/lib/systemd/system/cosmic-greeter.service.d/{ochna-backdrop,ochna-splash}.conf  (drop-ins, run in this order)
# postinst removes the copies a hand install left behind and rebuilds the initrd of every kernel (deb/postinst).
# The drop-ins are made from the repo's hand-install files with the path changed, so the two never drift.
# ponytail: the splash reaches running machines through the Depends that the apt workflow's linux-ochna build adds
# (packaging/linux-ochna/build.sh); the image build does not ship it. Upgrade path: build this package before the image.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
PKG=ochna-splash
VERSION="$(sed -n 's/^version = "\(.*\)"/\1/p' "$HERE/Cargo.toml" | head -1)+ochna${OCHNA_BUILD:-0}"
WORK="$ROOT/build/tools/$PKG"
OUT="$ROOT/out/desktop/$PKG"

cargo test --release --locked --manifest-path "$HERE/Cargo.toml" -q
cargo build --release --locked --manifest-path "$HERE/Cargo.toml"
rm -rf "$WORK"
mkdir -p "$WORK/usr/bin" "$WORK/usr/share/initramfs-tools/hooks" "$WORK/usr/share/initramfs-tools/scripts/init-top" \
    "$WORK/usr/share/initramfs-tools/scripts/init-bottom" "$WORK/usr/lib/systemd/system/cosmic-greeter.service.d" \
    "$WORK/usr/share/doc/$PKG" "$WORK/DEBIAN" "$OUT"
install -m 0755 "$HERE/target/release/$PKG" "$WORK/usr/bin/$PKG"
install -m 0755 "$HERE/ochna-backdrop" "$WORK/usr/bin/ochna-backdrop"
# OCHNA-D6: the automatic test of the log keys (sudo ochna-splash-test) and its two units; the units stay disabled
# until the script enables them
install -m 0755 "$HERE/ochna-splash-test" "$WORK/usr/bin/ochna-splash-test"
install -m 0644 "$HERE/ochna-splash-selftest.service" "$HERE/ochna-splash-selftest-early.service" "$WORK/usr/lib/systemd/system/"
install -m 0755 "$HERE/initramfs/hooks/$PKG" "$WORK/usr/share/initramfs-tools/hooks/$PKG"
install -m 0755 "$HERE/initramfs/scripts/init-top/$PKG" "$WORK/usr/share/initramfs-tools/scripts/init-top/$PKG"
install -m 0755 "$HERE/initramfs/scripts/init-bottom/$PKG" "$WORK/usr/share/initramfs-tools/scripts/init-bottom/$PKG"
sed 's#/usr/local/bin/#/usr/bin/#' "$HERE/cosmic-greeter-splash.conf" > "$WORK/usr/lib/systemd/system/cosmic-greeter.service.d/ochna-splash.conf"
sed 's#/usr/local/bin/#/usr/bin/#' "$HERE/ochna-backdrop.conf" > "$WORK/usr/lib/systemd/system/cosmic-greeter.service.d/ochna-backdrop.conf"
chmod 0644 "$WORK"/usr/lib/systemd/system/cosmic-greeter.service.d/*.conf
install -m 0755 "$HERE/deb/postinst" "$WORK/DEBIAN/postinst"
install -m 0755 "$HERE/deb/postrm" "$WORK/DEBIAN/postrm"
# OCHNA-D6: the log view (src/logview.rs) embeds DejaVu Sans Mono from the boot menu's assets; its licence text ships here
install -m 0644 "$ROOT/tools/ochna-boot/assets/fonts/DejaVu-copyright.txt" "$WORK/usr/share/doc/$PKG/"
printf 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/\nUpstream-Name: %s\nSource: https://github.com/ginotrinh/33-ochna-os\n\nFiles: *\nCopyright: OchnaOS contributors\nLicense: GPL-3.0\n On Debian systems the full text is in /usr/share/common-licenses/GPL-3.\n\nFiles: font embedded in usr/bin/ochna-splash\nCopyright: DejaVu fonts (Bitstream Vera license)\nLicense: Bitstream-Vera\n Full text: DejaVu-copyright.txt in this directory.\n' "$PKG" > "$WORK/usr/share/doc/$PKG/copyright"
cat > "$WORK/DEBIAN/control" <<EOF
Package: $PKG
Version: $VERSION
Architecture: amd64
Maintainer: OchnaOS <ochna@localhost>
Depends: initramfs-tools
Section: admin
Priority: optional
Description: OchnaOS boot splash with a progress bar
 Starts from the initramfs, shows the logo and a progress bar on the firmware picture without a mode change
 (a plane update on Intel GPUs), and hands the screen to the greeter's compositor. Add ochna.splash=0 to the
 kernel command line to turn it off.
EOF
# Whatever the build host's umask: directories 0755, files without group or other write (Debian policy)
find "$WORK" -type d -exec chmod 0755 {} +
find "$WORK" -type f -exec chmod go-w {} +
dpkg-deb --root-owner-group --build "$WORK" "$OUT/${PKG}_${VERSION}_amd64.deb"
