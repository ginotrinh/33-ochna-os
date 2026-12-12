#!/usr/bin/env bash
# OCHNA-G8: test of tools/ochna-backup on a small scratch tree (never on a real disk).
# Usage: tools/ochna-backup/test.sh   (exit 0 = every check passed)
# Covers: what is dropped and what is kept inside dropped trees (anchored paths), a clean backup verifying with
# 0 differences, tampering that must make verify fail (xattr value, xattr removed, content, mode, archive bytes), the control
# that `tar --compare` alone does NOT see an xattr change, copy, encrypt, decrypt-verify, and the refusals.
set -uo pipefail
H=$(cd "$(dirname "$0")" && pwd)
B="$H/backup.sh"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export GNUPGHOME=$T/gnupg OCHNA_BACKUP_ALLOW_RW=1
mkdir -m 700 "$GNUPGHOME"
fail=0
ok() { if [ "$2" = 0 ]; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }
sx() { python3 -c "import os,sys; os.setxattr(sys.argv[1], sys.argv[2], bytes.fromhex(sys.argv[3]))" "$1" "$2" "$3"; } # value as hex

mk_src() { # fresh source tree, plan and archive in $T/work and $T/hdd
    rm -rf "$T/src" "$T/work" "$T/hdd"
    local g=$T/src/gino
    mkdir -p "$g/vms/sub" "$g/.cache" "$g/proj/.cache" "$g/proj/vms" "$g/Desktop/projects/33-ochna-os/build"
    echo hello > "$g/notes.txt"
    head -c 3000 /dev/urandom > "$g/blob.bin"
    ln "$g/notes.txt" "$g/hard2"
    ln -s notes.txt "$g/sym"
    mkfifo "$g/fifo"
    python3 -c "import socket,sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])" "$g/sock"
    echo a > "$g/acl"; setfacl -m u:nobody:r "$g/acl"
    mkdir "$g/acldir"; setfacl -d -m u:nobody:rx "$g/acldir"
    echo x > "$g/xa"
    sx "$g/xa" user.k 7631
    sx "$g/xa" user.bin ff007a
    head -c 5000 /dev/urandom > "$g/vms/disk.img"
    echo log > "$g/vms/run.log"
    echo png > "$g/vms/sub/shot.png"
    echo junk > "$g/.cache/junk"
    echo keep > "$g/proj/.cache/keepme"
    echo keep > "$g/proj/vms/other.img"
    echo ev > "$g/Desktop/projects/33-ochna-os/build/p50-run1.txt"
    head -c 4000 /dev/urandom > "$g/Desktop/projects/33-ochna-os/build/clip.mp4"
    head -c 2000 /dev/zero | tr '\0' a > "$g/Desktop/projects/33-ochna-os/build/huge.log"
    printf 'drop gino/vms\ndrop gino/.cache\ndrop gino/Desktop/projects/33-ochna-os/build\nkeep-name *.log *.txt *.png\nkeep-max-bytes 1000\n' > "$T/drop.conf"
}
fresh() { # fresh tree, plan and archive; a control is meaningless when this fails, so stop
    mk_src || exit 3
    bash "$B" plan "$T/src" "$T/work" "$T/drop.conf" > /dev/null || { echo "SETUP FAIL plan"; exit 3; }
    bash "$B" create "$T/src" "$T/work" "$T/hdd" > /dev/null || { echo "SETUP FAIL create"; exit 3; }
}
listed() { tr '\0' '\n' < "$T/work/filelist.nul" | grep -Fxq "$1"; }

mk_src
bash "$B" plan "$T/src" "$T/work" "$T/drop.conf" > "$T/plan.out"; ok "plan exits 0" $?
listed gino/notes.txt; ok "a normal file is listed" $?
! listed gino/vms/disk.img; ok "a dropped file is not listed" $?
! listed gino/.cache/junk; ok "a dropped cache file is not listed" $?
listed gino/vms/run.log; ok "a log inside a dropped tree is kept" $?
listed gino/vms/sub/shot.png && listed gino/vms/sub; ok "a screenshot inside a dropped tree is kept with its directory" $?
listed gino/proj/.cache/keepme && listed gino/proj/vms/other.img; ok "the same names deeper in a project are not dropped (anchored)" $?
listed gino/Desktop/projects/33-ochna-os/build/p50-run1.txt; ok "an evidence file inside build/ is kept" $?
! listed gino/Desktop/projects/33-ochna-os/build/huge.log; ok "a log over keep-max-bytes is dropped" $?
! listed gino/Desktop/projects/33-ochna-os/build/clip.mp4; ok "a file not matching the keep globs is dropped" $?
grep -q 'dropped gino/vms: 1 files' "$T/plan.out"; ok "plan prints what each rule dropped" $?
! listed gino/sock && listed gino/fifo; ok "a socket is left out of the list, a fifo is archived" $?
grep -q 'system.posix_acl_access x1' "$T/plan.out" && grep -q 'system.posix_acl_default x1' "$T/plan.out" && grep -q 'user.bin x1' "$T/plan.out"; ok "plan prints xattr and ACL names, not values" $?

bash "$B" create "$T/src" "$T/work" "$T/hdd" > /dev/null; ok "create exits 0" $?
bash "$B" verify "$T/src" "$T/work" "$T/hdd/p4.tar.zst" > "$T/verify.out" 2>&1; ok "a clean backup verifies with 0 differences" $?
grep -q 'xattr and ACL check' "$T/verify.out" && ! grep -q FAIL "$T/verify.out"; ok "verify printed all three PASS lines and no FAIL" $?

echo "-- controls: each tampering must make verify fail"
fresh
sx "$T/src/gino/xa" user.k 7632
bash "$B" verify "$T/src" "$T/work" "$T/hdd/p4.tar.zst" > "$T/v.out" 2>&1; rc=$?
[ $rc != 0 ]; ok "xattr value changed: verify fails" $?
grep -q 'PASS tar --compare' "$T/v.out" && grep -q 'FAIL xattr' "$T/v.out"; ok "xattr value changed: tar --compare alone passes, the xattr check catches it" $?
fresh
python3 -c "import os,sys; os.removexattr(sys.argv[1], 'user.k')" "$T/src/gino/xa"
bash "$B" verify "$T/src" "$T/work" "$T/hdd/p4.tar.zst" > "$T/v.out" 2>&1; [ $? != 0 ]; ok "xattr removed: verify fails" $?
fresh
setfacl -m u:nobody:rw "$T/src/gino/acl"
bash "$B" verify "$T/src" "$T/work" "$T/hdd/p4.tar.zst" > "$T/v.out" 2>&1; [ $? != 0 ]; ok "ACL changed: verify fails" $?
fresh
echo changed >> "$T/src/gino/blob.bin"
bash "$B" verify "$T/src" "$T/work" "$T/hdd/p4.tar.zst" > "$T/v.out" 2>&1; [ $? != 0 ]; ok "content changed: verify fails" $?
fresh
chmod 600 "$T/src/gino/notes.txt"
bash "$B" verify "$T/src" "$T/work" "$T/hdd/p4.tar.zst" > "$T/v.out" 2>&1; [ $? != 0 ]; ok "mode changed: verify fails" $?
fresh
cp "$T/hdd/p4.tar.zst" "$T/bad.tar.zst"; printf '\x55' | dd of="$T/bad.tar.zst" bs=1 seek=100 conv=notrunc status=none
bash "$B" verify "$T/src" "$T/work" "$T/bad.tar.zst" > "$T/v.out" 2>&1; [ $? != 0 ]; ok "a flipped archive byte: verify fails" $?

echo "-- copy, encrypt, decrypt-verify"
fresh
bash "$B" copy "$T/hdd/p4.tar.zst" "$T/work" "$T/ssd" > /dev/null; ok "copy keeps the SHA-256" $?
printf 'test-passphrase-one\n' > "$T/pass1"; printf 'test-passphrase-two\n' > "$T/pass2"
export OCHNA_BACKUP_GPG_OPTS="--batch --pinentry-mode loopback --passphrase-file $T/pass1"
bash "$B" encrypt "$T/hdd/p4.tar.zst" "$T/ext" > /dev/null 2>&1; ok "encrypt exits 0" $?
bash "$B" verify-enc "$T/ext/p4.tar.zst.gpg" "$T/work" > /dev/null 2>&1; ok "the decrypted SHA-256 equals the archive's" $?
export OCHNA_BACKUP_GPG_OPTS="--batch --pinentry-mode loopback --passphrase-file $T/pass2"
bash "$B" verify-enc "$T/ext/p4.tar.zst.gpg" "$T/work" > /dev/null 2>&1; [ $? != 0 ]; ok "a wrong passphrase does not verify" $?
unset OCHNA_BACKUP_GPG_OPTS

echo "-- refusals"
OCHNA_BACKUP_ALLOW_RW=0 bash "$B" check-src "$T/src" > /dev/null 2>&1; [ $? = 2 ]; ok "a read-write source is refused" $?
PROJ=$HOME/Desktop/projects
if findmnt -no SOURCE -T "$PROJ" 2> /dev/null | grep -q '^/dev/nvme0n1p4\['; then
    bash "$B" check-dest "$PROJ/backup-test-never-created" > /dev/null 2>&1; [ $? = 2 ]; ok "a destination under the p4 bind mount is refused" $?
    [ ! -e "$PROJ/backup-test-never-created" ]; ok "the refused bind-mount destination was not created" $?
    OCHNA_BACKUP_ALLOW_RW=0 bash "$B" check-src "$PROJ" > /dev/null 2>&1; [ $? = 2 ]; ok "the p4 bind mount is refused as a source while it is read-write" $?
else
    echo "SKIP bind-mount cases (no p4 bind at $PROJ)"
fi
if [ -d /mnt/ubuntu-home/gino ]; then
    OCHNA_BACKUP_ALLOW_RW=0 bash "$B" check-src /mnt/ubuntu-home > /dev/null 2>&1; [ $? = 2 ]; ok "p4 at its fstab mount is refused as a source while read-write" $?
    bash "$B" check-dest /mnt/ubuntu-home/gino/backup-test-never-created > /dev/null 2>&1; [ $? = 2 ]; ok "a destination on nvme0n1 is refused" $?
    [ ! -e /mnt/ubuntu-home/gino/backup-test-never-created ]; ok "the refused destination was not created" $?
else
    echo "SKIP nvme0n1 destination (p4 is not mounted here)"
fi
bash "$B" create "$T/src" "$T/work" "$T/hdd" > /dev/null 2>&1; [ $? = 2 ]; ok "create refuses to overwrite an existing archive" $?
if [ "$(id -u)" != 0 ]; then # root reads a mode 000 directory, so this case needs an ordinary user
    mk_src; mkdir "$T/src/gino/locked"; echo s > "$T/src/gino/locked/f"; chmod 000 "$T/src/gino/locked"
    bash "$B" plan "$T/src" "$T/work" "$T/drop.conf" > /dev/null 2>&1; [ $? != 0 ]; ok "plan fails on an unreadable directory" $?
    [ ! -e "$T/work/filelist.nul" ]; ok "a failed plan leaves no file list" $?
    bash "$B" create "$T/src" "$T/work" "$T/hdd" > /dev/null 2>&1; [ $? = 2 ]; ok "create refuses without a clean plan" $?
    chmod 700 "$T/src/gino/locked"
fi
exit $fail
