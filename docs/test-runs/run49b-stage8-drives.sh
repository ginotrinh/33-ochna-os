#!/bin/sh
# OCHNA-G8: SMART of the two internal SATA drives and free space of the external drive, read-only.
# smartctl --scan types them as scsi, which hides SMART; -d sat reads it.
set -u
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 2; }
for m in WD20SPZX MZNLN512; do
    for d in /dev/disk/by-id/ata-*"$m"*; do
        case "$d" in *-part*) continue ;; esac
        echo "=== $m"
        smartctl -d sat -i -H -A "$d"
    done
done
M=$(mktemp -d)
echo "=== GDATA"
if mount -o ro LABEL=GDATA "$M"; then
    df -h "$M"
    ls "$M"
    umount "$M"
fi
rmdir "$M"
