#!/usr/bin/env bash
# OCHNA-N1: install ochna-p50-nvidia in a VM of out/ochna-base.qcow2 and check SPEC stage 5 round 1 criterion 2.
# Usage: base/nvidia-vm-test.sh   (DEB=<path>, default out/packaging/ochna-p50-nvidia_*_all.deb; KEEP=1 leaves the VM running)
# Needs: qemu-system-x86_64, OVMF, ssh, /dev/kvm, ~/.ssh/id_ed25519.pub
# Exit: 0 all checks pass | 1 a check failed | 2 setup problem
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
IMAGE="$ROOT/out/ochna-base.qcow2"
INFO="$ROOT/out/ochna-base.txt"
DEB="${DEB:-$(ls "$ROOT"/out/packaging/ochna-p50-nvidia_*_all.deb 2>/dev/null | tail -n1)}"
VM_DIR="${VM_DIR:-$HOME/vms/ochna33}"
DISK="$VM_DIR/nvidia-test.qcow2"
VARS="$VM_DIR/nvidia-OVMF_VARS.fd"
SERIAL="$VM_DIR/nvidia-serial.log"
PIDF="$VM_DIR/nvidia-qemu.pid"
PORT="${PORT:-2236}"
KEY="$HOME/.ssh/id_ed25519"
OVMF_CODE=/usr/share/OVMF/OVMF_CODE_4M.fd
OVMF_VARS=/usr/share/OVMF/OVMF_VARS_4M.fd
SSH_OPTS=(-q -i "$KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5)
SSH=(ssh "${SSH_OPTS[@]}" -p "$PORT" root@127.0.0.1)

die() { echo "base/nvidia-vm-test: $1" >&2; exit "${2:-1}"; }
log() { echo "base/nvidia-vm-test: $*"; }

[ -f "$IMAGE" ] && [ -f "$INFO" ] || die "run base/build.sh or fetch the base artifact first" 2
[ -n "$DEB" ] && [ -f "$DEB" ] || die "no ochna-p50-nvidia deb, run packaging/p50-nvidia/build.sh" 2
[ -r /dev/kvm ] && [ -w /dev/kvm ] || die "no access to /dev/kvm" 2
[ -f "$OVMF_CODE" ] && [ -f "$OVMF_VARS" ] || die "OVMF not found" 2
[ -f "$KEY.pub" ] || die "missing $KEY.pub" 2
KREL="$(sed -n 's/^kernel=//p' "$INFO")"
mkdir -p "$VM_DIR"

# OCHNA-N1: fresh overlay disk; DKMS and the driver need more than the 12.5 GiB image
rm -f "$DISK" "$VARS" "$SERIAL" "$PIDF"
qemu-img create -q -f qcow2 -F qcow2 -b "$IMAGE" "$DISK" 20G
cp "$OVMF_VARS" "$VARS"
start_vm() {
    qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 -machine q35 \
        -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE" \
        -drive if=pflash,format=raw,file="$VARS" \
        -drive file="$DISK",if=virtio \
        -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:"$PORT"-:22 \
        -smbios type=11,value="io.systemd.credential:ssh.authorized_keys.root=$(cat "$KEY.pub")" \
        -display none -serial file:"$SERIAL" \
        -daemonize -pidfile "$PIDF"
}
stop_vm() { [ -f "$PIDF" ] && kill "$(cat "$PIDF")" 2>/dev/null || true; }
wait_ssh() {
    for _ in $(seq 1 90); do
        if "${SSH[@]}" true 2>/dev/null; then return 0; fi
        sleep 4
    done
    die "ssh not up after 360 s, see $SERIAL"
}
start_vm
[ "${KEEP:-0}" = 1 ] || trap stop_vm EXIT
wait_ssh

fail=0
check() {
    if "${SSH[@]}" "$2" >/dev/null 2>&1; then log "PASS $1"; else log "FAIL $1"; fail=1; fi
}

# OCHNA-N1: root fills the image; grow it into the 20G overlay before installing
"${SSH[@]}" 'echo ", +" | sfdisk -q -N 2 --no-reread /dev/vda; partx -u /dev/vda; resize2fs -f "$(findmnt -n -o SOURCE /)"' >/dev/null 2>&1 || die "could not grow root" 2
scp "${SSH_OPTS[@]}" -P "$PORT" "$DEB" root@127.0.0.1:/root/ || die "scp failed" 2
DEBNAME="$(basename "$DEB")"
"${SSH[@]}" 'date +%s > /root/t0'
log "installing $DEBNAME (DKMS build takes a few minutes)"
if "${SSH[@]}" "DEBIAN_FRONTEND=noninteractive apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq /root/$DEBNAME" > "$VM_DIR/nvidia-apt.log" 2>&1; then
    log "PASS apt-get install $DEBNAME exit 0"
else
    log "FAIL apt-get install $DEBNAME, see $VM_DIR/nvidia-apt.log"; tail -n 20 "$VM_DIR/nvidia-apt.log"; fail=1
fi
log "driver: $("${SSH[@]}" "dpkg-query -W -f '\${Version}' nvidia-driver-580" 2>/dev/null)"
check "dkms status: nvidia installed for $KREL" "dkms status | grep -q 'nvidia.*$KREL.*installed'"
check "ESP initrd rebuilt after the install" "[ \$(stat -c %Y /boot/efi/ochna/$KREL/initrd.img) -ge \$(cat /root/t0) ]"
check "ESP initrd carries the nouveau blacklist" "lsinitramfs /boot/efi/ochna/$KREL/initrd.img | grep -q 'modprobe.d/nvidia-graphics-drivers.conf'"
log "ESP free: $("${SSH[@]}" "df -m --output=avail /boot/efi | tail -n1") MB"
check "ESP has at least 100 MB free" "[ \$(df -m --output=avail /boot/efi | tail -n1) -ge 100 ]"

# OCHNA-N1: reboot into the same kernel with the driver installed
"${SSH[@]}" 'systemctl reboot' >/dev/null 2>&1 || true
sleep 10
wait_ssh
check "running kernel is $KREL" "[ \"\$(uname -r)\" = '$KREL' ]"
check "nvidia module present for the running kernel" "modinfo -k \$(uname -r) nvidia"
check "nouveau not loaded" "! lsmod | grep -q '^nouveau'"
check "cosmic-greeter active" "systemctl is-active --quiet cosmic-greeter"
# OCHNA-G7: ask systemd for the value it resolves, so a drop-in in a wrong directory also fails here
check "suspend does not freeze the user session" "systemctl show systemd-suspend.service -p Environment | grep -q 'SYSTEMD_SLEEP_FREEZE_USER_SESSIONS=false'"
[ "$fail" = 0 ] && log "all checks passed" || log "some checks failed"
exit "$fail"
