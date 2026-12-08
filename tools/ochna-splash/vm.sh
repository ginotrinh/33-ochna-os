#!/usr/bin/env bash
# OCHNA-D6: throwaway VM for splash tests (stage 6 round 2 step 2).
# Usage: tools/ochna-splash/vm.sh start [disk image, qcow2 or raw] | ssh <command> | shot <name> | stop
# start: overlay on the disk (default out/ochna-base.qcow2), virtio-vga, SSH on 127.0.0.1:2236, monitor socket.
# shot: screendump to build/splash-<name>.png. Each start uses a fresh run directory, nothing is deleted.
set -euo pipefail
R=$(cd "$(dirname "$0")/../.." && pwd)
V=$HOME/vms/ochna33/splash
KEY=$HOME/.ssh/id_ed25519
RUN=$V/current
SSH=(ssh -q -i "$KEY" -p 2236 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 root@127.0.0.1)

case "${1:-}" in
start)
    disk=${2:-$R/out/ochna-base.qcow2}
    dir=$V/run-$(date +%Y%m%d-%H%M%S)
    mkdir -p "$dir"
    ln -sfn "$dir" "$RUN"
    fmt=$(qemu-img info --output=json "$disk" | python3 -c 'import json, sys; print(json.load(sys.stdin)["format"])')
    qemu-img create -q -f qcow2 -F "$fmt" -b "$disk" "$dir/disk.qcow2"
    cp /usr/share/OVMF/OVMF_VARS_4M.fd "$dir/vars.fd"
    qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 -machine q35 \
        -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
        -drive if=pflash,format=raw,file="$dir/vars.fd" \
        -drive file="$dir/disk.qcow2",if=virtio \
        -device virtio-vga -display none \
        -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2236-:22 \
        -smbios type=11,value="io.systemd.credential:ssh.authorized_keys.root=$(cat "$KEY.pub")" \
        -monitor unix:"$dir/mon.sock",server,nowait -serial file:"$dir/serial.log" \
        ${VM_EXTRA:-} \
        -daemonize -pidfile "$dir/qemu.pid"
    for _ in $(seq 1 60); do "${SSH[@]}" true 2>/dev/null && { echo "up: $dir"; exit 0; }; sleep 3; done
    echo "no SSH after 180 s: $dir" >&2; exit 1 ;;
ssh)
    shift; "${SSH[@]}" "$@" ;;
shot)
    printf 'screendump %s\n' "$RUN/$2.ppm" | python3 -c "
import socket, sys, time
s = socket.socket(socket.AF_UNIX); s.connect(sys.argv[1]); time.sleep(0.2)
s.sendall(sys.stdin.read().encode()); time.sleep(1.5); s.close()" "$RUN/mon.sock"
    python3 -c "from PIL import Image; import sys; Image.open(sys.argv[1]).save(sys.argv[2])" "$RUN/$2.ppm" "$R/build/splash-$2.png"
    echo "build/splash-$2.png" ;;
stop)
    [ -f "$RUN/qemu.pid" ] && kill "$(cat "$RUN/qemu.pid")" 2>/dev/null && echo stopped || echo "not running" ;;
*)
    sed -n 2,4p "$0"; exit 2 ;;
esac
