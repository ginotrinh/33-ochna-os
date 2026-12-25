//! OCHNA-U5: update OchnaOS from its signed apt repository.
//!
//! Usage: ochna-update [--check]
//!        ochna-update --keep FILE.deb...     install packages built or changed here and hold them
//!        ochna-update --release PACKAGE...   drop the hold; the next update takes the repository's version
//!   --check  list pending changes, install nothing
//! Exit: 0 updated (or, with --check, changes pending) | 3 nothing new | 1 apt failed | 2 usage
//! Runs `apt-get update`, a simulated `full-upgrade` to list what would change, then the real
//! `full-upgrade`. Configuration files changed locally are kept (`--force-confold`), so it never stops at a prompt.
//! While another apt or dpkg runs (apt-daily after a boot), it waits up to LOCK_WAIT.

use std::os::unix::fs::MetadataExt;
use std::process::{Command, ExitCode, Stdio};
use std::time::{Duration, Instant};

const DPKG_OPTS: [&str; 4] = ["-o", "Dpkg::Options::=--force-confold", "-o", "Dpkg::Options::=--force-confdef"];

/// What apt-get and dpkg lock while they work.
const LOCKS: [&str; 4] =
    ["/var/lib/dpkg/lock-frontend", "/var/lib/dpkg/lock", "/var/lib/apt/lists/lock", "/var/cache/apt/archives/lock"];
/// How long to wait for another apt; after it apt-get runs anyway and reports the lock itself.
const LOCK_WAIT: Duration = Duration::from_secs(300);

/// Whether `/proc/locks` text lists a lock on the file with this device and inode.
fn is_locked(locks: &str, dev: u64, ino: u64) -> bool {
    let major = ((dev >> 8) & 0xfff) | ((dev >> 32) & !0xfff);
    let minor = (dev & 0xff) | ((dev >> 12) & !0xff);
    let id = format!("{major:02x}:{minor:02x}:{ino}");
    locks.lines().any(|l| l.split_whitespace().any(|field| field == id))
}

/// The first apt or dpkg lock some process holds now.
fn locked() -> Option<&'static str> {
    let locks = std::fs::read_to_string("/proc/locks").ok()?;
    LOCKS.into_iter().find(|path| std::fs::metadata(path).is_ok_and(|m| is_locked(&locks, m.dev(), m.ino())))
}

/// Run apt-get once no other apt or dpkg holds a lock. Returns its output with `capture`, else an empty string.
// OCHNA-U7: DPkg::Lock::Timeout is not enough, apt 3.2.2 applies it to lock-frontend only
fn apt_get(args: &[&str], capture: bool) -> Result<String, String> {
    let start = Instant::now();
    let mut told = false;
    loop {
        while let Some(path) = locked().filter(|_| start.elapsed() < LOCK_WAIT) {
            if !told {
                println!("ochna-update: another apt or dpkg is running ({path}), waiting");
                told = true;
            }
            std::thread::sleep(Duration::from_secs(2));
        }
        let result = run_apt_get(args, capture);
        // another apt can take the lock between the wait and the run
        if result.is_ok() || start.elapsed() >= LOCK_WAIT || locked().is_none() {
            return result;
        }
    }
}

fn run_apt_get(args: &[&str], capture: bool) -> Result<String, String> {
    let mut cmd = Command::new("apt-get");
    cmd.args(args).env("DEBIAN_FRONTEND", "noninteractive").stdin(Stdio::null());
    if capture {
        cmd.stderr(Stdio::inherit());
        let out = cmd.output().map_err(|e| format!("apt-get: {e}"))?;
        if !out.status.success() {
            return Err(format!("apt-get {} failed ({})", args.join(" "), out.status));
        }
        Ok(String::from_utf8_lossy(&out.stdout).into_owned())
    } else {
        let status = cmd.status().map_err(|e| format!("apt-get: {e}"))?;
        if !status.success() {
            return Err(format!("apt-get {} failed ({status})", args.join(" ")));
        }
        Ok(String::new())
    }
}

/// Changes a simulated run would make: the `Inst` and `Remv` lines of `apt-get -s`.
fn pending(sim: &str) -> Vec<&str> {
    sim.lines().filter(|l| l.starts_with("Inst ") || l.starts_with("Remv ")).collect()
}

fn output(program: &str, args: &[&str]) -> Result<String, String> {
    let out = Command::new(program).args(args).env("LC_ALL", "C").stderr(Stdio::inherit()).output();
    let out = out.map_err(|e| format!("{program}: {e}"))?;
    if !out.status.success() {
        return Err(format!("{program} {} failed ({})", args.join(" "), out.status));
    }
    Ok(String::from_utf8_lossy(&out.stdout).trim().to_string())
}

/// Installed and candidate version from `apt-cache policy <package>`.
fn versions(policy: &str) -> Option<(&str, &str)> {
    let field = |name: &str| policy.lines().find_map(|l| l.trim().strip_prefix(name)).map(str::trim);
    Some((field("Installed:")?, field("Candidate:")?))
}

// OCHNA-U7: a held package must stay visible, or the machine silently stays on an old local build
fn report_held() -> Result<(), String> {
    for name in output("apt-mark", &["showhold"])?.lines() {
        let policy = output("apt-cache", &["policy", name])?;
        match versions(&policy) {
            Some((have, repo)) if have != repo => println!("ochna-update: held {name} {have}, repository has {repo}"),
            Some((have, _)) => println!("ochna-update: held {name} {have}"),
            None => println!("ochna-update: held {name}"),
        }
    }
    Ok(())
}

// OCHNA-U7: install local packages and hold them, so full-upgrade does not replace them
fn keep(files: &[String]) -> Result<ExitCode, String> {
    let mut paths = Vec::new();
    let mut names = Vec::new();
    for file in files {
        // apt-get takes a bare file name for a package name, so always pass the absolute path
        let path = std::fs::canonicalize(file).map_err(|e| format!("{file}: {e}"))?;
        let path = path.to_str().ok_or_else(|| format!("{file}: path is not UTF-8"))?.to_string();
        names.push(output("dpkg-deb", &["-f", &path, "Package"])?);
        paths.push(path);
    }
    let mut args = vec!["install", "-y", "--allow-downgrades", "--allow-change-held-packages"];
    args.extend(DPKG_OPTS);
    args.extend(paths.iter().map(String::as_str));
    apt_get(&args, false)?;
    let mut hold = vec!["hold"];
    hold.extend(names.iter().map(String::as_str));
    output("apt-mark", &hold)?;
    report_held()?;
    Ok(ExitCode::SUCCESS)
}

fn release(names: &[String]) -> Result<ExitCode, String> {
    let mut args = vec!["unhold"];
    args.extend(names.iter().map(String::as_str));
    println!("{}", output("apt-mark", &args)?);
    Ok(ExitCode::SUCCESS)
}

fn run(check: bool) -> Result<ExitCode, String> {
    // OCHNA-U5: a bad signature is only a warning for plain `apt-get update`
    apt_get(&["update", "--error-on=any"], false)?;
    let mut sim_args = vec!["-s"];
    sim_args.extend(DPKG_OPTS);
    sim_args.push("full-upgrade");
    let sim = apt_get(&sim_args, true)?;
    let changes = pending(&sim);
    report_held()?;
    if changes.is_empty() {
        println!("ochna-update: nothing new");
        return Ok(ExitCode::from(3));
    }
    println!("ochna-update: {} change(s):", changes.len());
    for c in &changes {
        println!("  {c}");
    }
    if check {
        return Ok(ExitCode::SUCCESS);
    }
    let mut args = vec!["-y"];
    args.extend(DPKG_OPTS);
    args.push("full-upgrade");
    apt_get(&args, false)?;
    if changes.iter().any(|c| c.starts_with("Inst linux-image-")) {
        println!("ochna-update: new kernel installed, reboot to use it");
    }
    println!("ochna-update: done");
    Ok(ExitCode::SUCCESS)
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let result = match args.iter().map(String::as_str).collect::<Vec<_>>().as_slice() {
        [] => run(false),
        ["--check"] => run(true),
        ["--keep", _, ..] => keep(&args[1..]),
        ["--release", _, ..] => release(&args[1..]),
        _ => {
            eprintln!("usage: ochna-update [--check | --keep FILE.deb... | --release PACKAGE...]");
            return ExitCode::from(2);
        }
    };
    match result {
        Ok(code) => code,
        Err(e) => {
            eprintln!("ochna-update: {e}");
            ExitCode::from(1)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{is_locked, pending, versions};

    #[test]
    fn finds_a_lock_by_device_and_inode() {
        let locks = "1: POSIX  ADVISORY  WRITE 6671 fe:02:131 0 EOF\n2: FLOCK  ADVISORY  WRITE 900 00:1b:77 0 EOF\n";
        assert!(is_locked(locks, 0xfe02, 131));
        assert!(!is_locked(locks, 0xfe02, 13));
        assert!(!is_locked(locks, 0xfe01, 131));
        assert!(!is_locked("", 0xfe02, 131));
    }

    #[test]
    fn reads_installed_and_candidate() {
        let policy = "cosmic-comp:\n  Installed: 0.1+ochna31.1\n  Candidate: 0.1+ochna32\n  Version table:\n";
        assert_eq!(versions(policy), Some(("0.1+ochna31.1", "0.1+ochna32")));
        assert_eq!(versions("N: Unable to locate package x\n"), None);
    }

    #[test]
    fn counts_inst_lines_only() {
        let sim = "Reading package lists...\nInst cosmic-settings [1.11.0+ochna1] (1.11.0+ochna2 OchnaOS:stable)\n\
                   Conf cosmic-settings (1.11.0+ochna2 OchnaOS:stable)\nInst linux-image-6.18.66-ochna (6.18.66-1ochna OchnaOS:stable)\nRemv old-tool [1.0]\n";
        let p = pending(sim);
        assert_eq!(p.len(), 3);
        assert!(p[1].starts_with("Inst linux-image-"));
        assert!(p[2].starts_with("Remv "));
        assert!(pending("0 upgraded, 0 newly installed, 0 to remove and 0 not upgraded.\n").is_empty());
    }
}
