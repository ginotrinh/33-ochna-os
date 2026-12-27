#!/usr/bin/env bash
# OchnaOS run 64: the published update (kernel 6.18.70), cosmic-comp with the sleep fade, and the checks before a restart.
# Usage: sudo bash run64-install.sh
set -uo pipefail
DEB=/home/gino/Desktop/projects/33-ochna-os/tmp/rc-51818889100/desktop-cosmic-comp/cosmic-comp_0.1+ochna54_amd64.deb
K=6.18.70-ochna L=/var/log/ochna-run64.log
stop() { echo "RUN 64: NOT OK, $1. Do not restart, tell Claude."; exit 1; }
[ "$(id -u)" = 0 ] || { echo "run it with sudo"; exit 2; }
[ -f "$DEB" ] || stop "the cosmic-comp package is missing"
ochna-update || stop "ochna-update failed"
DEBIAN_FRONTEND=noninteractive dpkg -i "$DEB" >"$L" 2>&1 || stop "cosmic-comp was not installed, see $L"
[ -d "/lib/modules/$K" ] || stop "kernel $K is not installed"
dkms status -k "$K" 2>/dev/null | grep -q '^nvidia/.*installed' || stop "no NVIDIA module for $K"
modinfo -k "$K" nvidia >/dev/null 2>&1 || stop "the NVIDIA module for $K cannot be read"
[ -z "$(dpkg --audit)" ] || stop "a package is half installed"
grep -ls "$K" /boot/efi/loader/entries/ochna-*.conf >/dev/null || stop "no boot entry for $K"
echo "RUN 64: OK to restart. Kernel $K, NVIDIA module ready, cosmic-comp $(dpkg-query -W -f='${Version}' cosmic-comp)"
