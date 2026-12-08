#!/usr/bin/env bash
# OCHNA-G7: make a VM disk with the desktop, from out/ochna-base.qcow2 plus the packages of the OchnaOS repository.
# Usage: tools/ochna-build/vm-desktop.sh [disk]    (default ~/vms/ochna33/desktop.qcow2; needs KVM, OVMF, an SSH key)
# Run it on OchnaOS itself: the repository source, key and pin files are copied from this machine.
set -euo pipefail
R=$(cd "$(dirname "$0")/../.." && pwd)
V=$HOME/vms/ochna33
DISK=${1:-$V/desktop.qcow2}
KEY=$HOME/.ssh/id_ed25519
OPTS=(-q -i "$KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5)
SSH=(ssh "${OPTS[@]}" -p 2236 root@127.0.0.1)
mkdir -p "$V"
rm -f "$DISK" "$V/desk-vars.fd" "$V/desk.pid"
qemu-img create -q -f qcow2 -F qcow2 -b "$R/out/ochna-base.qcow2" "$DISK" 20G
cp /usr/share/OVMF/OVMF_VARS_4M.fd "$V/desk-vars.fd"
qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 -machine q35 \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file="$V/desk-vars.fd" \
    -drive file="$DISK",if=virtio -device virtio-vga -display none \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2236-:22 \
    -smbios type=11,value="io.systemd.credential:ssh.authorized_keys.root=$(cat "$KEY.pub")" \
    -daemonize -pidfile "$V/desk.pid"
trap 'kill "$(cat "$V/desk.pid" 2>/dev/null)" 2>/dev/null || true' EXIT
for _ in $(seq 1 60); do "${SSH[@]}" true 2>/dev/null && break; sleep 3; done
scp "${OPTS[@]}" -P 2236 /etc/apt/sources.list.d/ochna.sources root@127.0.0.1:/etc/apt/sources.list.d/
scp "${OPTS[@]}" -P 2236 /usr/share/keyrings/ochna-archive-keyring.asc root@127.0.0.1:/usr/share/keyrings/
scp "${OPTS[@]}" -P 2236 /etc/apt/preferences.d/ochna /etc/apt/preferences.d/ochna-kernel root@127.0.0.1:/etc/apt/preferences.d/
PKGS="cosmic-app-library cosmic-applets cosmic-bg cosmic-comp cosmic-files cosmic-greeter cosmic-greeter-daemon
cosmic-icons cosmic-idle cosmic-launcher cosmic-notifications cosmic-osd cosmic-osk cosmic-panel cosmic-randr
cosmic-screenshot cosmic-session cosmic-settings cosmic-settings-daemon cosmic-term cosmic-wallpapers
cosmic-workspaces xdg-desktop-portal-cosmic ochna-aero-theme ochna-icons-whitesur
$(grep -vE '^[[:space:]]*(#|$)' "$R/desktop/packages.txt" | awk '{print $1}')"
"${SSH[@]}" "growpart /dev/vda 2 >/dev/null 2>&1; resize2fs /dev/vda2 >/dev/null 2>&1; df -h / | tail -1
    apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq $(echo $PKGS) >/tmp/apt.log 2>&1
    echo apt=\$?; tail -n 3 /tmp/apt.log; systemctl enable cosmic-greeter greetd 2>&1 | tail -n 2; systemctl set-default graphical.target
    dpkg-query -W cosmic-comp; sync; systemctl poweroff" || true
for _ in $(seq 1 30); do kill -0 "$(cat "$V/desk.pid" 2>/dev/null)" 2>/dev/null || break; sleep 2; done
echo "vm-desktop: $DISK"
