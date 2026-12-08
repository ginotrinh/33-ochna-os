#!/usr/bin/env bash
# OCHNA-U8: in a VM acting as an installed machine, the published ochna-update upgrades the theme, which brings in
# ochna-desktop, and a new user can type Vietnamese Telex in the terminal.
# Usage: packaging/desktop/vm-test.sh <ochna-aero-theme.deb> <ochna-desktop.deb>   needs the disk of vm-desktop.sh
set -uo pipefail
R=$(cd "$(dirname "$0")/../.." && pwd)
V=$HOME/vms/ochna33
KEY=$HOME/.ssh/id_ed25519
OPTS=(-q -i "$KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5)
SSH=(ssh "${OPTS[@]}" -p 2239 root@127.0.0.1)
PW="ochna-test-$(date +%s)"
bad=0
check() { if [ "$2" = 1 ]; then echo "PASS $1"; else echo "FAIL $1"; bad=1; fi; }
mon() { python3 -c 'import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); time.sleep(0.3)
for line in sys.argv[2:]:
    s.sendall((line + chr(10)).encode()); time.sleep(0.2)
time.sleep(0.8)' "$V/desktopt.sock" "$@"; }
# type one character per sendkey; only the characters this test needs
type_keys() {
    local text=$1 keys=() i c
    for ((i = 0; i < ${#text}; i++)); do
        c=${text:i:1}
        case $c in
        ' ') c=spc ;; '-') c=minus ;; '/') c=slash ;; '>') c=shift-dot ;;
        esac
        keys+=("sendkey $c")
    done
    mon "${keys[@]}" "sendkey ret"
}
rm -f "$V/desktopt.qcow2" "$V/desktopt-vars.fd" "$V/desktopt.pid" "$V/desktopt.sock"
qemu-img create -q -f qcow2 -F qcow2 -b "$V/desktop.qcow2" "$V/desktopt.qcow2"
cp /usr/share/OVMF/OVMF_VARS_4M.fd "$V/desktopt-vars.fd"
qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 -machine q35 \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file="$V/desktopt-vars.fd" \
    -drive file="$V/desktopt.qcow2",if=virtio -device virtio-vga -display none \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2239-:22 \
    -smbios type=11,value="io.systemd.credential:ssh.authorized_keys.root=$(cat "$KEY.pub")" \
    -monitor unix:"$V/desktopt.sock",server,nowait -daemonize -pidfile "$V/desktopt.pid"
trap 'kill "$(cat "$V/desktopt.pid" 2>/dev/null)" 2>/dev/null || true' EXIT
for _ in $(seq 1 60); do "${SSH[@]}" true 2>/dev/null && break; sleep 3; done
scp "${OPTS[@]}" -P 2239 "$1" "$2" root@127.0.0.1:/root/
# The installed machine has the published updater; the new builds sit in a flat repository like the next publication.
"${SSH[@]}" 'export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq && apt-get install -y -qq ochna-update dpkg-dev apt-utils >/dev/null 2>&1
    mkdir -p /root/repo && mv /root/*.deb /root/repo/ && (cd /root/repo && dpkg-scanpackages . > Packages 2>/dev/null && apt-ftparchive -o APT::FTPArchive::Release::Origin=OchnaOS release . > /root/Release && mv /root/Release .)
    echo "deb [trusted=yes] file:/root/repo ./" > /etc/apt/sources.list.d/next.list
    dpkg -s ochna-desktop >/dev/null 2>&1 && echo "ochna-desktop already there"
    ochna-update 2>&1 | grep -E "^ochna-update:|Inst ochna-|Inst fcitx5 " | head -n 12'
check "the update installed ochna-desktop" "$("${SSH[@]}" 'dpkg -s ochna-desktop 2>/dev/null | grep -q "install ok installed" && echo 1')"
check "the update installed fcitx5-unikey" "$("${SSH[@]}" 'dpkg -s fcitx5-unikey 2>/dev/null | grep -q "install ok installed" && echo 1')"
"${SSH[@]}" "useradd -m -s /bin/bash -G sudo,video,audio,render ochna && echo 'ochna:$PW' | chpasswd && systemctl restart cosmic-greeter"
sleep 25
type_keys "$PW"
sleep 40
check "a new user has fcitx5 running" "$("${SSH[@]}" 'pgrep -u ochna -x fcitx5 >/dev/null && echo 1')"
check "the session environment names fcitx" \
    "$("${SSH[@]}" 'tr "\0" "\n" < /proc/$(pgrep -u ochna -x cosmic-panel | head -n1)/environ | grep -qx "XMODIFIERS=@im=fcitx" && echo 1')"
"${SSH[@]}" 'u=$(id -u ochna); sock=$(ls /run/user/$u | grep -m1 "^wayland-[0-9]*$")
    setsid sudo -u ochna env XDG_RUNTIME_DIR=/run/user/$u WAYLAND_DISPLAY=$sock DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$u/bus \
        XMODIFIERS=@im=fcitx cosmic-term >/dev/null 2>&1 < /dev/null &'
sleep 12
type_keys "echo tieengs > /tmp/telex"
sleep 4
got=$("${SSH[@]}" 'cat /tmp/telex 2>/dev/null')
if [ "$got" != "tiếng" ]; then
    echo "first try gave '$got', switching input method with Ctrl+Space"
    mon "sendkey ctrl-spc"
    sleep 1
    type_keys "echo tieengs > /tmp/telex"
    sleep 4
    got=$("${SSH[@]}" 'cat /tmp/telex 2>/dev/null')
fi
check "typing 'tieengs' in the terminal gives tiếng (got '$got')" "$([ "$got" = "tiếng" ] && echo 1)"
mon "screendump $V/telex.ppm"
sleep 2
python3 -c 'from PIL import Image; import sys; Image.open(sys.argv[1]).save(sys.argv[2])' "$V/telex.ppm" "$R/build/vm-telex.png"
exit "$bad"
