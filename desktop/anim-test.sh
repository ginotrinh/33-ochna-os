#!/usr/bin/env bash
# OCHNA-D6: check the greeter and session animations in QEMU with hand-built cosmic-comp and cosmic-greeter.
# Usage: DISK=<desktop qcow2> desktop/anim-test.sh
# Boots an overlay of DISK, installs build/src/{cosmic-comp,cosmic-greeter}/target/release binaries, logs in a
# test user through the greeter, then copies both compositors' ochna-comp.log to build/anim-<greeter|session>.log
# and prints the per-frame step checks. The overlay is deleted at the end; DISK is never written.
set -uo pipefail
R="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
V=$HOME/vms/ochna33
KEY=$HOME/.ssh/id_ed25519
PORT=2236
PW="ochna-test-$(date +%s)"
DISK="${DISK:?set DISK to a desktop image (qcow2)}"
SSH=(ssh -q -i "$KEY" -p "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 root@127.0.0.1)
SCP=(scp -q -i "$KEY" -P "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)
OV="$V/anim.qcow2" VARS="$V/anim-vars.fd" SOCK="$V/anim.sock" PID="$V/anim.pid"

for b in cosmic-comp cosmic-greeter cosmic-session; do
    [ -x "$R/build/src/$b/target/release/$b" ] || { echo "anim-test: $b not built" >&2; exit 2; }
done
rm -f "$OV" "$VARS" "$SOCK" "$PID"
qemu-img create -q -f qcow2 -F qcow2 -b "$DISK" "$OV"
cp /usr/share/OVMF/OVMF_VARS_4M.fd "$VARS"
qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 -machine q35 \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file="$VARS" \
    -drive file="$OV",if=virtio \
    -device virtio-vga -display none -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:$PORT-:22 \
    -smbios type=11,value="io.systemd.credential:ssh.authorized_keys.root=$(cat "$KEY.pub")" \
    -monitor unix:"$SOCK",server,nowait -daemonize -pidfile "$PID" || exit 1
# Stop the VM and drop the overlay on every exit path.
trap 'kill "$(cat "$PID" 2>/dev/null)" 2>/dev/null; sleep 1; rm -f "$OV" "$VARS" "$SOCK" "$PID"' EXIT

mon() { printf '%s\n' "$@" | python3 -c "
import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); time.sleep(0.3)
for line in sys.stdin.read().splitlines():
    s.sendall((line + '\n').encode()); time.sleep(0.15)
time.sleep(1); s.close()" "$SOCK"; }

for _ in $(seq 1 60); do "${SSH[@]}" true 2>/dev/null && break; sleep 3; done
"${SSH[@]}" true || { echo "anim-test: no SSH" >&2; exit 1; }
"${SCP[@]}" "$R/build/src/cosmic-comp/target/release/cosmic-comp" "$R/build/src/cosmic-greeter/target/release/cosmic-greeter" "$R/build/src/cosmic-session/target/release/cosmic-session" root@127.0.0.1:/tmp/
"${SSH[@]}" "systemctl stop cosmic-greeter; install -m 0755 /tmp/cosmic-comp /usr/bin/cosmic-comp && install -m 0755 /tmp/cosmic-greeter /usr/bin/cosmic-greeter && install -m 0755 /tmp/cosmic-session /usr/bin/cosmic-session && rm -f /var/lib/cosmic-greeter/ochna-comp.log && useradd -m -s /bin/bash -G video,audio,render ochna && echo 'ochna:$PW' | chpasswd && systemctl start cosmic-greeter && echo installed"
sleep 25
keys="$(python3 -c "
import sys
print('\n'.join('sendkey ' + {'-': 'minus'}.get(c, c) for c in sys.argv[1]))" "$PW")"
mon "$keys" "sendkey ret"
sleep 30
# Log out the way cosmic-osd ends a session (SIGTERM to cosmic-session, which stops cosmic-comp with SIGTERM),
# to check the fade to black in the session log.
# TERM_TARGET=comp: print the signal masks of the session compositor's threads and send it SIGTERM twice then SIGHUP, as
# systemd does to a session scope at power off.
if [ "${TERM_TARGET:-session}" = comp ]; then
    "${SSH[@]}" 'p=$(pgrep -u ochna -x cosmic-comp | head -1); echo "cosmic-comp pid $p"; for t in /proc/$p/task/*; do echo "$(cat $t/comm) $(grep SigBlk $t/status)"; done | sort | uniq -c; kill -TERM $p; kill -TERM $p; kill -HUP $p; sleep 1; ps -p $p >/dev/null && echo "still running 1 s after SIGTERM" || echo "exited within 1 s"; sleep 3'
else
    "${SSH[@]}" 'pkill -TERM -x -u ochna cosmic-session; sleep 4; journalctl -b --no-pager -o short-monotonic | grep -E "cancelled|EXITING|cosmic-comp|Failed to stop|Failed to kill|SIGTERM|SIGKILL|Killing|scope|Removed session|greetd" | grep -v "Failed to create watcher" | tail -25'
fi
"${SCP[@]}" root@127.0.0.1:/var/lib/cosmic-greeter/ochna-comp.log "$R/build/anim-greeter.log" || echo "anim-test: no greeter log"
"${SCP[@]}" root@127.0.0.1:/home/ochna/ochna-comp.log "$R/build/anim-session.log" || echo "anim-test: no session log"
"${SSH[@]}" 'loginctl list-sessions --no-legend; pgrep -a cosmic-panel | head -2'
# Largest step between consecutive frames of each animation, and how many frames it took.
python3 - "$R/build/anim-greeter.log" "$R/build/anim-session.log" <<'PY'
import re, sys
for path in sys.argv[1:]:
    try:
        lines = open(path).read().splitlines()
    except OSError:
        continue
    runs = {}
    for line in lines:
        m = re.search(r"(greeter in|greeter out|slide \w+) p=([0-9.]+)", line)
        if m:
            runs.setdefault(m.group(1), []).append(float(m.group(2)))
    for name, ps in runs.items():
        steps = [b - a for a, b in zip(ps, ps[1:])]
        print(f"{path.rsplit('/', 1)[-1]}: {name}: {len(ps)} frames, max step {max(steps, default=0):.3f}")
    # Time spent rendering each frame during an animation (log_render_time in render/ochna.rs).
    times = {}
    for line in lines:
        m = re.search(r" render (.+) ([0-9.]+) ms$", line)
        if m:
            times.setdefault(m.group(1), []).append(float(m.group(2)))
    for name, ts in times.items():
        print(f"{path.rsplit('/', 1)[-1]}: render {name}: {len(ts)} frames, mean {sum(ts) / len(ts):.1f} ms, max {max(ts):.1f} ms")
    for line in lines:
        if not re.search(r" p=| render ", line):
            print("  " + line)
PY
