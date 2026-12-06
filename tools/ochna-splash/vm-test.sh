#!/usr/bin/env bash
# OCHNA-D6: slice 1 test in the VM started by vm.sh: install the binary and test unit, reboot, take a screendump
# every 0.2 s for 25 s, then print the splash journal and the kernel DRM lines of that boot.
# Usage: tools/ochna-splash/vm-test.sh   (VM already up: tools/ochna-splash/vm.sh start)
# Output: frames in ~/vms/ochna33/splash/current/frames/, mean brightness per frame on stdout (frames.txt).
set -euo pipefail
H=$(cd "$(dirname "$0")" && pwd)
RUN=$HOME/vms/ochna33/splash/current
KEY=$HOME/.ssh/id_ed25519
SCP=(scp -q -i "$KEY" -P 2236 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)
# A splash still running from the previous boot keeps the binary busy.
"$H/vm.sh" ssh 'systemctl stop ochna-splash-test.service 2>/dev/null; true'
"${SCP[@]}" "$H/target/release/ochna-splash" root@127.0.0.1:/usr/local/bin/ochna-splash
"${SCP[@]}" "$H/ochna-splash-test.service" root@127.0.0.1:/etc/systemd/system/ochna-splash-test.service
# INITRAMFS=1: also start the splash from the initramfs (hook, init-top, init-bottom), rebuild the initrd and copy
# it to the ESP entry the VM boots (/boot/efi/ochna/<kernel>/initrd.img).
if [ "${INITRAMFS:-0}" = 1 ]; then
    "$H/vm.sh" ssh 'mkdir -p /etc/initramfs-tools/hooks /etc/initramfs-tools/scripts/init-top /etc/initramfs-tools/scripts/init-bottom'
    "${SCP[@]}" "$H/initramfs/hooks/ochna-splash" root@127.0.0.1:/etc/initramfs-tools/hooks/ochna-splash
    "${SCP[@]}" "$H/initramfs/scripts/init-top/ochna-splash" root@127.0.0.1:/etc/initramfs-tools/scripts/init-top/ochna-splash
    "${SCP[@]}" "$H/initramfs/scripts/init-bottom/ochna-splash" root@127.0.0.1:/etc/initramfs-tools/scripts/init-bottom/ochna-splash
    "$H/vm.sh" ssh 'k=$(uname -r); update-initramfs -u -k "$k" >/dev/null && lsinitramfs /boot/initrd.img-$k | grep -c ochna-splash && cp /boot/initrd.img-$k /boot/efi/ochna/$k/initrd.img && echo "initrd on ESP updated"'
fi
"$H/vm.sh" ssh 'mkdir -p /etc/systemd/system/cosmic-greeter.service.d'
# BACKDROP=1: also install ochna-backdrop and its drop-in the way p50-login.sh does, so the greeter unit writes
# /run/ochna/backdrop-WxH.ppm before `ochna-splash --release` runs (drop-ins run in file name order: backdrop first).
# The splash then takes the hide-the-bar branch instead of the fade-to-colour branch, as on the P50.
if [ "${BACKDROP:-0}" = 1 ]; then
    "${SCP[@]}" "$H/ochna-backdrop" root@127.0.0.1:/usr/local/bin/ochna-backdrop
    "${SCP[@]}" "$H/ochna-backdrop.conf" root@127.0.0.1:/etc/systemd/system/cosmic-greeter.service.d/ochna-backdrop.conf
    "$H/vm.sh" ssh 'chmod 0755 /usr/local/bin/ochna-backdrop'
fi
"${SCP[@]}" "$H/cosmic-greeter-splash.conf" root@127.0.0.1:/etc/systemd/system/cosmic-greeter.service.d/ochna-splash.conf
# HOLD_GREETER=<seconds>: a drop-in that sorts after ochna-splash.conf and sleeps before greetd starts, so the
# splash has no master and no compositor for that long: the frames show whether the bar still moves then.
# SPLASH_OFF=1: add ochna.splash=0 to the ESP entries first, to check that nothing of the splash starts.
if [ -n "${HOLD_GREETER:-}" ]; then
    "$H/vm.sh" ssh "printf '[Service]\nExecStartPre=/bin/sleep $HOLD_GREETER\n' > /etc/systemd/system/cosmic-greeter.service.d/zz-hold.conf"
fi
if [ "${SPLASH_OFF:-0}" = 1 ]; then
    "$H/vm.sh" ssh 'sed -i "/^options/ s/\$/ ochna.splash=0/" /boot/efi/loader/entries/ochna-*.conf && grep -h "^options" /boot/efi/loader/entries/ochna-*.conf'
fi
"$H/vm.sh" ssh 'systemctl daemon-reload && systemctl enable ochna-splash-test.service && systemctl reboot' || true
mkdir -p "$RUN/frames"
# ESC_AT="10,14": press Esc at these seconds after the reboot command (the splash's log view opens and closes), SPEC
# round 2 criterion 5. The monitor takes one client at a time; vm-frames.py connects once per frame, so this fits in.
if [ -n "${ESC_AT:-}" ]; then
    python3 -c "
import socket, sys, time
t0 = time.monotonic()
for at in sys.argv[2].split(','):
    time.sleep(max(0.0, float(at) - (time.monotonic() - t0)))
    s = socket.socket(socket.AF_UNIX)
    s.connect(sys.argv[1])
    s.sendall(b'sendkey esc\n')
    time.sleep(0.2)
    s.close()
" "$RUN/mon.sock" "$ESC_AT" &
fi
python3 "$H/vm-frames.py" "$RUN/mon.sock" "$RUN/frames" 25 0.2 "$RUN/serial.log" > "$RUN/frames.txt"
for _ in $(seq 1 40); do "$H/vm.sh" ssh true 2>/dev/null && break; sleep 3; done
echo "== primary planes while the splash runs (unit timeout 60 s)"
"$H/vm.sh" ssh 'for d in /sys/kernel/debug/dri/*/state; do echo "$d"; grep -A3 "^plane" "$d" | grep -E "^plane|crtc=|fb=|allocated"; done'
echo "== splash journal"
"$H/vm.sh" ssh 'journalctl -b -o short-monotonic -u ochna-splash-test.service --no-pager | tail -20'
echo "== ochna-splash lines in the kernel log (the initramfs start logs to /dev/kmsg)"
"$H/vm.sh" ssh 'journalctl -b -k -o short-monotonic --no-pager | grep "ochna-splash:" | head -60'
echo "== backdrop files and the greeter ExecStartPre order"
"$H/vm.sh" ssh 'ls -la /run/ochna 2>&1; systemctl show cosmic-greeter.service -p ExecStartPre | grep -o "path=[^ ;]*"; journalctl -b -u cosmic-greeter -o short-monotonic --no-pager | grep -E "ochna|release" | head -20' || true
echo "== kernel DRM"
"$H/vm.sh" ssh 'journalctl -b -k -o short-monotonic --no-pager | grep -E "simpledrm|virtio_gpu|Console: switching|fbcon" | head -12'
echo "== frames (time s, mean brightness, distinct from previous)"
cat "$RUN/frames.txt"
