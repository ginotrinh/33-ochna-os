// OCHNA-D6: OchnaOS splash, stage 6 round 2 plan step 2 (screen hand-over without a black frame).
//! Puts the active VT in graphics mode, draws the splash frame (`art::frame`) on every DRM card that has a connected
//! connector, then drops DRM master but keeps the fd and framebuffer. Keeps each fd open until its device node
//! disappears (simpledrm is removed when the real GPU driver binds) and draws the same frame on the card that
//! replaces it. When another master puts its own framebuffer on our CRTC (the greeter's compositor), closes ours with
//! CLOSEFB, so the image stays until that frame shows, and exits. On SIGTERM, SIGINT, `--timeout` or a panic it
//! restores the VT to text mode; `--restore-vt` does only that, for the unit's ExecStopPost after a failed run.
//! Usage: ochna-splash [--timeout <seconds>] | --restore-vt | --dump <width> <height> <out.ppm>
//! Log lines go to stderr with CLOCK_MONOTONIC seconds, the clock of the kernel log.
mod art;

use drm::Device as _;
use drm::buffer::{Buffer, DrmFourcc};
use drm::control::{connector, crtc, dumbbuffer::DumbBuffer, framebuffer, Device as ControlDevice, Mode};
use std::collections::{HashMap, HashSet};
use std::fs::{File, OpenOptions};
use std::io::Write;
use std::os::fd::{AsFd, AsRawFd, BorrowedFd};
use std::os::unix::fs::OpenOptionsExt;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicI32, Ordering};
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

fn now() -> f64 {
    let mut ts = libc::timespec { tv_sec: 0, tv_nsec: 0 };
    unsafe { libc::clock_gettime(libc::CLOCK_MONOTONIC, &mut ts) };
    ts.tv_sec as f64 + ts.tv_nsec as f64 / 1e9
}

macro_rules! log {
    ($($a:tt)*) => { eprintln!("[{:.3}] ochna-splash: {}", now(), format!($($a)*)) };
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
    /// The splash frame as drawn, the starting point of the fade.
    frame: Vec<u32>,
    faded: bool,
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
fn pick_output(card: &Card) -> std::io::Result<Option<(connector::Handle, crtc::Handle, Mode)>> {
    let res = card.resource_handles()?;
    for &conn in res.connectors() {
        let info = card.get_connector(conn, false)?;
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

/// Open `path`, draw the splash frame on its connected output. Ok(None): the card has no connected output (yet).
fn show_on(path: &Path, cache: &mut FrameCache) -> Result<Option<Display>, String> {
    let file = OpenOptions::new()
        .read(true)
        .write(true)
        .custom_flags(libc::O_CLOEXEC)
        .open(path)
        .map_err(|e| format!("open: {e}"))?;
    let card = Card(file);
    // Opening made us DRM master if nobody was; querying needs no master, and a card polled while its panel is not
    // reported yet (or never, the NVIDIA card) must not block the compositor from becoming master.
    let _ = card.release_master_lock();
    let Some((conn, crtc, mode)) = pick_output(&card).map_err(|e| format!("query outputs: {e}"))? else {
        return Ok(None);
    };
    card.acquire_master_lock().map_err(|e| format!("take master: {e}"))?;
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
    card.set_crtc(crtc, Some(fb), (0, 0), &[conn], Some(mode)).map_err(|e| format!("set crtc {crtc:?}: {e}"))?;
    log!("{}: frame {w}x{h} on {conn:?} {crtc:?} fb {fb:?} in {:.0} ms; CRTC before: {before}", path.display(), (now() - t0) * 1000.0);
    // Give up DRM master but keep the fd and framebuffer, so the greeter's compositor can become master and replace
    // the frame with its own (plan step 2, as Plymouth does for GDM).
    if let Err(e) = card.release_master_lock() {
        log!("{}: drop master: {e}; the compositor may not get the screen until the splash exits", path.display());
    }
    Ok(Some(Display { path: path.to_path_buf(), card, crtc, fb, buffer, w: w as usize, frame, faded: false }))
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
    // Cards without a connected output, with the time of the last check: i915 reports the P50 panel only after its
    // first probe, some 0.3 s after the card node appears, so these are checked again every 100 ms (cheap, no
    // probe); the NVIDIA card with no panel stays here. Logged once per card.
    let mut waiting: HashMap<PathBuf, f64> = HashMap::new();
    let mut frames: FrameCache = Vec::new();
    // Cards that failed, with the last error: a node can appear before its driver finished probing (ENOENT from the
    // first ioctl), so these are retried every tick and logged only when the error changes.
    let mut failed: HashMap<PathBuf, String> = HashMap::new();
    // Cards whose CRTC another master took: never drawn on again.
    let mut handed: HashSet<PathBuf> = HashSet::new();
    while !STOP.load(Ordering::SeqCst) && now() - start < timeout && !(!handed.is_empty() && shown.is_empty()) {
        if handed.is_empty() {
            unbind_fbcon();
        }
        // greetd putting our VT back in text mode is the first sign of the greeter, about 0.8 s before the
        // compositor's first frame (QEMU): fade now, so that frame follows a matching colour instead of the logo.
        let vt = VT_NUM.load(Ordering::SeqCst);
        if vt >= 0 && shown.iter().any(|d| !d.faded) && vt_mode(vt) == Some(KD_TEXT) {
            log!("tty{vt} switched to text mode (greeter starting), fading");
            for d in shown.iter_mut().filter(|d| !d.faded) {
                fade(d);
            }
        }
        shown.retain(|d| {
            if !d.path.exists() {
                log!("{}: device removed, fd closed (fb {:?})", d.path.display(), d.fb);
                return false;
            }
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
        for path in cards() {
            if shown.iter().any(|d| d.path == path) || handed.contains(&path) {
                continue;
            }
            if waiting.get(&path).is_some_and(|&t| now() - t < 0.1) {
                continue;
            }
            match show_on(&path, &mut frames) {
                Ok(Some(d)) => {
                    if waiting.remove(&path).is_some() {
                        log!("{}: output connected now", path.display());
                    }
                    failed.remove(&path);
                    shown.push(d);
                }
                Ok(None) => {
                    if waiting.insert(path.clone(), now()).is_none() {
                        log!("{}: no connected output yet, checking every 100 ms", path.display());
                    }
                }
                Err(e) => {
                    if failed.get(&path) != Some(&e) {
                        log!("{}: {e}; retrying", path.display());
                        failed.insert(path, e);
                    }
                }
            }
        }
        std::thread::sleep(Duration::from_millis(20));
    }
    let why = if !handed.is_empty() && shown.is_empty() {
        "handed over"
    } else if STOP.load(Ordering::SeqCst) {
        "signal"
    } else {
        "timeout"
    };
    log!("exit after {:.2} s ({why}), {} card(s) still showing the splash", now() - start, shown.len());
    for d in &shown {
        close_fb(d);
    }
    drop(shown);
    // fbcon back first: under the compositor's DRM master it cannot change the screen, and without a hand-over it
    // shows the text console.
    rebind_fbcon(false);
    // After a hand-over the VT belongs to whoever took the screen; text mode here would break its display.
    if !handed.is_empty() {
        VT_NUM.store(-1, Ordering::SeqCst);
    } else {
        restore_vt();
    }
}

fn dump(w: usize, h: usize, out: &str) -> std::io::Result<()> {
    let mut f = std::io::BufWriter::new(File::create(out)?);
    write!(f, "P6\n{w} {h}\n255\n")?;
    for p in art::frame(w, h) {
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
        Some("--dump") if args.len() == 4 => {
            let (Ok(w), Ok(h)) = (args[1].parse(), args[2].parse()) else {
                eprintln!("--dump <width> <height> <out.ppm>");
                std::process::exit(2);
            };
            if let Err(e) = dump(w, h, &args[3]) {
                eprintln!("{}: {e}", args[3]);
                std::process::exit(1);
            }
        }
        _ => {
            let timeout = match args.as_slice() {
                [] => 30.0,
                [flag, v] if flag == "--timeout" => v.parse().unwrap_or_else(|_| {
                    eprintln!("--timeout needs seconds, got {v:?}");
                    std::process::exit(2)
                }),
                _ => {
                    eprintln!("usage: ochna-splash [--timeout <seconds>] | --restore-vt | --dump <width> <height> <out.ppm>");
                    std::process::exit(2)
                }
            };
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
            }
            run(timeout);
        }
    }
}
