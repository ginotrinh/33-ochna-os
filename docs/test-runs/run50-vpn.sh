#!/bin/sh
# OCHNA-G8: bring the Ubuntu VPN setup to OchnaOS (FortiClient VPN-only, its CA certificates,
# OpenVPN configs, the vpn-drop-lan-overlap service). Run with sudo from OchnaOS on the SATA SSD.
# The Ubuntu root is mounted read-only. FortiClient state is only copied aside, never over the new install.
set -eu
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 2; }
case "$(findmnt -no SOURCE /)" in /dev/nvme*) echo "root is on the NVMe, boot OchnaOS from the SATA SSD"; exit 2 ;; esac
H=$(getent passwd "${SUDO_USER:?run with sudo from your user}" | cut -d: -f6)
DEB=$(ls /mnt/ubuntu-home/"$SUDO_USER"/Downloads/forticlient_vpn_*_amd64.deb)
VPN=$H/Desktop/projects/0-gaos/environments/ubuntu-p50/vpn-wah
CARRY=$H/ochna-vpn-carry

echo "=== FortiClient VPN-only"
# OCHNA-G8: the deb does not depend on pkexec, and without it the GUI unlock button does nothing
apt-get install -y "$DEB" pkexec

M=$(mktemp -d)
mount -o ro,noload /dev/nvme0n1p2 "$M"
trap 'umount "$M"; rmdir "$M"' EXIT

echo "=== CA certificates"
if [ -d "$M/usr/local/share/ca-certificates" ]; then
    cp -rv "$M/usr/local/share/ca-certificates/." /usr/local/share/ca-certificates/
    update-ca-certificates
fi

echo "=== OpenVPN configs"
if [ -d "$M/etc/openvpn" ]; then
    (cd "$M" && find etc/openvpn -type f ! -name update-resolv-conf -exec cp -v --parents {} / \;)
fi

echo "=== keep a copy of the old FortiClient state in $CARRY"
mkdir -p "$CARRY"
for d in etc/forticlient var/lib/forticlient; do
    [ -d "$M/$d" ] && (cd "$M" && cp -a --parents "$d" "$CARRY")
done
chown -R "$SUDO_USER": "$CARRY"
chmod 700 "$CARRY"

echo "=== vpn-drop-lan-overlap"
install -m 755 "$VPN/vpn-drop-lan-overlap" /usr/local/sbin/vpn-drop-lan-overlap
install -m 644 "$VPN/vpn-drop-lan-overlap.service" /etc/systemd/system/vpn-drop-lan-overlap.service
systemctl daemon-reload
systemctl enable --now vpn-drop-lan-overlap

echo "=== result"
dpkg-query -W forticlient openvpn
systemctl is-active vpn-drop-lan-overlap
ls /etc/apt/sources.list.d/
