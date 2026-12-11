//! OCHNA-G8: replace named system partitions in front of a kept data partition.
//! Pure functions: parse `sfdisk --dump`, accept or refuse, build the new table.

pub const SECTOR: u64 = 512;
/// 1 MiB in sectors.
const ALIGN: u64 = 2048;

/// One partition line of an `sfdisk --dump`.
#[derive(Debug, Clone, PartialEq)]
pub struct Part {
    pub node: String,
    pub slot: u32,
    pub start: u64,
    pub size: u64,
    pub kind: String,
    /// Lower case.
    pub uuid: String,
    pub name: String,
    /// The line as sfdisk printed it.
    pub line: String,
}

#[derive(Debug, Clone)]
pub struct Table {
    /// Lines before the first partition, kept verbatim (label, label-id, first-lba, last-lba...).
    pub header: Vec<String>,
    pub parts: Vec<Part>,
}

/// What the caller declares about the target disk.
#[derive(Debug, Clone)]
pub struct Declared {
    pub keep_uuid: String,
    pub keep_start: u64,
    pub keep_sectors: u64,
    pub erase: Vec<String>,
}

#[derive(Debug, Clone)]
pub struct Plan {
    pub erase: Vec<Part>,
    pub keep: Part,
    pub esp_slot: u32,
    pub esp_start: u64,
    pub esp_sectors: u64,
    pub root_slot: u32,
    pub root_start: u64,
    pub root_sectors: u64,
}

fn field<'a>(line: &'a str, key: &str) -> Option<&'a str> {
    let after = line.split_once(&format!("{key}="))?.1.trim_start();
    match after.strip_prefix('"') {
        Some(q) => q.split('"').next(),
        None => after.split(',').next().map(str::trim),
    }
}

/// Parse `sfdisk --dump` of a GPT disk with 512-byte sectors.
pub fn parse_dump(out: &str) -> Result<Table, String> {
    let mut header = Vec::new();
    let mut parts = Vec::new();
    for line in out.lines().filter(|l| !l.trim().is_empty()) {
        let Some((node, rest)) = line.split_once(" : ") else {
            header.push(line.to_string());
            continue;
        };
        let node = node.trim().to_string();
        let digits = node.len() - node.trim_end_matches(|c: char| c.is_ascii_digit()).len();
        let slot = node[node.len() - digits..].parse().map_err(|_| format!("no partition number in {node}"))?;
        let number = |k: &str| field(rest, k).and_then(|v| v.parse::<u64>().ok()).ok_or_else(|| format!("no {k} for {node}"));
        parts.push(Part {
            slot,
            start: number("start")?,
            size: number("size")?,
            kind: field(rest, "type").unwrap_or_default().to_string(),
            uuid: field(rest, "uuid").ok_or_else(|| format!("no uuid for {node}"))?.to_lowercase(),
            name: field(rest, "name").unwrap_or_default().to_string(),
            line: line.to_string(),
            node,
        });
    }
    if !header.iter().any(|l| l.trim() == "label: gpt") {
        return Err("not a GPT disk".into());
    }
    if header.iter().any(|l| l.trim().starts_with("sector-size:") && l.trim() != "sector-size: 512") {
        return Err("sector size is not 512 bytes".into());
    }
    Ok(Table { header, parts })
}

/// Parse `<partuuid>:<start sector>:<sectors>`.
pub fn parse_keep(v: &str) -> Option<(String, u64, u64)> {
    let mut f = v.split(':');
    let (u, s, n) = (f.next()?, f.next()?.parse().ok()?, f.next()?.parse().ok()?);
    (f.next().is_none() && !u.is_empty()).then(|| (u.to_lowercase(), s, n))
}

/// Accept the declared replacement or say why not. `mounted` lists mount points on the target disk,
/// `esp` and `root` are the image partition sizes in sectors.
pub fn plan(t: &Table, d: &Declared, mounted: &[String], esp: u64, root: u64) -> Result<Plan, String> {
    if !mounted.is_empty() {
        return Err(format!("the disk has mounted partitions: {}", mounted.join(", ")));
    }
    let by_uuid = |u: &str| t.parts.iter().find(|p| p.uuid == u.to_lowercase());
    let keep = by_uuid(&d.keep_uuid).ok_or_else(|| format!("data partition {} is not on this disk", d.keep_uuid))?;
    if keep.start != d.keep_start || keep.size != d.keep_sectors {
        return Err(format!("data partition is at {}+{}, declared {}+{}", keep.start, keep.size, d.keep_start, d.keep_sectors));
    }
    if d.erase.is_empty() {
        return Err("no partition to erase was declared".into());
    }
    let mut erase: Vec<Part> = Vec::new();
    for u in &d.erase {
        let p = by_uuid(u).ok_or_else(|| format!("partition to erase {u} is not on this disk"))?;
        if p.uuid == keep.uuid || erase.iter().any(|e| e.uuid == p.uuid) {
            return Err(format!("partition {u} is the data partition or declared twice"));
        }
        if p.start + p.size > keep.start {
            return Err(format!("{} is not in front of the data partition", p.node));
        }
        erase.push(p.clone());
    }
    if let Some(p) = t.parts.iter().find(|p| p.uuid != keep.uuid && !erase.iter().any(|e| e.uuid == p.uuid)) {
        return Err(format!("unexpected partition {} ({}), not declared", p.node, p.uuid));
    }
    erase.sort_by_key(|p| p.start);
    let esp_start = erase[0].start.next_multiple_of(ALIGN);
    let root_start = (esp_start + esp).next_multiple_of(ALIGN);
    let root_sectors = keep.start.saturating_sub(root_start);
    if root_sectors < root {
        return Err(format!("not enough room: {root_sectors} sectors for root, the image needs {root}"));
    }
    let mut free = (1..).filter(|n| *n != keep.slot);
    let (esp_slot, root_slot) = (free.next().unwrap_or(1), free.next().unwrap_or(2));
    Ok(Plan { erase, keep: keep.clone(), esp_slot, esp_start, esp_sectors: esp, root_slot, root_start, root_sectors })
}

/// Node of partition `slot` on `disk` (sda1, nvme0n1p1).
pub fn node(disk: &str, slot: u32) -> String {
    let sep = if disk.ends_with(|c: char| c.is_ascii_digit()) { "p" } else { "" };
    format!("{disk}{sep}{slot}")
}

/// The whole new table as an sfdisk script: old header, the two new partitions, the data line verbatim.
/// `esp` and `root` are the image partitions (type and name are copied), the uuids are the new ones.
pub fn script(t: &Table, p: &Plan, disk: &str, esp: &Part, root: &Part, esp_uuid: &str, root_uuid: &str) -> String {
    let line = |slot: u32, start: u64, size: u64, img: &Part, uuid: &str| {
        format!("{} : start={start}, size={size}, type={}, uuid={uuid}, name=\"{}\"", node(disk, slot), img.kind, img.name)
    };
    let mut rows = vec![
        (p.esp_slot, line(p.esp_slot, p.esp_start, p.esp_sectors, esp, esp_uuid)),
        (p.root_slot, line(p.root_slot, p.root_start, p.root_sectors, root, root_uuid)),
        (p.keep.slot, p.keep.line.clone()),
    ];
    rows.sort_by_key(|r| r.0);
    let mut s = t.header.join("\n");
    s.push_str("\n\n");
    for (_, l) in rows {
        s.push_str(&l);
        s.push('\n');
    }
    s
}

#[cfg(test)]
mod tests {
    use super::*;

    // P50 NVMe as dumped on 2026-12-11: three system partitions without gaps in front of the data partition.
    const DUMP: &str = r#"label: gpt
label-id: FEFB1F10-ACBE-47C7-9DE6-960FE7415EDF
device: /dev/nvme0n1
unit: sectors
first-lba: 2048
last-lba: 1953525134
sector-size: 512

/dev/nvme0n1p1 : start=        2048, size=     2201600, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, uuid=AAAA0001-0000-0000-0000-000000000000
/dev/nvme0n1p2 : start=     2203648, size=   234375168, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, uuid=AAAA0002-0000-0000-0000-000000000000
/dev/nvme0n1p3 : start=   236578816, size=    19531776, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, uuid=AAAA0003-0000-0000-0000-000000000000
/dev/nvme0n1p4 : start=   256110592, size=  1697411072, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, uuid=2B8676B8-E54C-4F80-B7E0-22CE05909975
"#;
    const KEEP: &str = "2b8676b8-e54c-4f80-b7e0-22ce05909975";
    const ESP: u64 = 1_048_576;
    const ROOT: u64 = 25_165_824;

    fn table() -> Table {
        parse_dump(DUMP).unwrap()
    }
    fn declared() -> Declared {
        Declared {
            keep_uuid: KEEP.to_uppercase(),
            keep_start: 256_110_592,
            keep_sectors: 1_697_411_072,
            erase: (1..=3).map(|n| format!("aaaa000{n}-0000-0000-0000-000000000000")).collect(),
        }
    }
    fn refused(t: &Table, d: &Declared, mounted: &[String], why: &str) {
        let e = plan(t, d, mounted, ESP, ROOT).unwrap_err();
        assert!(e.contains(why), "{e}");
    }

    #[test]
    fn p50_layout_is_accepted_and_ends_at_the_data_partition() {
        let t = table();
        let p = plan(&t, &declared(), &[], ESP, ROOT).unwrap();
        assert_eq!((p.esp_slot, p.root_slot, p.keep.slot), (1, 2, 4));
        assert_eq!((p.esp_start, p.esp_sectors, p.root_start), (2048, ESP, 2048 + ESP));
        assert_eq!(p.root_start + p.root_sectors, 256_110_592);
        let part = t.parts[0].clone();
        let s = script(&t, &p, "/dev/nvme0n1", &part, &part, "e", "r");
        let after = parse_dump(&s).unwrap();
        assert_eq!(after.header, t.header);
        assert_eq!(after.parts.iter().map(|p| p.slot).collect::<Vec<_>>(), [1, 2, 4]);
        assert_eq!(after.parts[2].line, t.parts[3].line);
    }

    #[test]
    fn wrong_disk_is_refused() {
        let other = parse_dump(&DUMP.replace("2B8676B8", "99999999")).unwrap();
        refused(&other, &declared(), &[], "is not on this disk");
        let mut d = declared();
        d.erase[0] = "bbbb".into();
        refused(&table(), &d, &[], "is not on this disk");
    }

    #[test]
    fn moved_resized_or_renamed_data_partition_is_refused() {
        let mut d = declared();
        d.keep_start += 2048;
        refused(&table(), &d, &[], "declared");
        let mut d = declared();
        d.keep_sectors -= 1;
        refused(&table(), &d, &[], "declared");
        let mut d = declared();
        d.keep_uuid = "cccc".into();
        refused(&table(), &d, &[], "is not on this disk");
    }

    #[test]
    fn undeclared_partition_is_refused_before_and_after_the_data() {
        let mut d = declared();
        d.erase.remove(1);
        refused(&table(), &d, &[], "unexpected partition /dev/nvme0n1p2");
        let extra = format!("{DUMP}/dev/nvme0n1p5 : start=1953521664, size=2048, type=X, uuid=DDDD\n");
        refused(&parse_dump(&extra).unwrap(), &declared(), &[], "unexpected partition /dev/nvme0n1p5");
        let mut d = declared();
        d.erase.push("dddd".into());
        refused(&parse_dump(&extra).unwrap(), &d, &[], "not in front of");
    }

    #[test]
    fn data_partition_cannot_be_erased_and_the_list_cannot_be_empty_or_repeat() {
        let mut d = declared();
        d.erase.push(KEEP.into());
        refused(&table(), &d, &[], "data partition or declared twice");
        let mut d = declared();
        d.erase.push(d.erase[0].clone());
        refused(&table(), &d, &[], "data partition or declared twice");
        let mut d = declared();
        d.erase.clear();
        refused(&table(), &d, &[], "no partition to erase");
    }

    #[test]
    fn mounted_partition_is_refused() {
        refused(&table(), &declared(), &["/home".to_string()], "mounted");
    }

    #[test]
    fn image_too_large_for_the_region_is_refused() {
        let e = plan(&table(), &declared(), &[], ESP, 256_110_592).unwrap_err();
        assert!(e.contains("not enough room"), "{e}");
    }

    #[test]
    fn dump_and_keep_argument_parsing() {
        let named = parse_dump("label: gpt\n/dev/sda1 : start=2048, size=8, type=X, uuid=AB, name=\"EFI System, boot\", attrs=\"GUID:63\"\n").unwrap();
        assert_eq!((named.parts[0].name.as_str(), named.parts[0].size), ("EFI System, boot", 8));
        assert!(parse_dump("label: dos\n").is_err());
        assert!(parse_dump("label: gpt\nsector-size: 4096\n").is_err());
        assert_eq!(parse_keep("AB:1:2"), Some(("ab".into(), 1, 2)));
        assert_eq!(parse_keep("ab:1"), None);
        assert_eq!(parse_keep("ab:1:2:3"), None);
        assert_eq!(node("/dev/vda", 4), "/dev/vda4");
        assert_eq!(node("/dev/nvme0n1", 4), "/dev/nvme0n1p4");
    }
}
