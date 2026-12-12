// OCHNA-D6: read the OchnaOS kernel entries that esp-sync writes (base/rootfs/usr/lib/ochna/esp-sync).
//! Each `\loader\entries\ochna-<release>.conf` holds `title`, `version`, `linux`, `initrd`, `options`; this module
//! returns them newest version first, so the first entry is the default "OchnaOS" item and the rest go to
//! "Other kernels".
use alloc::string::{String, ToString};
use alloc::vec::Vec;
use uefi::CString16;
use uefi::fs::{FileSystem, PathBuf};

#[derive(Clone)]
pub struct Entry {
    pub version: String,
    /// ESP paths with forward slashes, as written in the entry file (`/ochna/<release>/vmlinuz`).
    pub linux: String,
    pub initrd: String,
    pub options: String,
}

/// Turn `/a/b` into the UEFI path `\a\b`.
pub fn esp_path(p: &str) -> PathBuf {
    let s: String = p.chars().map(|c| if c == '/' { '\\' } else { c }).collect();
    PathBuf::from(CString16::try_from(s.as_str()).unwrap_or_default())
}

fn parse(text: &str) -> Option<Entry> {
    let mut e = Entry { version: String::new(), linux: String::new(), initrd: String::new(), options: String::new() };
    for line in text.lines() {
        let line = line.trim();
        let (k, v) = match line.split_once(char::is_whitespace) {
            Some((k, v)) => (k, v.trim()),
            None => continue,
        };
        match k {
            "version" => e.version = v.to_string(),
            "linux" => e.linux = v.to_string(),
            "initrd" => e.initrd = v.to_string(),
            "options" => e.options = v.to_string(),
            _ => {}
        }
    }
    (!e.linux.is_empty()).then_some(e)
}

/// Compare versions by their numeric runs ("6.18.65-ochna" < "6.18.100-ochna").
fn version_key(v: &str) -> Vec<u64> {
    v.split(|c: char| !c.is_ascii_digit()).filter(|s| !s.is_empty()).map(|s| s.parse().unwrap_or(0)).collect()
}

/// Entries on the ESP that holds this image, newest first. Errors yield an empty list (the menu then still offers
/// firmware settings, Ubuntu (only when its loader is found), reboot and power off, and returning lets systemd-boot
/// show its own entries).
pub fn load(fs: &mut FileSystem) -> Vec<Entry> {
    let mut out = Vec::new();
    let dir = match fs.read_dir(uefi::cstr16!("\\loader\\entries")) {
        Ok(d) => d,
        Err(_) => return out,
    };
    let names: Vec<String> = dir
        .filter_map(|e| e.ok())
        .map(|info| info.file_name().to_string())
        .filter(|n| n.starts_with("ochna-") && n.ends_with(".conf"))
        .collect();
    for n in names {
        let path = esp_path(&alloc::format!("/loader/entries/{n}"));
        if let Ok(text) = fs.read_to_string(path) {
            if let Some(e) = parse(&text) {
                out.push(e);
            }
        }
    }
    out.sort_by(|a, b| version_key(&b.version).cmp(&version_key(&a.version)));
    out
}
