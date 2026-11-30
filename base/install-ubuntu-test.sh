#!/usr/bin/env bash
# OCHNA-I1: SPEC 4c criterion 7: run ochna-install inside a running Ubuntu 26.04 VM onto its second disk.
# Usage: base/install-ubuntu-test.sh   (needs out/ochna-base.img.zst[.sha256], tools/ochna-install/target/release/ochna-install)
# Needs: $VM_DIR/ubuntu-26.04-server-cloudimg-amd64.img, genisoimage, qemu, OVMF, /dev/kvm, ~/.ssh/id_ed25519.pub
# Exit: 0 all checks pass | 1 a check failed | 2 setup problem
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
RAW="$ROOT/out/ochna-base.img.zst"
BIN="$ROOT/tools/ochna-install/target/release/ochna-install"
VM_DIR="${VM_DIR:-$HOME/vms/ochna33}"
BASE="$VM_DIR/ubuntu-26.04-server-cloudimg-amd64.img"
UDISK="$VM_DIR/ubu-sys.qcow2"
TARGET="$VM_DIR/ubu-target.qcow2"
SEED="$VM_DIR/ubu-seed.iso"
VARS="$VM_DIR/ubu-VARS.fd"
PID="$VM_DIR/ubu-qemu.pid"
PORT="${PORT:-2237}"
KEY="$HOME/.ssh/id_ed25519"
OVMF_CODE=/usr/share/OVMF/OVMF_CODE_4M.fd
OVMF_VARS=/usr/share/OVMF/OVMF_VARS_4M.fd
OPTS=(-q -i "$KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5)

log() { echo "base/install-ubuntu-test: $*"; }
die() { log "$1"; exit "${2:-1}"; }
fail=0
pass() { log "PASS $1"; }
bad() { log "FAIL $1"; fail=1; }
stop_vm() { [ -f "$PID" ] && kill "$(cat "$PID")" 2>/dev/null; sleep 2; rm -f "$PID"; }
wait_ssh() { for _ in $(seq 1 90); do ssh "${OPTS[@]}" -p "$PORT" "$1@127.0.0.1" true 2>/dev/null && return 0; sleep 4; done; return 1; }
trap stop_vm EXIT

for f in "$RAW" "$BIN" "$BASE" "$OVMF_CODE" "$KEY.pub"; do [ -f "$f" ] || die "missing $f" 2; done
rm -f "$UDISK" "$TARGET" "$SEED"
qemu-img create -q -f qcow2 -F qcow2 -b "$BASE" "$UDISK" 16G
qemu-img create -q -f qcow2 "$TARGET" 40G
TMP="$(mktemp -d)"
printf 'instance-id: ochna-inst\nlocal-hostname: ubuntu-host\n' > "$TMP/meta-data"
printf '#cloud-config\nusers:\n  - name: ubuntu\n    sudo: ALL=(ALL) NOPASSWD:ALL\n    shell: /bin/bash\n    ssh_authorized_keys:\n      - %s\n' "$(cat "$KEY.pub")" > "$TMP/user-data"
genisoimage -quiet -output "$SEED" -volid cidata -joliet -rock "$TMP/user-data" "$TMP/meta-data"
rm -f "$TMP/user-data" "$TMP/meta-data"; rmdir "$TMP"

log "boot Ubuntu with a blank second disk"
qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 \
    -drive "file=$UDISK,if=none,id=sys" -device "virtio-blk-pci,drive=sys,serial=ubuntusys" \
    -drive "file=$TARGET,if=none,id=tgt" -device "virtio-blk-pci,drive=tgt,serial=ochnatarget" \
    -drive "file=$SEED,if=virtio,media=cdrom" \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:"$PORT"-:22 \
    -display none -serial file:"$VM_DIR/ubu-serial.log" -daemonize -pidfile "$PID" || die "qemu failed" 2
wait_ssh ubuntu || die "Ubuntu VM not reachable" 2
U=(ssh "${OPTS[@]}" -p "$PORT" ubuntu@127.0.0.1)
"${U[@]}" 'cloud-init status --wait' >/dev/null 2>&1
scp "${OPTS[@]}" -P "$PORT" "$BIN" "$RAW" "$RAW.sha256" ubuntu@127.0.0.1: || die "copy failed" 2
"${U[@]}" 'sudo sfdisk -d /dev/disk/by-id/virtio-ubuntusys; sudo blkid -o export /dev/disk/by-id/virtio-ubuntusys-part*' > "$VM_DIR/ubu-before.txt" 2>&1

log "install from the running Ubuntu"
"${U[@]}" "printf 'virtio-ochnatarget\nvirtio-ochnatarget\nochna\ntest-pw-4c\ntest-pw-4c\nochna-from-ubuntu\n' | sudo ./ochna-install --image ochna-base.img.zst --keep-ssh" > "$VM_DIR/ubu-run.txt" 2>&1
rc=$?
tail -2 "$VM_DIR/ubu-run.txt"
[ "$rc" = 0 ] && pass "ochna-install exit 0 on Ubuntu" || bad "ochna-install exit $rc on Ubuntu (see $VM_DIR/ubu-run.txt)"
grep -q "virtio-ubuntusys.*REFUSED: in use" "$VM_DIR/ubu-run.txt" && pass "Ubuntu system disk listed as in use" || bad "Ubuntu system disk listed as in use"
"${U[@]}" 'sudo sfdisk -d /dev/disk/by-id/virtio-ubuntusys; sudo blkid -o export /dev/disk/by-id/virtio-ubuntusys-part*' > "$VM_DIR/ubu-after.txt" 2>&1
cmp -s "$VM_DIR/ubu-before.txt" "$VM_DIR/ubu-after.txt" && pass "Ubuntu system disk: partition table and filesystem IDs unchanged" || bad "Ubuntu system disk changed"
"${U[@]}" 'findmnt -no SOURCE / && systemctl is-system-running' > "$VM_DIR/ubu-state.txt" 2>&1
grep -qE '^(running|degraded)$' "$VM_DIR/ubu-state.txt" && pass "Ubuntu still running ($(tail -1 "$VM_DIR/ubu-state.txt"))" || bad "Ubuntu still running"
NEW_PU="$(sed -n 's/.*root PARTUUID \([0-9a-f-]*\).*/\1/p' "$VM_DIR/ubu-run.txt")"
"${U[@]}" 'sudo systemctl poweroff' >/dev/null 2>&1; sleep 8; stop_vm

log "boot the disk installed from Ubuntu"
cp "$OVMF_VARS" "$VARS"
qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 -machine q35 \
    -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE" -drive if=pflash,format=raw,file="$VARS" \
    -drive "file=$TARGET,if=none,id=tgt" -device "virtio-blk-pci,drive=tgt,serial=ochnatarget" \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:"$PORT"-:22 \
    -smbios type=11,value="io.systemd.credential:ssh.authorized_keys.root=$(cat "$KEY.pub")" \
    -display none -serial file:"$VM_DIR/ubu-serial-installed.log" -daemonize -pidfile "$PID" || die "qemu failed" 2
if wait_ssh root; then
    R=(ssh "${OPTS[@]}" -p "$PORT" root@127.0.0.1)
    "${R[@]}" "[ \"\$(blkid -s PARTUUID -o value \$(findmnt -no SOURCE /))\" = '$NEW_PU' ] && [ \"\$(hostname)\" = ochna-from-ubuntu ] && id -nG ochna | grep -qw sudo && ! grep -qw ochna.live /proc/cmdline" \
        && pass "installed disk boots: root $NEW_PU, hostname, user" || bad "installed disk state"
else
    bad "disk installed from Ubuntu boots (see $VM_DIR/ubu-serial-installed.log)"
fi
[ "$fail" = 0 ] && log "all checks passed" || log "some checks failed"
exit "$fail"
