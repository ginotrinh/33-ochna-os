#!/usr/bin/env bash
# OCHNA-G8: test the ochna-install replace mode in QEMU (SPEC stage 8 criterion 4) on a file-backed disk
# laid out like the P50 NVMe: three system partitions without gaps, then the data partition up to the end.
# Usage: INSTALL_DEB=<deb> base/install-replace-test.sh      MODE=whole runs the whole-disk install instead
#        (control run: the data partition checks must FAIL).
# Needs: out/ochna-base.qcow2, out/ochna-base.img.zst[.sha256], qemu-system-x86_64, OVMF, /dev/kvm, ~/.ssh/id_ed25519.pub,
#        sfdisk, mkfs.ext4. No root on the host: only files are written.
# Exit: 0 all checks pass | 1 a check failed | 2 setup problem
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
LIVE_IMG="$ROOT/out/ochna-base.qcow2"
RAW="$ROOT/out/ochna-base.img.zst"
MODE="${MODE:-replace}"
VM_DIR="${VM_DIR:-$HOME/vms/ochna33}"
LIVE="$VM_DIR/rep-live.qcow2"
DISK="$VM_DIR/rep-target.raw"
OTHER="$VM_DIR/rep-other.raw"
VARS="$VM_DIR/rep-VARS.fd"
PID="$VM_DIR/rep-qemu.pid"
PORT="${PORT:-2237}"
KEY="$HOME/.ssh/id_ed25519"
OVMF_CODE=/usr/share/OVMF/OVMF_CODE_4M.fd
OVMF_VARS=/usr/share/OVMF/OVMF_VARS_4M.fd
SSH=(ssh -q -i "$KEY" -p "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 root@127.0.0.1)
SCP=(scp -q -i "$KEY" -P "$PORT" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null)
export PATH="$PATH:/usr/sbin:/sbin"

log() { echo "base/install-replace-test: $*"; }
die() { log "$1"; exit "${2:-1}"; }
fail=0
pass() { log "PASS $1"; }
bad() { log "FAIL $1"; fail=1; }
check() { if "${SSH[@]}" "$2" >/dev/null 2>&1; then pass "$1"; else bad "$1"; fi; }
same() { if [ "$2" = "$3" ]; then pass "$1"; else bad "$1: '$3', expected '$2'"; fi; }

for f in "$LIVE_IMG" "$RAW" "$OVMF_CODE" "$KEY.pub" "${INSTALL_DEB:-/nonexistent-set-INSTALL_DEB}"; do [ -f "$f" ] || die "missing $f" 2; done
mkdir -p "$VM_DIR"

# --- the mock disk (sizes in MiB) ---
ESP_MIB=512 SYS_MIB=13312 SWAP_MIB=512 DATA_MIB=1024
P1=2048
P2=$((P1 + ESP_MIB * 2048))
P3=$((P2 + SYS_MIB * 2048))
P4=$((P3 + SWAP_MIB * 2048))
P4_SECTORS=$((DATA_MIB * 2048))
U1=aaaa0001-1111-4111-8111-000000000001
U2=aaaa0002-1111-4111-8111-000000000002
U3=aaaa0003-1111-4111-8111-000000000003
U4=aaaa0004-1111-4111-8111-000000000004
DATA_FS_UUID=bbbb0004-2222-4222-8222-000000000004
LINUX=0FC63DAF-8483-4772-8E79-3D69D8477DE4

rm -rf "$LIVE" "$DISK" "$OTHER" "$VM_DIR/rep-data" "$VM_DIR/rep-fs.img"
truncate -s $(( (P4 + P4_SECTORS + 2048) * 512 )) "$DISK"
printf 'label: gpt\nstart=%s, size=%s, type=U, uuid=%s\nstart=%s, size=%s, type=%s, uuid=%s\nstart=%s, size=%s, type=S, uuid=%s\nstart=%s, size=%s, type=%s, uuid=%s\n' \
    $P1 $((P2 - P1)) $U1 $P2 $((P3 - P2)) $LINUX $U2 $P3 $((P4 - P3)) $U3 $P4 $P4_SECTORS $LINUX $U4 | sfdisk -q "$DISK" || die "mock table failed" 2
# data partition: ext4 holding random bytes, random boot block (first KiB) and random last MiB outside the filesystem
mkdir -p "$VM_DIR/rep-data/gino/projects"
head -c 850M /dev/urandom > "$VM_DIR/rep-data/gino/projects/random.bin"
truncate -s $((DATA_MIB - 1))M "$VM_DIR/rep-fs.img"
mkfs.ext4 -q -F -U $DATA_FS_UUID -d "$VM_DIR/rep-data" "$VM_DIR/rep-fs.img" || die "mkfs failed" 2
dd if="$VM_DIR/rep-fs.img" of="$DISK" bs=1M seek=$((P4 / 2048)) conv=notrunc,sparse status=none
dd if=/dev/urandom of="$DISK" bs=512 seek=$P4 count=2 conv=notrunc status=none
dd if=/dev/urandom of="$DISK" bs=1M seek=$((P4 / 2048 + DATA_MIB - 1)) count=1 conv=notrunc status=none
rm -rf "$VM_DIR/rep-data" "$VM_DIR/rep-fs.img"
# another GPT disk with unrelated partitions, for the wrong-disk case
truncate -s 14G "$OTHER"
printf 'label: gpt\nstart=2048, size=2048, type=%s\n' $LINUX | sfdisk -q "$OTHER" || die "other table failed" 2

data_sha() { dd if="$DISK" bs=1M skip=$((P4 / 2048)) count=$DATA_MIB status=none | sha256sum | cut -d' ' -f1; }
data_line() { sfdisk --dump "$DISK" 2>/dev/null | grep -i "uuid=$U4" | sed 's/.* : //'; }
LINE_BEFORE="$(data_line)"
log "data partition entry: $LINE_BEFORE"

stop_vm() { [ -f "$PID" ] && kill "$(cat "$PID")" 2>/dev/null; sleep 2; rm -f "$PID"; }
boot() {
    local name="$1"; shift
    stop_vm
    cp "$OVMF_VARS" "$VARS"
    qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 -machine q35 \
        -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE" \
        -drive if=pflash,format=raw,file="$VARS" \
        "$@" \
        -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:"$PORT"-:22 \
        -smbios type=11,value="io.systemd.credential:ssh.authorized_keys.root=$(cat "$KEY.pub")" \
        -display none -serial file:"$VM_DIR/rep-serial-$name.log" \
        -daemonize -pidfile "$PID" || return 1
    for _ in $(seq 1 90); do "${SSH[@]}" true 2>/dev/null && return 0; sleep 4; done
    return 1
}
poweroff_vm() { "${SSH[@]}" 'systemctl poweroff' >/dev/null 2>&1; for _ in $(seq 1 30); do kill -0 "$(cat "$PID" 2>/dev/null)" 2>/dev/null || return 0; sleep 2; done; stop_vm; }
trap stop_vm EXIT

qemu-img create -q -f qcow2 -F qcow2 -b "$LIVE_IMG" "$LIVE"
TGT_DRV=(-drive "file=$DISK,format=raw,if=none,id=tgt" -device "virtio-blk-pci,drive=tgt,serial=ochnatarget")
boot live -drive "file=$LIVE,if=none,id=live" -device "virtio-blk-pci,drive=live,serial=ochnalive" "${TGT_DRV[@]}" \
    -drive "file=$OTHER,format=raw,if=none,id=oth" -device "virtio-blk-pci,drive=oth,serial=ochnaother" \
    || die "live VM not reachable, see $VM_DIR/rep-serial-live.log" 2
"${SCP[@]}" "$RAW" "$INSTALL_DEB" root@127.0.0.1:/root/ || die "copy failed" 2
[ -f "$RAW.sha256" ] && "${SCP[@]}" "$RAW.sha256" root@127.0.0.1:/root/
"${SSH[@]}" "apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --allow-downgrades /root/$(basename "$INSTALL_DEB") >/dev/null" || die "installing the deb failed" 2

IMG=/root/$(basename "$RAW")
T=/dev/disk/by-id/virtio-ochnatarget
KEEP="$U4:$P4:$P4_SECTORS"
ERASE="--erase $U1 --erase $U2 --erase $U3"
BASE="ochna-install --image $IMG --user ochna --hostname ochna-vm --timezone Asia/Ho_Chi_Minh --keep-ssh"

# sectors written to both disks since boot, and their whole SHA-256
written() { "${SSH[@]}" "for d in $T /dev/disk/by-id/virtio-ochnaother; do awk '{print \$7}' /sys/class/block/\$(basename \$(readlink -f \$d))/stat; done" | tr '\n' ' '; }
disks_sha() { "${SSH[@]}" "sha256sum $T /dev/disk/by-id/virtio-ochnaother | cut -d' ' -f1" | tr '\n' ' '; }

# refuse <name> <expected message> <disk id> <arguments> [answers]: exit 2, the message, no sector written
refuse() {
    local before after rc
    before="$(written)"
    "${SSH[@]}" "printf '${5:-}' | $BASE --disk /dev/disk/by-id/$3 $4" > "$VM_DIR/rep-refuse.txt" 2>&1
    rc=$?
    "${SSH[@]}" sync
    after="$(written)"
    if [ $rc = 2 ] && grep -q "$2" "$VM_DIR/rep-refuse.txt" && [ -n "$before" ] && [ "$before" = "$after" ]; then
        pass "refused, nothing written: $1"
    else
        bad "refusal: $1 (exit $rc, written '$before' then '$after'): $(tail -1 "$VM_DIR/rep-refuse.txt")"
    fi
}

if [ "$MODE" = replace ]; then
    DISKS_BEFORE="$(disks_sha)"
    refuse "wrong disk" "is not on this disk" virtio-ochnaother "--keep $KEEP $ERASE"
    refuse "data partition at another sector" "declared" virtio-ochnatarget "--keep $U4:$((P4 + 2048)):$P4_SECTORS $ERASE"
    refuse "data partition of another size" "declared" virtio-ochnatarget "--keep $U4:$P4:$((P4_SECTORS - 2048)) $ERASE"
    refuse "data PARTUUID differs" "is not on this disk" virtio-ochnatarget "--keep cccc:$P4:$P4_SECTORS $ERASE"
    refuse "undeclared partition in the erase region" "unexpected partition" virtio-ochnatarget "--keep $KEEP --erase $U1 --erase $U2"
    refuse "--erase without --keep" "usage" virtio-ochnatarget "$ERASE"
    "${SSH[@]}" "mkdir -p /mnt/d && mount -o ro,noload $T-part4 /mnt/d" || bad "mounting the data partition read-only"
    refuse "a partition of the target is mounted" "mounted" virtio-ochnatarget "--keep $KEEP $ERASE"
    "${SSH[@]}" "umount /mnt/d"
    refuse "wrong confirmation" "confirmation does not match" virtio-ochnatarget "--keep $KEEP $ERASE" 'no\n'
    same "SHA-256 of both whole disks after all refusals" "$DISKS_BEFORE" "$(disks_sha)"
    ARGS="--keep $KEEP $ERASE"
else
    ARGS=""
fi

# the P50 mounts the data partition from fstab (tools/ochna-data): mount it that way, then unmount before installing
"${SSH[@]}" "mkdir -p /mnt/ubuntu-home /srv/projects && printf '%s\n' \
    'UUID=$DATA_FS_UUID /mnt/ubuntu-home ext4 noatime,nofail,x-systemd.device-timeout=30s 0 0 # ochna-data' \
    '/mnt/ubuntu-home/gino/projects /srv/projects none bind,nofail,x-systemd.requires-mounts-for=/mnt/ubuntu-home 0 0 # ochna-data' >> /etc/fstab \
    && systemctl daemon-reload && mount /mnt/ubuntu-home && mount /srv/projects" || bad "mounting the data partition from fstab"
check "data partition mounted from fstab, as on the P50" "mountpoint -q /mnt/ubuntu-home && mountpoint -q /srv/projects"
"${SSH[@]}" "umount /srv/projects /mnt/ubuntu-home && sync" || bad "unmounting the data partition"
# baseline after the read-write mount, which changes the superblock
SHA_BEFORE="$("${SSH[@]}" "sha256sum $T-part4 | cut -d' ' -f1")"
log "data partition before the install: $SHA_BEFORE"

log "install ($MODE)"
"${SSH[@]}" "printf 'virtio-ochnatarget\ntest-pw-g8\ntest-pw-g8\n' | $BASE --disk $T $ARGS" > "$VM_DIR/rep-run.txt" 2>&1
rc=$?
sed -n '/WILL BE ERASED/,$p' "$VM_DIR/rep-run.txt"
same "ochna-install exit" 0 $rc
if [ "$MODE" = replace ]; then
    for u in $U1 $U2 $U3; do grep -q "PARTUUID $u" "$VM_DIR/rep-run.txt" && pass "erase list names $u" || bad "erase list names $u"; done
fi
NEW_PU="$(sed -n 's/^OchnaOS installed.*root PARTUUID \([0-9a-f-]*\).*/\1/p' "$VM_DIR/rep-run.txt")"
if [ "$MODE" = replace ] && [ "${RERUN:-0}" = 1 ]; then
    # OCHNA-G8: recovery path of the install night. After the table was written, a rerun must name the two new partitions
    # (printed by the first run) in --erase, keep the data partition, and leave it byte for byte as it was.
    ESP_PU="$(sed -n 's/.*new ESP PARTUUID \([0-9a-f-]*\), new root PARTUUID \([0-9a-f-]*\).*/\1/p' "$VM_DIR/rep-run.txt")"
    ROOT_PU="$(sed -n 's/.*new ESP PARTUUID \([0-9a-f-]*\), new root PARTUUID \([0-9a-f-]*\).*/\2/p' "$VM_DIR/rep-run.txt")"
    [ -n "$ESP_PU" ] && [ -n "$ROOT_PU" ] && pass "the first run printed the two new PARTUUIDs" || bad "the first run printed the two new PARTUUIDs"
    "${SSH[@]}" "udevadm settle; sleep 5"
    log "rerun with --erase of the two new partitions"
    "${SSH[@]}" "printf 'virtio-ochnatarget\ntest-pw-g8\ntest-pw-g8\n' | $BASE --disk $T --keep $KEEP --erase $ESP_PU --erase $ROOT_PU" > "$VM_DIR/rep-run2.txt" 2>&1
    same "rerun exit" 0 $?
    sed -n '/WILL BE ERASED/,$p' "$VM_DIR/rep-run2.txt"
    NEW_PU="$(sed -n 's/^OchnaOS installed.*root PARTUUID \([0-9a-f-]*\).*/\1/p' "$VM_DIR/rep-run2.txt")"
fi
"${SSH[@]}" "udevadm settle; sleep 10"
check "systemd did not mount the target again" "! findmnt -rn -o SOURCE | grep -q '^/dev/vdb'"
poweroff_vm

# criterion 4: the data partition is byte for byte what it was, checked on the host with the VM off
same "data partition SHA-256" "$SHA_BEFORE" "$(data_sha)"
same "data partition table entry (start, size, type, PARTUUID)" "$LINE_BEFORE" "$(data_line)"
same "data filesystem UUID" "$DATA_FS_UUID" "$(blkid -p -s UUID -o value -O $((P4 * 512)) -S $((P4_SECTORS * 512)) "$DISK")"
same "number of partitions" 3 "$(sfdisk --dump "$DISK" | grep -c ' : ')"
same "root ends where the data partition starts" "$P4" "$(sfdisk --dump "$DISK" | grep -i "uuid=$NEW_PU" | sed 's/.*start= *\([0-9]*\), size= *\([0-9]*\).*/\1 \2/' | awk '{print $1 + $2}')"

if boot installed "${TGT_DRV[@]}"; then
    check "boots with root on partition 2 ($NEW_PU)" "findmnt -no SOURCE / | grep -qx /dev/vda2 && blkid -s PARTUUID -o value /dev/vda2 | grep -qx '$NEW_PU'"
    check "ESP is partition 1 and mounted" "findmnt -no SOURCE /boot/efi | grep -qx /dev/vda1"
    check "root filesystem fills its partition" "[ \$(df -B1G --output=size / | tail -1) -ge 12 ]"
    check "data partition visible with its UUID" "blkid -s UUID -o value /dev/vda4 | grep -qx $DATA_FS_UUID"
    check "no failed units" "systemctl is-system-running --wait | grep -qx running"
    poweroff_vm
else
    bad "installed system boots (see $VM_DIR/rep-serial-installed.log)"
fi
[ "$fail" = 0 ] && log "all checks passed ($MODE)" || log "some checks failed ($MODE)"
exit "$fail"
