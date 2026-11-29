//! OCHNA-U5: update OchnaOS from its signed apt repository.
//!
//! Usage: ochna-update [--check]
//!   --check  list pending changes, install nothing
//! Exit: 0 updated (or, with --check, changes pending) | 3 nothing new | 1 apt failed | 2 usage
//! Runs `apt-get update`, a simulated `full-upgrade` to list what would change, then the real
//! `full-upgrade`. Configuration files changed locally are kept (`--force-confold`), so it never stops at a prompt.

use std::process::{Command, ExitCode, Stdio};

const DPKG_OPTS: [&str; 4] = ["-o", "Dpkg::Options::=--force-confold", "-o", "Dpkg::Options::=--force-confdef"];

fn apt_get(args: &[&str], capture: bool) -> Result<String, String> {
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

fn run(check: bool) -> Result<ExitCode, String> {
    // OCHNA-U5: a bad signature is only a warning for plain `apt-get update`
    apt_get(&["update", "--error-on=any"], false)?;
    let mut sim_args = vec!["-s"];
    sim_args.extend(DPKG_OPTS);
    sim_args.push("full-upgrade");
    let sim = apt_get(&sim_args, true)?;
    let changes = pending(&sim);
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
    let check = match args.as_slice() {
        [] => false,
        [a] if a == "--check" => true,
        _ => {
            eprintln!("usage: ochna-update [--check]");
            return ExitCode::from(2);
        }
    };
    match run(check) {
        Ok(code) => code,
        Err(e) => {
            eprintln!("ochna-update: {e}");
            ExitCode::from(1)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::pending;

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
