#!/usr/bin/env bash
# OCHNA-G8: the install-night backup, run as root in a QEMU VM on file-backed fake disks (never on a real disk).
# Usage: tools/ochna-backup/vm-night-test.sh      (exit 0 = every check passed)
# What it covers beyond test.sh: root-only things (foreign owners, security.* and trusted.* xattrs, a root-only directory),
# night.sh itself (freeze, mount by label and UUID, NTFS and exFAT destinations), the interactive gpg prompts typed through a
# pseudo terminal, and a restore of the archive. Needs out/ochna-base.qcow2, qemu, OVMF, /dev/kvm, ~/.ssh/id_ed25519.pub.
# Files: VM_DIR (default ~/vms/ochna33) night-*.
set -uo pipefail
H=$(cd "$(dirname "$0")" && pwd)
R=$(cd "$H/../.." && pwd)
VM_DIR=${VM_DIR:-$HOME/vms/ochna33}
PORT=${PORT:-2238}
KEY=$HOME/.ssh/id_ed25519
BASEQ=$R/out/ochna-base.qcow2
OVMF_CODE=/usr/share/OVMF/OVMF_CODE_4M.fd
OVMF_VARS=/usr/share/OVMF/OVMF_VARS_4M.fd
SSHO=(-q -i "$KEY" -p "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5)
SSH=(ssh "${SSHO[@]}" root@127.0.0.1)
SCP=(scp -q -i "$KEY" -P "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)
PID=$VM_DIR/night-qemu.pid
fail=0
log() { echo "vm-night-test: $*"; }
for f in "$BASEQ" "$OVMF_CODE" "$KEY.pub"; do [ -f "$f" ] || { log "missing $f"; exit 2; }; done
mkdir -p "$VM_DIR"
rm -f "$VM_DIR"/night-live.qcow2 "$VM_DIR"/night-{p4,hdd,ext}.raw
truncate -s 1G "$VM_DIR/night-p4.raw"; truncate -s 1G "$VM_DIR/night-hdd.raw"; truncate -s 1G "$VM_DIR/night-ext.raw"
qemu-img create -q -f qcow2 -F qcow2 -b "$BASEQ" "$VM_DIR/night-live.qcow2"
cp "$OVMF_VARS" "$VM_DIR/night-VARS.fd"
disk() { echo -drive "file=$VM_DIR/night-$1.raw,format=raw,if=none,id=$1" -device "virtio-blk-pci,drive=$1,serial=ochna$1"; }
stop_vm() { [ -f "$PID" ] && kill "$(cat "$PID")" 2> /dev/null; sleep 2; rm -f "$PID"; }
trap stop_vm EXIT
# shellcheck disable=SC2046
qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 -machine q35 \
    -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE" -drive if=pflash,format=raw,file="$VM_DIR/night-VARS.fd" \
    -drive "file=$VM_DIR/night-live.qcow2,if=none,id=live" -device "virtio-blk-pci,drive=live,serial=ochnalive" \
    $(disk p4) $(disk hdd) $(disk ext) \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:"$PORT"-:22 \
    -smbios type=11,value="io.systemd.credential:ssh.authorized_keys.root=$(cat "$KEY.pub")" \
    -display none -serial file:"$VM_DIR/night-serial.log" -daemonize -pidfile "$PID" || { log "qemu failed"; exit 2; }
up=1; for _ in $(seq 1 90); do "${SSH[@]}" true 2> /dev/null && { up=0; break; }; sleep 4; done
[ $up = 0 ] || { log "VM not reachable"; exit 2; }

printf 'night-test-passphrase\n' > "$VM_DIR/night-pass1"
"${SSH[@]}" "mkdir -p /root/install-night" || exit 2
"${SCP[@]}" -r "$H" root@127.0.0.1:/root/install-night/ochna-backup || exit 2
"${SCP[@]}" "$VM_DIR/night-pass1" root@127.0.0.1:/root/pass1 || exit 2
"${SSH[@]}" "bash /root/install-night/ochna-backup/vm-night-build.sh" 2>&1 | tail -8 || exit 2

log "test.sh as root"
"${SSH[@]}" "bash /root/install-night/ochna-backup/test.sh" > "$VM_DIR/night-testsh.log" 2>&1; rc=$?
grep -vc '^PASS' "$VM_DIR/night-testsh.log" > /dev/null
log "test.sh exit $rc, $(grep -c '^PASS' "$VM_DIR/night-testsh.log") PASS, $(grep -c '^FAIL' "$VM_DIR/night-testsh.log") FAIL"
grep '^FAIL' "$VM_DIR/night-testsh.log"
[ $rc = 0 ] || fail=1

log "night.sh with the prompts typed on a pseudo terminal"
python3 "$H/vm-night-driver.py" "$VM_DIR/night-pass1" ssh -tt "${SSHO[@]}" root@127.0.0.1 "bash /root/install-night/ochna-backup/night.sh" > "$VM_DIR/night-run.log" 2>&1; rc=$?
tail -25 "$VM_DIR/night-run.log" | tr -d '\r'
[ $rc = 0 ] || { log "night.sh exit $rc"; fail=1; }

log "checks after the run"
"${SSH[@]}" "bash /root/install-night/ochna-backup/vm-night-check.sh" 2>&1 | tee "$VM_DIR/night-check.log"
[ "${PIPESTATUS[0]}" = 0 ] || fail=1
[ "$fail" = 0 ] && log "all checks passed" || log "some checks failed"
exit "$fail"
