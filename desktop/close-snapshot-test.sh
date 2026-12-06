#!/usr/bin/env bash
# OCHNA-D6: check in QEMU that the fade to black runs over a correct still picture of the screen (cosmic-comp
# render/mod.rs closing_snapshot_elements), at output scale 2 like the P50's panel. Logs in a test user, sets
# Virtual-1 to scale 2 with cosmic-randr, opens a Terminal, sets close_fade_ms = 900, sends SIGTERM to the
# session compositor, and compares a screendump taken mid-fade with one taken before: brightness-scaled, the
# mid-fade frame must match the frame before better than it matches the top-left quarter stretched over the
# screen (P50 run 29: the still picture showed that quarter).
# Usage: DISK=<desktop qcow2> [BIN=<cosmic-comp binary>] desktop/close-snapshot-test.sh
# BIN defaults to the quick build (build/src/cosmic-comp/target-quick/release/cosmic-comp).
# Prints PASS or FAIL with both differences; exit 1 on FAIL. Screendumps: build/snap-{before,mid1,mid2}.ppm.
set -uo pipefail
R="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
V=$HOME/vms/ochna33
KEY=$HOME/.ssh/id_ed25519
PORT=2238
PW="ochna-snap-$(date +%s)"
DISK="${DISK:?}"
SSH=(ssh -q -i "$KEY" -p "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 root@127.0.0.1)
SCP=(scp -q -i "$KEY" -P "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)
OV="$V/snap.qcow2" VARS="$V/snap-vars.fd" SOCK="$V/snap.sock" PID="$V/snap.pid"
rm -f "$OV" "$VARS" "$SOCK" "$PID"
qemu-img create -q -f qcow2 -F qcow2 -b "$DISK" "$OV"
cp /usr/share/OVMF/OVMF_VARS_4M.fd "$VARS"
qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 -machine q35 \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file="$VARS" -drive file="$OV",if=virtio \
    -device virtio-vga -display none -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:$PORT-:22 \
    -smbios type=11,value="io.systemd.credential:ssh.authorized_keys.root=$(cat "$KEY.pub")" \
    -monitor unix:"$SOCK",server,nowait -daemonize -pidfile "$PID" || exit 1
trap 'kill "$(cat "$PID" 2>/dev/null)" 2>/dev/null; sleep 1; rm -f "$OV" "$VARS" "$SOCK" "$PID"' EXIT
mon() { printf '%s\n' "$@" | python3 -c "
import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); time.sleep(0.2)
for line in sys.stdin.read().splitlines():
    s.sendall((line + '\n').encode()); time.sleep(0.15)
time.sleep(0.5); s.close()" "$SOCK"; }
for _ in $(seq 1 60); do "${SSH[@]}" true 2>/dev/null && break; sleep 3; done
"${SCP[@]}" "${BIN:-$R/build/src/cosmic-comp/target-quick/release/cosmic-comp}" root@127.0.0.1:/tmp/
"${SSH[@]}" "systemctl stop cosmic-greeter; install -m 0755 /tmp/cosmic-comp /usr/bin/cosmic-comp && mkdir -p /etc/ochna && printf 'trace = on\nclose_fade_ms = 900\n' > /etc/ochna/transitions.conf && useradd -m -s /bin/bash -G video,audio,render ochna && echo 'ochna:$PW' | chpasswd && systemctl start cosmic-greeter && echo installed"
sleep 25
mon "$(python3 -c "
import sys
print('\n'.join('sendkey ' + {'-': 'minus'}.get(c, c) for c in sys.argv[1]))" "$PW")" "sendkey ret"
sleep 30
# A Terminal window on screen, as on the P50 in run 28.
"${SSH[@]}" "sudo -u ochna env XDG_RUNTIME_DIR=/run/user/\$(id -u ochna) WAYLAND_DISPLAY=wayland-1 setsid cosmic-term >/dev/null 2>&1 &" ; sleep 6
"${SSH[@]}" "uid=\$(id -u ochna); sudo -u ochna env XDG_RUNTIME_DIR=/run/user/\$uid WAYLAND_DISPLAY=wayland-1 cosmic-randr mode --scale 2 Virtual-1 1280 800; echo randr-rc=\$?"; sleep 4
mon "screendump $R/build/snap-before.ppm"
"${SSH[@]}" "pgrep -a -u ochna cosmic; nohup sh -c 'sleep 2; pkill -TERM -u ochna -x cosmic-comp' > /dev/null 2>&1 &"
python3 -c "
import socket, sys, time
time.sleep(2.45)
for name in ('mid1', 'mid2'):
    s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); time.sleep(0.05)
    s.sendall(('screendump ' + sys.argv[2] + '/build/snap-' + name + '.ppm\n').encode()); time.sleep(0.25); s.close()
" "$SOCK" "$R"
wait
sleep 3
"${SCP[@]}" root@127.0.0.1:/home/ochna/ochna-comp.log "$R/build/snap-session.log"
grep "still picture" "$R/build/snap-session.log" || { echo "FAIL: no still picture logged"; exit 1; }
python3 - "$R/build" <<'EOF'
import sys
from PIL import Image, ImageChops, ImageStat
d = sys.argv[1]
before = Image.open(f"{d}/snap-before.ppm").convert("L")
mid = Image.open(f"{d}/snap-mid2.ppm").convert("L")
k = ImageStat.Stat(before).mean[0] / max(1.0, ImageStat.Stat(mid).mean[0])
mid = mid.point(lambda v: min(255, round(v * k)))
quarter = before.crop((0, 0, before.width // 2, before.height // 2)).resize(before.size)
same = ImageStat.Stat(ImageChops.difference(before, mid)).mean[0]
zoomed = ImageStat.Stat(ImageChops.difference(quarter, mid)).mean[0]
ok = same < 10 and same < zoomed / 2  # run 29 bug: 18.5 vs 6.5; fixed: 3.0 to 5.7 vs about 18 (QEMU, 2026-12-06)
print(f"{'PASS' if ok else 'FAIL'}: mid-fade frame vs frame before {same:.1f}/255, vs stretched quarter {zoomed:.1f}/255")
sys.exit(0 if ok else 1)
EOF
