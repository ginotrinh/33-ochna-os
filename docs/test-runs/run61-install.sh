#!/usr/bin/env bash
# OchnaOS run 61: install the desktop packages of GitHub desktop run 50 on this machine, without ochna-boot (the boot
# file cannot be tested in the VM and the desktop does not need it). Usage: sudo bash install.sh
set -uo pipefail
D="${RUN61_DEBS:-/home/gino/Desktop/projects/33-ochna-os/tmp/rc-51783110944}"
[ "$(id -u)" = 0 ] || { echo "run it with sudo"; exit 2; }
mapfile -t F < <(find "$D" -name '*.deb' ! -name 'ochna-boot_*')
[ "${#F[@]}" = 33 ] || { echo "RUN 61: expected 33 packages, found ${#F[@]}. Nothing installed."; exit 1; }
export DEBIAN_FRONTEND=noninteractive
if apt-get install -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold "${F[@]}" > /var/log/ochna-run61.log 2>&1; then
    echo "RUN 61: installed. cosmic-comp $(dpkg-query -W -f='${Version}' cosmic-comp)"
else
    tail -15 /var/log/ochna-run61.log; echo "RUN 61: FAILED, do not log out, tell Claude"; exit 1
fi
