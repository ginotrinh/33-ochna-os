#!/usr/bin/env bash
# OCHNA-G8: the backup part of the install night, in one run, from the SATA SSD (no repo, no Claude, no p4 needed).
# Usage: sudo bash night.sh      (a copy of tools/ochna-backup/ sits next to this file, see docs/test-runs/run51-install-night.txt)
# Steps: freeze p4 (unmount the Desktop/projects bind and the fstab mount, mount p4 read-only) -> plan, you read it ->
# create on the HDD -> copy to the SATA SSD -> encrypt onto the external drive -> drop the page cache and verify all three.
# Writes only to the three backup destinations and to the work dir on the SSD. Never writes to p4 or the NVMe.
# Not tested as root on the real disks: tools/ochna-backup/test.sh covers backup.sh on a scratch tree, this file only
# sequences it and mounts by label and UUID.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
B=$HERE/backup.sh
P4_UUID=ba1631bb-1e37-495a-ac93-a22499dff8f6
HDD_LABEL=DEVOPS
EXT_LABEL=GDATA
USER_HOME=/home/${SUDO_USER:-gino}
SSD_DIR=${SSD_DIR:-$USER_HOME/install-night/backup}
WORK=$SSD_DIR/work
M=/mnt/night

die() { echo "STOP: $*" >&2; exit 2; }
[ "$(id -u)" = 0 ] || die "run with sudo"
[ -x "$B" ] || die "$B not found"
mkdir -p "$M/p4" "$M/hdd" "$M/ext" "$SSD_DIR" "$WORK"

echo "== 1. freeze p4"
for t in "$USER_HOME/Desktop/projects" /mnt/ubuntu-home; do
    if findmnt -M "$t" > /dev/null; then umount "$t" || die "cannot unmount $t (a terminal, editor or Claude session still uses it); close them and run again"; fi
done
findmnt -rn -S "UUID=$P4_UUID" > /dev/null && die "p4 is still mounted somewhere; unmount it and run again"
mount -o ro "UUID=$P4_UUID" "$M/p4"
findmnt -no OPTIONS "$M/p4"

mount_label() { # label fstype mountpoint [options]
    local cur; cur=$(findmnt -rn -o TARGET -S "LABEL=$1" | head -n1 || true)
    if [ -n "$cur" ]; then umount "$cur" || die "cannot unmount $cur"; fi
    mount -t "$2" ${4:+-o "$4"} "LABEL=$1" "$3" || die "cannot mount $1"
}
echo "== 2. mount the HDD ($HDD_LABEL) and the external drive ($EXT_LABEL)"
mount_label "$HDD_LABEL" ntfs3 "$M/hdd"
mount_label "$EXT_LABEL" exfat "$M/ext"
touch "$M/hdd/.night-write-test" && rm "$M/hdd/.night-write-test" || die "$HDD_LABEL is not writable"
touch "$M/ext/.night-write-test" && rm "$M/ext/.night-write-test" || die "$EXT_LABEL is not writable"
mkdir -p "$M/hdd/ochna-p4-backup" "$M/ext/ochna-p4-backup"

echo "== 3. plan (read it: sizes, what is dropped, what is kept, errors must be 0)"
bash "$B" plan "$M/p4" "$WORK" "$HERE/drop.conf"
read -r -p "Plan correct? Type yes to back up: " a
[ "$a" = yes ] || die "not confirmed, nothing written"

echo "== 4. create on the HDD"
bash "$B" create "$M/p4" "$WORK" "$M/hdd/ochna-p4-backup"
echo "== 5. copy to the SATA SSD"
bash "$B" copy "$M/hdd/ochna-p4-backup/p4.tar.zst" "$WORK" "$SSD_DIR"
echo "== 6. encrypt onto the external drive (gpg asks for the passphrase now and once more at the check; type the same one; keep it OUTSIDE the laptop)"
bash "$B" encrypt "$SSD_DIR/p4.tar.zst" "$M/ext/ochna-p4-backup"

echo "== 7. verify from the disks, not from the page cache"
sync
echo 3 > /proc/sys/vm/drop_caches
fail=0
bash "$B" verify "$M/p4" "$WORK" "$M/hdd/ochna-p4-backup/p4.tar.zst" || fail=1
sha256sum -c <(printf '%s  %s\n' "$(cat "$WORK/p4.tar.zst.sha256")" "$SSD_DIR/p4.tar.zst") || fail=1
echo "(gpg asks for the passphrase once more)"
bash "$B" verify-enc "$M/ext/ochna-p4-backup/p4.tar.zst.gpg" "$WORK" || fail=1
cp "$WORK/p4.tar.zst.sha256" "$M/ext/ochna-p4-backup/p4.tar.zst.sha256"
echo
if [ "$fail" = 0 ]; then
    echo "BACKUP OK. SHA-256 of the archive: $(cat "$WORK/p4.tar.zst.sha256")"
    echo "p4 stays mounted read-only at $M/p4. Do not mount it read-write before the install."
else
    echo "BACKUP NOT OK: do not go on to the install. Send the output to Claude."
    exit 1
fi
