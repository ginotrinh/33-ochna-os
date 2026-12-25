#!/usr/bin/env bash
# OCHNA-D: throwaway VM to build and try desktop components without installing anything on the host.
# Usage: desktop/vm/vm.sh start | stop | ssh <command...> | put <src...> <dst>
# The VM disk sits on the base image `out/ochna-base.qcow2` of the main checkout (also from a worktree, where out/ is
# absent). After `start`, mount the scratch disk: vm.sh ssh 'mount /dev/vdb /scratch'. Run `vm.sh ssh sync` before
# `stop`: stop kills qemu without a clean shutdown.
# bootindex=1: without it the firmware tries four network boots first and the VM needs about 4 minutes to come up.
set -euo pipefail
# The main checkout, found through git so the script works from a worktree too.
R="$(cd "$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --path-format=absolute --git-common-dir)/.." && pwd)"
V=$HOME/vms/ochna33
KEY=$HOME/.ssh/id_ed25519
PORT=2241
OPTS=(-i "$KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 -o LogLevel=ERROR)
case "${1:?start|stop|ssh|put}" in
start)
    mkdir -p "$V"
    [ -e "$V/dev.qcow2" ] || qemu-img create -q -f qcow2 -F qcow2 -b "$R/out/ochna-base.qcow2" "$V/dev.qcow2"
    [ -e "$V/dev-scratch.qcow2" ] || qemu-img create -q -f qcow2 "$V/dev-scratch.qcow2" 40G
    [ -e "$V/dev-vars.fd" ] || cp /usr/share/OVMF/OVMF_VARS_4M.fd "$V/dev-vars.fd"
    qemu-system-x86_64 -enable-kvm -cpu host -m 16384 -smp 6 -machine q35 \
        -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
        -drive if=pflash,format=raw,file="$V/dev-vars.fd" \
        -drive file="$V/dev.qcow2",if=none,id=os -device virtio-blk-pci,drive=os,bootindex=1 -drive file="$V/dev-scratch.qcow2",if=virtio \
        -device virtio-vga -display none -device qemu-xhci -device usb-tablet -qmp unix:"$V/dev.qmp",server,nowait \
        -nic "user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:$PORT-:22" \
        -smbios type=11,value="io.systemd.credential:ssh.authorized_keys.root=$(cat "$KEY.pub")" \
        -monitor unix:"$V/dev.sock",server,nowait -daemonize -pidfile "$V/dev.pid"
    for _ in $(seq 1 60); do ssh "${OPTS[@]}" -p $PORT root@127.0.0.1 true 2>/dev/null && { echo up; exit 0; }; sleep 3; done
    echo "no ssh"; exit 1 ;;
stop) kill "$(cat "$V/dev.pid")" ;;
ssh) shift; ssh "${OPTS[@]}" -p $PORT root@127.0.0.1 "$@" ;;
put) shift; scp -r "${OPTS[@]}" -P $PORT "${@:1:$#-1}" "root@127.0.0.1:${!#}" ;;
esac
