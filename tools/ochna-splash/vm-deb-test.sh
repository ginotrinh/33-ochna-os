#!/usr/bin/env bash
# OCHNA-D6: test the ochna-splash package and how it reaches a machine through apt (SPEC stage 6 round 2 criterion 8),
# in the QEMU VM started by vm.sh on the desktop image.
# Usage: tools/ochna-splash/vm-deb-test.sh [hand]
#   hand: first install the test splash by hand (vm-test.sh with INITRAMFS=1 BACKDROP=1), so the package's postinst has
#   leftovers to remove, as on the P50.
# What it does: builds linux-ochna with OCHNA_BUILD=901 from the kernel debs of the version the VM runs, puts it and
# the ochna-splash deb in a flat local repository inside the VM (the only source apt sees), simulates and runs
# `apt-get full-upgrade` as ochna-update does, checks the result, reboots and records the screen and the splash log.
# Output: PASS or FAIL lines, build/vmdeb-*.txt is made by the caller (redirect stdout); frames in the run directory.
# Exit 1 when a check fails.
set -uo pipefail
H=$(cd "$(dirname "$0")" && pwd)
R=$(cd "$H/../.." && pwd)
RUN=$HOME/vms/ochna33/splash/current
KEY=$HOME/.ssh/id_ed25519
SCP=(scp -q -r -i "$KEY" -P 2236 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)
vm() { "$H/vm.sh" ssh "$@"; }
fail=0
check() { if vm "$2" >/dev/null 2>&1; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }

if [ "${1:-}" = hand ]; then
    BACKDROP=1 INITRAMFS=1 "$H/vm-test.sh" > "$R/build/vmdeb-hand-setup.txt" 2>&1 || { echo "hand install setup failed"; exit 1; }
    check "hand install: hook in /etc" "[ -f /etc/initramfs-tools/hooks/ochna-splash ] && [ -x /usr/local/bin/ochna-splash ]"
fi

KVER=$(vm "dpkg-query -W -f '\${Version}' linux-image-6.18.65-ochna")
KDIR=$(ls -d "$R"/build/kernel-*"${KVER#6.18.65-}"* 2>/dev/null | head -n1)
[ -n "$KDIR" ] || { echo "no saved kernel debs for $KVER under build/"; exit 1; }
SPLASH_DEB=$(ls "$R"/out/desktop/ochna-splash/ochna-splash_*_amd64.deb | tail -n1)
REPO="$R/tmp/vmrepo"
rm -rf "$REPO"
mkdir -p "$REPO"
"$R/packaging/release/build.sh" > /dev/null   # OCHNA-A007: linux-ochna depends on it
OCHNA_BUILD=901 "$R/packaging/linux-ochna/build.sh" "$KDIR" > /dev/null
cp "$R"/out/packaging/linux-ochna_"$KVER"+ochna901_amd64.deb "$R"/out/packaging/ochna-release_*.deb "$SPLASH_DEB" "$REPO/"
(cd "$REPO" && apt-ftparchive packages . > Packages && gzip -kf Packages)
vm "rm -rf /root/vmrepo /root/vmparts; mkdir -p /root/vmparts"
"${SCP[@]}" "$REPO" root@127.0.0.1:/root/vmrepo
vm "printf 'Types: deb\nURIs: file:///root/vmrepo\nSuites: ./\nTrusted: yes\n' > /root/vmparts/local.sources"
APT="-o Dir::Etc::sourcelist=/dev/null -o Dir::Etc::sourceparts=/root/vmparts"
vm "apt-get $APT update -qq 2>&1 | tail -3"
echo "== simulated full-upgrade (what ochna-update shows)"
vm "apt-get $APT -s full-upgrade | grep '^Inst'"
check "full-upgrade would install ochna-splash and upgrade linux-ochna" "apt-get $APT -s full-upgrade | grep -q '^Inst ochna-splash' && apt-get $APT -s full-upgrade | grep -q '^Inst linux-ochna'"
echo "== real full-upgrade"
vm "DEBIAN_FRONTEND=noninteractive apt-get $APT -y -o Dpkg::Options::=--force-confold full-upgrade 2>&1 | tail -25"
check "ochna-splash installed" "dpkg-query -W -f '\${Status}' ochna-splash | grep -q 'install ok installed'"
check "linux-ochna carries +ochna901" "dpkg-query -W -f '\${Version}' linux-ochna | grep -q '+ochna901'"
check "hand leftovers gone (etc hook, usr/local binaries, etc drop-ins)" "[ ! -e /etc/initramfs-tools/hooks/ochna-splash ] && [ ! -e /usr/local/bin/ochna-splash ] && [ ! -e /usr/local/bin/ochna-backdrop ] && [ ! -e /etc/systemd/system/cosmic-greeter.service.d/ochna-splash.conf ] && [ ! -e /etc/systemd/system/ochna-splash-test.service ]"
check "packaged files in place" "[ -x /usr/bin/ochna-splash ] && [ -x /usr/bin/ochna-backdrop ] && [ -f /usr/lib/systemd/system/cosmic-greeter.service.d/ochna-splash.conf ] && [ -f /usr/lib/systemd/system/cosmic-greeter.service.d/ochna-backdrop.conf ]"
check "initrd holds the splash (at least 3 entries)" "[ \$(lsinitramfs /boot/initrd.img-6.18.65-ochna | grep -c ochna-splash) -ge 3 ]"
check "ESP initrd is the rebuilt one" "cmp /boot/initrd.img-6.18.65-ochna /boot/efi/ochna/6.18.65-ochna/initrd.img"
check "drop-in order: backdrop before release" "systemctl show cosmic-greeter.service -p ExecStartPre | grep -o 'path=[^ ;]*' | tr '\n' ' ' | grep -q 'ochna-backdrop path=/usr/bin/ochna-splash'"

echo "== reboot and watch"
vm "systemctl reboot" || true
mkdir -p "$RUN/frames"
python3 "$H/vm-frames.py" "$RUN/mon.sock" "$RUN/frames" 25 0.2 "$RUN/serial.log" > "$RUN/frames.txt"
for _ in $(seq 1 40); do vm true 2>/dev/null && break; sleep 3; done
echo "== ochna-splash lines in the kernel log"
vm 'journalctl -b -k -o short-monotonic --no-pager | grep "ochna-splash:" | sed -E "s/^\[ *[0-9.]*\] ochna ochna-splash: //" | cut -c1-170'
check "the splash drew and was handed over" "journalctl -b -k --no-pager | grep -q 'splash handed over'"
check "no hand-installed splash left" "[ ! -e /usr/local/bin/ochna-splash ]"
echo "== package removal (apt takes linux-ochna with it: its Depends names the splash)"
vm "apt-get -s remove ochna-splash | grep '^Remv'"
vm "DEBIAN_FRONTEND=noninteractive apt-get -y remove ochna-splash 2>&1 | tail -3"
check "initrd without the splash after removal" "[ \$(lsinitramfs /boot/initrd.img-6.18.65-ochna | grep -c ochna-splash) -eq 0 ] && cmp /boot/initrd.img-6.18.65-ochna /boot/efi/ochna/6.18.65-ochna/initrd.img"
[ "$fail" = 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit "$fail"
