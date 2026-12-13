#!/usr/bin/env bash
# OCHNA-B1: build the OchnaOS base disk image (UEFI, GPT, systemd-boot) without root.
# Usage: base/build.sh   (KERNEL_DIR=out: local kernel debs; MMDEBSTRAP_MODE=root: CI container as root)
# Needs: mmdebstrap (unshare mode), mkfs.ext4 >= 1.47.1 with libarchive13t64, mkfs.vfat, mtools, sfdisk, qemu-img, curl
# Output: out/ochna-base.qcow2, out/ochna-base.txt (kernel, sizes, build time)
# Exit: 0 built | 1 build or check failure | 2 missing tool
set -euo pipefail
# OCHNA-B4: UTF-8 locale so mkfs.ext4 (libarchive) can read UTF-8 path names in the tar
export LC_ALL=C.UTF-8

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
OUT="$ROOT/out"
WORK="$ROOT/build/base"
REPO="ginotrinh/33-ochna-os"
SUITE=resolute
MIRROR=http://archive.ubuntu.com/ubuntu
COMPONENTS="main restricted universe multiverse"
ROOT_SIZE="${ROOT_SIZE:-6G}"
ESP_MIB=512
START="$(date +%s)"

die() { echo "base/build.sh: $1" >&2; exit "${2:-1}"; }
log() { echo "base/build.sh: $*"; }

for t in mmdebstrap mkfs.ext4 mkfs.vfat mmd mcopy sfdisk qemu-img curl sha256sum zstd; do
    command -v "$t" >/dev/null || die "missing tool: $t" 2
done

rm -rf "$WORK"
mkdir -p "$WORK/kernel" "$OUT"

# OCHNA-B1: kernel packages from GitHub Releases, or KERNEL_DIR
if [ -n "${KERNEL_DIR:-}" ]; then
    cp "$KERNEL_DIR"/linux-image-*-ochna_*.deb "$KERNEL_DIR"/linux-headers-*-ochna_*.deb "$KERNEL_DIR"/SHA256SUMS "$WORK/kernel/"
else
    # OCHNA-B4: release tag from the kernel-status branch; direct download URLs avoid the API rate limit
    KVER="${KERNEL_VERSION:-$("$ROOT/kernel/state.sh" get built)}"
    [ -n "$KVER" ] || die "no built kernel on branch kernel-status"
    BASE_URL="https://github.com/$REPO/releases/download/v$KVER-ochna"
    curl -fsSL -o "$WORK/kernel/SHA256SUMS" "$BASE_URL/SHA256SUMS"
    awk '{sub(/^\.\//, "", $2); print $2}' "$WORK/kernel/SHA256SUMS" | while read -r f; do
        curl -fsSL -o "$WORK/kernel/$f" "$BASE_URL/$f"
    done
fi
(cd "$WORK/kernel" && sha256sum -c SHA256SUMS) || die "kernel checksum mismatch"
IMAGE_DEB="$(ls "$WORK"/kernel/linux-image-*-ochna_*.deb | head -n1)"
HEADERS_DEB="$(ls "$WORK"/kernel/linux-headers-*-ochna_*.deb | head -n1)"
KREL="$(basename "$IMAGE_DEB" | sed -n 's/^linux-image-\(.*-ochna\)_.*/\1/p')"
[ -n "$KREL" ] || die "cannot read kernel release from $IMAGE_DEB"
log "kernel $KREL"
# OCHNA-U5: linux-ochna metapackage and ochna-archive-keyring, installed with the kernel
# OCHNA-A007: ochna-release too, so a new image carries the system name
rm -rf "$OUT/packaging"
"$ROOT/packaging/linux-ochna/build.sh" "$WORK/kernel" >/dev/null || die "linux-ochna build failed"
"$ROOT/packaging/keyring/build.sh" >/dev/null || die "ochna-archive-keyring build failed"
"$ROOT/packaging/release/build.sh" >/dev/null || die "ochna-release build failed"
OCHNA_DEBS="$(ls "$OUT"/packaging/linux-ochna_*.deb "$OUT"/packaging/ochna-archive-keyring_*.deb "$OUT"/packaging/ochna-release_*.deb | xargs)"

# OCHNA-B1: root filesystem as a tar, built in a user namespace
PKGS="$(grep -vE '^\s*(#|$)' "$HERE/packages.txt" | paste -sd, -)"
# OCHNA-D3: DESKTOP_DIR=<dir of desktop .deb files> adds the ochna-aero desktop to the image
DESKTOP_HOOKS=()
if [ -n "${DESKTOP_DIR:-}" ]; then
    ls "$DESKTOP_DIR"/*.deb >/dev/null || die "no .deb in $DESKTOP_DIR"
    DESKTOP_PKGS="$(grep -vE '^\s*(#|$)' "$ROOT/desktop/packages.txt" | xargs)"
    # OCHNA-D6: the desktop-* artifacts now carry ochna-boot, and installing it makes the menu the systemd-boot
    # default; keep it out of the image (installed with apt) until the menu has booted the P50 once
    DESKTOP_DEBS="$(ls "$DESKTOP_DIR"/*.deb | grep -v '/ochna-boot_' | xargs)"
    DESKTOP_HOOKS=(
        --customize-hook="mkdir -p \"\$1/tmp/desktop\""
        --customize-hook="copy-in $DESKTOP_DEBS /tmp/desktop"
        --customize-hook="chroot \"\$1\" sh -c 'DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends /tmp/desktop/*.deb $DESKTOP_PKGS && rm -rf /tmp/desktop'"
        # OCHNA-N2: greeter WirePlumber without Bluetooth; tmpfiles creates the greeter's config dirs at boot, owned by the greeter
        --customize-hook="mkdir -p \"\$1/usr/share/ochna/greeter\""
        --customize-hook="copy-in $ROOT/desktop/greeter/50-ochna-greeter-no-bluetooth.conf /usr/share/ochna/greeter"
        --customize-hook="upload $ROOT/desktop/greeter/ochna-greeter.tmpfiles /usr/lib/tmpfiles.d/ochna-greeter.conf"
    )
    ROOT_SIZE="${ROOT_SIZE_DESKTOP:-12G}"
fi
# OCHNA-I1: partition GUIDs chosen now; fstab and the kernel command line name partitions by PARTUUID
ROOT_PARTUUID="$(cat /proc/sys/kernel/random/uuid)"
ESP_PARTUUID="$(cat /proc/sys/kernel/random/uuid)"
FILL="s/@ROOT_PARTUUID@/$ROOT_PARTUUID/g; s/@ESP_PARTUUID@/$ESP_PARTUUID/g"
CMDLINE="$(sed "$FILL" "$HERE/rootfs/etc/kernel/cmdline")"
mmdebstrap --mode="${MMDEBSTRAP_MODE:-unshare}" --variant=apt --format=tar \
    --include="$PKGS" \
    --aptopt='APT::Install-Recommends "false"' \
    --setup-hook='mkdir -p "$1/etc/apt/preferences.d"' \
    --setup-hook="copy-in $HERE/rootfs/etc/apt/preferences.d/ochna-kernel /etc/apt/preferences.d" \
    --customize-hook="copy-in $IMAGE_DEB $HEADERS_DEB $OCHNA_DEBS /tmp" \
    --customize-hook='chroot "$1" sh -c "DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends /tmp/linux-*.deb /tmp/ochna-archive-keyring_*.deb /tmp/ochna-release_*.deb && rm -f /tmp/linux-*.deb /tmp/ochna-archive-keyring_*.deb /tmp/ochna-release_*.deb"' \
    "${DESKTOP_HOOKS[@]}" \
    --customize-hook="sync-in $HERE/rootfs /" \
    --customize-hook="sed -i '$FILL' \"\$1/etc/fstab\" \"\$1/etc/kernel/cmdline\"" \
    --customize-hook='mkdir -p "$1/boot/efi"' \
    --customize-hook='chroot "$1" systemctl enable ochna-ssh-hostkeys.service NetworkManager.service ssh.socket' \
    --customize-hook='rm -f "$1"/etc/ssh/ssh_host_*' \
    --customize-hook="download /boot/vmlinuz-$KREL $WORK/vmlinuz" \
    --customize-hook="download /boot/initrd.img-$KREL $WORK/initrd.img" \
    --customize-hook="download /usr/lib/systemd/boot/efi/systemd-bootx64.efi $WORK/systemd-bootx64.efi" \
    "$SUITE" "$WORK/rootfs.tar" \
    "deb $MIRROR $SUITE $COMPONENTS" \
    "deb $MIRROR $SUITE-updates $COMPONENTS" \
    "deb http://security.ubuntu.com/ubuntu $SUITE-security $COMPONENTS"

# OCHNA-B1: no keys or passwords in the image
if tar -tf "$WORK/rootfs.tar" | grep -qE 'etc/ssh/ssh_host_'; then die "SSH host keys left in image"; fi
ROOT_PW="$(tar -xOf "$WORK/rootfs.tar" ./etc/shadow | awk -F: '$1=="root"{print $2}')"
case "$ROOT_PW" in '*'*|'!'*) ;; *) die "root has a password in the image" ;; esac
if tar -tf "$WORK/rootfs.tar" | grep -E '(^|/)\.ssh/authorized_keys$'; then die "authorized_keys left in image"; fi
# OCHNA-I1: PARTUUID placeholders filled in
if tar -xOf "$WORK/rootfs.tar" ./etc/fstab ./etc/kernel/cmdline | grep -q '@[A-Z_]*@'; then die "PARTUUID placeholder left in fstab or cmdline"; fi

# OCHNA-B1: EFI system partition with systemd-boot and the kernel
ESP="$WORK/esp.img"
truncate -s "${ESP_MIB}M" "$ESP"
mkfs.vfat -F 32 -n OCHNA-ESP "$ESP" >/dev/null
# OCHNA-U2: same layout and entry format as base/rootfs/usr/lib/ochna/esp-sync
mmd -i "$ESP" ::/EFI ::/EFI/BOOT ::/loader ::/loader/entries ::/ochna "::/ochna/$KREL"
mcopy -i "$ESP" "$WORK/systemd-bootx64.efi" ::/EFI/BOOT/BOOTX64.EFI
mcopy -i "$ESP" "$WORK/vmlinuz" "::/ochna/$KREL/vmlinuz"
mcopy -i "$ESP" "$WORK/initrd.img" "::/ochna/$KREL/initrd.img"
printf 'default ochna-%s.conf\ntimeout 3\n' "$KREL" > "$WORK/loader.conf"
printf 'title OchnaOS\nversion %s\nsort-key ochna\nlinux /ochna/%s/vmlinuz\ninitrd /ochna/%s/initrd.img\noptions %s\n' \
    "$KREL" "$KREL" "$KREL" "$CMDLINE" > "$WORK/entry.conf"
mcopy -i "$ESP" "$WORK/loader.conf" ::/loader/loader.conf
mcopy -i "$ESP" "$WORK/entry.conf" "::/loader/entries/ochna-$KREL.conf"

# OCHNA-B1: root partition filled from the tar, ownership kept
truncate -s "$ROOT_SIZE" "$WORK/root.img"
mkfs.ext4 -q -L ochna-root -d "$WORK/rootfs.tar" "$WORK/root.img"

# OCHNA-B1: GPT disk: ESP then x86-64 root
ROOT_BYTES="$(stat -c %s "$WORK/root.img")"
DISK="$WORK/disk.raw"
truncate -s $(( (1 + ESP_MIB + 1) * 1024 * 1024 + ROOT_BYTES )) "$DISK"
printf 'label: gpt\nstart=1MiB, size=%sMiB, type=U, name="esp", uuid=%s\nstart=%sMiB, size=%s, type=4f68bce3-e8cd-4db1-96e7-fbcaf984b709, name="root", uuid=%s\n' \
    "$ESP_MIB" "$ESP_PARTUUID" "$(( 1 + ESP_MIB ))" "$(( ROOT_BYTES / 512 ))" "$ROOT_PARTUUID" | sfdisk -q "$DISK"
dd if="$ESP" of="$DISK" bs=1M seek=1 conv=notrunc status=none
dd if="$WORK/root.img" of="$DISK" bs=1M seek=$(( 1 + ESP_MIB )) conv=notrunc status=none
qemu-img convert -O qcow2 "$DISK" "$OUT/ochna-base.qcow2"
# OCHNA-I1: raw disk for ochna-install
zstd -q -T0 -10 -f -o "$OUT/ochna-base.img.zst" "$DISK"
(cd "$OUT" && sha256sum ochna-base.img.zst > ochna-base.img.zst.sha256)

END="$(date +%s)"
{
    echo "kernel=$KREL"
    echo "build_seconds=$(( END - START ))"
    echo "rootfs_tar_bytes=$(stat -c %s "$WORK/rootfs.tar")"
    echo "qcow2_bytes=$(stat -c %s "$OUT/ochna-base.qcow2")"
    echo "img_zst_bytes=$(stat -c %s "$OUT/ochna-base.img.zst")"
    echo "root_partuuid=$ROOT_PARTUUID"
    echo "packages_installed=$(tar -xOf "$WORK/rootfs.tar" ./var/lib/dpkg/status | grep -c '^Package: ')"
} > "$OUT/ochna-base.txt"
log "done"
cat "$OUT/ochna-base.txt"
