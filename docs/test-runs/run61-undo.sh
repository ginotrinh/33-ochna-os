#!/usr/bin/env bash
# OchnaOS run 61: go back to the +ochna35 packages kept by apt. Works from a text console, without network.
# dpkg, not apt: apt fetches the old versions from the repository instead of using these files.
# Usage: sudo bash undo.sh
set -uo pipefail
A="${RUN61_OLD:-/var/cache/apt/archives}" L=/var/log/ochna-run61-undo.log
[ "$(id -u)" = 0 ] || { echo "run it with sudo"; exit 2; }
mapfile -t F < <(find "$A" -maxdepth 1 -name '*+ochna35_*.deb' ! -name 'ochna-boot_*')
[ "${#F[@]}" = 32 ] || { echo "RUN 61 undo: expected 32 packages, found ${#F[@]}. Nothing changed."; exit 1; }
export DEBIAN_FRONTEND=noninteractive
if dpkg --force-confdef --force-confold -i "${F[@]}" > $L 2>&1 && dpkg -r ochna-cursors-whitesur >> $L 2>&1; then
    echo "RUN 61 undo: done. cosmic-comp $(dpkg-query -W -f='${Version}' cosmic-comp). Now: sudo systemctl restart cosmic-greeter"
else
    tail -15 $L; echo "RUN 61 undo: FAILED"; exit 1
fi
