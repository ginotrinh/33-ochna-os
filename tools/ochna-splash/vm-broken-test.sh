#!/usr/bin/env bash
# OCHNA-D6: SPEC stage 6 round 2 criterion 7 in QEMU: with the boot splash broken on purpose the machine still reaches
# a visible greeter, and the log can be read afterwards.
# Usage: tools/ochna-splash/vm-broken-test.sh [scenario...]
#        (VM up on a desktop image: tools/ochna-splash/vm.sh start <desktop image>)
# Scenarios (default: all, in this order):
#   baseline   the splash package as it is
#   crash      the splash binary exits at once (a copy of /bin/false), in the initramfs and in the root
#   hang       the splash is stopped (SIGSTOP) right before the greeter starts, while it holds the screen
#   nobackdrop ochna-backdrop fails, so there is no backdrop file (the "missing theme" case; the art is in the binary)
#   nokms      nomodeset on the kernel command line: no real GPU driver, only the firmware framebuffer
# For each: reboot, wait, then report whether cosmic-greeter is active, whether cosmic-comp runs, the mean brightness of
# a screendump (build/splash-broken-<scenario>.png; look at it, a number alone does not prove a greeter), and the
# splash lines of the boot. PASS needs: greeter active, cosmic-comp running, screen not black.
# SPLASH_DEB names the package (default: newest out/desktop/ochna-splash/*.deb).
set -uo pipefail
H=$(cd "$(dirname "$0")" && pwd)
R=$(cd "$H/../.." && pwd)
KEY=$HOME/.ssh/id_ed25519
SCP=(scp -q -i "$KEY" -P 2236 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)
vm() { "$H/vm.sh" ssh "$@"; }
SPLASH_DEB=${SPLASH_DEB:-$(ls -t "$R"/out/desktop/ochna-splash/ochna-splash_*_amd64.deb | head -n1)}
fail=0

wait_up() { for _ in $(seq 1 90); do vm true 2>/dev/null && return 0; sleep 3; done; return 1; }
reboot_vm() {
    local old
    old=$(vm cat /proc/sys/kernel/random/boot_id)
    vm 'systemctl reboot' 2>/dev/null
    for _ in $(seq 1 60); do
        sleep 3
        new=$(vm cat /proc/sys/kernel/random/boot_id 2>/dev/null) && [ -n "$new" ] && [ "$new" != "$old" ] && return 0
    done
    return 1
}
sync_initrd() { vm 'update-initramfs -u -k all >/dev/null 2>&1; /usr/lib/ochna/esp-sync >/dev/null 2>&1'; }

BOOT_DEB=${BOOT_DEB:-$(ls -t "$R"/out/desktop/ochna-boot/ochna-boot_*_amd64.deb | head -n1)}
echo "== install $(basename "$SPLASH_DEB") and $(basename "$BOOT_DEB")"
"${SCP[@]}" "$SPLASH_DEB" root@127.0.0.1:/tmp/ochna-splash.deb
# ochna-boot brings the current esp-sync, which reads /etc/kernel/cmdline.d; without it the VM boots without the
# production parameters (quiet, fbdev_emulation=0) and the scenarios prove nothing about a real boot.
"${SCP[@]}" "$BOOT_DEB" root@127.0.0.1:/tmp/ochna-boot.deb
vm "DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --reinstall /tmp/ochna-splash.deb /tmp/ochna-boot.deb 2>&1 | tail -1; mkdir -p /etc/kernel/cmdline.d; printf 'quiet loglevel=3 vt.global_cursor_default=0 drm_kms_helper.fbdev_emulation=0\n' > /etc/kernel/cmdline.d/50-splash.conf; /usr/lib/ochna/esp-sync >/dev/null 2>&1"

apply() {
    case "$1" in
        baseline) : ;;
        crash) vm 'cp -a /usr/bin/ochna-splash /root/ochna-splash.good && cp /bin/false /usr/bin/ochna-splash' && sync_initrd ;;
        hang)
            vm 'mkdir -p /etc/systemd/system/cosmic-greeter.service.d && printf "#!/bin/sh\npid=\$(cat /run/ochna-splash.pid) && kill -STOP \"\$pid\" && echo \"broken-test: stopped splash pid \$pid\" > /dev/kmsg\n" > /usr/local/sbin/stop-splash && chmod +x /usr/local/sbin/stop-splash && printf "[Service]\nExecStartPre=-/usr/local/sbin/stop-splash\n" > /etc/systemd/system/cosmic-greeter.service.d/aa-break.conf && systemctl daemon-reload' ;;
        nobackdrop) vm 'cp -a /usr/bin/ochna-backdrop /root/ochna-backdrop.good && cp /bin/false /usr/bin/ochna-backdrop && rm -f /var/lib/ochna/backdrop-*' ;;
        # The entry file is edited directly: an older image's esp-sync does not read /etc/kernel/cmdline.d.
        nokms) vm 'sed -i "/^options/ s/\$/ nomodeset/" /boot/efi/loader/entries/ochna-*.conf && grep -q nomodeset /boot/efi/loader/entries/ochna-*.conf' ;;
        *) echo "unknown scenario $1"; return 1 ;;
    esac
}

restore() {
    case "$1" in
        crash) vm 'cp -a /root/ochna-splash.good /usr/bin/ochna-splash' && sync_initrd ;;
        hang) vm 'rm -f /etc/systemd/system/cosmic-greeter.service.d/aa-break.conf /usr/local/sbin/stop-splash && systemctl daemon-reload' ;;
        nobackdrop) vm 'cp -a /root/ochna-backdrop.good /usr/bin/ochna-backdrop' ;;
        nokms) vm 'sed -i "s/ nomodeset//" /boot/efi/loader/entries/ochna-*.conf' ;;
    esac
}

for s in ${@:-baseline crash hang nobackdrop nokms}; do
    echo "== $s"
    apply "$s" || { echo "FAIL $s: could not set up"; fail=1; continue; }
    reboot_vm || { echo "FAIL $s: no SSH after reboot"; fail=1; continue; }
    # Long enough for the greeter on this VM (about 10 s) plus the splash's own limits (HANDOVER_WAIT 15 s).
    sleep 40
    greeter=$(vm 'systemctl is-active cosmic-greeter' 2>/dev/null)
    comp=$(vm 'pgrep -c -f cosmic-comp' 2>/dev/null)
    "$H/vm.sh" shot "broken-$s" >/dev/null 2>&1
    bright=$(python3 -c "from PIL import Image, ImageStat; import sys; print(round(ImageStat.Stat(Image.open(sys.argv[1]).convert('L')).mean[0]))" "$R/build/splash-broken-$s.png" 2>/dev/null || echo 0)
    echo "greeter=$greeter cosmic-comp=$comp brightness=$bright"
    vm 'echo "cmdline: $(cut -d" " -f3- /proc/cmdline)"; systemctl show cosmic-greeter -p ActiveEnterTimestampMonotonic; journalctl -b --no-pager | grep -E "ochna-splash|ochna-backdrop|broken-test|cosmic-comp.*([Mm]aster|ermission)" | cut -c1-170 | tail -n 12; echo "splash still alive: $(pgrep -c -x ochna-splash)"'
    if ! vm 'grep -qw drm_kms_helper.fbdev_emulation=0 /proc/cmdline'; then
        echo "FAIL $s: the boot did not use the production command line"; fail=1
    elif [ "$greeter" = active ] && [ "${comp:-0}" -ge 1 ] && [ "${bright:-0}" -ge 40 ]; then echo "PASS $s"; else echo "FAIL $s"; fail=1; fi
    restore "$s"
done
[ "$fail" = 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit "$fail"
