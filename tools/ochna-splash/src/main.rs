// OCHNA-D6: OchnaOS splash, stage 6 round 2 plan step 2 (screen hand-over without a black frame).
//! Puts the active VT in graphics mode and unbinds fbcon, opens every DRM card as DRM master as soon as it appears
//! and draws the splash frame (`art::frame`) on its connected output. Keeps each fd open until its device node
//! disappears (simpledrm is removed when the real GPU driver binds) and draws the same frame on the card that
//! replaces it. When the greeter starts (the VT goes to text mode) it fades the frame and gives up DRM master; when
//! another master puts its own framebuffer on our CRTC (the greeter's compositor), it closes ours with CLOSEFB, so
//! the image stays until that frame shows, and exits. On SIGTERM, SIGINT, `--timeout` or a panic it
//! restores the VT to text mode; `--restore-vt` does only that, for the unit's ExecStopPost after a failed run.
//! Usage: ochna-splash [--kmsg] [--timeout <seconds>] | --release | --restore-vt | --dump <width> <height> <out.ppm>
//! Log lines go to stderr with CLOCK_MONOTONIC seconds, the clock of the kernel log.
mod art;
mod inject;
mod logview;
mod progress;

use drm::Device as _;
use drm::buffer::{Buffer, DrmFourcc};
use drm::control::{connector, crtc, dumbbuffer::DumbBuffer, framebuffer, plane, Device as ControlDevice, Mode};
use std::collections::{HashMap, HashSet};
use std::fs::{File, OpenOptions};
use std::io::Write;
use std::os::fd::{AsFd, AsRawFd, BorrowedFd};
use std::os::unix::fs::OpenOptionsExt;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicI32, AtomicU32, Ordering};
use std::time::Duration;

// Linux VT ioctls (linux/vt.h, linux/kd.h); not exported by the libc crate.
const VT_GETSTATE: libc::c_ulong = 0x5603;
const KDSETMODE: libc::c_ulong = 0x4B3A;
const KD_TEXT: libc::c_ulong = 0;
const KD_GRAPHICS: libc::c_ulong = 1;
const KDGETMODE: libc::c_ulong = 0x4B3B;

/// Number of the VT put in graphics mode, -1 when none; read by the panic hook and `restore_vt`. A number, not an
/// fd: getty's vhangup() on that VT makes every fd opened before it fail with EIO.
static VT_NUM: AtomicI32 = AtomicI32::new(-1);
static STOP: AtomicBool = AtomicBool::new(false);
/// Set by SIGUSR1 from `ochna-splash --release`: the greeter is about to start.
static RELEASE: AtomicBool = AtomicBool::new(false);
/// Handshake with `--release`: the running splash writes its pid here at start and creates RELEASED_FILE once it
/// has faded and given up DRM master.
const PID_FILE: &str = "/run/ochna-splash.pid";
const RELEASED_FILE: &str = "/run/ochna-splash.released";
/// Seconds `--release` waits before it kills the splash. A healthy release takes 10 to 20 ms on the P50 and about
/// 350 ms with the fade, and the splash can stall about 0.75 s while the i915 driver takes over from simpledrm, so the
/// limit leaves room for all of them; only a broken splash costs this long.
const RELEASE_WAIT: f64 = 3.0;

extern "C" fn on_release(_: libc::c_int) {
    RELEASE.store(true, Ordering::SeqCst);
}


fn now() -> f64 {
    let mut ts = libc::timespec { tv_sec: 0, tv_nsec: 0 };
    unsafe { libc::clock_gettime(libc::CLOCK_MONOTONIC, &mut ts) };
    ts.tv_sec as f64 + ts.tv_nsec as f64 / 1e9
}

/// `/dev/kmsg` fd when started with `--kmsg` (from the initramfs, where stderr is the console), else -1. Opened once
/// at start, because `/dev` moves to the real root later.
static KMSG_FD: AtomicI32 = AtomicI32::new(-1);

/// One log line: to the kernel log at level 6 (the journal keeps it, `loglevel=3` keeps it off the screen) with
/// `--kmsg`, else to stderr. One write per line, since each write to /dev/kmsg is one record.
fn emit(line: &str) {
    let fd = KMSG_FD.load(Ordering::SeqCst);
    if fd >= 0 {
        // The splash's own clock is inside the record: the journal stamp of a /dev/kmsg write was seen lagging the
        // write by up to a second (QEMU), so lines are lined up against this number, not against the stamp.
        let rec = format!("<6>ochna-splash: [{:.3}] {line}", now());
        unsafe { libc::write(fd, rec.as_ptr().cast(), rec.len()) };
    } else {
        eprintln!("[{:.3}] ochna-splash: {line}", now());
    }
}

macro_rules! log {
    ($($a:tt)*) => { emit(&format!($($a)*)) };
}

/// Set by SIGUSR2 from the initramfs init-bottom script: move into the real root before run-init deletes the
/// initramfs, as Plymouth does with `--newroot`.
static NEWROOT: AtomicBool = AtomicBool::new(false);
/// Written by the init-bottom script: the real root's mount point (`${rootmnt}`, normally `/root`).
const NEWROOT_FILE: &str = "/run/ochna-splash.newroot";
/// Created by the splash once it is inside the real root; the init-bottom script waits for it.
const CHROOTED_FILE: &str = "/run/ochna-splash.chrooted";

extern "C" fn on_newroot(_: libc::c_int) {
    NEWROOT.store(true, Ordering::SeqCst);
}

/// chroot into the real root named in NEWROOT_FILE, then report through a /run directory fd opened before the
/// chroot (the real root's /run is still empty until init moves the initramfs /run onto it).
fn enter_new_root() {
    let root = match std::fs::read_to_string(NEWROOT_FILE) {
        Ok(r) => r.trim().to_string(),
        Err(e) => {
            log!("{NEWROOT_FILE}: {e}; staying in the initramfs root");
            return;
        }
    };
    let Ok(run) = File::open("/run") else {
        log!("cannot open /run before chroot; staying in the initramfs root");
        return;
    };
    let Ok(croot) = std::ffi::CString::new(root.as_str()) else { return };
    if unsafe { libc::chroot(croot.as_ptr()) } < 0 || std::env::set_current_dir("/").is_err() {
        log!("chroot {root}: {}", std::io::Error::last_os_error());
        return;
    }
    let name = std::ffi::CString::new(CHROOTED_FILE.trim_start_matches("/run/")).unwrap_or_default();
    let fd = unsafe { libc::openat(run.as_raw_fd(), name.as_ptr(), libc::O_CREAT | libc::O_WRONLY | libc::O_CLOEXEC, 0o644) };
    if fd >= 0 {
        unsafe { libc::close(fd) };
    }
    log!("moved into the real root {root}");
}

/// True when `/proc/<pid>/comm` names the splash (the kernel adds a newline).
fn is_splash(comm: &str) -> bool {
    comm.trim_end() == "ochna-splash"
}

/// `--release`, run before the greeter starts: signal the running splash and wait (at most RELEASE_WAIT) until it has faded
/// and given up DRM master. Always succeeds. A splash that does not answer is killed, because while it lives it keeps
/// DRM master and the greeter's compositor cannot start.
fn release_running_splash() {
    let Ok(pid) = std::fs::read_to_string(PID_FILE).map(|s| s.trim().parse::<i32>().unwrap_or(0)) else {
        log!("--release: no {PID_FILE}, no splash running");
        return;
    };
    if pid <= 0 || unsafe { libc::kill(pid, libc::SIGUSR1) } < 0 {
        log!("--release: cannot signal pid {pid}: {}", std::io::Error::last_os_error());
        return;
    }
    let start = now();
    while now() - start < RELEASE_WAIT {
        if Path::new(RELEASED_FILE).exists() || unsafe { libc::kill(pid, 0) } < 0 {
            log!("--release: splash released the screen after {:.0} ms", (now() - start) * 1000.0);
            return;
        }
        std::thread::sleep(Duration::from_millis(10));
    }
    // OCHNA-D6: kill a splash that did not answer.
    // BUG: this only logged and returned, so a stuck splash kept DRM master and cosmic-greeter failed on every restart
    // until the unit gave up: no login screen (found by vm-broken-test.sh `hang`, SPEC round 2 criterion 7).
    // FIX: SIGKILL it, which closes its DRM fd and frees the card, then wait until the process is gone.
    // WHY the name check: a stale pid file can name a pid that now belongs to another process.
    if !is_splash(&std::fs::read_to_string(format!("/proc/{pid}/comm")).unwrap_or_default()) {
        log!("--release: no answer from pid {pid} within {RELEASE_WAIT} s, and it is not ochna-splash; greeter starts anyway");
        return;
    }
    log!("--release: no answer from pid {pid} within {RELEASE_WAIT} s, killing it so the greeter gets the screen");
    // SAFETY: kill(2) with a pid just checked to be a splash process.
    unsafe { libc::kill(pid, libc::SIGKILL) };
    let killed = now();
    while now() - killed < 1.0 {
        // A zombie holds no file descriptors, so it counts as gone.
        let stat = std::fs::read_to_string(format!("/proc/{pid}/stat")).unwrap_or_default();
        if stat.is_empty() || stat.rsplit(')').next().is_some_and(|s| s.trim_start().starts_with('Z')) {
            // The killed splash could not remove its own pid file; a greeter restart must not read it again.
            let _ = std::fs::remove_file(PID_FILE);
            return;
        }
        std::thread::sleep(Duration::from_millis(10));
    }
    log!("--release: pid {pid} is still there 1 s after SIGKILL");
}

#[repr(C)]
struct VtStat {
    v_active: u16,
    v_signal: u16,
    v_state: u16,
}

/// Open a tty without making it our controlling terminal (O_NOCTTY): as the controlling terminal, getty's vhangup()
/// on it sends SIGHUP and kills the splash.
fn open_tty(path: &str) -> std::io::Result<File> {
    OpenOptions::new().read(true).write(true).custom_flags(libc::O_NOCTTY | libc::O_CLOEXEC).open(path)
}

/// Number of the foreground VT, so the mode is set and restored on `/dev/tty<N>` even after a VT switch.
fn active_vt() -> Result<i32, String> {
    let tty0 = open_tty("/dev/tty0").map_err(|e| format!("/dev/tty0: {e}"))?;
    let mut st = VtStat { v_active: 0, v_signal: 0, v_state: 0 };
    if unsafe { libc::ioctl(tty0.as_raw_fd(), VT_GETSTATE, &mut st) } < 0 {
        return Err(format!("VT_GETSTATE: {}", std::io::Error::last_os_error()));
    }
    Ok(st.v_active as i32)
}

/// KDSETMODE on `/dev/tty<vt>`, opened fresh each time.
/// KDGETMODE of `/dev/tty<vt>`; None when it cannot be read.
fn vt_mode(vt: i32) -> Option<libc::c_ulong> {
    let tty = open_tty(&format!("/dev/tty{vt}")).ok()?;
    let mut mode: libc::c_int = 0;
    (unsafe { libc::ioctl(tty.as_raw_fd(), KDGETMODE, &mut mode) } >= 0).then_some(mode as libc::c_ulong)
}

fn set_vt_mode(vt: i32, mode: libc::c_ulong) -> Result<(), String> {
    let path = format!("/dev/tty{vt}");
    let tty = open_tty(&path).map_err(|e| format!("{path}: {e}"))?;
    if unsafe { libc::ioctl(tty.as_raw_fd(), KDSETMODE, mode) } < 0 {
        return Err(format!("{path}: KDSETMODE {mode}: {}", std::io::Error::last_os_error()));
    }
    Ok(())
}

/// Set when the splash unbound fbcon, so every exit path binds it again.
static FBCON_UNBOUND: AtomicBool = AtomicBool::new(false);

/// fbcon's entries under /sys/class/vtconsole (the one named "frame buffer device"; the other is the dummy console).
fn fbcon_vtcons() -> Vec<PathBuf> {
    std::fs::read_dir("/sys/class/vtconsole")
        .map(|d| {
            d.flatten()
                .map(|e| e.path())
                .filter(|p| std::fs::read_to_string(p.join("name")).is_ok_and(|n| n.contains("frame buffer")))
                .collect()
        })
        .unwrap_or_default()
}

/// OCHNA-D6 black 2: with fbcon bound, greetd putting VT 1 back in text mode lets fbcon take the CRTC before the
/// compositor's first frame. Unbound, the VT falls back to the dummy console, which draws nothing, so the splash frame
/// stays until the compositor replaces it. Called every tick: a newly registered GPU framebuffer can bind fbcon again.
fn unbind_fbcon() {
    for p in fbcon_vtcons() {
        let bind = p.join("bind");
        if std::fs::read_to_string(&bind).is_ok_and(|b| b.trim() == "1") {
            match std::fs::write(&bind, "0") {
                Ok(()) => {
                    FBCON_UNBOUND.store(true, Ordering::SeqCst);
                    log!("{}: fbcon unbound", p.display());
                }
                Err(e) => log!("{}: unbind fbcon: {e}; fbcon may take the screen when the VT resets", p.display()),
            }
        }
    }
}

/// Bind fbcon again (only if the splash unbound it, unless `force`), so the text console and its log come back.
fn rebind_fbcon(force: bool) {
    if !FBCON_UNBOUND.swap(false, Ordering::SeqCst) && !force {
        return;
    }
    for p in fbcon_vtcons() {
        let bind = p.join("bind");
        if std::fs::read_to_string(&bind).is_ok_and(|b| b.trim() == "0") {
            match std::fs::write(&bind, "1") {
                Ok(()) => log!("{}: fbcon bound again", p.display()),
                Err(e) => log!("{}: bind fbcon: {e}", p.display()),
            }
        }
    }
}

/// Put the VT back in text mode so fbcon draws again; safe to call more than once.
fn restore_vt() {
    let vt = VT_NUM.swap(-1, Ordering::SeqCst);
    if vt >= 0 {
        match set_vt_mode(vt, KD_TEXT) {
            Ok(()) => log!("tty{vt} back in text mode"),
            Err(e) => log!("{e}"),
        }
    }
}

extern "C" fn on_signal(_: libc::c_int) {
    STOP.store(true, Ordering::SeqCst);
}

struct Card(File);

impl AsFd for Card {
    fn as_fd(&self) -> BorrowedFd<'_> {
        self.0.as_fd()
    }
}
impl drm::Device for Card {}
impl ControlDevice for Card {}

/// A card showing the splash frame. The fd stays open until the device goes away or the splash ends, because
/// closing it removes the framebuffer and the kernel clears the screen; `close_fb` first keeps the image instead.
struct Display {
    path: PathBuf,
    card: Card,
    crtc: crtc::Handle,
    fb: framebuffer::Handle,
    buffer: DumbBuffer,
    w: usize,
    /// The splash frame without the bar; the bar is drawn over it (`paint_bar`), and the fade starts from it.
    frame: Vec<u32>,
    faded: bool,
    /// The greeter started and this display had the compositor's backdrop on disk: DRM master is given up, but the
    /// bar keeps moving until the compositor's first frame replaces ours (`hide_bar` only if that never comes).
    lingering: bool,
    /// Where the progress bar goes (art::bar_rect).
    bar: (usize, usize, usize, usize),
    /// Last fill (in bar pixels), visibility (0..=255) and shine drawn, to skip frames that would look the same.
    painted: Option<(usize, u32, Option<u32>)>,
}

/// Colour of cosmic-comp's first frame before the greeter has a surface (QEMU, desktop image base run 46354544731,
/// `logs/notes.2026.12.md`): the fade ends on it, so the compositor's first frame matches the last splash frame.
const FADE_TO: u32 = 0x27292a;
const FADE_MS: f64 = 300.0;

/// Copy 0x00RRGGBB pixels into the dumb buffer (XRGB8888, little endian), row by row with the buffer's pitch.
fn write_pixels(card: &Card, buffer: &mut DumbBuffer, w: usize, px: &[u32]) -> std::io::Result<()> {
    let pitch = buffer.pitch() as usize;
    let mut map = card.map_dumb_buffer(buffer)?;
    for (y, row) in px.chunks_exact(w).enumerate() {
        let dst = &mut map.as_mut()[y * pitch..y * pitch + w * 4];
        for (d, p) in dst.chunks_exact_mut(4).zip(row) {
            d.copy_from_slice(&p.to_le_bytes());
        }
    }
    Ok(())
}

/// Copy a `rect` (x, y, width, height) of 0x00RRGGBB pixels into the dumb buffer, row by row.
fn write_rect(card: &Card, buffer: &mut DumbBuffer, rect: (usize, usize, usize, usize), px: &[u32]) -> std::io::Result<()> {
    let (x, y, rw, rh) = rect;
    let pitch = buffer.pitch() as usize;
    let mut map = card.map_dumb_buffer(buffer)?;
    for (row, src) in px.chunks_exact(rw).take(rh).enumerate() {
        let at = (y + row) * pitch + x * 4;
        for (d, p) in map.as_mut()[at..at + rw * 4].chunks_exact_mut(4).zip(src) {
            d.copy_from_slice(&p.to_le_bytes());
        }
    }
    Ok(())
}

/// DIRTYFB for one rectangle, for drivers that scan out from a host copy (virtio); ENOSYS means not needed.
static DIRTYFB_FAILED_LOGGED: AtomicBool = AtomicBool::new(false);

fn flush_rect(d: &Display, rect: (usize, usize, usize, usize)) {
    let clip = drm::control::ClipRect::new(rect.0 as u16, rect.1 as u16, (rect.0 + rect.2) as u16, (rect.1 + rect.3) as u16);
    if let Err(e) = d.card.dirty_framebuffer(d.fb, &[clip]) {
        // Logged once per run, whenever it first happens: after the release the splash is no longer DRM master, and
        // DIRTYFB may be refused then (EACCES); the log is how a frozen bar on a real panel gets explained.
        if e.raw_os_error() != Some(libc::ENOSYS) && !DIRTYFB_FAILED_LOGGED.swap(true, Ordering::SeqCst) {
            log!("{}: DIRTYFB for the bar: {e} (master dropped: {})", d.path.display(), d.lingering);
        }
    }
}

/// Draw the progress bar on one display: `fill` 0..=1, `visible` 0..=1, `shine` the light band's place or None. Only
/// the bar's rectangle is written, and nothing at all when it would look as it did on the last call.
/// Returns whether anything was written.
fn paint_bar(d: &mut Display, fill: f32, visible: f32, shine: Option<f32>) -> bool {
    let fill_px = (d.bar.2 as f32 * fill.clamp(0.0, 1.0)).round() as usize;
    let key = (fill_px, (visible.clamp(0.0, 1.0) * 255.0) as u32, shine.map(|s| (s * 64.0) as u32));
    if d.painted == Some(key) {
        return false;
    }
    let px = art::draw_bar(&d.frame, d.w, d.bar, fill, visible, shine);
    if let Err(e) = write_rect(&d.card, &mut d.buffer, d.bar, &px) {
        log!("{}: draw the bar: {e}", d.path.display());
        return false;
    }
    flush_rect(d, d.bar);
    d.painted = Some(key);
    true
}

/// Latest `Manager.Progress` of systemd as the bits of an f32, or NO_PROGRESS while it is not known. Written by
/// the thread of `spawn_progress_poller`, read by the main loop.
/// OCHNA-D6: the Esc log view (logview.rs). The poller thread fetches the log twice a second only while LOG_OPEN is
/// set; the main loop draws what it finds in LOG_TEXT. A thread, because `journalctl` can take a while to answer.
static LOG_OPEN: AtomicBool = AtomicBool::new(false);
static LOG_TEXT: std::sync::Mutex<String> = std::sync::Mutex::new(String::new());

fn spawn_log_poller() {
    std::thread::spawn(|| loop {
        std::thread::sleep(Duration::from_millis(500));
        if LOG_OPEN.load(Ordering::SeqCst) {
            let text = logview::fetch_log();
            if let Ok(mut slot) = LOG_TEXT.lock() {
                *slot = text;
            }
        }
    });
}

/// DIRTYFB for the whole frame (drivers that scan out from a host copy need it; ENOSYS or a refusal is not an error).
fn flush_full(d: &Display) {
    let full = drm::control::ClipRect::new(0, 0, d.w as u16, (d.frame.len() / d.w) as u16);
    let _ = d.card.dirty_framebuffer(d.fb, &[full]);
}

/// Draw the log on every display; `text` empty shows a waiting line.
fn draw_log(shown: &mut [Display], renderer: &mut logview::Renderer, text: &str) {
    let mut lines = logview::tail_lines(text, 300);
    if lines.is_empty() {
        lines.push(String::from("(reading the log)"));
    }
    for d in shown.iter_mut() {
        let h = d.frame.len() / d.w;
        let px = renderer.frame(d.w, h, &lines);
        match write_pixels(&d.card, &mut d.buffer, d.w, &px) {
            Ok(()) => flush_full(d),
            Err(e) => log!("{}: draw the log: {e}", d.path.display()),
        }
    }
}

/// Put the splash frame back on every display; the bar is painted again on the next tick (`painted` forgets it).
fn restore_splash(shown: &mut [Display]) {
    for d in shown.iter_mut() {
        if let Err(e) = write_pixels(&d.card, &mut d.buffer, d.w, &d.frame) {
            log!("{}: restore the splash: {e}", d.path.display());
        }
        d.painted = None;
        flush_full(d);
    }
}

static SYSTEMD_PROGRESS: AtomicU32 = AtomicU32::new(NO_PROGRESS);
const NO_PROGRESS: u32 = u32::MAX;

/// Ask systemd for its job progress twice a second, from a thread of its own: `systemctl` can hang while systemd is
/// busy, and the bar and the hand-over must not wait for it. Before the real root is entered the command does not
/// exist and every try fails at once, which leaves the value unknown. Failures never reach the log, there are
/// hundreds of them in the initramfs; the first success does.
fn spawn_progress_poller() {
    std::thread::spawn(|| {
        let mut logged = false;
        loop {
            let out = std::process::Command::new("systemctl").args(["show", "-p", "Progress", "--value"]).output();
            if let Ok(o) = out {
                if let Some(p) = String::from_utf8_lossy(&o.stdout).trim().parse::<f32>().ok().filter(|p| (0.0..=1.0).contains(p)) {
                    SYSTEMD_PROGRESS.store(p.to_bits(), Ordering::SeqCst);
                    if !logged {
                        log!("systemd Progress readable: {p:.3}");
                        logged = true;
                    }
                }
            }
            std::thread::sleep(Duration::from_millis(500));
        }
    });
}

fn systemd_progress() -> Option<f32> {
    match SYSTEMD_PROGRESS.load(Ordering::SeqCst) {
        NO_PROGRESS => None,
        bits => Some(f32::from_bits(bits)),
    }
}

/// OCHNA-D6: the fallback end of a lingering display (the compositor's backdrop frame is on disk, SPEC round 3
/// criterion 1) when the compositor's first frame never came: hide the bar over HIDE_MS so the last frame equals that
/// backdrop (logo only), flush it, and give up DRM master if still held. No fade to FADE_TO. In the normal case the
/// display is not hidden here: the compositor's own first frame replaces ours while the bar is still moving.
fn hide_bar(d: &mut Display) {
    let start = now();
    let mut steps = 0;
    loop {
        let t = ((now() - start) * 1000.0 / HIDE_MS).min(1.0) as f32;
        if paint_bar(d, 1.0, 1.0 - t, None) {
            steps += 1;
        }
        if t >= 1.0 {
            break;
        }
        std::thread::sleep(Duration::from_millis(8));
    }
    if let Err(e) = d.card.release_master_lock() {
        log!("{}: drop master after hiding the bar: {e}", d.path.display());
    }
    d.faded = true;
    log!("{}: bar hidden in {:.0} ms, {steps} steps", d.path.display(), (now() - start) * 1000.0);
}
const HIDE_MS: f64 = 150.0;
/// Where `ochna-backdrop` writes the splash frame the greeter's compositor starts from (render/ochna.rs BACKDROP_DIR).
const BACKDROP_DIR: &str = "/run/ochna";

/// OCHNA-D6: fade the splash frame to FADE_TO over FADE_MS (smoothstep), drawing into the framebuffer on screen and
/// flushing it with DIRTYFB. Holds DRM master only while fading: the greeter's compositor asks for it later.
fn fade(d: &mut Display) {
    if let Err(e) = d.card.acquire_master_lock() {
        log!("{}: take master for the fade: {e}; drawing without it", d.path.display());
    }
    let start = now();
    let mut steps = 0;
    let mut px = vec![0u32; d.frame.len()];
    loop {
        let t = ((now() - start) * 1000.0 / FADE_MS).min(1.0);
        let a = (t * t * (3.0 - 2.0 * t) * 255.0) as u32;
        for (o, &p) in px.iter_mut().zip(&d.frame) {
            *o = art::mix(p, FADE_TO, a);
        }
        if let Err(e) = write_pixels(&d.card, &mut d.buffer, d.w, &px) {
            log!("{}: fade step {steps}: {e}; stopping the fade", d.path.display());
            break;
        }
        // Drivers that scan out from a host copy (virtio) show the change only after DIRTYFB; ENOSYS means not needed.
        // One clip covering the frame: drm 0.15 passes a non-null pointer for an empty list, which the kernel rejects
        // with EINVAL (num_clips and clips_ptr must be both zero or both set).
        let full = drm::control::ClipRect::new(0, 0, d.w as u16, (d.frame.len() / d.w) as u16);
        if let Err(e) = d.card.dirty_framebuffer(d.fb, &[full]) {
            if e.raw_os_error() != Some(libc::ENOSYS) && steps == 0 {
                log!("{}: DIRTYFB: {e}; the fade may not show", d.path.display());
            }
        }
        steps += 1;
        if t >= 1.0 {
            break;
        }
    }
    if let Err(e) = d.card.release_master_lock() {
        log!("{}: drop master after the fade: {e}", d.path.display());
    }
    d.faded = true;
    log!("{}: faded to {FADE_TO:06x} in {:.0} ms, {steps} steps", d.path.display(), (now() - start) * 1000.0);
}

// DRM_IOCTL_MODE_CLOSEFB = DRM_IOWR(0xD0, struct drm_mode_closefb) from linux/drm.h (kernel 6.8+); not in drm 0.15.
const DRM_IOCTL_MODE_CLOSEFB: libc::c_ulong = 0xc008_64d0;

#[repr(C)]
struct DrmModeClosefb {
    fb_id: u32,
    pad: u32,
}

/// Close our framebuffer without taking it off the plane (CLOSEFB): the splash image stays on screen after this
/// process exits, until the next master shows its own frame.
fn close_fb(d: &Display) {
    let mut arg = DrmModeClosefb { fb_id: u32::from(d.fb), pad: 0 };
    if unsafe { libc::ioctl(d.card.as_fd().as_raw_fd(), DRM_IOCTL_MODE_CLOSEFB, &mut arg) } < 0 {
        log!("{}: CLOSEFB fb {:?}: {}; the screen may clear on exit", d.path.display(), d.fb, std::io::Error::last_os_error());
    }
}

/// First connected connector with modes, the CRTC driving it (or the first one it can use) and the mode to keep:
/// the CRTC's current mode when it has one, so no mode change happens, else the connector's first (preferred) mode.
/// `force` asks the driver to probe the connectors: with the kernel's fbdev client off (the P50) nothing else probes
/// the eDP panel before the compositor does, and until then i915 reports it as not connected.
fn pick_output(card: &Card, force: bool) -> std::io::Result<Option<(connector::Handle, crtc::Handle, Mode)>> {
    let res = card.resource_handles()?;
    for &conn in res.connectors() {
        let info = card.get_connector(conn, force)?;
        if info.state() != connector::State::Connected || info.modes().is_empty() {
            continue;
        }
        let mut crtc = None;
        if let Some(enc) = info.current_encoder() {
            crtc = card.get_encoder(enc)?.crtc();
        }
        if crtc.is_none() {
            for &enc in info.encoders() {
                let e = card.get_encoder(enc)?;
                if let Some(&c) = res.filter_crtcs(e.possible_crtcs()).first() {
                    crtc = Some(c);
                    break;
                }
            }
        }
        let Some(crtc) = crtc else { continue };
        let mode = card.get_crtc(crtc)?.mode().unwrap_or(info.modes()[0]);
        return Ok(Some((conn, crtc, mode)));
    }
    Ok(None)
}

/// Splash frames already rendered, by size: a 4K frame takes about 200 ms to render on the P50, too long to redo
/// when the real GPU driver replaces simpledrm at the same size.
type FrameCache = Vec<((usize, usize), Vec<u32>)>;

/// Open a DRM card. Opening the primary node makes us DRM master when nobody is, and we keep it: while a userspace
/// master exists the kernel's fbdev client (fbcon) cannot commit, and on the P50 fbcon's first commit on i915 uses
/// the EDID pixel clock (534583 kHz) instead of the firmware's (533250 kHz), forcing a full modeset that powers the
/// eDP panel off and on for about 1 s (P50 run 2, `logs/notes.2026.12.md`). Master is given up when the greeter starts.
fn open_card(path: &Path) -> Result<Card, String> {
    let file = OpenOptions::new()
        .read(true)
        .write(true)
        .custom_flags(libc::O_CLOEXEC)
        .open(path)
        .map_err(|e| format!("open: {e}"))?;
    let card = Card(file);
    if let Err(e) = card.acquire_master_lock() {
        log!("{}: not DRM master ({e}); fbcon may change the mode before the splash draws", path.display());
    }
    Ok(card)
}

/// Draw the splash frame on the connected output of `card`, keeping DRM master. Ok(Err(card)): no connected output
/// yet, the card comes back to be checked again.
fn show_on(path: &Path, card: Card, cache: &mut FrameCache) -> Result<Result<Display, Card>, String> {
    // OCHNA-D6: on a real GPU driver the frame goes on the primary plane of the CRTC the firmware already runs
    // (set_plane), never through set_crtc.
    // BUG: P50 runs 2 to 6 (2026-12-04): the splash's set_crtc on i915 asked for the mode the EDID gives
    // (534583 kHz), not the firmware's (533250 kHz), a full modeset that powered the eDP panel off for about 1 s.
    // FIX: set_plane cannot change the mode, so it cannot start a modeset; with no CRTC running yet it does
    // nothing and the card is checked again, so the screen is never touched when it would have to go dark.
    let driver = card.get_driver().map(|d| d.name().to_string_lossy().into_owned()).unwrap_or_default();
    let by_plane = PLANE_DRIVERS.contains(&driver.as_str());
    let Some((conn, crtc, mode)) = pick_output(&card, by_plane).map_err(|e| format!("query outputs: {e}"))? else {
        return Ok(Err(card));
    };
    if by_plane {
        let running = card.get_crtc(crtc).map(|c| c.mode().is_some() && c.framebuffer().is_some()).unwrap_or(false);
        if !running {
            return Ok(Err(card));
        }
    }
    let (w, h) = (mode.size().0 as u32, mode.size().1 as u32);
    let t0 = now();
    let mut buffer = card.create_dumb_buffer((w, h), DrmFourcc::Xrgb8888, 32).map_err(|e| format!("dumb buffer {w}x{h}: {e}"))?;
    let size = (w as usize, h as usize);
    if !cache.iter().any(|(s, _)| *s == size) {
        cache.push((size, art::frame(size.0, size.1)));
    }
    let frame = cache.iter().find(|(s, _)| *s == size).map(|(_, f)| f.clone()).unwrap_or_default();
    write_pixels(&card, &mut buffer, w as usize, &frame).map_err(|e| format!("map: {e}"))?;
    let fb = card.add_framebuffer(&buffer, 24, 32).map_err(|e| format!("add framebuffer: {e}"))?;
    // What the driver left on the CRTC before our frame: no mode means our set_crtc is a full modeset; no fb means
    // the plane was already off when the device appeared (the kernel blanked the screen, not us).
    let before = match card.get_crtc(crtc) {
        Ok(c) => format!("mode {:?}, fb {:?}", c.mode().map(|m| m.size()), c.framebuffer()),
        Err(e) => format!("unknown ({e})"),
    };
    let how = if by_plane {
        let plane = primary_plane(&card, crtc).map_err(|e| format!("find the primary plane of {crtc:?}: {e}"))?;
        card.set_plane(plane, crtc, Some(fb), 0, (0, 0, w, h), (0, 0, w << 16, h << 16))
            .map_err(|e| format!("set plane {plane:?}: {e}"))?;
        "set_plane"
    } else {
        card.set_crtc(crtc, Some(fb), (0, 0), &[conn], Some(mode)).map_err(|e| format!("set crtc {crtc:?}: {e}"))?;
        "set_crtc"
    };
    log!("{}: frame {w}x{h} by {how} on {conn:?} {crtc:?} fb {fb:?} in {:.0} ms; CRTC before: {before}", path.display(), (now() - t0) * 1000.0);
    let bar = art::bar_rect(w as usize, h as usize);
    Ok(Ok(Display { path: path.to_path_buf(), card, crtc, fb, buffer, w: w as usize, frame, faded: false, lingering: false, bar, painted: None }))
}

/// Drivers whose frame goes on by set_plane (see show_on).
const PLANE_DRIVERS: [&str; 1] = ["i915"];
/// A card with no connected output yet is checked again after this long. Each check of an i915 card probes its
/// connectors (pick_output with force), so not faster than four times a second.
const WAIT_RECHECK: f64 = 0.25;
/// The bar appears BAR_DELAY seconds after the splash starts and fades in over BAR_FADE, so the first splash frame
/// is still the boot menu's last frame.
const BAR_DELAY: f64 = 0.4;
const BAR_FADE: f64 = 0.4;

/// Put the bar at full fill into `d.frame`, so a fade to FADE_TO starts from the frame as it is on screen.
fn bake_bar(d: &mut Display) {
    let px = art::draw_bar(&d.frame, d.w, d.bar, 1.0, 1.0, None);
    for (row, src) in px.chunks_exact(d.bar.2).enumerate() {
        let at = (d.bar.1 + row) * d.w + d.bar.0;
        d.frame[at..at + d.bar.2].copy_from_slice(src);
    }
}

/// The plane currently scanning out on `crtc` with a framebuffer: the primary plane of a running CRTC (the cursor
/// plane has no framebuffer yet). Universal planes must be switched on, or the primary plane is not listed.
fn primary_plane(card: &Card, crtc: crtc::Handle) -> std::io::Result<plane::Handle> {
    card.set_client_capability(drm::ClientCapability::UniversalPlanes, true)?;
    for p in card.plane_handles()? {
        let info = card.get_plane(p)?;
        if info.crtc() == Some(crtc) && info.framebuffer().is_some() {
            return Ok(p);
        }
    }
    Err(std::io::Error::new(std::io::ErrorKind::NotFound, "no plane with a framebuffer on the CRTC"))
}

/// Who allocated framebuffer `fb_id` on `card_path` (`/dev/dri/cardN`), from debugfs `dri/N/framebuffer`
/// ("allocated by = <comm>"): tells fbcon from the greeter's compositor in the log. Best effort.
fn fb_owner(card_path: &Path, fb_id: u32) -> String {
    let minor = card_path.file_name().and_then(|n| n.to_str()).and_then(|n| n.strip_prefix("card")).unwrap_or("?");
    let file = format!("/sys/kernel/debug/dri/{minor}/framebuffer");
    let Ok(text) = std::fs::read_to_string(&file) else { return format!("owner unknown, {file} unreadable") };
    let head = format!("framebuffer[{fb_id}]:");
    text.split("framebuffer[")
        .map(|b| format!("framebuffer[{b}"))
        .find(|b| b.starts_with(&head))
        .and_then(|b| b.lines().find_map(|l| l.trim().strip_prefix("allocated by = ").map(str::to_string)))
        .map(|o| format!("allocated by {o}"))
        .unwrap_or_else(|| "owner not listed".into())
}

fn cards() -> Vec<PathBuf> {
    let mut v: Vec<PathBuf> = std::fs::read_dir("/dev/dri")
        .map(|d| d.flatten().map(|e| e.path()).filter(|p| p.file_name().is_some_and(|n| n.to_string_lossy().starts_with("card"))).collect())
        .unwrap_or_default();
    v.sort();
    v
}

fn run(timeout: f64) {
    match active_vt() {
        Ok(vt) => match set_vt_mode(vt, KD_GRAPHICS) {
            Ok(()) => VT_NUM.store(vt, Ordering::SeqCst),
            Err(e) => log!("{e}; fbcon may draw over the splash"),
        },
        Err(e) => log!("no VT ({e}); drawing without graphics mode"),
    }
    let start = now();
    let mut shown: Vec<Display> = Vec::new();
    // Cards open as DRM master with no connected output yet, with the time of the last check: i915 reports the P50
    // panel only after its first probe, some 0.3 s after the card node appears, so these are checked again every
    // 100 ms (cheap, no probe); the NVIDIA card with no panel stays here until the greeter starts. Logged once.
    let mut waiting: HashMap<PathBuf, (Card, f64)> = HashMap::new();
    let mut seen_waiting: HashSet<PathBuf> = HashSet::new();
    let mut frames: FrameCache = Vec::new();
    // Cards that failed, with the last error: a node can appear before its driver finished probing (ENOENT from the
    // first ioctl), so these are retried every tick and logged only when the error changes.
    let mut failed: HashMap<PathBuf, String> = HashMap::new();
    // Cards whose CRTC another master took: never drawn on again.
    let mut handed: HashSet<PathBuf> = HashSet::new();
    // When the greeter started (our VT went to text mode); after HANDOVER_WAIT without a compositor frame the splash
    // gives up and restores the text console (a console-only image has no compositor at all).
    let mut greeter_at: Option<f64> = None;
    const HANDOVER_WAIT: f64 = 15.0;
    // The progress bar (SPEC round 2 criterion 3): the model, the last time it was drawn, and the last time its fill
    // moved by a pixel (the light band shows when it has not for BAR_STALL seconds).
    spawn_progress_poller();
    spawn_log_poller();
    // OCHNA-D6: the Esc log view. While it is open nothing else draws on the display and the time limits do not end
    // the splash, so a boot that sticks can be read for as long as needed.
    let mut keys = logview::Keyboard::new();
    let mut renderer: Option<logview::Renderer> = None;
    let (mut log_open, mut log_shown, mut last_log_draw) = (false, String::new(), 0.0f64);
    let mut bar = progress::Bar::new(start);
    let (mut last_paint, mut last_moved, mut last_fill_px, mut last_report) = (0.0f64, start, 0usize, start);
    const BAR_STALL: f64 = 0.8;
    while !STOP.load(Ordering::SeqCst)
        && (log_open || now() - start < timeout)
        && !(!handed.is_empty() && shown.is_empty())
        // Greeter started while the splash shows nothing on a card (P50 with fbdev off: the panel is reported only
        // when the compositor probes it): nothing to hand over, the VT already belongs to the greeter.
        && !(greeter_at.is_some() && shown.is_empty())
        && (log_open || !greeter_at.is_some_and(|t| now() - t > HANDOVER_WAIT))
    {
        if NEWROOT.swap(false, Ordering::SeqCst) {
            enter_new_root();
        }
        if handed.is_empty() {
            unbind_fbcon();
        }
        // The greeter is about to start: `--release` from the greeter unit's ExecStartPre (SIGUSR1) asks for it before
        // greetd runs; our VT going to text mode (greetd opened it) is the fallback when that hook is missing. Fade, so
        // the compositor's first frame follows a matching colour instead of the logo, give up DRM master (fade does)
        // and close cards without an output: the compositor must get every card as master (P50 run 4: while the
        // splash still held master, cosmic-comp failed to add card1 and exited, the greeter came 3.4 s later).
        let vt = VT_NUM.load(Ordering::SeqCst);
        let asked = RELEASE.load(Ordering::SeqCst);
        if greeter_at.is_none() && (asked || (vt >= 0 && vt_mode(vt) == Some(KD_TEXT))) {
            greeter_at = Some(now());
            log!("greeter starting ({}), releasing the screen", if asked { "SIGUSR1 from --release" } else { "VT in text mode" });
            // OCHNA-D6: end each display by what the compositor will start from.
            // BUG: the bar ran to full and vanished here, but the compositor draws its first frame only about 1.5 s
            // (QEMU) to 2.7 s (P50 run 30: greeter unit at 6.6 s, first commit at 9.4 s) later, and the login box
            // some 1.5 s after that, so a still logo stood alone for several seconds: the machine looked hung.
            // FIX: with the compositor's backdrop frame on disk (it starts from the splash frame), give up DRM master
            // now and keep the display `lingering`: the bar keeps moving, capped below full, until the compositor's
            // first frame replaces ours (the retain below). Without a backdrop run the bar to full and fade to the
            // colour of the stock compositor's first frame, as before.
            // WHY not hold master and keep painting: the compositor must be master the moment it starts (P50 run 4);
            // writing pixels into our own dumb buffer needs no master on i915 (scanout reads the memory).
            let has_backdrop = |d: &Display| Path::new(&format!("{BACKDROP_DIR}/backdrop-{}x{}.ppm", d.w, d.frame.len() / d.w)).exists();
            if !log_open && shown.iter().any(|d| !d.faded && !has_backdrop(d)) {
                for _ in 0..200 {
                    let fill = bar.advance(now(), now() - start, systemd_progress(), progress::Phase::Releasing);
                    for d in shown.iter_mut().filter(|d| !d.faded && !has_backdrop(d)) {
                        paint_bar(d, fill, 1.0, None);
                    }
                    if fill >= 1.0 {
                        break;
                    }
                    std::thread::sleep(Duration::from_millis(8));
                }
            }
            for d in shown.iter_mut().filter(|d| !d.faded) {
                if has_backdrop(d) || log_open {
                    let t_drop = now();
                    if let Err(e) = d.card.release_master_lock() {
                        log!("{}: drop master at the release: {e}", d.path.display());
                    }
                    d.lingering = true;
                    log!("{}: master dropped in {:.0} ms, the bar keeps moving until the compositor's first frame", d.path.display(), (now() - t_drop) * 1000.0);
                } else {
                    log!("{}: no backdrop frame, fading to {FADE_TO:06x}", d.path.display());
                    bake_bar(d);
                    fade(d);
                }
            }
            if !waiting.is_empty() {
                log!("closing {} card(s) without a connected output, so the compositor can open them", waiting.len());
                waiting.clear();
            }
            if let Err(e) = std::fs::write(RELEASED_FILE, b"") {
                log!("{RELEASED_FILE}: {e}; --release will wait for its timeout");
            }
        }
        shown.retain(|d| {
            // No check on the device path here: /dev is briefly missing while the initramfs moves it to the real
            // root, and closing the simpledrm fd then would clear the screen. An unplugged device answers ENODEV.
            // Another master (the greeter's compositor, or fbcon after a VT reset) put its own framebuffer on our
            // CRTC: the hand-over is done on this card.
            match d.card.get_crtc(d.crtc).map(|c| c.framebuffer()) {
                Ok(Some(fb)) if fb == d.fb => true,
                Ok(other) => {
                    let owner = other.map(|fb| fb_owner(&d.path, u32::from(fb))).unwrap_or_else(|| "plane off".into());
                    log!("{}: {:?} now shows fb {other:?} ({owner}), splash handed over", d.path.display(), d.crtc);
                    close_fb(d);
                    handed.insert(d.path.clone());
                    false
                }
                // The device is unplugged (simpledrm while the real driver binds) before its node disappears.
                Err(e) if e.raw_os_error() == Some(libc::ENODEV) => {
                    log!("{}: device unplugged, fd closed (fb {:?})", d.path.display(), d.fb);
                    false
                }
                Err(e) => {
                    log!("{}: get crtc {:?}: {e}; keeping the fd", d.path.display(), d.crtc);
                    true
                }
            }
        });
        waiting.retain(|p, _| p.exists());
        failed.retain(|p, _| p.exists());
        // After the greeter started, new cards belong to the compositor.
        if greeter_at.is_none() {
            for path in cards() {
                if shown.iter().any(|d| d.path == path) || handed.contains(&path) {
                    continue;
                }
                let card = match waiting.remove(&path) {
                    Some((card, t)) if now() - t < WAIT_RECHECK => {
                        waiting.insert(path, (card, t));
                        continue;
                    }
                    Some((card, _)) => card,
                    None => match open_card(&path) {
                        Ok(card) => card,
                        Err(e) => {
                            if failed.get(&path) != Some(&e) {
                                log!("{}: {e}; retrying", path.display());
                                failed.insert(path, e);
                            }
                            continue;
                        }
                    },
                };
                match show_on(&path, card, &mut frames) {
                    Ok(Ok(d)) => {
                        if seen_waiting.contains(&path) {
                            log!("{}: output connected now", path.display());
                        }
                        failed.remove(&path);
                        shown.push(d);
                        // A display that joins while the log is open (simpledrm replaced by the real GPU driver)
                        // starts with the splash frame; the log is drawn on it at the next tick.
                        log_shown.clear();
                        last_log_draw = 0.0;
                    }
                    Ok(Err(card)) => {
                        if seen_waiting.insert(path.clone()) {
                            log!("{}: no connected output yet, checking every 100 ms", path.display());
                        }
                        waiting.insert(path, (card, now()));
                    }
                    Err(e) => {
                        if failed.get(&path) != Some(&e) {
                            log!("{}: {e}; retrying", path.display());
                            failed.insert(path, e);
                        }
                    }
                }
            }
        }
        // The bar: advance the model every tick, draw every 33 ms while a display is up and the greeter is not yet
        // starting (the release above ends it).
        let t = now();
        // Esc toggles the log view (SPEC round 2 criterion 5); an open view redraws when the log text changed.
        if let Some(node) = keys.poll(t) {
            log_open = !log_open;
            LOG_OPEN.store(log_open, Ordering::SeqCst);
            log!("log view {} (Esc from {node})", if log_open { "opened" } else { "closed" });
            if log_open {
                log_shown.clear();
                last_log_draw = 0.0;
            } else {
                restore_splash(&mut shown);
            }
        }
        if log_open && t - last_log_draw >= 0.5 {
            last_log_draw = t;
            let text = LOG_TEXT.lock().map(|s| s.clone()).unwrap_or_default();
            if text != log_shown || log_shown.is_empty() {
                draw_log(&mut shown, renderer.get_or_insert_with(logview::Renderer::new), &text);
                log_shown = if text.is_empty() { String::from("\u{0}waiting") } else { text };
            }
        }
        if !log_open && (greeter_at.is_none() || shown.iter().any(|d| d.lingering)) && t - last_paint >= 0.033 {
            let phase = if shown.iter().any(|d| d.lingering) { progress::Phase::Lingering } else { progress::Phase::Before };
            let fill = bar.advance(t, t - start, systemd_progress(), phase);
            let fill_px = (shown.first().map_or(640, |d| d.bar.2) as f32 * fill) as usize;
            if fill_px != last_fill_px {
                (last_fill_px, last_moved) = (fill_px, t);
            }
            let visible = ((t - start - BAR_DELAY) / BAR_FADE).clamp(0.0, 1.0) as f32;
            let shine = (t - last_moved > BAR_STALL).then(|| (((t - last_moved) % 1.4) / 1.4) as f32);
            let painted = shown.iter_mut().filter(|d| !d.faded).map(|d| paint_bar(d, fill, visible, shine)).filter(|&p| p).count();
            if !shown.is_empty() && t - last_report >= 1.0 {
                log!("bar {:.1} %, systemd {:?}, {} display(s) redrawn, last pixel step {:.1} s ago", fill * 100.0, systemd_progress(), painted, t - last_moved);
                last_report = t;
            }
            last_paint = t;
        }
        std::thread::sleep(Duration::from_millis(20));
    }
    drop(waiting);
    let greeter_owns_vt = greeter_at.is_some() && shown.is_empty();
    let why = if !handed.is_empty() && shown.is_empty() {
        "handed over"
    } else if greeter_owns_vt {
        "greeter started, no card showing the splash"
    } else if STOP.load(Ordering::SeqCst) {
        "signal"
    } else if greeter_at.is_some() {
        "no compositor frame within HANDOVER_WAIT after the greeter started"
    } else {
        "timeout"
    };
    log!("exit after {:.2} s ({why}), {} card(s) still showing the splash", now() - start, shown.len());
    // A lingering display still here never got the compositor's frame: leave the logo without a bar frozen near full.
    // Master first: DIRTYFB, which the last paint needs, is refused without it (QEMU virtio). A compositor that holds
    // master makes this fail; then it has the screen and this display would have been handed over already.
    for d in shown.iter_mut().filter(|d| d.lingering && !log_open) {
        if let Err(e) = d.card.acquire_master_lock() {
            log!("{}: take master for the last frame: {e}", d.path.display());
        }
        hide_bar(d);
    }
    for d in &shown {
        close_fb(d);
    }
    drop(shown);
    // fbcon back first: under the compositor's DRM master it cannot change the screen, and without a hand-over it
    // shows the text console.
    rebind_fbcon(false);
    // After a hand-over, or once the greeter started with nothing left on screen from us, the VT belongs to the
    // greeter; text mode here would break its display.
    if !handed.is_empty() || greeter_owns_vt {
        VT_NUM.store(-1, Ordering::SeqCst);
    } else {
        restore_vt();
    }
}

/// `progress` None: the splash frame as it is the backdrop of the compositor (no bar); Some(p): the frame with the
/// bar filled to p, to look at it.
fn dump(w: usize, h: usize, out: &str, progress: Option<f32>) -> std::io::Result<()> {
    let mut f = std::io::BufWriter::new(File::create(out)?);
    write!(f, "P6\n{w} {h}\n255\n")?;
    let mut frame = art::frame(w, h);
    if let Some(p) = progress {
        let rect = art::bar_rect(w, h);
        let px = art::draw_bar(&frame, w, rect, p, 1.0, None);
        for (row, src) in px.chunks_exact(rect.2).enumerate() {
            let at = (rect.1 + row) * w + rect.0;
            frame[at..at + rect.2].copy_from_slice(src);
        }
    }
    for p in frame {
        f.write_all(&[(p >> 16) as u8, (p >> 8) as u8, p as u8])?;
    }
    f.flush()
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    match args.first().map(String::as_str) {
        Some("--restore-vt") => {
            // ExecStopPost runs after every stop; after a clean exit the splash has already restored the VT or
            // handed it to the compositor, and text mode now would break the compositor's display.
            if std::env::var("SERVICE_RESULT").is_ok_and(|r| r == "success") {
                log!("splash exited cleanly, VT left as is");
                return;
            }
            rebind_fbcon(true);
            match active_vt() {
                Ok(vt) => {
                    VT_NUM.store(vt, Ordering::SeqCst);
                    restore_vt();
                }
                Err(e) => log!("no VT ({e}); nothing to restore"),
            }
        }
        Some("--release") => release_running_splash(),
        // The text the log view would show now (journal or kernel buffer); for checking it on a machine.
        Some("--log-dump") => print!("{}", logview::fetch_log()),
        // For the automatic test (ochna-splash-test): press Esc on a virtual keyboard at the given seconds.
        Some("--press-esc") if args.len() >= 2 => {
            let times: Vec<f64> = args[1..].iter().filter_map(|a| a.parse().ok()).collect();
            if let Err(e) = inject::press_esc_at(&times) {
                eprintln!("ochna-splash --press-esc: {e}");
                std::process::exit(1);
            }
        }
        Some("--dump") if args.len() == 4 || args.len() == 5 => {
            let (Ok(w), Ok(h)) = (args[1].parse(), args[2].parse()) else {
                eprintln!("--dump <width> <height> <out.ppm> [<bar fill 0..1>]");
                std::process::exit(2);
            };
            if let Err(e) = dump(w, h, &args[3], args.get(4).and_then(|p| p.parse().ok())) {
                eprintln!("{}: {e}", args[3]);
                std::process::exit(1);
            }
        }
        _ => {
            let mut timeout = 30.0;
            let mut it = args.iter();
            while let Some(a) = it.next() {
                match (a.as_str(), it.clone().next()) {
                    ("--timeout", Some(v)) => {
                        timeout = v.parse().unwrap_or_else(|_| {
                            eprintln!("--timeout needs seconds, got {v:?}");
                            std::process::exit(2)
                        });
                        it.next();
                    }
                    ("--kmsg", _) => match OpenOptions::new().write(true).custom_flags(libc::O_CLOEXEC).open("/dev/kmsg") {
                        Ok(f) => KMSG_FD.store(std::os::fd::IntoRawFd::into_raw_fd(f), Ordering::SeqCst),
                        Err(e) => eprintln!("/dev/kmsg: {e}; logging to stderr"),
                    },
                    _ => {
                        eprintln!("usage: ochna-splash [--kmsg] [--timeout <seconds>] | --release | --restore-vt | --dump <width> <height> <out.ppm>");
                        std::process::exit(2)
                    }
                }
            }
            let default_hook = std::panic::take_hook();
            std::panic::set_hook(Box::new(move |p| {
                rebind_fbcon(false);
                restore_vt();
                default_hook(p);
            }));
            unsafe {
                libc::signal(libc::SIGTERM, on_signal as *const () as libc::sighandler_t);
                libc::signal(libc::SIGINT, on_signal as *const () as libc::sighandler_t);
                // A hangup of a tty we opened must not end the splash.
                libc::signal(libc::SIGHUP, libc::SIG_IGN);
                libc::signal(libc::SIGUSR1, on_release as *const () as libc::sighandler_t);
                libc::signal(libc::SIGUSR2, on_newroot as *const () as libc::sighandler_t);
            }
            // A stale RELEASED_FILE from a previous run would end the --release wait at once.
            let _ = std::fs::remove_file(RELEASED_FILE);
            if let Err(e) = std::fs::write(PID_FILE, format!("{}\n", std::process::id())) {
                log!("{PID_FILE}: {e}; --release cannot find the splash, the VT fallback still works");
            }
            run(timeout);
            let _ = std::fs::remove_file(PID_FILE);
        }
    }
}
