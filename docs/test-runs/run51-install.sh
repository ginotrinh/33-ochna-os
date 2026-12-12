#!/usr/bin/env bash
# OCHNA-G8: build the ochna-install command for the P50 NVMe from its live partition table, so nothing is typed by hand.
# Usage: sudo bash run51-install.sh            print what would be erased and kept, and the command; writes nothing
#        sudo bash run51-install.sh --go       the same, then run ochna-install (it asks you to type the disk name)
#        add --rerun after an install that failed once the table was written (erases the 2 new partitions instead of 3)
# The data partition is found by its start sector, then its size and PARTUUID must match the numbers of SPEC stage 8
# criterion 5; any difference stops here. The three partitions in front of it are the ones to erase.
set -euo pipefail
DISK=/dev/nvme0n1
KEEP_START=256110592
KEEP_SECTORS=1697411072
KEEP_UUID=2b8676b8-e54c-4f80-b7e0-22ce05909975
IMG=${IMG:-/home/${SUDO_USER:-gino}/install-night/ochna-base.img.zst}

die() { echo "STOP: $*" >&2; exit 2; }
[ "$(id -u)" = 0 ] || die "run with sudo"
[ -f "$IMG" ] || die "image not found: $IMG"
command -v ochna-install > /dev/null || die "ochna-install is not installed"
findmnt -rn -S "$DISK" > /dev/null && die "a partition of $DISK is mounted; unmount it first"
dump=$(sfdisk -d "$DISK")
keep=""; erase=()
while IFS= read -r line; do
    case $line in *start=*) ;; *) continue ;; esac
    start=$(sed -n 's/.*start= *\([0-9]*\),.*/\1/p' <<< "$line")
    size=$(sed -n 's/.*size= *\([0-9]*\),.*/\1/p' <<< "$line")
    uuid=$(sed -n 's/.*uuid=\([0-9A-Fa-f-]*\).*/\1/p' <<< "$line" | tr 'A-F' 'a-f')
    if [ "$start" = "$KEEP_START" ]; then
        [ "$size" = "$KEEP_SECTORS" ] && [ "$uuid" = "$KEEP_UUID" ] || die "the partition at sector $KEEP_START differs from the SPEC: size $size, uuid $uuid"
        keep="$uuid:$start:$size"
    else
        erase+=("$uuid")
    fi
done <<< "$dump"
[ -n "$keep" ] || die "no partition starts at sector $KEEP_START"
if [[ " $* " == *" --rerun "* ]]; then
    # Recovery after a failed install: the table already holds the new ESP and root (2 partitions in front of the data one).
    # Tried in the VM (base/install-replace-test.sh with RERUN=1): the data partition stays byte for byte the same.
    [ "${#erase[@]}" = 2 ] || die "--rerun expects 2 partitions in front of the data partition, found ${#erase[@]}"
else
    [ "${#erase[@]}" = 3 ] || die "expected 3 partitions to erase, found ${#erase[@]} (after a failed install use --rerun)"
fi
byid=""
for f in /dev/disk/by-id/nvme-*; do
    case $f in *-part*|*nvme-eui.*) continue ;; esac
    [ "$(readlink -f "$f")" = "$DISK" ] && byid=$f && break
done
[ -n "$byid" ] || die "no /dev/disk/by-id name for $DISK"

echo "Disk to install on: $byid"
echo "KEPT (not touched): $keep"
echo "ERASED:"
printf '  %s\n' "${erase[@]}"
cmd=(ochna-install --image "$IMG" --disk "$byid" --keep "$keep")
for e in "${erase[@]}"; do cmd+=(--erase "$e"); done
echo "Command:"
printf '  %q' "${cmd[@]}"; echo
if [[ " $* " == *" --go "* ]]; then exec "${cmd[@]}"; fi
