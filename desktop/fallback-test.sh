#!/usr/bin/env bash
# OCHNA-D6: SPEC phase 6 round 3 criterion 4 in QEMU: when part of the transitions is missing or broken, the login
# screen still shows, the desktop is reached, a log out comes back to the login screen, and the greeter exits at
# most 0.6 s after the session started.
# Usage: DISK=<desktop qcow2> [OCHNA_TARGET=target-quick] desktop/fallback-test.sh <case> [<case> ...]
# Cases:  no-images     backdrop PPMs and the ochna-aero wallpaper removed before the greeter starts
#         stock-comp    the image's own cosmic-comp (no transitions patch), patched greeter and session
#         stock-greeter patched cosmic-comp and session, the image's own cosmic-greeter
#         bad-conf      /etc/ochna/transitions.conf full of wrong keys and values
# Every case also checks that no ochna-comp.log was written (no case sets `trace = on`).
# Prints one PASS or FAIL line per case; exit 1 when a case fails. The VM start and login follow
# desktop/anim-test.sh (second copy of that block; merge into a shared file if a third script needs it).
set -uo pipefail
R="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
V=$HOME/vms/ochna33
KEY=$HOME/.ssh/id_ed25519
PORT=2237
DISK="${DISK:?set DISK to a desktop image (qcow2)}"
T="${OCHNA_TARGET:-target}"
[ "$#" -gt 0 ] || { echo "usage: $0 no-images|stock-comp|stock-greeter|bad-conf ..." >&2; exit 2; }
SSH=(ssh -q -i "$KEY" -p "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 root@127.0.0.1)
SCP=(scp -q -i "$KEY" -P "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)
OV="$V/fallback.qcow2" VARS="$V/fallback-vars.fd" SOCK="$V/fallback.sock" PID="$V/fallback.pid"
bin() { local f="$R/build/src/$1/$T/release/$1"; [ -x "$f" ] || f="$R/build/src/$1/target/release/$1"; echo "$f"; }
stop_vm() { kill "$(cat "$PID" 2>/dev/null)" 2>/dev/null; sleep 1; rm -f "$OV" "$VARS" "$SOCK" "$PID"; }
trap stop_vm EXIT
mon() { printf '%s\n' "$@" | python3 -c "
import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); time.sleep(0.3)
for line in sys.stdin.read().splitlines():
    s.sendall((line + '\n').encode()); time.sleep(0.15)
time.sleep(1); s.close()" "$SOCK"; }
login() {
    mon "$(python3 -c "
import sys
print('\n'.join('sendkey ' + {'-': 'minus'}.get(c, c) for c in sys.argv[1]))" "$1")" "sendkey ret"
}

# One case: boot a fresh overlay, install the binaries the case keeps, break what the case breaks, log in,
# then read the watch log the VM wrote. Echoes PASS or FAIL with the reason.
run_case() {
    local case=$1 pw="ochna-fb-$(date +%s)" install="cosmic-comp cosmic-greeter cosmic-session" prep=":"
    case "$case" in
        no-images) prep="rm -f /run/ochna/backdrop-*.ppm /usr/share/backgrounds/ochna/ochna-aero.png" ;;
        stock-comp) install="cosmic-greeter cosmic-session" ;;
        stock-greeter) install="cosmic-comp cosmic-session" ;;
        bad-conf) prep="mkdir -p /etc/ochna && printf '%s\n' 'greeter_fade_in_ms = -5' 'slide_ms = abc' 'close_fade_ms = 999999' 'greeter_out_scale_pct = 3' 'slide_overshoot_pct = 1e9' '= =' 'garbage' > /etc/ochna/transitions.conf" ;;
        *) echo "$case: FAIL (unknown case)"; return 1 ;;
    esac
    stop_vm
    qemu-img create -q -f qcow2 -F qcow2 -b "$DISK" "$OV"
    cp /usr/share/OVMF/OVMF_VARS_4M.fd "$VARS"
    qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 -machine q35 \
        -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
        -drive if=pflash,format=raw,file="$VARS" -drive file="$OV",if=virtio \
        -device virtio-vga -display none -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:$PORT-:22 \
        -smbios type=11,value="io.systemd.credential:ssh.authorized_keys.root=$(cat "$KEY.pub")" \
        -monitor unix:"$SOCK",server,nowait -daemonize -pidfile "$PID" || { echo "$case: FAIL (no VM)"; return 1; }
    for _ in $(seq 1 60); do "${SSH[@]}" true 2>/dev/null && break; sleep 3; done
    "${SSH[@]}" true || { echo "$case: FAIL (no SSH)"; return 1; }
    local files=() b
    for b in $install; do files+=("$(bin "$b")"); done
    "${SCP[@]}" "${files[@]}" root@127.0.0.1:/tmp/
    # The watch loop records, every 50 ms, whether the user's session, the greeter and the user's panel run.
    "${SSH[@]}" "systemctl stop cosmic-greeter; for b in $install; do install -m 0755 /tmp/\$b /usr/bin/\$b; done; $prep; useradd -m -s /bin/bash -G video,audio,render ochna && echo 'ochna:$pw' | chpasswd && systemctl start cosmic-greeter && (setsid sh -c 'while :; do t=\$(cut -d\" \" -f1 /proc/uptime); s=\$(pgrep -u ochna -x cosmic-session); g=\$(pgrep -x cosmic-greeter); p=\$(pgrep -u ochna -x cosmic-panel); echo \"\$t \${s:+S}\${g:+G}\${p:+P}\"; sleep 0.05; done > /tmp/watch.log' < /dev/null > /dev/null 2>&1 &) && echo installed" | grep -q installed || { echo "$case: FAIL (install)"; return 1; }
    sleep 25
    "${SSH[@]}" 'tail -1 /tmp/watch.log' | grep -q G || { echo "$case: FAIL (no login screen 25 s after the greeter started)"; return 1; }
    login "$pw"
    sleep 30
    # Log out the way cosmic-osd does, then the greeter must come back.
    "${SSH[@]}" 'pkill -TERM -x -u ochna cosmic-session'
    sleep 15
    "${SCP[@]}" root@127.0.0.1:/tmp/watch.log "$R/build/fallback-$case.log" || { echo "$case: FAIL (no watch log)"; return 1; }
    # No case turns `trace = on`, so a patched compositor must not have written its frame trace (criterion 5:
    # a packaged install leaves no ochna-comp.log in the user's home). The stock compositor never writes it.
    local traces
    traces=$("${SSH[@]}" 'ls /home/ochna/ochna-comp.log /var/lib/cosmic-greeter/ochna-comp.log 2>/dev/null')
    [ -z "$traces" ] || { echo "$case: FAIL (trace written without trace = on: $traces)"; return 1; }
    python3 - "$R/build/fallback-$case.log" "$case" <<'EOF'
import sys
rows = [(float(t), f) for t, *rest in (l.split() for l in open(sys.argv[1]) if l.strip()) for f in [rest[0] if rest else ""]]
case = sys.argv[2]
session = next((t for t, f in rows if "S" in f), None)
if session is None:
    print(f"{case}: FAIL (no session after login)"); sys.exit(1)
gone = next((t for t, f in rows if t > session and "G" not in f), None)
panel = next((t for t, f in rows if t > session and "P" in f), None)
back = next((t for t, f in rows if panel and t > panel and "S" not in f and "G" in f), None)
problems = []
if gone is None or gone - session > 0.6 + 0.1:
    problems.append(f"greeter still up {('%.2f s' % (gone - session)) if gone else 'until the end'} after the session started")
if panel is None:
    problems.append("no panel: desktop not reached")
if back is None:
    problems.append("no login screen after log out")
w = "greeter gone %.2f s after the session started (watch every 50 ms), panel at +%.1f s, login screen back after log out: %s" % (
    (gone - session) if gone else -1, (panel - session) if panel else -1, "yes" if back else "no")
print(f"{case}: {'FAIL (' + '; '.join(problems) + ')' if problems else 'PASS'}: {w}")
sys.exit(1 if problems else 0)
EOF
}

rc=0
for c in "$@"; do run_case "$c" || rc=1; done
exit $rc
