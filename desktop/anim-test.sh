#!/usr/bin/env bash
# OCHNA-D6: check the greeter and session animations in QEMU with hand-built cosmic-comp and cosmic-greeter.
# Usage: DISK=<desktop qcow2> [OCHNA_TARGET=target-quick] [TERM_TARGET=comp] desktop/anim-test.sh
# Boots an overlay of DISK, installs build/src/{cosmic-comp,cosmic-greeter,cosmic-session} binaries, logs in a
# test user through the greeter, then copies both compositors' ochna-comp.log to build/anim-<greeter|session>.log
# and prints the per-frame step checks. The overlay is deleted at the end; DISK is never written. Default run: log
# in, log out, log in again, reboot, then anim-log-summary.py --check --expect-close (exit 1 on a failed check).
set -uo pipefail
R="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
V=$HOME/vms/ochna33
KEY=$HOME/.ssh/id_ed25519
PORT=2236
PW="ochna-test-$(date +%s)"
DISK="${DISK:?set DISK to a desktop image (qcow2)}"
# OCHNA_TARGET=target-quick takes binaries from the quick build (no LTO); default: the release build.
T="${OCHNA_TARGET:-target}"
SSH=(ssh -q -i "$KEY" -p "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 root@127.0.0.1)
SCP=(scp -q -i "$KEY" -P "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)
OV="$V/anim.qcow2" VARS="$V/anim-vars.fd" SOCK="$V/anim.sock" PID="$V/anim.pid"

# Binary of each component: from $T when built there, else from the release build.
bin() { local f="$R/build/src/$1/$T/release/$1"; [ -x "$f" ] || f="$R/build/src/$1/target/release/$1"; echo "$f"; }
for b in cosmic-comp cosmic-greeter cosmic-session; do
    [ -x "$(bin $b)" ] || { echo "anim-test: $b not built" >&2; exit 2; }
    echo "anim-test: $(bin $b)"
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
"${SCP[@]}" "$(bin cosmic-comp)" "$(bin cosmic-greeter)" "$(bin cosmic-session)" root@127.0.0.1:/tmp/
"${SSH[@]}" "systemctl stop cosmic-greeter; install -m 0755 /tmp/cosmic-comp /usr/bin/cosmic-comp && install -m 0755 /tmp/cosmic-greeter /usr/bin/cosmic-greeter && install -m 0755 /tmp/cosmic-session /usr/bin/cosmic-session && rm -f /var/lib/cosmic-greeter/ochna-comp.log && mkdir -p /etc/ochna && echo 'trace = on' >> /etc/ochna/transitions.conf && useradd -m -s /bin/bash -G video,audio,render ochna && echo 'ochna:$PW' | chpasswd && systemctl start cosmic-greeter && echo installed"
sleep 25
login() {
    keys="$(python3 -c "
import sys
print('\n'.join('sendkey ' + {'-': 'minus'}.get(c, c) for c in sys.argv[1]))" "$PW")"
    mon "$keys" "sendkey ret"
}
login
sleep 30
# TERM_TARGET=comp: print the signal masks of the session compositor's threads, send it SIGTERM twice then
# SIGHUP, and stop there (no log out, no reboot).
if [ "${TERM_TARGET:-}" = comp ]; then
    "${SSH[@]}" 'p=$(pgrep -u ochna -x cosmic-comp | head -1); echo "cosmic-comp pid $p"; for t in /proc/$p/task/*; do echo "$(cat $t/comm) $(grep SigBlk $t/status)"; done | sort | uniq -c; kill -TERM $p; kill -TERM $p; kill -HUP $p; sleep 1; ps -p $p >/dev/null && echo "still running 1 s after SIGTERM" || echo "exited within 1 s"; sleep 3'
else
    # 1. Log out the way cosmic-osd ends a session: SIGTERM to cosmic-session, which stops cosmic-comp first.
    "${SSH[@]}" 'pkill -TERM -x -u ochna cosmic-session; sleep 4'
    # 2. Log in again, then reboot the way Restart and Power Off end a session: systemd stops the session scope
    #    (P50 runs 18 and 19 failed only on this path; hand-sent kills did not reproduce it). Reboot rather than
    #    power off, so the logs can still be fetched.
    sleep 20
    login
    sleep 30
    "${SSH[@]}" 'systemctl reboot' || true
    sleep 15
    for _ in $(seq 1 60); do "${SSH[@]}" true 2>/dev/null && break; sleep 3; done
    "${SSH[@]}" true || echo "anim-test: no SSH after reboot"
fi
"${SCP[@]}" root@127.0.0.1:/var/lib/cosmic-greeter/ochna-comp.log "$R/build/anim-greeter.log" || echo "anim-test: no greeter log"
"${SCP[@]}" root@127.0.0.1:/home/ochna/ochna-comp.log "$R/build/anim-session.log" || echo "anim-test: no session log"
python3 "$R/desktop/anim-log-summary.py" "$R/build/anim-greeter.log" "$R/build/anim-session.log" | grep -v '^  '
if [ "${TERM_TARGET:-}" = comp ]; then
    python3 "$R/desktop/anim-log-summary.py" --check "$R/build/anim-greeter.log" "$R/build/anim-session.log"
else
    # Two fades to black expected: the log out and the reboot.
    python3 "$R/desktop/anim-log-summary.py" --check --expect-close "$R/build/anim-greeter.log" "$R/build/anim-session.log"
fi
