//! OCHNA-I1: block devices from `lsblk -P` and which whole disks may be erased.

use std::collections::HashMap;

/// One `lsblk -P` row (disk, partition, lvm, crypt, loop, rom...).
#[derive(Debug, Clone)]
pub struct Dev {
    pub path: String,
    pub kind: String,
    pub size: u64,
    pub model: String,
    pub serial: String,
    pub tran: String,
    pub mountpoint: String,
    pub parent: String,
    pub fstype: String,
    pub label: String,
}

/// A whole disk with the reason it must not be erased, if any.
#[derive(Debug, Clone)]
pub struct Disk {
    pub dev: Dev,
    pub refused: Option<String>,
}

/// Columns read from lsblk.
pub const COLUMNS: &str = "PATH,TYPE,SIZE,MODEL,SERIAL,TRAN,MOUNTPOINT,PKNAME,FSTYPE,LABEL";

/// Parse `lsblk -P -p -b -o COLUMNS` output.
pub fn parse_lsblk(out: &str) -> Vec<Dev> {
    out.lines().filter(|l| !l.trim().is_empty()).map(|l| {
        let f = pairs(l);
        let get = |k: &str| f.get(k).cloned().unwrap_or_default();
        Dev {
            path: get("PATH"),
            kind: get("TYPE"),
            size: get("SIZE").parse().unwrap_or(0),
            model: get("MODEL"),
            serial: get("SERIAL"),
            tran: get("TRAN"),
            mountpoint: get("MOUNTPOINT"),
            parent: get("PKNAME"),
            fstype: get("FSTYPE"),
            label: get("LABEL"),
        }
    }).collect()
}

/// `KEY="value" KEY2="value"` pairs; lsblk escapes quotes inside values as `\x22`.
fn pairs(line: &str) -> HashMap<String, String> {
    let mut m = HashMap::new();
    let mut rest = line.trim();
    while let Some(eq) = rest.find("=\"") {
        let key = rest[..eq].trim().to_string();
        let after = &rest[eq + 2..];
        let Some(end) = after.find('"') else { break };
        m.insert(key, after[..end].replace("\\x22", "\"").replace("\\x20", " "));
        rest = &after[end + 1..];
    }
    m
}

/// Top-level disk of a device by walking PKNAME (partition → disk, lvm → partition → disk).
fn top_disk<'a>(devs: &'a [Dev], path: &str) -> Option<&'a Dev> {
    let by_path: HashMap<&str, &Dev> = devs.iter().map(|d| (d.path.as_str(), d)).collect();
    let mut cur = *by_path.get(path)?;
    for _ in 0..16 {
        if cur.parent.is_empty() {
            return Some(cur);
        }
        cur = *by_path.get(cur.parent.as_str())?;
    }
    None
}

/// Whole disks (TYPE=disk) with a refusal reason when the disk holds anything mounted
/// (the running system, the live medium, the image file, swap) or is too small for the image.
pub fn classify(devs: &[Dev], min_bytes: u64) -> Vec<Disk> {
    let mut busy: HashMap<String, Vec<String>> = HashMap::new();
    for d in devs.iter().filter(|d| !d.mountpoint.is_empty()) {
        if let Some(top) = top_disk(devs, &d.path) {
            busy.entry(top.path.clone()).or_default().push(d.mountpoint.clone());
        }
    }
    devs.iter().filter(|d| d.kind == "disk").map(|d| {
        let refused = if let Some(m) = busy.get(&d.path) {
            Some(format!("in use (mounted: {})", m.join(", ")))
        } else if d.size < min_bytes {
            Some(format!("too small ({} GB, need {} GB)", d.size / 1_000_000_000, min_bytes.div_ceil(1_000_000_000)))
        } else {
            None
        };
        Disk { dev: d.clone(), refused }
    }).collect()
}

/// What is on a disk now, e.g. "ntfs WIN11, vfat" (partitions with a filesystem).
pub fn contents(devs: &[Dev], disk: &str) -> String {
    let parts: Vec<String> = devs.iter().filter(|d| d.parent == disk && !d.fstype.is_empty())
        .map(|d| if d.label.is_empty() { d.fstype.clone() } else { format!("{} {}", d.fstype, d.label) }).collect();
    if parts.is_empty() { "no filesystems".into() } else { parts.join(", ") }
}

/// Replace every old partition GUID with its new value; drop the live-medium option and serial consoles
/// (the last console= is /dev/console, and a laptop shows only tty0).
pub fn rewrite_ids(text: &str, map: &[(String, String)]) -> String {
    let mut s = text.to_string();
    for (old, new) in map {
        s = s.replace(old.as_str(), new.as_str());
        s = s.replace(old.to_uppercase().as_str(), new.as_str());
    }
    s.lines().map(|l| {
        l.split(' ').filter(|w| *w != "ochna.live" && !w.starts_with("console=ttyS")).collect::<Vec<_>>().join(" ")
    }).collect::<Vec<_>>().join("\n") + if text.ends_with('\n') { "\n" } else { "" }
}

#[cfg(test)]
mod tests {
    use super::*;

    const LSBLK: &str = r#"PATH="/dev/sda" TYPE="disk" SIZE="2000398934016" MODEL="WDC WD20SPZX" SERIAL="WX1" TRAN="sata" MOUNTPOINT="" PKNAME=""
PATH="/dev/sda1" TYPE="part" SIZE="2000397795328" MODEL="" SERIAL="" TRAN="" MOUNTPOINT="" PKNAME="/dev/sda"
PATH="/dev/sdb" TYPE="disk" SIZE="512110190592" MODEL="SAMSUNG\x20MZNLN512" SERIAL="S2" TRAN="sata" MOUNTPOINT="" PKNAME=""
PATH="/dev/sdb2" TYPE="part" SIZE="511000000000" MODEL="" SERIAL="" TRAN="" MOUNTPOINT="" PKNAME="/dev/sdb" FSTYPE="ntfs" LABEL="WIN11"
PATH="/dev/nvme0n1" TYPE="disk" SIZE="1000204886016" MODEL="Samsung SSD 980 1TB" SERIAL="S3" TRAN="nvme" MOUNTPOINT="" PKNAME=""
PATH="/dev/nvme0n1p2" TYPE="part" SIZE="120000000000" MODEL="" SERIAL="" TRAN="nvme" MOUNTPOINT="/" PKNAME="/dev/nvme0n1"
PATH="/dev/nvme0n1p4" TYPE="part" SIZE="869000000000" MODEL="" SERIAL="" TRAN="nvme" MOUNTPOINT="" PKNAME="/dev/nvme0n1"
PATH="/dev/mapper/vg-home" TYPE="lvm" SIZE="800000000000" MODEL="" SERIAL="" TRAN="" MOUNTPOINT="/home" PKNAME="/dev/nvme0n1p4"
PATH="/dev/sdc" TYPE="disk" SIZE="8000000000" MODEL="USB stick" SERIAL="U1" TRAN="usb" MOUNTPOINT="" PKNAME=""
"#;

    fn find<'a>(d: &'a [Disk], p: &str) -> &'a Disk {
        d.iter().find(|x| x.dev.path == p).unwrap()
    }

    #[test]
    fn running_system_and_small_disks_are_refused() {
        let devs = parse_lsblk(LSBLK);
        assert_eq!(devs[2].model, "SAMSUNG MZNLN512");
        let disks = classify(&devs, 13_000_000_000);
        assert_eq!(disks.len(), 4);
        assert!(find(&disks, "/dev/sdb").refused.is_none());
        assert!(find(&disks, "/dev/sda").refused.is_none());
        let nvme = find(&disks, "/dev/nvme0n1").refused.clone().unwrap();
        assert!(nvme.contains("/") && nvme.contains("/home"), "{nvme}");
        assert!(find(&disks, "/dev/sdc").refused.clone().unwrap().starts_with("too small"));
        assert_eq!(contents(&devs, "/dev/sdb"), "ntfs WIN11");
        assert_eq!(contents(&devs, "/dev/sdc"), "no filesystems");
    }

    #[test]
    fn ids_rewritten_and_live_option_dropped() {
        let map = vec![("aaaa-1111".to_string(), "bbbb-2222".to_string())];
        let cmd = "root=PARTUUID=aaaa-1111 rw ochna.live console=tty0 console=ttyS0,115200\n";
        assert_eq!(rewrite_ids(cmd, &map), "root=PARTUUID=bbbb-2222 rw console=tty0\n");
        let fstab = "# c\nPARTUUID=AAAA-1111  /  ext4  defaults  0  1\n";
        assert_eq!(rewrite_ids(fstab, &map), "# c\nPARTUUID=bbbb-2222  /  ext4  defaults  0  1\n");
    }
}
