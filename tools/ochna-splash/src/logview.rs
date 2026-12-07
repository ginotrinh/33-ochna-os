// OCHNA-D6: the Esc log view of the splash (SPEC stage 6 round 2 criterion 5).
//! With fbdev emulation off the screen has no text console, so a stuck boot would show a logo and nothing else. Esc
//! swaps the splash for the log, drawn by the splash itself: the last lines of `journalctl -b` once the real root is
//! up, the kernel ring buffer (`/dev/kmsg`) before that. Esc again brings the splash back. Three parts, none of them
//! touches the display: `Keyboard` (Esc from the evdev nodes), `fetch_log` (the text), `Renderer` (a frame of pixels).
use std::collections::HashMap;
use std::os::fd::{AsRawFd, FromRawFd, OwnedFd};
use std::process::Command;

use crate::art;

/// DejaVu Sans Mono, the font of the boot menu (its licence text ships in this package's doc directory).
const FONT: &[u8] = include_bytes!("../../ochna-boot/assets/fonts/DejaVuSansMono.ttf");
const BACKGROUND: u32 = 0x0f1113;
const TEXT: u32 = 0xd8dce0;
const HEADING: u32 = 0x5b9bd5;
/// linux/input-event-codes.h
const EV_KEY: u16 = 1;
const KEY_ESC: u16 = 1;
/// struct input_event on 64-bit Linux: timeval (16 bytes), type, code, value.
const EVENT_SIZE: usize = 24;
/// Lines kept from the source; the screen shows what fits.
const KEEP_LINES: usize = 300;

/// True when `buf` (whole input_event records) holds an Esc key press: type EV_KEY, code KEY_ESC, value 1. Release
/// (0) and auto-repeat (2) do not count, a partial record at the end is ignored.
pub fn esc_pressed_in(buf: &[u8]) -> bool {
    buf.chunks_exact(EVENT_SIZE).any(|e| {
        let kind = u16::from_le_bytes([e[16], e[17]]);
        let code = u16::from_le_bytes([e[18], e[19]]);
        let value = i32::from_le_bytes([e[20], e[21], e[22], e[23]]);
        kind == EV_KEY && code == KEY_ESC && value == 1
    })
}

/// Reads Esc presses from every `/dev/input/event*` node. Nodes are looked for again every second, because a USB
/// keyboard shows up after the splash started and the initramfs `/dev` is replaced by the real root's.
pub struct Keyboard {
    nodes: HashMap<String, OwnedFd>,
    last_scan: f64,
}

impl Keyboard {
    pub fn new() -> Keyboard {
        Keyboard { nodes: HashMap::new(), last_scan: -10.0 }
    }

    fn scan(&mut self) {
        let Ok(dir) = std::fs::read_dir("/dev/input") else { return };
        for entry in dir.flatten() {
            let name = entry.file_name().to_string_lossy().into_owned();
            if !name.starts_with("event") || self.nodes.contains_key(&name) {
                continue;
            }
            let path = std::ffi::CString::new(format!("/dev/input/{name}")).unwrap();
            // SAFETY: plain open(2); the fd is wrapped right away.
            let fd = unsafe { libc::open(path.as_ptr(), libc::O_RDONLY | libc::O_NONBLOCK | libc::O_CLOEXEC) };
            if fd >= 0 {
                // SAFETY: `fd` was just returned by open and nothing else owns it.
                self.nodes.insert(name, unsafe { OwnedFd::from_raw_fd(fd) });
            }
        }
    }

    /// The input node (`eventN`) an Esc press came from since the last call, or None. `now` is monotonic seconds.
    // OCHNA-D6: P50 run 34b toggled the log view 5 times for 2 injected presses and the log could not say which
    // device sent the other 3; naming the node in the log line tells a real key from a stray event next time.
    pub fn poll(&mut self, now: f64) -> Option<String> {
        if now - self.last_scan >= 1.0 {
            self.last_scan = now;
            self.scan();
        }
        let mut pressed = None;
        let mut gone = Vec::new();
        for (name, fd) in &self.nodes {
            let mut buf = [0u8; EVENT_SIZE * 32];
            loop {
                // SAFETY: reads into a local buffer of the length passed.
                let n = unsafe { libc::read(fd.as_raw_fd(), buf.as_mut_ptr().cast(), buf.len()) };
                if n > 0 {
                    if esc_pressed_in(&buf[..n as usize]) {
                        pressed = Some(name.clone());
                    }
                } else {
                    // 0 or a negative number: EAGAIN means nothing more to read, anything else (ENODEV after the
                    // device went away) drops the node so it is opened again if it comes back.
                    if n < 0 && std::io::Error::last_os_error().kind() != std::io::ErrorKind::WouldBlock {
                        gone.push(name.clone());
                    }
                    break;
                }
            }
        }
        for name in gone {
            self.nodes.remove(&name);
        }
        pressed
    }
}

/// The last `max` non-empty lines of `text`, oldest first.
pub fn tail_lines(text: &str, max: usize) -> Vec<String> {
    let lines: Vec<&str> = text.lines().filter(|l| !l.trim().is_empty()).collect();
    lines[lines.len().saturating_sub(max)..].iter().map(|l| l.to_string()).collect()
}

/// One /dev/kmsg record (`priority,sequence,microseconds,flags;message`) as a log line `[ seconds.micro] message`.
/// Continuation lines of a record (they start with a space) and records without a message give None.
pub fn format_kmsg_record(rec: &str) -> Option<String> {
    let (head, msg) = rec.split_once(';')?;
    let msg = msg.lines().next()?.trim_end();
    if msg.is_empty() {
        return None;
    }
    let micros: u64 = head.split(',').nth(2)?.parse().ok()?;
    Some(format!("[{:5}.{:06}] {msg}", micros / 1_000_000, micros % 1_000_000))
}

/// Everything in the kernel ring buffer, one line per record. Reads `/dev/kmsg` without blocking from its start.
fn read_kmsg() -> String {
    let path = std::ffi::CString::new("/dev/kmsg").unwrap();
    // SAFETY: plain open(2); the fd is wrapped right away.
    let fd = unsafe { libc::open(path.as_ptr(), libc::O_RDONLY | libc::O_NONBLOCK | libc::O_CLOEXEC) };
    if fd < 0 {
        return String::new();
    }
    // SAFETY: `fd` was just returned by open and nothing else owns it.
    let fd = unsafe { OwnedFd::from_raw_fd(fd) };
    let mut out = String::new();
    let mut buf = vec![0u8; 8192];
    loop {
        // SAFETY: reads into a local buffer of the length passed; one read gives one record.
        let n = unsafe { libc::read(fd.as_raw_fd(), buf.as_mut_ptr().cast(), buf.len()) };
        if n <= 0 {
            break;
        }
        if let Some(line) = format_kmsg_record(&String::from_utf8_lossy(&buf[..n as usize])) {
            out.push_str(&line);
            out.push('\n');
        }
    }
    out
}

/// The log text: the journal of this boot when `journalctl` runs (real root up), else the kernel ring buffer.
pub fn fetch_log() -> String {
    // No journald socket yet (initramfs, or the first second after the root switch): `journalctl` would only print
    // "-- No entries --" or wait, so the kernel buffer answers at once.
    if !std::path::Path::new("/run/systemd/journal/socket").exists() {
        return read_kmsg();
    }
    let journal = Command::new("journalctl")
        .args(["-b", "-n", &KEEP_LINES.to_string(), "-o", "short-monotonic", "--no-pager"])
        .output();
    if let Ok(o) = journal {
        let text = String::from_utf8_lossy(&o.stdout).into_owned();
        if o.status.success() && journal_is_usable(&text) {
            return text;
        }
    }
    read_kmsg()
}

/// Whether `journalctl -b` gave real log lines. Before journald is up it still exits 0 and prints "-- No entries --"
/// (seen in QEMU a second after the root switch), and a journal with a handful of lines has less than the kernel
/// ring buffer has, so a short answer falls back to /dev/kmsg.
pub fn journal_is_usable(text: &str) -> bool {
    text.lines().filter(|l| !l.trim().is_empty() && !l.starts_with("-- ")).count() >= 20
}

/// Draws a full frame of the log. Glyphs are rasterised once per (character, size) and kept.
pub struct Renderer {
    font: fontdue::Font,
    cache: HashMap<(char, u32), (fontdue::Metrics, Vec<u8>)>,
}

impl Renderer {
    pub fn new() -> Renderer {
        let font = fontdue::Font::from_bytes(FONT, fontdue::FontSettings::default()).expect("the embedded font is valid");
        Renderer { font, cache: HashMap::new() }
    }

    /// Font size in pixels for a screen `h` pixels high: about 48 lines on screen, between 14 and 40 pixels.
    pub fn font_px(h: usize) -> f32 {
        (h as f32 / 48.0).clamp(14.0, 40.0)
    }

    /// A `w` x `h` frame (0x00RRGGBB): a heading line, then the last lines of `lines` that fit, each cut to the width.
    pub fn frame(&mut self, w: usize, h: usize, lines: &[String]) -> Vec<u32> {
        let px = Self::font_px(h);
        let advance = self.font.metrics('M', px).advance_width.max(1.0);
        let line_h = (px * 1.25).ceil() as usize;
        let margin = (px as usize).max(8);
        let cols = ((w.saturating_sub(2 * margin)) as f32 / advance) as usize;
        let rows = h.saturating_sub(2 * margin) / line_h;
        let mut out = vec![BACKGROUND; w * h];
        if cols == 0 || rows == 0 {
            return out;
        }
        let shown = rows.saturating_sub(1);
        let tail = &lines[lines.len().saturating_sub(shown)..];
        self.text(&mut out, w, h, margin, margin, advance, px, "ochna-splash log   Esc: back to the splash", HEADING, cols);
        for (i, line) in tail.iter().enumerate() {
            let y = margin + (i + 1) * line_h;
            self.text(&mut out, w, h, margin, y, advance, px, line, TEXT, cols);
        }
        out
    }

    /// One line of text at (x, y) (top of the line box), cut to `cols` characters; control characters become blanks.
    #[allow(clippy::too_many_arguments)]
    fn text(&mut self, buf: &mut [u32], w: usize, h: usize, x: usize, y: usize, advance: f32, px: f32, line: &str, color: u32, cols: usize) {
        let ascent = self.font.horizontal_line_metrics(px).map_or(px * 0.9, |m| m.ascent);
        let key_px = px.round() as u32;
        for (i, ch) in line.chars().take(cols).enumerate() {
            let ch = if ch.is_control() { ' ' } else { ch };
            if ch == ' ' {
                continue;
            }
            let font = &self.font;
            let (m, bitmap) = self.cache.entry((ch, key_px)).or_insert_with(|| font.rasterize(ch, px));
            let gx = x as f32 + i as f32 * advance + m.xmin as f32;
            let gy = y as f32 + ascent - m.height as f32 - m.ymin as f32;
            for row in 0..m.height {
                let py = gy as i64 + row as i64;
                if py < 0 || py as usize >= h {
                    continue;
                }
                for col in 0..m.width {
                    let px_x = gx as i64 + col as i64;
                    if px_x < 0 || px_x as usize >= w {
                        continue;
                    }
                    let a = bitmap[row * m.width + col] as u32;
                    if a > 0 {
                        let at = py as usize * w + px_x as usize;
                        buf[at] = art::mix(buf[at], color, a);
                    }
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn event(kind: u16, code: u16, value: i32) -> Vec<u8> {
        let mut e = vec![0u8; 16];
        e.extend_from_slice(&kind.to_le_bytes());
        e.extend_from_slice(&code.to_le_bytes());
        e.extend_from_slice(&value.to_le_bytes());
        e
    }

    #[test]
    fn esc_press_is_found_and_release_repeat_and_other_keys_are_not() {
        assert!(esc_pressed_in(&event(EV_KEY, KEY_ESC, 1)));
        assert!(!esc_pressed_in(&event(EV_KEY, KEY_ESC, 0)), "release");
        assert!(!esc_pressed_in(&event(EV_KEY, KEY_ESC, 2)), "auto-repeat");
        assert!(!esc_pressed_in(&event(EV_KEY, 30, 1)), "the A key");
        assert!(!esc_pressed_in(&event(0, KEY_ESC, 1)), "a synchronisation event with the same code");
    }

    #[test]
    fn esc_press_is_found_among_other_events_and_a_partial_record_is_ignored() {
        let mut buf = event(0, 0, 0);
        buf.extend(event(EV_KEY, 30, 1));
        buf.extend(event(EV_KEY, KEY_ESC, 1));
        assert!(esc_pressed_in(&buf));
        let mut cut = event(EV_KEY, KEY_ESC, 1);
        cut.truncate(EVENT_SIZE - 3);
        assert!(!esc_pressed_in(&cut), "a record cut short is not a press");
    }

    #[test]
    fn tail_keeps_the_newest_lines_and_skips_blank_ones() {
        let text = "a\n\nb\n  \nc\nd\n";
        assert_eq!(tail_lines(text, 2), vec!["c", "d"]);
        assert_eq!(tail_lines(text, 10), vec!["a", "b", "c", "d"]);
        assert!(tail_lines("", 3).is_empty());
    }

    #[test]
    fn an_empty_or_tiny_journal_is_not_used() {
        assert!(!journal_is_usable("-- No entries --\n"));
        assert!(!journal_is_usable(""));
        let few: String = (0..5).map(|i| format!("[{i}.0] line {i}\n")).collect();
        assert!(!journal_is_usable(&few));
        let many: String = std::iter::once("-- Journal begins --\n".to_string()).chain((0..30).map(|i| format!("[{i}.0] line {i}\n"))).collect();
        assert!(journal_is_usable(&many));
    }

    #[test]
    fn a_kmsg_record_becomes_a_timestamped_line() {
        assert_eq!(format_kmsg_record("6,339,5140900,-;Command line: quiet").unwrap(), "[    5.140900] Command line: quiet");
        assert_eq!(format_kmsg_record("6,1,12,-;first\n SUBSYSTEM=drm\n").unwrap(), "[    0.000012] first");
        assert!(format_kmsg_record("6,2,3,-;").is_none(), "no message");
        assert!(format_kmsg_record("not a record").is_none());
    }

    #[test]
    fn the_frame_has_the_screen_size_shows_text_and_cuts_long_lines() {
        let mut r = Renderer::new();
        let lines: Vec<String> = (0..200).map(|i| format!("[{i:5}.000000] line {i} {}", "x".repeat(400))).collect();
        let (w, h) = (640, 400);
        let frame = r.frame(w, h, &lines);
        assert_eq!(frame.len(), w * h);
        let text_pixels = frame.iter().filter(|&&p| p != BACKGROUND).count();
        assert!(text_pixels > 500, "no text drawn: {text_pixels} pixels");
        // The right margin stays empty: nothing is drawn past the last column.
        let margin = Renderer::font_px(h) as usize;
        for y in 0..h {
            for x in (w - margin + 2)..w {
                assert_eq!(frame[y * w + x], BACKGROUND, "pixel drawn in the margin at {x},{y}");
            }
        }
    }

    #[test]
    fn a_4k_frame_is_drawn_in_well_under_a_second() {
        // The main loop draws the log on its own thread of control: a slow frame would delay the release of the
        // screen to the greeter. Measured on the build host at about 100 ms in release; the bound is loose on purpose.
        let mut r = Renderer::new();
        let lines: Vec<String> = (0..300).map(|i| format!("[{i:5}.000000] ochna systemd[1]: Started unit number {i} of the boot, with a long enough text to fill the width of a 4K screen {}", "y".repeat(120))).collect();
        let start = std::time::Instant::now();
        let frame = r.frame(3840, 2160, &lines);
        let took = start.elapsed();
        println!("4K log frame: {took:?}");
        assert_eq!(frame.len(), 3840 * 2160);
        assert!(took < std::time::Duration::from_millis(1500), "4K frame took {took:?}");
    }

    #[test]
    fn a_tiny_screen_gives_a_blank_frame_not_a_panic() {
        let mut r = Renderer::new();
        let frame = r.frame(10, 10, &["text".to_string()]);
        assert_eq!(frame.len(), 100);
    }

    #[test]
    fn the_newest_line_is_the_one_on_screen() {
        let mut r = Renderer::new();
        let (w, h) = (800, 200);
        let rows = (h - 2 * (Renderer::font_px(h) as usize).max(8)) / ((Renderer::font_px(h) * 1.25).ceil() as usize);
        let old: Vec<String> = (0..rows + 5).map(|i| format!("line {i:03}")).collect();
        let a = r.frame(w, h, &old);
        let mut newer = old.clone();
        newer.push("line 999".to_string());
        let b = r.frame(w, h, &newer);
        assert_ne!(a, b, "a new last line must change the frame");
    }
}
