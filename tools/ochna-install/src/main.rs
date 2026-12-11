//! OCHNA-I1: install OchnaOS from a raw disk image onto a whole disk.
//! OCHNA-G8: or, with --keep and --erase, in place of the named partitions in front of a kept data partition:
//! --keep <partuuid>:<start sector>:<sectors> --erase <partuuid> [--erase <partuuid> ...]
//!
//! Usage: ochna-install --image <ochna-base.img.zst> [--disk <path>] [--user <name>] [--hostname <name>] [--timezone <Area/City>] [--keep-ssh]
//! The installed system has SSH off (ssh.socket, ssh.service disabled) unless --keep-ssh.
//! Runs from the live medium or from any running Linux, as root. Erases the chosen disk.
//! Refuses disks with anything mounted (the running system, the live medium, the image file).
//! Asks on stdin: the disk name typed again to confirm, the password twice, and each of user, hostname
//! and time zone not given as an option. An empty time zone keeps the image default (UTC).
//! Exit: 0 installed | 1 install failed | 2 usage, refused disk or wrong confirmation

mod disks;
mod replace;

use std::fs::{self, OpenOptions};
use std::io::{self, BufRead, BufWriter, IsTerminal, Read, Write};
use std::os::unix::fs::{OpenOptionsExt, symlink};
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode, Stdio};

const TOOLS: [&str; 14] = ["blockdev", "lsblk", "wipefs", "sfdisk", "partx", "udevadm", "e2fsck", "resize2fs", "tune2fs", "mount", "umount", "chroot", "zstd", "systemctl"];
// OCHNA-I1: open(2) O_EXCL on a block device fails while the kernel or a mount holds it (Linux x86-64 value)
const O_EXCL: i32 = 0o200;
const MNT: &str = "/run/ochna-install/root";

struct Opts {
    image: PathBuf,
    disk: Option<String>,
    user: Option<String>,
    hostname: Option<String>,
    timezone: Option<String>,
    keep_ssh: bool,
    /// OCHNA-G8: set in replace mode.
    replace: Option<replace::Declared>,
}

enum Fail {
    Usage(String),
    Install(String),
}

fn usage() -> Fail {
    Fail::Usage("usage: ochna-install --image <ochna-base.img.zst> [--disk <path>] [--user <name>] [--hostname <name>] [--timezone <Area/City>] [--keep-ssh] [--keep <partuuid>:<start>:<sectors> --erase <partuuid>...]".into())
}

fn parse_args() -> Result<Opts, Fail> {
    let mut it = std::env::args().skip(1);
    let (mut image, mut disk, mut user, mut hostname, mut timezone, mut keep_ssh) = (None, None, None, None, None, false);
    let (mut keep, mut erase) = (None, Vec::new());
    while let Some(a) = it.next() {
        let v = || -> Result<String, Fail> { Err(usage()) };
        match a.as_str() {
            "--image" => image = Some(PathBuf::from(it.next().map_or_else(v, Ok)?)),
            "--disk" => disk = Some(it.next().map_or_else(v, Ok)?),
            "--user" => user = Some(it.next().map_or_else(v, Ok)?),
            "--hostname" => hostname = Some(it.next().map_or_else(v, Ok)?),
            "--timezone" => timezone = Some(it.next().map_or_else(v, Ok)?),
            "--keep-ssh" => keep_ssh = true,
            "--keep" => keep = Some(replace::parse_keep(&it.next().map_or_else(v, Ok)?).ok_or_else(usage)?),
            "--erase" => erase.push(it.next().map_or_else(v, Ok)?),
            _ => return Err(usage()),
        }
    }
    // OCHNA-G8: --erase without --keep must not fall through to the whole-disk mode
    let replace = match keep {
        Some((keep_uuid, keep_start, keep_sectors)) => Some(replace::Declared { keep_uuid, keep_start, keep_sectors, erase }),
        None if erase.is_empty() => None,
        None => return Err(usage()),
    };
    Ok(Opts { image: image.ok_or_else(usage)?, disk, user, hostname, timezone, keep_ssh, replace })
}

/// Run a tool, inherit stderr, fail with its name on a non-zero exit (codes in `ok` also pass).
fn run(cmd: &str, args: &[&str], ok: &[i32]) -> Result<String, Fail> {
    let out = Command::new(cmd).args(args).stdin(Stdio::null()).stderr(Stdio::inherit()).output()
        .map_err(|e| Fail::Install(format!("{cmd}: {e}")))?;
    let code = out.status.code().unwrap_or(-1);
    if code != 0 && !ok.contains(&code) {
        return Err(Fail::Install(format!("{cmd} {} failed ({})", args.join(" "), out.status)));
    }
    Ok(String::from_utf8_lossy(&out.stdout).into_owned())
}

fn ask(prompt: &str, input: &mut impl BufRead) -> Result<String, Fail> {
    print!("{prompt}");
    io::stdout().flush().ok();
    let mut s = String::new();
    input.read_line(&mut s).map_err(|e| Fail::Install(format!("stdin: {e}")))?;
    Ok(s.trim_end_matches(['\n', '\r']).to_string())
}

/// Like `ask`, with terminal echo off when stdin is a terminal, so the password never appears on screen or in a `script` log.
fn ask_secret(prompt: &str, input: &mut impl BufRead) -> Result<String, Fail> {
    let tty = io::stdin().is_terminal();
    let stty = |arg: &str| Command::new("stty").arg(arg).stdin(Stdio::inherit()).status().map(|s| s.success()).unwrap_or(false);
    if tty && !stty("-echo") {
        return Err(Fail::Install("cannot turn off terminal echo for the password".into()));
    }
    let r = ask(prompt, input);
    if tty {
        stty("echo");
        println!();
    }
    r
}

/// Stable name for a disk: the /dev/disk/by-id link that points at it (ata-, nvme-, usb-, virtio-, scsi-).
fn by_id(dev: &str) -> Option<String> {
    let mut names: Vec<String> = fs::read_dir("/dev/disk/by-id").ok()?.flatten().filter_map(|e| {
        let n = e.file_name().into_string().ok()?;
        let target = fs::canonicalize(e.path()).ok()?;
        (target == Path::new(dev) && !n.contains("-part") && !n.starts_with("wwn-") && !n.starts_with("nvme-eui.")).then_some(n)
    }).collect();
    names.sort();
    names.into_iter().next()
}

fn valid_user(u: &str) -> bool {
    let mut c = u.chars();
    matches!(c.next(), Some('a'..='z' | '_')) && u.len() <= 32
        && c.all(|ch| ch.is_ascii_lowercase() || ch.is_ascii_digit() || ch == '_' || ch == '-')
}

fn valid_host(h: &str) -> bool {
    !h.is_empty() && h.len() <= 63 && !h.starts_with('-') && !h.ends_with('-')
        && h.chars().all(|ch| ch.is_ascii_alphanumeric() || ch == '-')
}

// OCHNA-A005: choose the time zone of the installed system.
// BUG: the installer never set a time zone, so every installed machine showed UTC, the image default.
// FIX: take --timezone or ask for it, validate it, and point /etc/localtime of the target at the zone file.
// WHY: no zone is hard-coded as default (the repo is public); a relative symlink is the form timedatectl writes.
fn valid_zone(z: &str) -> bool {
    z.split('/').all(|p| !matches!(p, "" | "." | "..")
        && p.chars().all(|ch| ch.is_ascii_alphanumeric() || matches!(ch, '_' | '-' | '+' | '.')))
}

/// True when `root` holds a compiled zone file for `zone`; a directory or a text file such as zone.tab is not one.
fn zone_exists(root: &Path, zone: &str) -> bool {
    let mut magic = [0u8; 4];
    valid_zone(zone) && fs::File::open(root.join("usr/share/zoneinfo").join(zone))
        .and_then(|mut f| f.read_exact(&mut magic)).is_ok() && &magic == b"TZif"
}

/// Point `root`/etc/localtime at `zone`. Errors, leaving the link as it was, when `root` has no such zone.
fn set_timezone(root: &Path, zone: &str) -> Result<(), Fail> {
    if !zone_exists(root, zone) {
        return Err(Fail::Install(format!("time zone {zone} is not in the installed system, which stays on UTC")));
    }
    let link = root.join("etc/localtime");
    match fs::remove_file(&link) {
        Err(e) if e.kind() != io::ErrorKind::NotFound => Err(e),
        _ => symlink(format!("../usr/share/zoneinfo/{zone}"), &link),
    }
    .map_err(|e| Fail::Install(format!("localtime: {e}")))
}

fn new_uuid() -> Result<String, Fail> {
    Ok(fs::read_to_string("/proc/sys/kernel/random/uuid").map_err(|e| Fail::Install(format!("uuid: {e}")))?.trim().to_string())
}

/// Partition paths of a disk in order (handles sdb2, nvme0n1p2, vdb2).
fn partitions(disk: &str) -> Result<Vec<String>, Fail> {
    let out = run("lsblk", &["-P", "-p", "-b", "-o", disks::COLUMNS, disk], &[])?;
    Ok(disks::parse_lsblk(&out).into_iter().filter(|d| d.kind == "part").map(|d| d.path).collect())
}

fn install(o: &Opts) -> Result<(), Fail> {
    if !Path::new("/proc/self").exists() || euid() != 0 {
        return Err(Fail::Usage("ochna-install must run as root".into()));
    }
    for t in TOOLS {
        if Command::new("sh").args(["-c", &format!("command -v {t}")]).stdout(Stdio::null()).status().map(|s| !s.success()).unwrap_or(true) {
            return Err(Fail::Install(format!("missing tool: {t}")));
        }
    }
    // OCHNA-I1: image integrity and the size the target needs
    let img = o.image.canonicalize().map_err(|e| Fail::Usage(format!("{}: {e}", o.image.display())))?;
    let sums = PathBuf::from(format!("{}.sha256", img.display()));
    if sums.exists() {
        let dir = img.parent().unwrap_or(Path::new("/"));
        let ok = Command::new("sha256sum").arg("-c").arg("--quiet").arg(&sums).current_dir(dir).status()
            .map_err(|e| Fail::Install(format!("sha256sum: {e}")))?;
        if !ok.success() { return Err(Fail::Install("image checksum mismatch".into())); }
        println!("image checksum OK");
    } else {
        println!("warning: no {} next to the image, checksum not checked", sums.display());
    }
    let list = run("zstd", &["-lv", img.to_str().unwrap_or_default()], &[])?;
    let raw_bytes: u64 = list.lines().find_map(|l| l.trim().strip_prefix("Decompressed Size:"))
        .and_then(|s| s.split('(').nth(1)).and_then(|s| s.split_whitespace().next()).and_then(|s| s.replace(',', "").parse().ok())
        .ok_or_else(|| Fail::Install("cannot read the decompressed size of the image".into()))?;

    let out = run("lsblk", &["-P", "-p", "-b", "-o", disks::COLUMNS], &[])?;
    let devs = disks::parse_lsblk(&out);
    let all = disks::classify(&devs, raw_bytes);
    println!("\nDisks:");
    for d in &all {
        let name = by_id(&d.dev.path).unwrap_or_else(|| "-".into());
        println!("  {:<14} {:>6} GB  {:<5} {:<28} serial {:<16} id {}  {}", d.dev.path, d.dev.size / 1_000_000_000, d.dev.tran,
            d.dev.model, d.dev.serial, name, d.refused.as_deref().map(|r| format!("REFUSED: {r}")).unwrap_or_else(|| "can be erased".into()));
        // OCHNA-I1: filesystems and labels on the disk, so the user recognises it before erasing
        println!("  {:<14} contains: {}", "", disks::contents(&devs, &d.dev.path));
    }
    let stdin = io::stdin();
    let mut input = stdin.lock();
    let chosen = match &o.disk { Some(d) => d.clone(), None => ask("\nDisk to erase (path or by-id name): ", &mut input)? };
    let chosen_dev = if chosen.starts_with("/dev/") { fs::canonicalize(&chosen) } else { fs::canonicalize(format!("/dev/disk/by-id/{chosen}")) }
        .map_err(|_| Fail::Usage(format!("no such disk: {chosen}")))?;
    let target = all.iter().find(|d| Path::new(&d.dev.path) == chosen_dev)
        .ok_or_else(|| Fail::Usage(format!("{chosen} is not a whole disk")))?;
    if let Some(r) = &target.refused {
        return Err(Fail::Usage(format!("{} refused: {r}", target.dev.path)));
    }
    let disk = target.dev.path.clone();
    let name = by_id(&disk).ok_or_else(|| Fail::Usage(format!("{disk} has no /dev/disk/by-id name; refusing")))?;
    // OCHNA-G8: every refusal of the replace mode happens here, before anything is written
    let planned = match &o.replace {
        Some(d) => Some(prepare(&img, raw_bytes, &disk, d)?),
        None => None,
    };
    match &planned {
        None => println!("\nALL DATA ON {disk} ({} GB, {}, serial {}) WILL BE ERASED.\nIt contains: {}", target.dev.size / 1_000_000_000,
            target.dev.model, target.dev.serial, disks::contents(&devs, &disk)),
        Some(r) => {
            println!("\nON {disk} ({}, serial {}) THESE PARTITIONS WILL BE ERASED:", target.dev.model, target.dev.serial);
            for p in &r.plan.erase {
                let fs = devs.iter().find(|d| d.path == p.node).map(|d| format!("{} {}", d.fstype, d.label)).unwrap_or_default();
                println!("  {:<16} {:>8} MiB  PARTUUID {}  {}", p.node, p.size / 2048, p.uuid, fs.trim());
            }
            println!("KEPT, not written: {} {} MiB  PARTUUID {}  start {} sectors {}",
                r.plan.keep.node, r.plan.keep.size / 2048, r.plan.keep.uuid, r.plan.keep.start, r.plan.keep.size);
            println!("New: ESP {} MiB, root {} MiB", r.plan.esp_sectors / 2048, r.plan.root_sectors / 2048);
        }
    }
    if ask(&format!("Type the disk id to confirm [{name}]: "), &mut input)? != name {
        return Err(Fail::Usage("confirmation does not match, nothing written".into()));
    }
    let user = match &o.user { Some(u) => u.clone(), None => ask("User name: ", &mut input)? };
    if !valid_user(&user) || user == "root" { return Err(Fail::Usage(format!("invalid user name: {user}"))); }
    let pw = ask_secret("Password: ", &mut input)?;
    if pw.is_empty() || pw != ask_secret("Password again: ", &mut input)? { return Err(Fail::Usage("passwords empty or different".into())); }
    let host = match &o.hostname { Some(h) => h.clone(), None => ask("Hostname: ", &mut input)? };
    if !valid_host(&host) { return Err(Fail::Usage(format!("invalid hostname: {host}"))); }
    // OCHNA-A005: asked and checked before the disk is written; a running system without tzdata checks the syntax only
    let zone = match &o.timezone { Some(z) => z.clone(), None => ask("Time zone, e.g. Asia/Ho_Chi_Minh [UTC]: ", &mut input)? };
    let zone = Some(zone.trim()).filter(|z| !z.is_empty());
    if let Some(z) = zone {
        let known = !Path::new("/usr/share/zoneinfo").is_dir() || zone_exists(Path::new("/"), z);
        if !valid_zone(z) || !known { return Err(Fail::Usage(format!("invalid time zone: {z}, nothing written"))); }
    }

    let (esp, root, ids) = match &planned {
        None => write_whole(&img, raw_bytes, &disk)?,
        Some(r) => write_replace(&img, &disk, r)?,
    };
    let new_root = ids[0].1.clone();
    run("e2fsck", &["-f", "-y", &root], &[1])?;
    run("resize2fs", &[&root], &[])?;
    run("tune2fs", &["-U", "random", &root], &[])?;

    // OCHNA-I1: configure the installed system
    fs::create_dir_all(MNT).map_err(|e| Fail::Install(format!("{MNT}: {e}")))?;
    run("mount", &[&root, MNT], &[])?;
    let result = configure(&esp, &user, &pw, &host, zone, o.keep_ssh, &ids);
    let _ = run("umount", &["-R", MNT], &[]);
    result?;
    run("sync", &[], &[])?;
    println!("\nOchnaOS installed on {disk} ({name}); root PARTUUID {new_root}. Choose this disk in the firmware boot menu.");
    Ok(())
}

/// ESP node, root node, and the (old, new) PARTUUID pairs with root first.
type Written = (String, String, Vec<(String, String)>);

/// OCHNA-I1: the whole disk becomes the image.
fn write_whole(img: &Path, raw_bytes: u64, disk: &str) -> Result<Written, Fail> {
    // OCHNA-I1: write the image; O_EXCL makes the open fail if anything still holds the disk
    println!("\nwriting image to {disk}");
    run("wipefs", &["-a", "-q", disk], &[])?;
    {
        let dev = OpenOptions::new().write(true).custom_flags(O_EXCL).open(disk)
            .map_err(|e| Fail::Install(format!("open {disk} exclusively: {e}")))?;
        let mut zstd = Command::new("zstd").args(["-dc", img.to_str().unwrap_or_default()]).stdout(Stdio::piped()).spawn()
            .map_err(|e| Fail::Install(format!("zstd: {e}")))?;
        let mut w = BufWriter::with_capacity(4 << 20, &dev);
        let n = io::copy(zstd.stdout.as_mut().expect("piped"), &mut w).map_err(|e| Fail::Install(format!("write {disk}: {e}")))?;
        w.flush().map_err(|e| Fail::Install(format!("write {disk}: {e}")))?;
        drop(w);
        dev.sync_all().map_err(|e| Fail::Install(format!("sync {disk}: {e}")))?;
        if !zstd.wait().map(|s| s.success()).unwrap_or(false) || n != raw_bytes {
            return Err(Fail::Install(format!("image write incomplete ({n} of {raw_bytes} bytes)")));
        }
    }
    // OCHNA-I1: GPT backup header to the end of the disk, root partition to the end, new GUIDs
    run("sfdisk", &["-q", "--relocate", "gpt-bak-std", disk], &[])?;
    let old_root = run("sfdisk", &["--part-uuid", disk, "2"], &[])?.trim().to_lowercase();
    let old_esp = run("sfdisk", &["--part-uuid", disk, "1"], &[])?.trim().to_lowercase();
    let grow = Command::new("sfdisk").args(["-q", "--no-reread", "-N", "2", disk]).stdin(Stdio::piped()).spawn()
        .and_then(|mut c| { c.stdin.take().expect("piped").write_all(b", +\n")?; c.wait() })
        .map_err(|e| Fail::Install(format!("sfdisk grow: {e}")))?;
    if !grow.success() { return Err(Fail::Install("sfdisk could not grow the root partition".into())); }
    let (new_root, new_esp) = (new_uuid()?, new_uuid()?);
    run("sfdisk", &["-q", "--disk-id", disk, &new_uuid()?], &[])?;
    run("sfdisk", &["-q", "--part-uuid", disk, "1", &new_esp], &[])?;
    run("sfdisk", &["-q", "--part-uuid", disk, "2", &new_root], &[])?;
    run("partx", &["-u", disk], &[])?;
    run("udevadm", &["settle"], &[])?;
    let parts = partitions(disk)?;
    let (esp, root) = match parts.as_slice() { [e, r] => (e.clone(), r.clone()), _ => return Err(Fail::Install(format!("expected 2 partitions on {disk}, found {parts:?}"))) };
    Ok((esp, root, vec![(old_root, new_root), (old_esp, new_esp)]))
}

/// OCHNA-G8: everything the replace mode needs, read without writing to the target.
struct Replace {
    table: replace::Table,
    plan: replace::Plan,
    esp: replace::Part,
    root: replace::Part,
}

fn zstd_stream(img: &Path) -> Result<std::process::Child, Fail> {
    Command::new("zstd").arg("-dc").arg(img).stdout(Stdio::piped()).spawn().map_err(|e| Fail::Install(format!("zstd: {e}")))
}

/// Partition table of the image, read from its first MiB through a sparse copy.
fn image_table(img: &Path, raw_bytes: u64) -> Result<replace::Table, Fail> {
    let err = |e: io::Error| Fail::Install(format!("image table: {e}"));
    let mut head = vec![0u8; 1 << 20];
    let mut z = zstd_stream(img)?;
    z.stdout.as_mut().expect("piped").read_exact(&mut head).map_err(err)?;
    let _ = z.kill();
    let _ = z.wait();
    fs::create_dir_all("/run/ochna-install").map_err(err)?;
    let copy = "/run/ochna-install/image-head";
    let mut f = fs::File::create(copy).map_err(err)?;
    f.write_all(&head).and_then(|()| f.set_len(raw_bytes)).map_err(err)?;
    let dump = run("sfdisk", &["--dump", copy], &[]);
    let _ = fs::remove_file(copy);
    replace::parse_dump(&dump?).map_err(Fail::Install)
}

fn prepare(img: &Path, raw_bytes: u64, disk: &str, d: &replace::Declared) -> Result<Replace, Fail> {
    let image = image_table(img, raw_bytes)?;
    let [esp, root] = image.parts.as_slice() else {
        return Err(Fail::Install("the image must hold exactly an ESP and a root partition".into()));
    };
    let table = replace::parse_dump(&run("sfdisk", &["--dump", disk], &[])?).map_err(|e| Fail::Usage(format!("{disk}: {e}, nothing written")))?;
    let out = run("lsblk", &["-P", "-p", "-b", "-o", disks::COLUMNS, disk], &[])?;
    let mounted: Vec<String> = disks::parse_lsblk(&out).into_iter().map(|x| x.mountpoint).filter(|m| !m.is_empty()).collect();
    let plan = replace::plan(&table, d, &mounted, esp.size, root.size).map_err(|e| Fail::Usage(format!("{disk} refused: {e}, nothing written")))?;
    Ok(Replace { plan, table, esp: esp.clone(), root: root.clone() })
}

/// Start and size of a partition as the kernel sees it.
fn kernel_view(node: &str) -> Option<(u64, u64)> {
    let base = Path::new("/sys/class/block").join(Path::new(node).file_name()?);
    let read = |f: &str| fs::read_to_string(base.join(f)).ok()?.trim().parse::<u64>().ok();
    Some((read("start")?, read("size")?))
}

/// Copy `len` bytes of the stream into a partition opened exclusively.
fn write_partition(src: &mut impl Read, node: &str, len: u64) -> Result<(), Fail> {
    let err = |e: io::Error| Fail::Install(format!("write {node}: {e}"));
    let dev = OpenOptions::new().write(true).custom_flags(O_EXCL).open(node).map_err(err)?;
    let mut w = BufWriter::with_capacity(4 << 20, &dev);
    let n = io::copy(&mut src.take(len), &mut w).map_err(err)?;
    w.flush().map_err(err)?;
    drop(w);
    dev.sync_all().map_err(err)?;
    if n != len {
        return Err(Fail::Install(format!("write {node} incomplete ({n} of {len} bytes)")));
    }
    Ok(())
}

/// OCHNA-G8: one table write, then the image partitions into the new partitions. The disk node is never written directly.
fn write_replace(img: &Path, disk: &str, r: &Replace) -> Result<Written, Fail> {
    let (new_esp, new_root) = (new_uuid()?, new_uuid()?);
    let text = replace::script(&r.table, &r.plan, disk, &r.esp, &r.root, &new_esp, &new_root);
    println!("\nwriting the partition table of {disk}");
    let mut c = Command::new("sfdisk").args(["-q", "--no-reread", "--wipe", "never", "--wipe-partitions", "never", disk])
        .stdin(Stdio::piped()).spawn().map_err(|e| Fail::Install(format!("sfdisk: {e}")))?;
    c.stdin.take().expect("piped").write_all(text.as_bytes()).map_err(|e| Fail::Install(format!("sfdisk: {e}")))?;
    if !c.wait().map(|s| s.success()).unwrap_or(false) {
        return Err(Fail::Install("sfdisk could not write the new table".into()));
    }
    // OCHNA-G8: after this point a rerun must name these two in --erase, the old PARTUUIDs are gone
    println!("new ESP PARTUUID {new_esp}, new root PARTUUID {new_root} (a rerun must --erase these two)");
    run("blockdev", &["--rereadpt", disk], &[])?;
    run("udevadm", &["settle"], &[])?;

    let p = &r.plan;
    let after = replace::parse_dump(&run("sfdisk", &["--dump", disk], &[])?).map_err(Fail::Install)?;
    let kept = after.parts.iter().any(|x| x.slot == p.keep.slot && x.line == p.keep.line);
    if after.parts.len() != 3 || !kept {
        return Err(Fail::Install(format!("unexpected table on {disk} after writing it")));
    }
    let (esp, root) = (replace::node(disk, p.esp_slot), replace::node(disk, p.root_slot));
    // OCHNA-G8: ESP and root must end at or before the data partition; the data partition must not move
    let data_end = p.keep.start + p.keep.size;
    for (node, want, limit) in [(&esp, (p.esp_start, p.esp_sectors), p.keep.start), (&root, (p.root_start, p.root_sectors), p.keep.start),
        (&p.keep.node, (p.keep.start, p.keep.size), data_end)] {
        if kernel_view(node) != Some(want) || want.0 + want.1 > limit {
            return Err(Fail::Install(format!("{node}: kernel sees {:?}, expected {want:?}", kernel_view(node))));
        }
    }

    println!("writing the image partitions");
    let mut z = zstd_stream(img)?;
    {
        let src = z.stdout.as_mut().expect("piped");
        let mut at = 0;
        let mut copies = [(&r.esp, &esp), (&r.root, &root)];
        copies.sort_by_key(|c| c.0.start);
        for (part, node) in copies {
            let from = part.start * replace::SECTOR;
            io::copy(&mut (&mut *src).take(from - at), &mut io::sink()).map_err(|e| Fail::Install(format!("image: {e}")))?;
            write_partition(src, node, part.size * replace::SECTOR)?;
            at = from + part.size * replace::SECTOR;
        }
        io::copy(src, &mut io::sink()).map_err(|e| Fail::Install(format!("image: {e}")))?;
    }
    if !z.wait().map(|s| s.success()).unwrap_or(false) {
        return Err(Fail::Install("zstd failed while writing the image".into()));
    }
    Ok((esp, root, vec![(r.root.uuid.clone(), new_root), (r.esp.uuid.clone(), new_esp)]))
}

fn configure(esp: &str, user: &str, pw: &str, host: &str, zone: Option<&str>, keep_ssh: bool, ids: &[(String, String)]) -> Result<(), Fail> {
    let efi = format!("{MNT}/boot/efi");
    run("mount", &[esp, &efi], &[])?;
    let mut files = vec![format!("{MNT}/etc/kernel/cmdline"), format!("{MNT}/etc/fstab")];
    for e in fs::read_dir(format!("{efi}/loader/entries")).map_err(|e| Fail::Install(format!("ESP entries: {e}")))?.flatten() {
        files.push(e.path().display().to_string());
    }
    for f in &files {
        let t = fs::read_to_string(f).map_err(|e| Fail::Install(format!("{f}: {e}")))?;
        fs::write(f, disks::rewrite_ids(&t, ids)).map_err(|e| Fail::Install(format!("{f}: {e}")))?;
    }
    let groups: String = fs::read_to_string(format!("{MNT}/etc/group")).unwrap_or_default().lines()
        .filter_map(|l| l.split(':').next()).filter(|g| ["sudo", "video", "audio", "render", "netdev"].contains(g)).collect::<Vec<_>>().join(",");
    run("chroot", &[MNT, "useradd", "-m", "-s", "/bin/bash", "-G", &groups, user], &[])?;
    let mut c = Command::new("chroot").args([MNT, "chpasswd"]).stdin(Stdio::piped()).spawn().map_err(|e| Fail::Install(format!("chpasswd: {e}")))?;
    c.stdin.take().expect("piped").write_all(format!("{user}:{pw}\n").as_bytes()).map_err(|e| Fail::Install(format!("chpasswd: {e}")))?;
    if !c.wait().map(|s| s.success()).unwrap_or(false) { return Err(Fail::Install("chpasswd failed".into())); }
    fs::write(format!("{MNT}/etc/hostname"), format!("{host}\n")).map_err(|e| Fail::Install(format!("hostname: {e}")))?;
    let hosts = fs::read_to_string(format!("{MNT}/etc/hosts")).unwrap_or_default();
    let hosts: String = hosts.lines().filter(|l| !l.starts_with("127.0.1.1")).map(|l| format!("{l}\n")).collect();
    fs::write(format!("{MNT}/etc/hosts"), format!("{hosts}127.0.1.1\t{host}\n")).map_err(|e| Fail::Install(format!("hosts: {e}")))?;
    // OCHNA-I1: a fresh machine-id on first boot
    fs::write(format!("{MNT}/etc/machine-id"), "").map_err(|e| Fail::Install(format!("machine-id: {e}")))?;
    // OCHNA-I2: no SSH listener on an installed laptop unless asked for
    if !keep_ssh {
        run("systemctl", &["--root", MNT, "disable", "--quiet", "ssh.socket", "ssh.service"], &[])?;
        println!("SSH disabled on the installed system (enable later with: systemctl enable --now ssh.socket)");
    }
    // OCHNA-A005: last step, so that a zone missing from the image leaves everything else configured
    if let Some(z) = zone {
        set_timezone(Path::new(MNT), z)?;
        println!("time zone {z}");
    }
    Ok(())
}

fn euid() -> u32 {
    // OCHNA-I1: effective uid from /proc, no libc dependency
    fs::read_to_string("/proc/self/status").ok().and_then(|s| s.lines().find_map(|l| l.strip_prefix("Uid:"))
        .and_then(|v| v.split_whitespace().nth(1)).and_then(|v| v.parse().ok())).unwrap_or(u32::MAX)
}

fn main() -> ExitCode {
    let r = parse_args().and_then(|o| install(&o));
    match r {
        Ok(()) => ExitCode::SUCCESS,
        Err(Fail::Usage(m)) => { eprintln!("ochna-install: {m}"); ExitCode::from(2) }
        Err(Fail::Install(m)) => { eprintln!("ochna-install: {m}"); ExitCode::from(1) }
    }
}

#[cfg(test)]
mod tests {
    use super::{set_timezone, valid_host, valid_user, valid_zone, zone_exists};
    use std::fs;

    #[test]
    fn names() {
        assert!(valid_user("gino") && valid_user("_a-1") && !valid_user("Gino") && !valid_user("1a") && !valid_user(""));
        assert!(valid_host("ochna-p50") && !valid_host("-x") && !valid_host("a_b") && !valid_host(""));
    }

    #[test]
    fn zone_names() {
        assert!(valid_zone("UTC") && valid_zone("Asia/Ho_Chi_Minh") && valid_zone("Etc/GMT+7") && valid_zone("America/Argentina/Rio_Gallegos"));
        for bad in ["", "/etc/passwd", "../x", "Asia/..", "Asia//Tokyo", "Asia/", "Asia/Ho Chi Minh"] {
            assert!(!valid_zone(bad), "{bad:?}");
        }
    }

    #[test]
    fn zone_is_linked_into_the_target_only_when_it_exists() {
        let root = std::env::temp_dir().join(format!("ochna-install-tz-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        fs::create_dir_all(root.join("usr/share/zoneinfo/Asia")).unwrap();
        fs::create_dir_all(root.join("etc")).unwrap();
        fs::write(root.join("usr/share/zoneinfo/Asia/Ho_Chi_Minh"), b"TZif2...").unwrap();
        fs::write(root.join("usr/share/zoneinfo/zone.tab"), b"# text").unwrap();
        let link = root.join("etc/localtime");
        std::os::unix::fs::symlink("../usr/share/zoneinfo/Etc/UTC", &link).unwrap();
        assert!(!zone_exists(&root, "Asia") && !zone_exists(&root, "zone.tab") && !zone_exists(&root, "Mars/Base"));
        assert!(set_timezone(&root, "Mars/Base").is_err());
        assert_eq!(fs::read_link(&link).unwrap().to_str(), Some("../usr/share/zoneinfo/Etc/UTC"));
        assert!(set_timezone(&root, "Asia/Ho_Chi_Minh").is_ok());
        assert_eq!(fs::read_link(&link).unwrap().to_str(), Some("../usr/share/zoneinfo/Asia/Ho_Chi_Minh"));
        // an image that ships no link at all
        fs::remove_file(&link).unwrap();
        assert!(set_timezone(&root, "Asia/Ho_Chi_Minh").is_ok() && link.is_symlink());
        fs::remove_dir_all(&root).unwrap();
    }
}
