// OCHNA-D6: host test of src/cmdline.rs (the "L" key command line). Run by tools/ochna-boot/cmdline-test.sh.
extern crate alloc;
#[path = "../src/cmdline.rs"]
mod cmdline;

fn main() {
    let p50 = "root=PARTUUID=abc rw console=tty0 quiet loglevel=3 vt.global_cursor_default=0 drm_kms_helper.fbdev_emulation=0 drm.debug=0x04";
    assert_eq!(cmdline::text_log(p50), "root=PARTUUID=abc rw console=tty0 drm.debug=0x04 ochna.splash=0");
    // A splash switch already on the entry is replaced, not doubled.
    assert_eq!(cmdline::text_log("rw ochna.splash=1 quiet"), "rw ochna.splash=0");
    // Nothing to drop: only the splash switch is added; a parameter that merely contains "quiet" stays.
    assert_eq!(cmdline::text_log("rw noquiet=1"), "rw noquiet=1 ochna.splash=0");
    // Empty and extra blanks.
    assert_eq!(cmdline::text_log(""), "ochna.splash=0");
    assert_eq!(cmdline::text_log("  rw   quiet  "), "rw ochna.splash=0");
    println!("cmdline-test: all pass");
}
