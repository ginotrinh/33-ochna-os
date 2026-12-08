#!/usr/bin/env bash
# OCHNA-U7: in a VM, a package installed with `ochna-update --keep` survives an update that offers a higher version.
# Usage: tools/ochna-update/vm-test.sh <ochna-update.deb> <cosmic-comp.deb> <ochna-desktop.deb>   needs the disk of vm-desktop.sh
set -uo pipefail
V=$HOME/vms/ochna33
KEY=$HOME/.ssh/id_ed25519
OPTS=(-q -i "$KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5)
SSH=(ssh "${OPTS[@]}" -p 2238 root@127.0.0.1)
bad=0
check() { if [ "$2" = 1 ]; then echo "PASS $1"; else echo "FAIL $1"; bad=1; fi; }
rm -f "$V/update.qcow2" "$V/update-vars.fd" "$V/update.pid"
qemu-img create -q -f qcow2 -F qcow2 -b "$V/desktop.qcow2" "$V/update.qcow2"
cp /usr/share/OVMF/OVMF_VARS_4M.fd "$V/update-vars.fd"
qemu-system-x86_64 -enable-kvm -cpu host -m 4096 -smp 4 -machine q35 \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd \
    -drive if=pflash,format=raw,file="$V/update-vars.fd" \
    -drive file="$V/update.qcow2",if=virtio -device virtio-vga -display none \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2238-:22 \
    -smbios type=11,value="io.systemd.credential:ssh.authorized_keys.root=$(cat "$KEY.pub")" \
    -daemonize -pidfile "$V/update.pid"
trap 'kill "$(cat "$V/update.pid" 2>/dev/null)" 2>/dev/null || true' EXIT
for _ in $(seq 1 60); do "${SSH[@]}" true 2>/dev/null && break; sleep 3; done
scp "${OPTS[@]}" -P 2238 "$1" root@127.0.0.1:/root/ochna-update.deb
scp "${OPTS[@]}" -P 2238 "$2" root@127.0.0.1:/root/local.deb
scp "${OPTS[@]}" -P 2238 "$3" root@127.0.0.1:/root/ochna-desktop.deb
# A flat repository with the same package one build higher, like the next published build would be.
"${SSH[@]}" 'export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq && apt-get install -y -qq dpkg-dev /root/ochna-update.deb /root/ochna-desktop.deb >/dev/null 2>&1
    mkdir -p /root/repo && dpkg-deb -R /root/local.deb /root/next && sed -i "s/^Version: .*/Version: 0.1+ochna99/" /root/next/DEBIAN/control
    dpkg-deb --root-owner-group -b /root/next /root/repo/next.deb >/dev/null && (cd /root/repo && dpkg-scanpackages . > Packages 2>/dev/null)
    echo "deb [trusted=yes] file:/root/repo ./" > /etc/apt/sources.list.d/next.list'
want=$("${SSH[@]}" 'dpkg-deb -f /root/local.deb Version')
have() { "${SSH[@]}" 'dpkg-query -W -f="\${Version}" cosmic-comp'; }
keep=$("${SSH[@]}" 'cd /root && ochna-update --keep local.deb 2>&1 | grep "^ochna-update:"')
echo "$keep"
check "--keep installs the local build ($want)" "$([ "$(have)" = "$want" ] && echo 1)"
out=$("${SSH[@]}" 'ochna-update 2>&1'); rc=$?
echo "$out" | grep -E "^ochna-update:|Inst cosmic-comp" | head -n 8
check "update leaves the held build in place" "$([ "$(have)" = "$want" ] && echo 1)"
check "update says the package is held and what the repository has" \
    "$(echo "$out" | grep -qF "held cosmic-comp $want, repository has 0.1+ochna99" && echo 1)"
check "update exits 0 or 3 ($rc)" "$([ "$rc" = 0 ] || [ "$rc" = 3 ] && echo 1)"
"${SSH[@]}" 'ochna-update --release cosmic-comp; ochna-update 2>&1 | grep -E "^ochna-update:|Inst cosmic-comp" | head -n 8'
check "after --release the update takes the repository build" "$([ "$(have)" = 0.1+ochna99 ] && echo 1)"
# A local build made with the default number +ochna0 is below every published one: --keep must downgrade and keep it.
"${SSH[@]}" 'dpkg-deb -R /root/local.deb /root/zero && sed -i "s/^Version: .*/Version: 0.1+ochna0/" /root/zero/DEBIAN/control &&
    dpkg-deb --root-owner-group -b /root/zero /root/zero.deb >/dev/null && ochna-update --keep /root/zero.deb >/dev/null 2>&1; ochna-update >/dev/null 2>&1'
check "a +ochna0 build is installed by --keep and survives the update" "$([ "$(have)" = 0.1+ochna0 ] && echo 1)"
exit "$bad"
