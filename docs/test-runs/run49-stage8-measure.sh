#!/bin/sh
# OCHNA-G8: read-only measurements before the stage 8 backup. Run with sudo from OchnaOS on the SATA SSD.
# Mounts are read-only (ext4 with noload, so no journal replay). The only file written is the
# partition table dump in the invoking user's home, on the SATA SSD.
set -u
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 2; }
case "$(findmnt -no SOURCE /)" in /dev/nvme*) echo "root is on the NVMe, boot OchnaOS from the SATA SSD"; exit 2 ;; esac
H=$(getent passwd "${SUDO_USER:-root}" | cut -d: -f6)
M=$(mktemp -d)

echo "=== disks"
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS,MODEL,TRAN

echo "=== SMART"
smartctl --scan | while read -r dev _ type _; do
    echo "--- $dev ($type)"
    smartctl -i -H -A -d "$type" "$dev"
done

echo "=== NVMe partition table, saved to $H/nvme0n1.sfdisk"
sfdisk -d /dev/nvme0n1 | tee "$H/nvme0n1.sfdisk"

look() { # device, mount options
    echo "=== $1"
    mount -o "$2" "$1" "$M" || return
    df -h "$M"
}
look LABEL=DEVOPS ro && { ls "$M"; umount "$M"; }
look /dev/nvme0n1p1 ro && { find "$M" -maxdepth 3 -type d; umount "$M"; }
for p in /dev/nvme0n1p2 /dev/nvme0n1p3; do
    look "$p" ro,noload || continue
    for d in etc var usr/local opt root; do [ -d "$M/$d" ] && du -shx "$M/$d"; done
    [ -d "$M/etc/systemd/system" ] && { echo "--- system units"; ls -R "$M/etc/systemd/system"; }
    for d in usr/local opt var/lib root; do [ -d "$M/$d" ] && { echo "--- $d"; ls -A "$M/$d"; }; done
    umount "$M"
done
rmdir "$M"
