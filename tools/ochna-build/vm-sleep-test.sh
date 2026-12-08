#!/usr/bin/env bash
# OCHNA-G7: sleep and wake the desktop in a VM and count the compositor's connector probes while a fake GPU sleeps.
# Usage: tools/ochna-build/vm-sleep-test.sh [cosmic-comp.deb]    VT=1 switches consoles like nvidia-sleep.sh does,
#        PMTEST=1 uses the kernel suspend test (S3 leaves the VM screen black, with the old compositor too).
# Needs the disk of vm-desktop.sh, KVM, OVMF, python3-pil. Exit 0 only when every check passes.
# The VM has no NVIDIA card: this checks the compositor's behaviour, not the driver hang itself.
set -uo pipefail
R=$(cd "$(dirname "$0")/../.." && pwd)
V=$HOME/vms/ochna33
KEY=$HOME/.ssh/id_ed25519
OPTS=(-q -i "$KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5)
SSH=(ssh "${OPTS[@]}" -p 2237 root@127.0.0.1)
PW="ochna-test-$(date +%s)"
W=$(mktemp -d)
bad=0
mon() { python3 - "$V/sleep.sock" "$@" <<'EOF'
import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); time.sleep(0.3)
for line in sys.argv[2:]:
    s.sendall((line + chr(10)).encode()); time.sleep(0.15)
time.sleep(0.8)
print(s.recv(65536).decode(errors="replace"))
EOF
}
shot() { mon "screendump $V/$1.ppm" >/dev/null; sleep 2
    python3 -c 'from PIL import Image, ImageStat; import sys
im = Image.open(sys.argv[1]).convert("L"); im.save(sys.argv[2]); print("%s mean brightness %d" % (sys.argv[3], ImageStat.Stat(im).mean[0]))' \
        "$V/$1.ppm" "$R/build/$1.png" "$1"; }
check() { if [ "$2" = 1 ]; then echo "PASS $1"; else echo "FAIL $1"; bad=1; fi; }

rm -f "$V/sleep.qcow2" "$V/sleep-vars.fd" "$V/sleep.sock" "$V/sleep.pid"
qemu-img create -q -f qcow2 -F qcow2 -b "$V/desktop.qcow2" "$V/sleep.qcow2"
cp /usr/share/OVMF/OVMF_VARS_4M.fd "$V/sleep-vars.fd"
qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 -machine q35 -global ICH9-LPC.disable_s3=0 \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file="$V/sleep-vars.fd" \
    -drive file="$V/sleep.qcow2",if=virtio -device virtio-vga -display none \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2237-:22 \
    -smbios type=11,value="io.systemd.credential:ssh.authorized_keys.root=$(cat "$KEY.pub")" \
    -monitor unix:"$V/sleep.sock",server,nowait -daemonize -pidfile "$V/sleep.pid"
trap 'kill "$(cat "$V/sleep.pid" 2>/dev/null)" 2>/dev/null; rm -rf "$W"' EXIT
for _ in $(seq 1 60); do "${SSH[@]}" true 2>/dev/null && break; sleep 3; done

# The fake GPU: a unit that runs where nvidia-suspend.service runs, and a system-sleep hook like the NVIDIA one.
cat > "$W/fake-gpu" <<'EOF'
#!/bin/sh
n() { grep -c MODE_GETCONNECTOR /root/comp.strace; }
case "$1" in
pre)
    a=$(n); from=$(wc -l < /root/comp.strace); udevadm trigger --action=change --subsystem-match=drm; sleep 3; b=$(n)
    logger -t fake-gpu "ioctls while asleep: $(tail -n +$((from + 1)) /root/comp.strace |
        grep -oE 'DRM_IOCTL_[A-Z0-9_]+' | sort | uniq -c | tr -s ' ' | tr '\n' ' ')"
    logger -t fake-gpu "probes while asleep: $((b - a))"
    [ -f /root/vt-mode ] && { fgconsole > /run/fake-vt; chvt 63; }
    ;;
post)
    [ -f /run/fake-vt ] && { chvt "$(cat /run/fake-vt)"; rm /run/fake-vt; }
    ;;
esac
exit 0
EOF
printf '%s\n' '[Unit]' 'Before=systemd-suspend.service' '[Service]' 'Type=oneshot' 'ExecStart=/usr/local/bin/fake-gpu pre' \
    '[Install]' 'WantedBy=systemd-suspend.service' > "$W/fake-gpu.service"
printf '%s\n' '#!/bin/sh' '[ "$1" = post ] && /usr/local/bin/fake-gpu post' 'exit 0' > "$W/fake-gpu-hook"
"${SSH[@]}" "mkdir -p /usr/lib/systemd/system-sleep"
scp "${OPTS[@]}" -P 2237 "$W/fake-gpu" root@127.0.0.1:/usr/local/bin/fake-gpu
scp "${OPTS[@]}" -P 2237 "$W/fake-gpu.service" root@127.0.0.1:/etc/systemd/system/
scp "${OPTS[@]}" -P 2237 "$W/fake-gpu-hook" root@127.0.0.1:/usr/lib/systemd/system-sleep/fake-gpu
if [ "$#" -gt 0 ]; then scp "${OPTS[@]}" -P 2237 "$1" root@127.0.0.1:/root/cosmic-comp.deb; fi
[ "${VT:-0}" = 1 ] && "${SSH[@]}" 'touch /root/vt-mode'
"${SSH[@]}" "chmod 755 /usr/local/bin/fake-gpu /usr/lib/systemd/system-sleep/fake-gpu; systemctl daemon-reload
    systemctl enable -q fake-gpu.service
    export DEBIAN_FRONTEND=noninteractive
    [ -f /root/cosmic-comp.deb ] && apt-get install -y -qq /root/cosmic-comp.deb >/dev/null 2>&1
    { command -v strace && command -v chvt; } >/dev/null || { apt-get update -qq && apt-get install -y -qq strace kbd >/dev/null 2>&1; }
    dpkg-query -W cosmic-comp
    useradd -m -s /bin/bash -G sudo,video,audio,render ochna && echo 'ochna:$PW' | chpasswd && systemctl restart cosmic-greeter"
sleep 25
keys=()
for ((i = 0; i < ${#PW}; i++)); do c=${PW:i:1}; [ "$c" = - ] && c=minus; keys+=("sendkey $c"); done
mon "${keys[@]}" "sendkey ret" >/dev/null
sleep 40
shot vm-sleep-before
pid=$("${SSH[@]}" 'pgrep -u ochna -x cosmic-comp | head -n1')
check "desktop session has a compositor" "$([ -n "$pid" ] && echo 1)"
"${SSH[@]}" "setsid strace -f -tt -e trace=ioctl -o /root/comp.strace -p $pid >/dev/null 2>&1 < /dev/null &
    sleep 2; udevadm trigger --action=change --subsystem-match=drm; sleep 3"
before=$("${SSH[@]}" 'grep -c MODE_GETCONNECTOR /root/comp.strace')
check "awake, a display event makes it probe ($before probes)" "$([ "${before:-0}" -gt 0 ] && echo 1)"

lock() { "${SSH[@]}" 'systemd-inhibit --list --no-pager | grep -c "cosmic-comp.*sleep.*delay"'; }
for cycle in 1 2; do
    echo "--- sleep $cycle"
    check "holds the delay lock before sleeping" "$([ "$(lock)" = 1 ] && echo 1)"
    if [ "${PMTEST:-0}" = 1 ]; then
        # The kernel's test mode suspends up to freezing the processes, waits 5 s and resumes by itself: the virtual GPU
        # keeps its state, so the screenshot after waking shows whether the picture came back.
        "${SSH[@]}" 'echo freezer > /sys/power/pm_test; systemctl suspend --no-block'
        sleep 30
        check "the kernel ran suspend cycle $cycle" "$([ "$("${SSH[@]}" 'journalctl -b -k | grep -c "PM: suspend exit"')" = "$cycle" ] && echo 1)"
    else
        "${SSH[@]}" 'systemctl suspend --no-block'
        state=""
        for _ in $(seq 1 30); do sleep 2; state=$(mon "info status"); echo "$state" | grep -q suspended && break; done
        check "the VM went to sleep" "$(echo "$state" | grep -q suspended && echo 1)"
        mon "system_wakeup" >/dev/null
        sleep 20
    fi
    asleep=$("${SSH[@]}" 'journalctl -b -t fake-gpu -o cat | tail -n1')
    check "no probe while asleep ($asleep)" "$([ "$asleep" = "probes while asleep: 0" ] && echo 1)"
    a=$("${SSH[@]}" 'grep -c MODE_GETCONNECTOR /root/comp.strace')
    "${SSH[@]}" 'udevadm trigger --action=change --subsystem-match=drm; sleep 3'
    b=$("${SSH[@]}" 'grep -c MODE_GETCONNECTOR /root/comp.strace')
    check "awake again, a display event makes it probe ($((b - a)) probes)" "$([ "$((b - a))" -gt 0 ] && echo 1)"
    check "holds the delay lock again after waking" "$([ "$(lock)" = 1 ] && echo 1)"
done
check "same compositor process survived" "$("${SSH[@]}" "kill -0 $pid && echo 1")"
mon "sendkey shift" >/dev/null
sleep 3
shot vm-sleep-after
"${SSH[@]}" 'echo "console after wake: $(cat /sys/class/tty/tty0/active)"; loginctl list-sessions --no-legend; systemctl is-system-running'
"${SSH[@]}" 'journalctl -b -o short-precise --no-pager | grep -E "display probing|Starting fake-gpu\.|fake-gpu\[|PM: suspend (entry|exit)|panicked|Unrecoverable" | cut -c1-170'
exit "$bad"
