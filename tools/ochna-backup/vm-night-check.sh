#!/usr/bin/env bash
# OCHNA-G8: guest side of vm-night-test.sh, part 2. Runs as root in the VM after night.sh: checks the result and restores
# the archive to see owners, security.* and trusted.* xattrs come back. Prints PASS or FAIL lines.
set -uo pipefail
B=/root/install-night/ochna-backup/backup.sh
M=/mnt/night
SSD=/home/gino/install-night/backup
fail=0
ok() { if [ "$2" = 0 ]; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }
export OCHNA_BACKUP_GPG_OPTS="--batch --pinentry-mode loopback --passphrase-file /root/pass1"

ls "$M/hdd/ochna-p4-backup/p4.tar.zst" > /dev/null 2>&1; ok "archive on the HDD" $?
ls "$M/ext/ochna-p4-backup/p4.tar.zst.gpg" > /dev/null 2>&1; ok "encrypted copy on the external drive" $?
cmp "$M/hdd/ochna-p4-backup/p4.tar.zst" "$SSD/p4.tar.zst" > /dev/null 2>&1; ok "SSD copy is byte for byte the HDD archive" $?
touch "$M/p4/should-fail" 2> /dev/null; [ $? != 0 ]; ok "p4 is still read-only after the run" $?
bash "$B" verify-enc "$M/ext/ochna-p4-backup/p4.tar.zst.gpg" "$SSD/work" > /dev/null 2>&1; ok "the passphrase typed at the prompt decrypts the copy" $?
[ "$(cat "$SSD/work/p4.tar.zst.sha256")" = "$(sha256sum "$M/hdd/ochna-p4-backup/p4.tar.zst" | cut -d' ' -f1)" ]; ok "recorded SHA-256 equals the HDD archive's" $?

# restore into a scratch dir on the SSD and compare what only root can see
R=$SSD/restore; mkdir -p "$R"
zstd -dc "$M/hdd/ochna-p4-backup/p4.tar.zst" | tar -C "$R" --xattrs --xattrs-include='*' --acls --numeric-owner -xpf - 2> "$R.err"; ok "restore extracts without error" $?
[ "$(stat -c %u:%g "$R/gino/foreign")" = 4242:4343 ]; ok "foreign owner 4242:4343 restored" $?
[ "$(stat -c %a "$R/gino/foreign")" = 640 ]; ok "mode 640 restored" $?
[ "$(python3 -c "import os,sys; print(os.getxattr(sys.argv[1],'security.capability').hex())" "$R/gino/capfile")" = 0100000200000000000000000000000000000000 ]; ok "security.capability restored" $?
[ "$(python3 -c "import os,sys; print(os.getxattr(sys.argv[1],'trusted.test').hex())" "$R/gino/trustedfile")" = 7631 ]; ok "trusted.* xattr restored" $?
[ "$(python3 -c "import os,sys; print(os.getxattr(sys.argv[1],'user.bin').hex())" "$R/gino/userx")" = ff007a ]; ok "binary user xattr restored" $?
[ "$(getfacl -p "$R/gino/acl" 2> /dev/null | grep -c 'user:nobody:r--')" = 1 ]; ok "access ACL restored" $?
[ -f "$R/gino/rootonly/f" ]; ok "a root-only directory is in the archive" $?
[ "$(stat -c %i "$R/gino/notes.txt")" = "$(stat -c %i "$R/gino/hard2")" ]; ok "hard link restored" $?
[ -p "$R/gino/fifo" ] && [ ! -e "$R/gino/sock" ]; ok "fifo archived, socket left out" $?
[ ! -e "$R/gino/vms/disk.img" ] && [ -f "$R/gino/vms/run.log" ] && [ -f "$R/gino/proj/.cache/keepme" ]; ok "drop and keep rules held" $?
[ ! -e "$R/gino/big.bin.x" ] && [ -f "$R/gino/big.bin" ]; ok "an ordinary big file is in" $?
rm -rf "$R" "$R.err"

# controls with root-only changes: each must make verify fail (p4 goes rw for the change, then ro again)
tamper() { # description, python statement run on the file
    mount -o remount,rw "$M/p4"
    python3 -c "$2"
    sync; mount -o remount,ro "$M/p4"
    echo 3 > /proc/sys/vm/drop_caches
    bash "$B" verify "$M/p4" "$SSD/work" "$M/hdd/ochna-p4-backup/p4.tar.zst" > /root/verify-tamper.out 2>&1; [ $? != 0 ]; ok "verify fails after: $1" $?
}
tamper "trusted.* xattr changed" "import os; os.setxattr('$M/p4/gino/trustedfile','trusted.test',b'v2')"
tamper "trusted.* xattr put back, owner changed" "import os; os.setxattr('$M/p4/gino/trustedfile','trusted.test',bytes.fromhex('7631')); os.chown('$M/p4/gino/foreign', 4243, 4343)"
tamper "owner put back, security.capability removed" "import os; os.chown('$M/p4/gino/foreign', 4242, 4343); os.removexattr('$M/p4/gino/capfile','security.capability')"
mount -o remount,rw "$M/p4"
python3 -c "import os; os.setxattr('$M/p4/gino/capfile','security.capability',bytes.fromhex('0100000200000000000000000000000000000000'))"
sync; mount -o remount,ro "$M/p4"
# everything is put back: the clean verify must pass again, so the failures above were caused by the changes
echo 3 > /proc/sys/vm/drop_caches
bash "$B" verify "$M/p4" "$SSD/work" "$M/hdd/ochna-p4-backup/p4.tar.zst" > /root/verify-clean.out 2>&1
ok "verify passes again once everything is put back" $?
exit $fail
