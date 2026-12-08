#!/usr/bin/env bash
# OCHNA-G7: test tools/ochna-data/ochna-data in QEMU with a second disk that stands for Ubuntu's /home partition.
# Usage: tools/ochna-data/vm-test.sh <desktop qcow2>
# Checks: setup refuses a folder with files and a wrong owner (fstab untouched); setup and check pass; the mounts come
# back after a reboot and the greeter still starts; the machine boots without the disk (nofail); remove cleans up.
# Output: PASS or FAIL lines, exit 1 on any FAIL. The data disk is a new file under ~/vms/ochna33/data/.
set -uo pipefail
H=$(cd "$(dirname "$0")" && pwd)
R=$(cd "$H/../.." && pwd)
VM=$R/tools/ochna-splash/vm.sh
IMAGE=${1:?desktop qcow2}
KEY=$HOME/.ssh/id_ed25519
SCP=(scp -q -i "$KEY" -P 2236 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)
UUID=11111111-2222-3333-4444-555555555555
vm() { "$VM" ssh "$@"; }
fail=0
check() { if vm "$2" >/dev/null 2>&1; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }
reboot_vm() {
    local old new
    old=$(vm cat /proc/sys/kernel/random/boot_id)
    vm 'systemctl reboot' 2>/dev/null
    for _ in $(seq 1 60); do
        sleep 3
        new=$(vm cat /proc/sys/kernel/random/boot_id 2>/dev/null) && [ -n "$new" ] && [ "$new" != "$old" ] && return 0
    done
    return 1
}

D=$HOME/vms/ochna33/data
mkdir -p "$D"
tree=$(mktemp -d "$D/tree.XXXXXX")
mkdir -p "$tree/gino/Desktop/projects/0-gaos" "$tree/gino/Desktop/projects/33-ochna-os"
git init -q "$tree/gino/Desktop/projects/0-gaos"
git -C "$tree/gino/Desktop/projects/0-gaos" -c user.name=t -c user.email=t@t commit -q --allow-empty -m "seed commit"
disk=$tree.img
truncate -s 512M "$disk"
# -d copies the tree with its owner (uid 1000 here, as on Ubuntu).
mkfs.ext4 -q -U "$UUID" -d "$tree" "$disk"

"$VM" stop >/dev/null 2>&1
VM_EXTRA="-drive file=$disk,format=raw,if=virtio" "$VM" start "$IMAGE" | tail -n1
"${SCP[@]}" "$H/ochna-data" root@127.0.0.1:/root/ochna-data
vm 'command -v git >/dev/null || { apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq git; } >/dev/null 2>&1'
vm 'id gino >/dev/null 2>&1 || { getent passwd 1000 >/dev/null && echo "uid 1000 is taken by $(getent passwd 1000 | cut -d: -f1)"; useradd -m -u 1000 gino; }'
check "test user gino is uid 1000" '[ "$(id -u gino)" = 1000 ]'
run="OCHNA_DATA_UUID=$UUID SUDO_USER=gino sh /root/ochna-data"

vm 'cp /etc/fstab /root/fstab.orig 2>/dev/null || : > /root/fstab.orig'
vm 'install -d -o gino -g gino /home/gino/Desktop/projects && echo keep > /home/gino/Desktop/projects/mine.txt'
check "setup refuses a folder that has files" "! $run setup"
check "refused: fstab unchanged and nothing mounted" '! grep -q ochna-data /etc/fstab 2>/dev/null && ! mountpoint -q /mnt/ubuntu-home && grep -q keep /home/gino/Desktop/projects/mine.txt'
vm 'rm /home/gino/Desktop/projects/mine.txt'
vm 'useradd -m -u 1555 other'
check "setup refuses when the folder belongs to another uid" "mkdir -p /tmp/x && mount /dev/disk/by-uuid/$UUID /tmp/x && cp -a /tmp/x/gino /tmp/x/other && umount /tmp/x && ! OCHNA_DATA_UUID=$UUID SUDO_USER=other sh /root/ochna-data setup"

check "setup passes" "$run setup"
check "check passes as the user" "su gino -c 'OCHNA_DATA_UUID=$UUID sh /dev/stdin check' < /root/ochna-data"
check "the commit is on the data disk, owned by gino" '[ "$(stat -c %u /home/gino/Desktop/projects/33-ochna-os/build/p50-run36-data.txt)" = 1000 ]'
check "setup a second time changes nothing" "$run setup && [ \$(grep -c ochna-data /etc/fstab) = 2 ]"
reboot_vm || { echo "FAIL no SSH after reboot"; fail=1; }
sleep 15
check "after a reboot both mounts are there" 'mountpoint -q /mnt/ubuntu-home && mountpoint -q /home/gino/Desktop/projects && [ -f /home/gino/Desktop/projects/33-ochna-os/build/p50-run36-data.txt ]'
check "the greeter is active with the mounts" 'systemctl is-active cosmic-greeter'
echo "mount units: $(vm 'systemd-analyze blame --no-pager 2>/dev/null | grep -E "ubuntu|projects" | tr "\n" " "')"

# Boot again without the data disk: nofail must let the machine come up.
vm 'systemctl poweroff' 2>/dev/null
sleep 12
overlay=$(readlink -f "$HOME/vms/ochna33/splash/current")/disk.qcow2
"$VM" stop >/dev/null 2>&1
if "$VM" start "$overlay" | tail -n1; then
    sleep 15
    check "boots without the data disk, greeter active" 'systemctl is-active cosmic-greeter && ! mountpoint -q /mnt/ubuntu-home'
    check "remove cleans fstab" 'SUDO_USER=gino sh /root/ochna-data remove && ! grep -q ochna-data /etc/fstab'
    check "fstab is back to the original" 'cmp -s /etc/fstab /root/fstab.orig'
else
    echo "FAIL the VM did not boot without the data disk"; fail=1
fi
"$VM" stop >/dev/null 2>&1
[ "$fail" = 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit "$fail"
