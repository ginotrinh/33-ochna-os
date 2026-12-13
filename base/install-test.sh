#!/usr/bin/env bash
# OCHNA-I1: test ochna-install in QEMU (SPEC 4c criteria 2 to 5): live VM installs onto a blank virtual disk.
# Usage: base/install-test.sh   (needs out/ochna-base.qcow2, out/ochna-base.img.zst[.sha256]; INSTALL_DEB=<deb> if the image lacks ochna-install)
# Needs: qemu-system-x86_64, OVMF, /dev/kvm, ~/.ssh/id_ed25519.pub; root access to the VMs by systemd credential, as in base/vm-test.sh
# Exit: 0 all checks pass | 1 a check failed | 2 setup problem
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
LIVE_IMG="$ROOT/out/ochna-base.qcow2"
RAW="$ROOT/out/ochna-base.img.zst"
VM_DIR="${VM_DIR:-$HOME/vms/ochna33}"
LIVE="$VM_DIR/inst-live.qcow2"
TARGET="$VM_DIR/inst-target.qcow2"
VARS="$VM_DIR/inst-VARS.fd"
PID="$VM_DIR/inst-qemu.pid"
PORT="${PORT:-2236}"
KEY="$HOME/.ssh/id_ed25519"
OVMF_CODE=/usr/share/OVMF/OVMF_CODE_4M.fd
OVMF_VARS=/usr/share/OVMF/OVMF_VARS_4M.fd
SSH=(ssh -q -i "$KEY" -p "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 root@127.0.0.1)
SCP=(scp -q -i "$KEY" -P "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)

log() { echo "base/install-test: $*"; }
die() { log "$1"; exit "${2:-1}"; }
fail=0
pass() { log "PASS $1"; }
bad() { log "FAIL $1"; fail=1; }
check() { if "${SSH[@]}" "$2" >/dev/null 2>&1; then pass "$1"; else bad "$1"; fi; }

for f in "$LIVE_IMG" "$RAW" "$OVMF_CODE" "$KEY.pub"; do [ -f "$f" ] || die "missing $f" 2; done
mkdir -p "$VM_DIR"

# OCHNA-I2: a unit passed by SMBIOS credential prints the TCP listeners to the serial console after each boot,
# so a system with SSH off can be inspected without logging in to it
cred() { printf 'type=11,value=io.systemd.credential.binary:%s=%s' "$1" "$(printf '%b' "$2" | base64 | tr -d '\n')"; }
PROBE_UNIT='[Unit]\nDefaultDependencies=no\nAfter=multi-user.target\n[Service]\nType=oneshot\nExecStart=/bin/sh -c "sleep 20; { echo OCHNA-PROBE-BEGIN; ss -Hltn; echo OCHNA-PROBE-END; } >/dev/ttyS0; sync"\n'
# wait_probe <boot name>: the probe of that boot has finished
wait_probe() { for _ in $(seq 1 90); do grep -q OCHNA-PROBE-END "$VM_DIR/inst-serial-$1.log" 2>/dev/null && return 0; sleep 4; done; return 1; }
# listens_22 <boot name>: the probe saw a listener on TCP port 22
listens_22() { sed -n '/OCHNA-PROBE-BEGIN/,/OCHNA-PROBE-END/p' "$VM_DIR/inst-serial-$1.log" | grep -qE ':22[[:space:]]'; }

stop_vm() { [ -f "$PID" ] && kill "$(cat "$PID")" 2>/dev/null; sleep 2; rm -f "$PID"; }
# OCHNA-I1: start a VM with the given -drive arguments; disks get serials so /dev/disk/by-id has names
launch() {
    local name="$1"; shift
    stop_vm
    cp "$OVMF_VARS" "$VARS"
    qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 -machine q35 \
        -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE" \
        -drive if=pflash,format=raw,file="$VARS" \
        "$@" \
        -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:"$PORT"-:22 \
        -smbios type=11,value="io.systemd.credential:ssh.authorized_keys.root=$(cat "$KEY.pub")" \
        -smbios "$(cred systemd.extra-unit.ochna-probe.service "$PROBE_UNIT")" \
        -smbios "$(cred systemd.unit-dropin.multi-user.target '[Unit]\nWants=ochna-probe.service\n')" \
        -display none -serial file:"$VM_DIR/inst-serial-$name.log" \
        -daemonize -pidfile "$PID"
}
# OCHNA-I1: start a VM and wait until root can log in over SSH
boot() {
    launch "$@" || return 1
    for _ in $(seq 1 90); do "${SSH[@]}" true 2>/dev/null && return 0; sleep 4; done
    return 1
}
trap stop_vm EXIT

rm -f "$LIVE" "$TARGET"
qemu-img create -q -f qcow2 -F qcow2 -b "$LIVE_IMG" "$LIVE"
qemu-img create -q -f qcow2 "$TARGET" "${TARGET_GB:-40}G"
LIVE_DRV=(-drive "file=$LIVE,if=none,id=live" -device "virtio-blk-pci,drive=live,serial=ochnalive")
TGT_DRV=(-drive "file=$TARGET,if=none,id=tgt" -device "virtio-blk-pci,drive=tgt,serial=ochnatarget")

log "boot live VM with a blank target disk"
boot live "${LIVE_DRV[@]}" "${TGT_DRV[@]}" || die "live VM not reachable, see $VM_DIR/inst-serial-live.log" 2
"${SCP[@]}" "$RAW" root@127.0.0.1:/root/ || die "copy image failed" 2
[ -f "$RAW.sha256" ] && "${SCP[@]}" "$RAW.sha256" root@127.0.0.1:/root/
if [ -n "${INSTALL_DEB:-}" ]; then
    # OCHNA-I1: dependencies (fdisk) come from the archive, so the lists are needed first
    "${SCP[@]}" "$INSTALL_DEB" root@127.0.0.1:/root/ && "${SSH[@]}" "apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --allow-downgrades /root/$(basename "$INSTALL_DEB") >/dev/null && dpkg-query -W ochna-install" || log "installing $INSTALL_DEB failed"
fi
check "ochna-install present" "command -v ochna-install"
# OCHNA-I1: script(1) comes from bsdutils, not in the image
"${SSH[@]}" "command -v script >/dev/null || { apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq bsdutils >/dev/null; }; command -v script" || log "installing bsdutils failed"
IMG=/root/$(basename "$RAW")

# OCHNA-I1: criterion 2, refusals write nothing
"${SSH[@]}" "ochna-install --image $IMG --disk /dev/disk/by-id/virtio-ochnalive </dev/null" >/dev/null 2>&1
[ $? = 2 ] && pass "live system disk refused (exit 2)" || bad "live system disk refused"
"${SSH[@]}" "printf 'wrong-name\n' | ochna-install --image $IMG --disk /dev/disk/by-id/virtio-ochnatarget --user ochna --hostname ochna-vm" >/dev/null 2>&1
[ $? = 2 ] && pass "wrong confirmation refused (exit 2)" || bad "wrong confirmation refused"
# OCHNA-A005: an unknown time zone is refused before anything is written.
# BUG: the installer had no time zone option and left the installed system on UTC.
# FIX: this refusal case, a seventh answer for the install, and a check on the installed boot.
# WHY: the unit tests do not cover the prompt order or the booted system.
"${SSH[@]}" "printf 'virtio-ochnatarget\ntest-pw-4c\ntest-pw-4c\n' | ochna-install --image $IMG --disk /dev/disk/by-id/virtio-ochnatarget --user ochna --hostname ochna-vm --timezone Mars/Base" > "$VM_DIR/inst-zone.txt" 2>&1
[ $? = 2 ] && grep -q 'invalid time zone' "$VM_DIR/inst-zone.txt" && pass "unknown time zone refused (exit 2)" || bad "unknown time zone refused"
check "target untouched after refusals" "! blkid -p /dev/disk/by-id/virtio-ochnatarget"
"${SSH[@]}" "ochna-install --image $IMG </dev/null" > "$VM_DIR/inst-list.txt" 2>&1
grep -q "virtio-ochnalive.*REFUSED: in use" "$VM_DIR/inst-list.txt" && pass "disk list marks the live disk in use" || bad "disk list marks the live disk in use"
grep -q "virtio-ochnatarget.*can be erased" "$VM_DIR/inst-list.txt" && pass "disk list offers the target" || bad "disk list offers the target"

log "install onto the target disk"
# OCHNA-I1: run under script(1) as the project rule logs sudo commands: stdin is a terminal, the typescript must not hold the password
# OCHNA-I1: answers paced like typing; bytes written before a prompt are echoed by the terminal before echo can be turned off
"${SSH[@]}" "{ sleep 30; for a in virtio-ochnatarget virtio-ochnatarget ochna test-pw-4c test-pw-4c ochna-vm Asia/Ho_Chi_Minh; do printf '%s\n' \"\$a\"; sleep 2; done; } | script -q -e -c 'ochna-install --image $IMG' /root/install.typescript" > "$VM_DIR/inst-run.txt" 2>&1
rc=$?
tail -3 "$VM_DIR/inst-run.txt"
[ "$rc" = 0 ] && pass "ochna-install exit 0" || bad "ochna-install exit $rc (see $VM_DIR/inst-run.txt)"
check "password not in the script(1) log or on screen" "grep -q 'Password again' /root/install.typescript && ! grep -q 'test-pw-4c' /root/install.typescript"
grep -q 'test-pw-4c' "$VM_DIR/inst-run.txt" && bad "password echoed to the terminal output" || pass "password not echoed to the terminal output"
grep -q "It contains: no filesystems" "$VM_DIR/inst-run.txt" && pass "confirmation shows what the target holds" || bad "confirmation shows what the target holds"
NEW_PU="$(sed -n 's/.*root PARTUUID \([0-9a-f-]*\).*/\1/p' "$VM_DIR/inst-run.txt")"
# OCHNA-I2: SSH is off on the installed system by default; the test turns it back on only to reach the VM
check "installed system has ssh.socket and ssh.service disabled" "mkdir -p /mnt/t && mount /dev/disk/by-id/virtio-ochnatarget-part2 /mnt/t && [ \"\$(systemctl --root=/mnt/t is-enabled ssh.socket)\" = disabled ] && ! systemctl --root=/mnt/t is-enabled --quiet ssh.service"
"${SSH[@]}" "umount /mnt/t" || log "unmounting the target failed"
"${SSH[@]}" 'systemctl poweroff' >/dev/null 2>&1; sleep 8

# OCHNA-I2: the booted system, untouched by the test, must not listen on port 22
log "boot the installed disk with SSH as installed"
if launch quiet "${TGT_DRV[@]}" && wait_probe quiet; then
    listens_22 quiet && bad "booted system listens on port 22" || pass "booted system does not listen on port 22"
else
    bad "no probe output from the installed system (see $VM_DIR/inst-serial-quiet.log)"
fi

# OCHNA-I2: both disks carry an ESP now, so the live disk is named as the one to boot
boot live -drive "file=$LIVE,if=none,id=live" -device "virtio-blk-pci,drive=live,serial=ochnalive,bootindex=0" \
    -drive "file=$TARGET,if=none,id=tgt" -device "virtio-blk-pci,drive=tgt,serial=ochnatarget,bootindex=1" \
    || die "live VM not reachable on the second boot" 2
"${SSH[@]}" "mkdir -p /mnt/t && mount /dev/disk/by-id/virtio-ochnatarget-part2 /mnt/t && systemctl --root=/mnt/t enable --quiet ssh.socket && umount /mnt/t" || log "re-enabling SSH for the test failed"
"${SSH[@]}" 'systemctl poweroff' >/dev/null 2>&1; sleep 8

# OCHNA-I1: criterion 3, installed disk alone
log "boot the installed disk alone"
if boot installed "${TGT_DRV[@]}"; then
    # OCHNA-I2: positive control, the same probe must see port 22 once SSH is enabled
    wait_probe installed && listens_22 installed && pass "probe sees port 22 when SSH is enabled" || bad "probe does not see port 22"
    check "root is the installed partition ($NEW_PU)" "findmnt -no SOURCE / | grep -q /dev/vda2 && blkid -s PARTUUID -o value /dev/vda2 | grep -qx '$NEW_PU'"
    check "no ochna.live on the installed system" "! grep -qw ochna.live /proc/cmdline"
    check "no serial console on the installed system" "! grep -q 'console=ttyS' /proc/cmdline /etc/kernel/cmdline"
    check "hostname ochna-vm" "[ \"\$(hostname)\" = ochna-vm ]"
    # OCHNA-A005: the answer given at install time is the zone of the booted system
    check "time zone Asia/Ho_Chi_Minh" "[ \"\$(readlink /etc/localtime)\" = ../usr/share/zoneinfo/Asia/Ho_Chi_Minh ] && [ \"\$(date +%z)\" = +0700 ]"
    check "user ochna in group sudo" "id -nG ochna | grep -qw sudo"
    check "root fills the disk (> 35 GB)" "[ \$(df -B1G --output=size / | tail -1) -gt 35 ]"
    check "fstab and ESP entries use the new PARTUUID" "grep -q '$NEW_PU' /etc/fstab && grep -q '$NEW_PU' /boot/efi/loader/entries/*.conf"
    check "greeter active" "systemctl is-active cosmic-greeter || systemctl is-active display-manager"
    # OCHNA-I1: criterion 6, four newer kernels installed: ESP keeps the newest 3 and the running one
    [ -n "${ESP_SYNC:-}" ] && "${SCP[@]}" "$ESP_SYNC" root@127.0.0.1:/usr/lib/ochna/esp-sync
    "${SSH[@]}" 'k=$(uname -r); for v in 9.9.1 9.9.2 9.9.3 9.9.4; do cp /boot/vmlinuz-$k /boot/vmlinuz-$v-ochna; cp /boot/initrd.img-$k /boot/initrd.img-$v-ochna; done
        /usr/lib/ochna/esp-sync >/dev/null; ls /boot/efi/loader/entries | sort | tr "\n" " "; echo; grep default /boot/efi/loader/loader.conf; du -sh /boot/efi/ochna/$k | cut -f1; df -h --output=used,size /boot/efi | tail -1
        rm -f /boot/vmlinuz-9.9.*-ochna /boot/initrd.img-9.9.*-ochna; /usr/lib/ochna/esp-sync >/dev/null; ls /boot/efi/loader/entries | tr "\n" " "' > "$VM_DIR/inst-esp.txt" 2>&1
    cat "$VM_DIR/inst-esp.txt"
    run_k="$("${SSH[@]}" uname -r)"
    if sed -n 1p "$VM_DIR/inst-esp.txt" | grep -q "ochna-$run_k.conf ochna-9.9.2-ochna.conf ochna-9.9.3-ochna.conf ochna-9.9.4-ochna.conf" \
        && sed -n 2p "$VM_DIR/inst-esp.txt" | grep -q "default ochna-9.9.4-ochna.conf" \
        && sed -n 5p "$VM_DIR/inst-esp.txt" | grep -q "ochna-$run_k.conf" && ! sed -n 5p "$VM_DIR/inst-esp.txt" | grep -q 9.9; then
        pass "ESP keeps 3 newest and the running kernel, drops the rest, cleans up after removal"
    else
        bad "ESP kernel limit"
    fi
    "${SSH[@]}" 'ochna-update >/tmp/u.log 2>&1; echo $?' > "$VM_DIR/inst-update.txt" 2>&1
    case "$(tail -1 "$VM_DIR/inst-update.txt")" in 0|3) pass "ochna-update exit $(tail -1 "$VM_DIR/inst-update.txt")" ;; *) bad "ochna-update exit $(tail -1 "$VM_DIR/inst-update.txt")" ;; esac
    "${SSH[@]}" 'systemctl poweroff' >/dev/null 2>&1; sleep 8
else
    bad "installed disk boots (see $VM_DIR/inst-serial-installed.log)"
fi

# OCHNA-I1: criterion 4, live disk still attached, firmware boots the installed disk first
log "boot the installed disk with the live disk attached"
TGT_FIRST=(-drive "file=$TARGET,if=none,id=tgt" -device "virtio-blk-pci,drive=tgt,serial=ochnatarget,bootindex=0")
LIVE_SECOND=(-drive "file=$LIVE,if=none,id=live" -device "virtio-blk-pci,drive=live,serial=ochnalive,bootindex=1")
if boot both "${TGT_FIRST[@]}" "${LIVE_SECOND[@]}"; then
    check "root is the installed disk, not the live disk" "[ \"\$(blkid -s PARTUUID -o value \$(findmnt -no SOURCE /))\" = '$NEW_PU' ] && readlink -f /dev/disk/by-id/virtio-ochnatarget-part2 | grep -qx \$(findmnt -no SOURCE /)"
else
    bad "installed disk boots with the live disk attached"
fi
[ "$fail" = 0 ] && log "all checks passed" || log "some checks failed"
exit "$fail"
