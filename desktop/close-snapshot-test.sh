#!/usr/bin/env bash
# OCHNA-D6: check in QEMU that the fade to black runs over a correct still picture of the screen (cosmic-comp
# render/mod.rs closing_snapshot_elements), at output scale 2 like the P50's panel. Logs in a test user, sets
# Virtual-1 to scale 2 with cosmic-randr, opens a Terminal, sets close_fade_ms = 900, sends SIGTERM to the
# session compositor, and compares a screendump taken mid-fade with one taken before: brightness-scaled, the
# mid-fade frame must match the frame before better than it matches the top-left quarter stretched over the
# screen (P50 run 29: the still picture showed that quarter).
# Usage: DISK=<desktop qcow2> [BIN=<cosmic-comp binary>] [UPGRADE=1] desktop/close-snapshot-test.sh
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
PKGS="linux-image-6.18.65-ochna linux-ochna cosmic-comp cosmic-greeter cosmic-session ochna-boot ochna-splash ochna-update"
if [ "${UPGRADE:-0}" = 1 ]; then
    # UPGRADE=1: no hand-built binary. The VM updates itself from the published apt repository with ochna-update,
    # reboots, and the test below runs the packaged cosmic-comp (SPEC phase 6 round 3 criterion 5). What happened
    # goes to build/upgrade-{before,run,after}.txt.
    INSTALL_CMD="true &&"
    "${SSH[@]}" "apt-get update -qq; echo '== Inst list of a simulated full-upgrade'; apt-get -s full-upgrade | grep '^Inst'; echo '== before'; uname -vr; dpkg-query -W -f '\${Package} \${Version}\n' $PKGS" > "$R/build/upgrade-before.txt" 2>&1
    "${SSH[@]}" 'ochna-update; echo exit=$?' > "$R/build/upgrade-run.txt" 2>&1
    "${SSH[@]}" 'systemctl reboot' || true
    sleep 40
    for _ in $(seq 1 60); do "${SSH[@]}" true 2>/dev/null && break; sleep 3; done
    "${SSH[@]}" "echo '== after'; uname -vr; cat /proc/cmdline; dpkg-query -W -f '\${Package} \${Version}\n' $PKGS; cat /etc/kernel/cmdline.d/*.conf 2>/dev/null; grep -h '^options' /boot/efi/loader/entries/ochna-*.conf; ls /boot/efi/ochna; echo '== splash (OCHNA-D6 criterion 8)'; echo \"initrd entries: \$(lsinitramfs /boot/initrd.img-6.18.65-ochna | grep -c ochna-splash)\"; cmp /boot/initrd.img-6.18.65-ochna /boot/efi/ochna/6.18.65-ochna/initrd.img && echo ESP-initrd-same; echo \"splash log lines this boot: \$(journalctl -b -k --no-pager | grep -c 'ochna-splash:')\"; journalctl -b -k --no-pager | grep -E 'ochna-splash: .*(by set_|handed over|exit after)' | cut -c1-200" > "$R/build/upgrade-after.txt" 2>&1
else
    INSTALL_CMD="install -m 0755 /tmp/cosmic-comp /usr/bin/cosmic-comp &&"
    "${SCP[@]}" "${BIN:-$R/build/src/cosmic-comp/target-quick/release/cosmic-comp}" root@127.0.0.1:/tmp/
fi
"${SSH[@]}" "systemctl stop cosmic-greeter; $INSTALL_CMD mkdir -p /etc/ochna && printf 'trace = on\nclose_fade_ms = 900\n' > /etc/ochna/transitions.conf && useradd -m -s /bin/bash -G video,audio,render ochna && echo 'ochna:$PW' | chpasswd && systemctl start cosmic-greeter && echo installed"
sleep 25
mon "$(python3 -c "
import sys
print('\n'.join('sendkey ' + {'-': 'minus'}.get(c, c) for c in sys.argv[1]))" "$PW")" "sendkey ret"
sleep 30
# A Terminal window on screen, as on the P50 in run 28.
"${SSH[@]}" "sudo -u ochna env XDG_RUNTIME_DIR=/run/user/\$(id -u ochna) WAYLAND_DISPLAY=wayland-1 setsid cosmic-term >/dev/null 2>&1 &" ; sleep 6
"${SSH[@]}" "uid=\$(id -u ochna); sudo -u ochna env XDG_RUNTIME_DIR=/run/user/\$uid WAYLAND_DISPLAY=wayland-1 cosmic-randr mode --scale 2 Virtual-1 1280 800; echo randr-rc=\$?"; sleep 4
mon "screendump $R/build/snap-before.ppm"
if [ "${UPGRADE:-0}" = 1 ]; then
    # What the packaged compositor and greeter did, for when the screen is black (P50-like failures show here first).
    "${SSH[@]}" "echo '== units'; systemctl is-active greetd cosmic-greeter; systemctl --failed --no-legend; echo '== processes'; pgrep -a cosmic-comp; pgrep -a cosmic-session; echo '== session user files'; ls -la /home/ochna/ochna-comp.log /var/lib/cosmic-greeter/ochna-comp.log /etc/ochna/transitions.conf 2>&1; echo '== greeter journal'; journalctl -b -u greetd -u cosmic-greeter --no-pager | tail -40; echo '== drm and gpu lines'; dmesg | grep -iE 'drm|virtio|gpu|simpledrm' | tail -25" > "$R/build/upgrade-diag.txt" 2>&1
fi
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
CHECK_FAILED=0
if [ "${UPGRADE:-0}" = 1 ]; then
    # The packaged build's login transitions too (greeter fade-in and out, Panel and Dock slide, fade to black):
    # the same per-step checks as anim-test.sh, on the traces of this boot.
    "${SCP[@]}" root@127.0.0.1:/var/lib/cosmic-greeter/ochna-comp.log "$R/build/snap-greeter.log" || echo "no greeter trace"
    python3 "$R/desktop/anim-log-summary.py" "$R/build/snap-greeter.log" "$R/build/snap-session.log" | grep -v '^  '
    python3 "$R/desktop/anim-log-summary.py" --check "$R/build/snap-greeter.log" "$R/build/snap-session.log" || CHECK_FAILED=1
fi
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
rc=$?
[ "$CHECK_FAILED" = 0 ] || rc=1
exit "$rc"
