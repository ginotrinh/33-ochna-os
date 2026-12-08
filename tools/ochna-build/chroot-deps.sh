#!/bin/sh
# OCHNA-G7: install the cosmic-comp build dependencies inside the throwaway root filesystem (run via chroot-run.sh).
# A user namespace maps only uid 0, so packages that give files to another owner need a root:root statoverride.
LOG=/w/tmp/chroot-apt.log
P="git ca-certificates build-essential devscripts equivs dpkg-dev debhelper just cargo rustc cmake pkg-config
libegl1-mesa-dev libfontconfig-dev libgbm-dev libinput-dev libpixman-1-dev libseat-dev libsystemd-dev libudev-dev
libwayland-dev libxcb1-dev libxkbcommon-dev libdisplay-info-dev"
dpkg-statoverride --list /var/cache/man >/dev/null 2>&1 || dpkg-statoverride --add root root 0755 /var/cache/man
{
    apt-get -f install -y -qq
    apt-get install -y -qq --no-install-recommends $P
} > "$LOG" 2>&1
echo "apt=$?"
grep -E "^E:|dpkg: error|error setting" "$LOG" | tail -n 6
missing=0
for p in $P; do
    dpkg -s "$p" 2>/dev/null | grep -q "^Status: install ok installed" || { echo "missing $p"; missing=1; }
done
exit "$missing"
