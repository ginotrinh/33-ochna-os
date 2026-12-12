#!/usr/bin/env bash
# OCHNA-G8: back up the Ubuntu /home partition (p4) before OchnaOS replaces p1 to p3 (SPEC stage 8 criterion 1).
# Runs from the SATA SSD without the repo or Claude: needs bash, tar, zstd, gpg, python3, sha256sum, findmnt, df.
#
#   backup.sh check-src  SRC                      refuse a source that is mounted read-write
#   backup.sh check-dest DIR                      refuse a destination on nvme0n1 (create and copy also refuse the source's disk and too little space)
#   backup.sh plan    SRC WORK [DROP_CONF]        what goes in, what is dropped, how big; writes WORK/filelist.nul and WORK/plan.bytes
#   backup.sh create  SRC WORK DEST               tar | zstd into DEST/p4.tar.zst, SHA-256 into WORK/p4.tar.zst.sha256
#   backup.sh verify  SRC WORK ARCHIVE            SHA-256, `tar --compare` against SRC, xattr and ACL check; exit 0 = 0 differences
#   backup.sh copy    ARCHIVE WORK DEST           copy to another disk and compare the SHA-256 with the recorded one
#   backup.sh encrypt ARCHIVE DEST                gpg symmetric AES256 of the archive into DEST/p4.tar.zst.gpg
#   backup.sh verify-enc ENCRYPTED WORK           decrypt to a pipe and compare the SHA-256 with the recorded one
#
# SRC must be mounted read-only (p4 frozen), so a compare can only differ when the backup is wrong. The passphrase is typed
# at the gpg prompt: it is never an argument, an environment variable or a log line. Nothing here writes to SRC, to
# nvme0n1, or to the disk SRC is on.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
PY="python3 -I $HERE/ochna_backup.py"
TAR_OPTS=(--xattrs --xattrs-include='*' --acls --numeric-owner)
# Test hooks only. OCHNA_BACKUP_ALLOW_RW lets the tests use a scratch tree; OCHNA_BACKUP_GPG_OPTS carries gpg options
# (the tests give --batch --pinentry-mode loopback --passphrase-file <file>, a path, not the secret).
ALLOW_RW=${OCHNA_BACKUP_ALLOW_RW:-0}
# Default loopback: gpg asks on the terminal itself. The desktop pinentry (pinentry-gnome3 on the P50) needs a display
# and a session bus, which `sudo` in a terminal does not have.
read -r -a GPG_OPTS <<< "${OCHNA_BACKUP_GPG_OPTS:---pinentry-mode loopback}"

die() { echo "REFUSED: $*" >&2; exit 2; }

disk_of() { # /dev/nvme0n1p4 -> nvme0n1 ; /dev/sdb2 -> sdb ; empty only for the tests (ALLOW_RW=1) on a tmpfs
    local src out
    src=$(findmnt -no SOURCE -T "$1" | head -n1) || die "cannot find the file system of $1"
    src=${src%%\[*}   # a bind mount shows /dev/nvme0n1p4[/gino/Desktop/projects]: keep the device
    case $src in
        /dev/*) ;;
        *) [ "$ALLOW_RW" = 1 ] && return 0; die "$1 is not on a block device ($src), so the disk cannot be told" ;;
    esac
    out=$(lsblk -no PKNAME "$src" 2>/dev/null) || die "lsblk cannot tell the disk of $src"
    out=${out%%$'\n'*}
    [ -n "$out" ] || out=$(basename "$src")   # a whole-disk device has no parent
    echo "$out"
}

# p4 is mounted twice (the fstab mount and the Desktop/projects bind), and each mount has its own ro flag, so every
# mount of the file system that holds $1 must be read-only, and so must the file system itself.
check_src() {
    [ -d "$1" ] || die "$1 is not a directory"
    [ "$ALLOW_RW" != 1 ] || return 0
    local mm id opts rw=
    mm=$(findmnt -no MAJ:MIN -T "$1" | head -n1 | tr -d ' ')
    [ -n "$mm" ] || die "cannot find the file system of $1"
    findmnt -no FS-OPTIONS -T "$1" | head -n1 | tr ',' '\n' | grep -qx ro || rw=1
    while read -r id opts; do
        [ "$id" = "$mm" ] || continue
        printf '%s\n' "$opts" | tr ',' '\n' | grep -qx ro || rw=1
    done < <(findmnt -rn -o MAJ:MIN,OPTIONS)
    [ -z "$rw" ] || die "$1: the file system or one of its mounts is read-write; unmount the Desktop/projects bind, then mount it read-only (p4 must be frozen)"
}

check_dest() { # $1 = destination directory (may not exist yet; its parent is looked at)
    local d=$1
    while [ ! -d "$d" ]; do d=$(dirname "$d"); done
    local disk; disk=$(disk_of "$d")
    [ "$disk" != nvme0n1 ] || die "$1 is on nvme0n1, the disk that is about to be replaced"
    [ -z "${SRC_DISK:-}" ] || [ "$disk" != "$SRC_DISK" ] || die "$1 is on the same disk as the source ($SRC_DISK)"
}

need_bytes() { # destination directory, bytes needed
    local d=$1
    while [ ! -d "$d" ]; do d=$(dirname "$d"); done
    local free; free=$(df --output=avail -B1 "$d" | tail -n1 | tr -d ' ')
    [ "$free" -gt "$2" ] || die "$1 has $free bytes free, the archive can need $2"
}

cmd=${1:-}
case "$cmd" in
check-src) check_src "$2" ;;
check-dest) check_dest "$2" ;;
plan)
    SRC=$2 WORK=$3 CONF=${4:-$HERE/drop.conf}
    check_src "$SRC"
    $PY plan "$SRC" "$CONF" "$WORK"
    ;;
create)
    SRC=$2 WORK=$3 DEST=$4
    check_src "$SRC"
    SRC_DISK=$(disk_of "$SRC")
    check_dest "$DEST"
    [ -s "$WORK/filelist.nul" ] || die "run plan first ($WORK/filelist.nul is missing)"
    mkdir -p "$DEST"
    [ ! -e "$DEST/p4.tar.zst" ] || die "$DEST/p4.tar.zst exists; remove it yourself if it is an old try"
    # An upper bound: the compressed archive is not bigger than the file bytes the plan counted.
    need_bytes "$DEST" "$(cat "$WORK/plan.bytes")"
    tar -C "$SRC" --null --no-recursion "${TAR_OPTS[@]}" -T "$WORK/filelist.nul" -cf - \
        | zstd -T0 -3 -q \
        | tee "$DEST/p4.tar.zst" \
        | sha256sum | cut -d' ' -f1 > "$WORK/p4.tar.zst.sha256"
    sync
    echo "archive: $DEST/p4.tar.zst ($(stat -c %s "$DEST/p4.tar.zst") bytes) sha256 $(cat "$WORK/p4.tar.zst.sha256")"
    ;;
verify)
    SRC=$2 WORK=$3 ARCHIVE=$4
    check_src "$SRC"
    fail=0
    got=$(sha256sum "$ARCHIVE" | cut -d' ' -f1)
    if [ "$got" = "$(cat "$WORK/p4.tar.zst.sha256")" ]; then echo "PASS archive SHA-256 matches the one recorded at create"; else echo "FAIL archive SHA-256 differs"; fail=1; fi
    # tar --compare: content, mode, owner, mtime, symlink target, hard links. It does not see xattr changes.
    if zstd -dc "$ARCHIVE" | tar -C "$SRC" "${TAR_OPTS[@]}" -df - 2> "$WORK/compare.err"; then echo "PASS tar --compare: 0 differences"; else echo "FAIL tar --compare (first lines of $WORK/compare.err below)"; head -n 20 "$WORK/compare.err"; fail=1; fi
    if zstd -dc "$ARCHIVE" | $PY check "$SRC" "$WORK"; then echo "PASS xattr and ACL check"; else echo "FAIL xattr and ACL check"; fail=1; fi
    exit $fail
    ;;
copy)
    ARCHIVE=$2 WORK=$3 DEST=$4
    SRC_DISK=$(disk_of "$ARCHIVE")
    check_dest "$DEST"
    need_bytes "$DEST" "$(stat -c %s "$ARCHIVE")"
    mkdir -p "$DEST"
    cp --no-preserve=all "$ARCHIVE" "$DEST/$(basename "$ARCHIVE")"
    sync
    got=$(sha256sum "$DEST/$(basename "$ARCHIVE")" | cut -d' ' -f1)
    [ "$got" = "$(cat "$WORK/p4.tar.zst.sha256")" ] && echo "PASS copy SHA-256 matches" || { echo "FAIL copy SHA-256 differs"; exit 1; }
    ;;
encrypt)
    ARCHIVE=$2 DEST=$3
    check_dest "$DEST"
    need_bytes "$DEST" "$(stat -c %s "$ARCHIVE")"
    mkdir -p "$DEST"
    GPG_TTY=$(tty 2>/dev/null || true); export GPG_TTY
    gpg "${GPG_OPTS[@]}" --symmetric --cipher-algo AES256 --s2k-mode 3 --s2k-digest-algo SHA512 --s2k-count 65011712 \
        --compress-algo none --no-symkey-cache -o "$DEST/$(basename "$ARCHIVE").gpg" "$ARCHIVE"
    echo "encrypted: $DEST/$(basename "$ARCHIVE").gpg ($(stat -c %s "$DEST/$(basename "$ARCHIVE").gpg") bytes)"
    ;;
verify-enc)
    ENC=$2 WORK=$3
    GPG_TTY=$(tty 2>/dev/null || true); export GPG_TTY
    got=$(gpg "${GPG_OPTS[@]}" --no-symkey-cache -d "$ENC" | sha256sum | cut -d' ' -f1)
    [ "$got" = "$(cat "$WORK/p4.tar.zst.sha256")" ] && echo "PASS decrypted SHA-256 matches the archive's" || { echo "FAIL decrypted SHA-256 differs"; exit 1; }
    ;;
*) sed -n '2,18p' "$0"; exit 64 ;;
esac
