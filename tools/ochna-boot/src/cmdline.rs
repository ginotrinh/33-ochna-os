// OCHNA-D6: the command line of the "L" key (SPEC stage 6 round 2 criterion 5).
//! `text_log` turns the command line of a kernel entry into the one that boots OchnaOS with the text console and the
//! log on the screen instead of the splash: no `quiet`, no `loglevel=`, fbdev emulation left on (the entry carries
//! `drm_kms_helper.fbdev_emulation=0` so the kernel's console client does not change the mode while the splash holds
//! the picture), the cursor back, and `ochna.splash=0` so the initramfs script and the root unit start no splash.
//! The file has no `no_std` or UEFI item, so `tools/ochna-boot/cmdline-test.sh` compiles it on the host.
use alloc::string::String;
use alloc::vec::Vec;

/// Parameters the splash setup adds to the entry and that the text mode must not have.
const DROPPED_EXACT: [&str; 1] = ["quiet"];
const DROPPED_PREFIX: [&str; 4] =
    ["loglevel=", "vt.global_cursor_default=", "drm_kms_helper.fbdev_emulation=", "ochna.splash="];

/// `options` of an entry without the quiet-boot parameters, plus `ochna.splash=0`. Everything else (root, drm.debug,
/// console=, ochna.live, ...) stays as it was, in the same order.
pub fn text_log(options: &str) -> String {
    let mut kept: Vec<&str> = options
        .split_whitespace()
        .filter(|t| !DROPPED_EXACT.contains(t) && !DROPPED_PREFIX.iter().any(|p| t.starts_with(p)))
        .collect();
    kept.push("ochna.splash=0");
    kept.join(" ")
}
