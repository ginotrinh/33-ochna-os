#!/usr/bin/env bash
# OCHNA-D6: run the whole `sudo ochna-splash-test` chain (SPEC round 2 criterion 5) in the QEMU VM started by vm.sh on
# the desktop image, the way the person at the P50 would: the only thing done by hand there is the L key at the menu,
# which this script sends through the QEMU monitor.
# Usage: tools/ochna-splash/vm-selftest.sh      (VM up: tools/ochna-splash/vm.sh start <desktop image>)
# Needs out/desktop/ochna-boot/*.deb and out/desktop/ochna-splash/*.deb (BOOT_DEB and SPLASH_DEB name others).
# Output: the report of the VM, and PASS or FAIL lines. Exit 1 when a check fails.
set -uo pipefail
H=$(cd "$(dirname "$0")" && pwd)
R=$(cd "$H/../.." && pwd)
RUN=$HOME/vms/ochna33/splash/current
KEY=$HOME/.ssh/id_ed25519
SCP=(scp -q -i "$KEY" -P 2236 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)
vm() { "$H/vm.sh" ssh "$@"; }
fail=0
check() { if vm "$2" >/dev/null 2>&1; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }
wait_up() { for _ in $(seq 1 90); do vm true 2>/dev/null && return 0; sleep 3; done; return 1; }
wait_down() { for _ in $(seq 1 90); do vm true 2>/dev/null || return 0; sleep 2; done; return 1; }

BOOT_DEB=${BOOT_DEB:-$(ls "$R"/out/desktop/ochna-boot/ochna-boot_*_amd64.deb | tail -n1)}
SPLASH_DEB=${SPLASH_DEB:-$(ls "$R"/out/desktop/ochna-splash/ochna-splash_*_amd64.deb | tail -n1)}
"${SCP[@]}" "$BOOT_DEB" root@127.0.0.1:/tmp/ochna-boot.deb
"${SCP[@]}" "$SPLASH_DEB" root@127.0.0.1:/tmp/ochna-splash.deb
vm "DEBIAN_FRONTEND=noninteractive apt-get install -y -qq /tmp/ochna-splash.deb /tmp/ochna-boot.deb 2>&1 | tail -2; mkdir -p /etc/kernel/cmdline.d; printf 'quiet loglevel=3 vt.global_cursor_default=0 drm_kms_helper.fbdev_emulation=0\n' > /etc/kernel/cmdline.d/50-splash.conf; /usr/lib/ochna/esp-sync"
# The VM reaches its greeter in about 5 s of splash, the P50 in about 8 s; a 4 s wait before the greeter gives the Esc boot
# the window it has on the P50 (the early unit starts about 2 s after the splash and presses 1.4 s and 2.9 s later).
vm "mkdir -p /etc/systemd/system/cosmic-greeter.service.d; printf '[Service]\nExecStartPre=/bin/sleep 4\n' > /etc/systemd/system/cosmic-greeter.service.d/zz-hold.conf; systemctl daemon-reload"
check "the test script is installed" "[ -x /usr/bin/ochna-splash-test ] && [ -f /usr/lib/systemd/system/ochna-splash-selftest.service ]"

echo "== start (as the person types it)"
vm "ochna-splash-test start" > "$R/build/selftest-start.txt" 2>&1 &
START_PID=$!
sleep 4
cat "$R/build/selftest-start.txt"
# The L key: the VM reboots after 20 s; send L every 2 s for a while once the menu can be up (the boot that follows
# the first L ignores the others, they land in the kernel).
wait_down || { echo "FAIL the VM did not reboot"; exit 1; }
python3 -c "
import socket, sys, time
t0 = time.monotonic()
for at in range(6, 20, 2):
    time.sleep(max(0.0, at - (time.monotonic() - t0)))
    s = socket.socket(socket.AF_UNIX)
    s.connect(sys.argv[1])
    s.sendall(b'sendkey l\n')
    time.sleep(0.3)
    s.close()
" "$RUN/mon.sock"
wait "$START_PID" 2>/dev/null
wait_up || { echo "FAIL no ssh after the L boot"; exit 1; }
echo "== L boot is up; the test arms the Esc boot by itself"
# After the L check the VM reboots by itself (25 s sleep + 25 s countdown) and later reaches stage done.
wait_down || { echo "FAIL no second reboot"; exit 1; }
wait_up || { echo "FAIL no ssh after the Esc boot"; exit 1; }
for _ in $(seq 1 40); do [ "$(vm 'cat /var/lib/ochna-splash-test/stage 2>/dev/null')" = done ] && break; sleep 5; done
echo "== report of the VM"
vm "ochna-splash-test status" | cut -c1-200
check "stage is done" "[ \"\$(cat /var/lib/ochna-splash-test/stage)\" = done ]"
check "L key result is PASS" "grep -q 'RESULT L key: PASS' /var/lib/ochna-splash-test/report.txt"
check "Esc key result is PASS" "grep -q 'RESULT Esc key: PASS' /var/lib/ochna-splash-test/report.txt"
check "debug log switched off again" "! grep -h '^options' /boot/efi/loader/entries/ochna-*.conf | grep -q drm.debug && [ ! -e /etc/kernel/cmdline.d/90-debug.conf ]"
check "units disabled again" "! systemctl is-enabled ochna-splash-selftest.service >/dev/null 2>&1"
[ "$fail" = 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit "$fail"
