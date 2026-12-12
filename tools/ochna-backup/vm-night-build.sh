#!/usr/bin/env bash
# OCHNA-G8: guest side of vm-night-test.sh, part 1. Runs as root in the VM: builds the fake p4 (real UUID, foreign owners,
# security.* and trusted.* xattrs, ACL, socket, fifo, hard link), a fake DEVOPS (NTFS) and a fake GDATA (exFAT).
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq ntfs-3g exfatprogs acl gnupg > /dev/null  # gnupg: the VM image lacks it, the P50 has it
P4=/dev/disk/by-id/virtio-ochnap4
mkfs.ext4 -q -F -U ba1631bb-1e37-495a-ac93-a22499dff8f6 "$P4"
mkdir -p /mnt/f
mount "$P4" /mnt/f
g=/mnt/f/gino
sx() { python3 -c "import os,sys; os.setxattr(sys.argv[1], sys.argv[2], bytes.fromhex(sys.argv[3]))" "$1" "$2" "$3"; }
mkdir -p "$g/vms" "$g/.cache" "$g/proj/.cache" "$g/Desktop/projects/33-ochna-os/build" "$g/rootonly" "$g/.local/share/Trash"
echo hello > "$g/notes.txt"; chown 1000:1000 "$g/notes.txt"
echo foreign > "$g/foreign"; chown 4242:4343 "$g/foreign"; chmod 640 "$g/foreign"
echo cap > "$g/capfile"
# security.capability: version 2 header, empty sets (20 bytes), the kernel checks the size
sx "$g/capfile" security.capability 0100000200000000000000000000000000000000
echo t > "$g/trustedfile"; sx "$g/trustedfile" trusted.test 7631
echo u > "$g/userx"; sx "$g/userx" user.bin ff007a
echo a > "$g/acl"; setfacl -m u:nobody:r "$g/acl"
mkdir "$g/acldir"; setfacl -d -m u:nobody:rx "$g/acldir"
mkfifo "$g/fifo"
python3 -c "import socket,sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])" "$g/sock"
ln "$g/notes.txt" "$g/hard2"; ln -s notes.txt "$g/sym"
echo secret > "$g/rootonly/f"; chmod 700 "$g/rootonly"
head -c 3000000 /dev/urandom > "$g/vms/disk.img"; echo log > "$g/vms/run.log"
head -c 2000000 /dev/urandom > "$g/.cache/junk"
echo keep > "$g/proj/.cache/keepme"
echo ev > "$g/Desktop/projects/33-ochna-os/build/p50-run1.txt"
head -c 3000000 /dev/urandom > "$g/Desktop/projects/33-ochna-os/build/clip.mp4"
head -c 20000000 /dev/urandom > "$g/big.bin"
sync; umount /mnt/f
mkntfs -Q -F -L DEVOPS /dev/disk/by-id/virtio-ochnahdd > /dev/null
mkfs.exfat -L GDATA /dev/disk/by-id/virtio-ochnaext > /dev/null
echo "fake disks built"; blkid /dev/disk/by-id/virtio-ochnap4 /dev/disk/by-id/virtio-ochnahdd /dev/disk/by-id/virtio-ochnaext
# the kernel loads these on the first mount of that type, as it will on the real night; list what is known now
grep -E 'ntfs3|exfat' /proc/filesystems || echo "ntfs3 and exfat not loaded yet (loaded on first mount)"
