#!/usr/bin/env bash
# OCHNA-D6: test the L key of the boot menu (SPEC stage 6 round 2 criterion 5) in the QEMU VM started by
# tools/ochna-splash/vm.sh on the desktop image.
# Usage: tools/ochna-boot/vm-lkey-test.sh [normal]
#   (no argument) boot, press L at the menu: the kernel command line must have lost quiet, loglevel=, the cursor and
#   fbdev parameters and gained ochna.splash=0, and the splash must not have started.
#   normal: the same without pressing L (control): the P50-like parameters stay and the splash starts.
# What it does: installs the ochna-boot and ochna-splash debs of out/desktop, gives the ESP entries the quiet-boot parameters
# the P50 has (a drop-in in /etc/kernel/cmdline.d), reboots, sends the key through the monitor, and prints the
# command line the kernel got. Exit 1 when a check fails.
set -uo pipefail
H=$(cd "$(dirname "$0")" && pwd)
R=$(cd "$H/../.." && pwd)
RUN=$HOME/vms/ochna33/splash/current
KEY=$HOME/.ssh/id_ed25519
SCP=(scp -q -i "$KEY" -P 2236 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)
vm() { "$R/tools/ochna-splash/vm.sh" ssh "$@"; }
fail=0
check() { if vm "$2" >/dev/null 2>&1; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }

# BOOT_DEB and SPLASH_DEB name other files, e.g. the debs of a CI run (the desktop-ochna-extras artifact).
DEB=${BOOT_DEB:-$(ls "$R"/out/desktop/ochna-boot/ochna-boot_*_amd64.deb | tail -n1)}
"${SCP[@]}" "$DEB" root@127.0.0.1:/tmp/ochna-boot.deb
SPLASH_DEB=${SPLASH_DEB:-$(ls "$R"/out/desktop/ochna-splash/ochna-splash_*_amd64.deb | tail -n1)}
"${SCP[@]}" "$SPLASH_DEB" root@127.0.0.1:/tmp/ochna-splash.deb
vm "DEBIAN_FRONTEND=noninteractive apt-get install -y -qq /tmp/ochna-splash.deb /tmp/ochna-boot.deb 2>&1 | tail -2; mkdir -p /etc/kernel/cmdline.d; printf 'quiet loglevel=3 vt.global_cursor_default=0 drm_kms_helper.fbdev_emulation=0\n' > /etc/kernel/cmdline.d/50-splash.conf; /usr/lib/ochna/esp-sync"
echo "== entry options before the boot"
vm "grep -h '^options' /boot/efi/loader/entries/ochna-*.conf"
check "the entry has the quiet-boot parameters" "grep -h '^options' /boot/efi/loader/entries/ochna-*.conf | grep -q 'quiet loglevel=3'"
vm "systemctl reboot" || true
python3 -c "
import socket, sys, time
mode = sys.argv[2]
t0 = time.monotonic()
# Screendumps of the menu at 3, 4 and 5 s (build/lkey-menu-<s>.ppm), then the key every 2 s from 5 s to 15 s: the
# first one that reaches the menu boots the kernel, the others land in the kernel or the greeter and do nothing.
for at in [3, 4, 5, 7, 9, 11, 13, 15]:
    time.sleep(max(0.0, at - (time.monotonic() - t0)))
    s = socket.socket(socket.AF_UNIX)
    s.connect(sys.argv[1])
    if mode != 'normal' and at >= 5:
        s.sendall(b'sendkey l\n')
        time.sleep(0.3)
    if at <= 5 or at in (9, 13):
        # 3 to 5 s: the menu; 9 and 13 s: what the L boot shows (the text console and the log, SPEC criterion 5)
        s.sendall(('screendump ' + sys.argv[3] + '-' + str(at) + '.ppm\n').encode())
        time.sleep(0.4)
    s.close()
" "$RUN/mon.sock" "${1:-l}" "$R/build/lkey-menu"
for _ in $(seq 1 60); do vm true 2>/dev/null && break; sleep 3; done
echo "== kernel command line of this boot"
vm "cat /proc/cmdline"
if [ "${1:-l}" = normal ]; then
    check "control: quiet and loglevel=3 are still there" "grep -q 'quiet' /proc/cmdline && grep -q 'loglevel=3' /proc/cmdline"
    check "control: the splash started" "journalctl -b -k --no-pager | grep -q 'ochna-splash:'"
else
    check "L: quiet is gone" "! grep -qw 'quiet' /proc/cmdline"
    check "L: loglevel, cursor and fbdev parameters are gone" "! grep -Eq 'loglevel=|vt.global_cursor_default=|fbdev_emulation=' /proc/cmdline"
    check "L: ochna.splash=0 is there" "grep -qw 'ochna.splash=0' /proc/cmdline"
    check "L: no splash line in the kernel log" "! journalctl -b -k --no-pager | grep -q 'ochna-splash:'"
fi
[ "$fail" = 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit "$fail"
