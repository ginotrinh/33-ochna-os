#!/usr/bin/env bash
# OCHNA-D6: boot the desktop image with display, create a test user over SSH, log in through the greeter, save screenshots.
# Usage: desktop/login-test.sh [extra.deb ...]   (needs out/ochna-base.qcow2 built with the desktop, OVMF, KVM, python3-pil)
# Extra .deb files are installed into the running VM before the test user is created.
# Output: build/greeter-user.png, build/desktop-first.png, session and process list on stdout
set -uo pipefail
R=/home/gino/Desktop/projects/33-ochna-os
V=$HOME/vms/ochna33
KEY=$HOME/.ssh/id_ed25519
PW="ochna-test-$(date +%s)"
mon() { printf '%s\n' "$@" | python3 -c "
import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); time.sleep(0.3)
for line in sys.stdin.read().splitlines():
    s.sendall((line + '\n').encode()); time.sleep(0.15)
time.sleep(1); s.close()" "$V/shot.sock"; }
# OCHNA-D9: with GPU=1 screendump has no surface, so the frame is read over VNC
shot() { [ "${GPU:-0}" = 1 ] && { python3 "$R/desktop/vnc-shot.py" 127.0.0.1 5907 "$R/build/$1.png"; return; }
    mon "screendump $V/$1.ppm"; sleep 2; python3 -c "
from PIL import Image; import sys; Image.open(sys.argv[1]).save(sys.argv[2])" "$V/$1.ppm" "$R/build/$1.png"; echo "saved build/$1.png"; }
SSH=(ssh -q -i "$KEY" -p 2235 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 root@127.0.0.1)

# OCHNA-D9: GPU=1 gives the guest an OpenGL virtio GPU (virgl) on the host render node, for blur and effects
VGA=(-device virtio-vga -display none)
[ "${GPU:-0}" = 1 ] && VGA=(-device virtio-vga-gl -display "egl-headless,rendernode=${RENDERNODE:-/dev/dri/renderD128}" -vnc 127.0.0.1:7)
rm -f "$V/shot.qcow2" "$V/shot-vars.fd" "$V/shot.sock" "$V/shot.pid"
# OCHNA-I1: DISK=<qcow2> boots another disk (e.g. one written by ochna-install), LOGIN_PW=<password> logs in as the existing user ochna
qemu-img create -q -f qcow2 -F qcow2 -b "${DISK:-$R/out/ochna-base.qcow2}" "$V/shot.qcow2"
cp /usr/share/OVMF/OVMF_VARS_4M.fd "$V/shot-vars.fd"
qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 -machine q35 \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file="$V/shot-vars.fd" \
    -drive file="$V/shot.qcow2",if=virtio \
    "${VGA[@]}" -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2235-:22 \
    -smbios type=11,value="io.systemd.credential:ssh.authorized_keys.root=$(cat "$KEY.pub")" \
    -monitor unix:"$V/shot.sock",server,nowait \
    -daemonize -pidfile "$V/shot.pid"
for _ in $(seq 1 60); do "${SSH[@]}" true 2>/dev/null && break; sleep 3; done
echo "pam_env locale errors this boot: $("${SSH[@]}" 'journalctl -b | grep -c "Unable to open env file: /etc/default/locale"')"
# OCHNA-D7: install extra packages given on the command line
if [ "$#" -gt 0 ]; then
    scp -q -i "$KEY" -P 2235 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "$@" root@127.0.0.1:/tmp/
    names="$(for f in "$@"; do printf '/tmp/%s ' "$(basename "$f")"; done)"
    "${SSH[@]}" "apt-get update -qq; DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --reinstall --no-install-recommends $names; echo apt-install=\$?" 2>&1 | tail -3
fi
if [ -n "${LOGIN_PW:-}" ]; then
    PW="$LOGIN_PW"
else
    "${SSH[@]}" "useradd -m -s /bin/bash -G sudo,video,audio,render ochna && echo 'ochna:$PW' | chpasswd && systemctl restart cosmic-greeter"
fi
sleep 25
shot greeter-user
# type the password: one sendkey per character, then Enter
keys="$(python3 -c "
import sys
m = {'-': 'minus'}
print('\n'.join('sendkey ' + m.get(c, c) for c in sys.argv[1]))" "$PW")"
mon "$keys" "sendkey ret"
sleep 40
shot desktop-first
# OCHNA-D7: open Settings in the user's session to see the theme on an app window
"${SSH[@]}" 'u=$(id -u ochna); sock=$(ls /run/user/$u | grep -m1 "^wayland-[0-9]*$"); setsid sudo -u ochna env XDG_RUNTIME_DIR=/run/user/$u WAYLAND_DISPLAY=$sock cosmic-settings >/dev/null 2>&1 < /dev/null &'
sleep 12
shot desktop-app
# OCHNA-I3: polkit grants the logged-in user (active session) network control and reboot; root over SSH bypasses polkit, so check the session process
"${SSH[@]}" 'p=$(pgrep -u ochna -x cosmic-session | head -1); [ -n "$p" ] || { echo "FAIL no cosmic-session for ochna"; exit 0; }
    for a in org.freedesktop.NetworkManager.network-control org.freedesktop.NetworkManager.enable-disable-wifi org.freedesktop.login1.reboot org.freedesktop.login1.power-off; do
        if pkcheck --action-id "$a" --process "$p" >/dev/null 2>&1; then echo "PASS polkit $a"; else echo "FAIL polkit $a"; fi
    done'
# OCHNA-N2: the greeter's WirePlumber has Bluetooth off, so a device that reconnects at boot goes to the user session
"${SSH[@]}" 'f=/var/lib/cosmic-greeter/.config/wireplumber/wireplumber.conf.d/50-ochna-greeter-no-bluetooth.conf; if grep -q "monitor.bluez = disabled" "$f" && [ "$(stat -c %U "$(dirname "$f")")" = cosmic-greeter ] && [ "$(stat -c %U /var/lib/cosmic-greeter)" = cosmic-greeter ]; then echo "PASS greeter WirePlumber Bluetooth off"; else echo "FAIL greeter WirePlumber Bluetooth off"; ls -la /var/lib/cosmic-greeter "$(dirname "$f")"; fi'
# OCHNA-N2: wireplumber in the user session loads the PipeWire BlueZ plugin
"${SSH[@]}" 'if journalctl -b --no-pager _COMM=wireplumber | grep -q "BlueZ SPA plugin is missing"; then echo "FAIL wireplumber BlueZ SPA plugin"; elif pgrep -u ochna -x wireplumber >/dev/null; then echo "PASS wireplumber BlueZ SPA plugin"; else echo "FAIL wireplumber not running for ochna"; fi'
# OCHNA-G7: the Bluetooth applet toggle needs rfkill
"${SSH[@]}" 'if PATH="$PATH:/usr/sbin" command -v rfkill >/dev/null; then echo "PASS rfkill present"; else echo "FAIL rfkill missing"; fi'
"${SSH[@]}" 'journalctl -b --no-pager | grep -iE "cosmic-comp.*(renderer|gles|llvmpipe|virgl|egl)" | tail -4 | cut -c1-200; loginctl list-sessions --no-legend; pgrep -a cosmic | awk "{print \$2}" | sort -u | xargs' 2>&1
kill "$(cat "$V/shot.pid")"
