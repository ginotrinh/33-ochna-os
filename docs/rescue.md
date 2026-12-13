# Rescue: the OchnaOS on the NVMe does not start, or you need its files

The OchnaOS on the SATA SSD is never touched by the installer, so it is the way in. This runs without Claude. Read it to the end first.

## 1. Start from the SATA SSD

Power on, press F12, pick the entry of the 512 GB SATA SSD. On the P50 it showed as "ATA HDD3"; if unsure, try the "ATA HDD" entries one by one: the right one shows the OchnaOS menu. The menu must have no line "Ubuntu".

## 2. Find the NVMe partitions by id

The two roots share the label "ochna-root", so never mount by label. `-part1` is the ESP (512 MiB), `-part2` the root (about 122 GiB), `-part4` the data (about 810 GiB). Several names point to the same partition (with the serial, with `_1`, and `nvme-eui.…`): use any one of them.

```
ls -l /dev/disk/by-id | grep -i nvme
```

## 3. Mount the NVMe root read-only

The data partition needs no mount: the SATA system already mounts it by `fstab` at `/mnt/ubuntu-home` (read-write), so your files are in `/mnt/ubuntu-home/gino`.

```
sudo mkdir -p /mnt/nvme-root
sudo mount -o ro /dev/disk/by-id/<nvme id>-part2 /mnt/nvme-root
ls /mnt/nvme-root/etc/os-release /mnt/ubuntu-home/gino
```

## 4. Read why it did not start

```
sudo journalctl --directory=/mnt/nvme-root/var/log/journal --list-boots | tail -3
sudo journalctl --directory=/mnt/nvme-root/var/log/journal -b 0 -p err --no-pager | tail -40
```

`-b 0` is the latest boot of the NVMe system. A flood of `Broken pipe` lines from `xdg-desktop-portal-cosmic` in the last second is shutdown noise (seen at the end of a normal boot). No `/var/log/journal` directory means the logs were only in RAM and are gone. Send the output to Claude. Do not repair anything by hand.

## 5. Unmount and go back

```
sudo umount /mnt/nvme-root
```

Reboot without F12: the firmware boot order starts the NVMe again.
