// OCHNA-D6: OchnaOS boot menu, a UEFI application started by systemd-boot (SPEC stage 6 round 1).
//! Shows the approved layout (logo, "OchnaOS", glass panel with six items, the selected item's command line, a 5 s
//! countdown ring, key hints) on the gino-style background, then boots the chosen item. Any failure before the menu
//! can run returns an error status, so systemd-boot shows its own menu with the OchnaOS entries (criterion 6).
#![no_main]
#![no_std]

extern crate alloc;

mod boot;
mod entries;
mod gfx;

#[allow(dead_code)]
mod assets {
    include!(concat!(env!("OUT_DIR"), "/assets.rs"));
}

use alloc::format;
use alloc::string::String;
use alloc::vec::Vec;
use core::arch::x86_64::_rdtsc;
use core::time::Duration;
use gfx::{Canvas, Font, Image, Rect, Ring};
use uefi::boot::{EventType, TimerTrigger, Tpl};
use uefi::fs::FileSystem;
use uefi::prelude::*;
use uefi::boot::ScopedProtocol;
use uefi::proto::console::gop::GraphicsOutput;
use uefi::proto::console::text::{Key, ScanCode};
use uefi::{Char16, boot as uboot, system};

const TEXT: u32 = 0x1e2b3c;
const HEADING: u32 = 0x1e395b;
const MUTED: u32 = 0x3f536b;
const ACCENT: u32 = 0x1559a8;
const BORDER: u32 = 0xa9c4e4;
const WHITE: u32 = 0xffffff;
const ERROR: u32 = 0xb3261e;
const COUNTDOWN_MS: u64 = 5000;
const TRANSITION_MS: u64 = 400;

#[derive(Clone, Copy, PartialEq)]
enum Item {
    Ochna(usize),
    Other,
    Firmware,
    Ubuntu,
    Reboot,
    PowerOff,
}

struct Fonts {
    body: &'static Font,
    small: &'static Font,
    head: &'static Font,
    title: &'static Font,
    mono: &'static Font,
    logos: &'static [Image],
    ring: &'static Ring,
}

fn fonts(s: i32) -> Fonts {
    if s >= 2 {
        Fonts {
            body: &assets::FONT_BODY_2,
            small: &assets::FONT_SMALL_2,
            head: &assets::FONT_HEAD_2,
            title: &assets::FONT_TITLE_2,
            mono: &assets::FONT_MONO_2,
            logos: &assets::LOGO_2,
            ring: &assets::RING_2,
        }
    } else {
        Fonts {
            body: &assets::FONT_BODY_1,
            small: &assets::FONT_SMALL_1,
            head: &assets::FONT_HEAD_1,
            title: &assets::FONT_TITLE_1,
            mono: &assets::FONT_MONO_1,
            logos: &assets::LOGO_1,
            ring: &assets::RING_1,
        }
    }
}

/// Screen geometry in pixels, computed once from the canvas size and UI scale.
struct Layout {
    logo: Rect,
    title_base: i32,
    panel: Rect,
    head_base: i32,
    row0: i32,
    row_h: i32,
    cmd_base: i32,
    ring: Rect,
    count_base: i32,
    hint_base: i32,
}

fn layout(c: &Canvas, f: &Fonts, rows: usize) -> Layout {
    let s = c.s;
    let w = c.w as i32;
    let h = c.h as i32;
    let logo_sz = f.logos[0].w as i32;
    let panel_w = 760 * s;
    let row_h = 56 * s;
    let head_h = 64 * s;
    let panel_h = head_h + rows as i32 * row_h + 16 * s;
    // Vertical stack: logo, title, panel, command line, countdown; hints sit at the bottom edge.
    let stack = logo_sz + 70 * s + 24 * s + panel_h + 48 * s + 60 * s;
    let top = ((h - 70 * s - stack) / 2).max(16 * s);
    let logo = Rect::new((w - logo_sz) / 2, top, logo_sz, logo_sz);
    let title_base = top + logo_sz + 56 * s;
    let panel = Rect::new((w - panel_w) / 2, title_base + 24 * s + 14 * s, panel_w, panel_h);
    let cmd_base = panel.y + panel_h + 36 * s;
    let ring_d = f.ring.d as i32;
    let ring = Rect::new(w / 2 - 150 * s, cmd_base + 22 * s, ring_d, ring_d);
    Layout {
        logo,
        title_base,
        panel,
        head_base: panel.y + 44 * s,
        row0: panel.y + head_h,
        row_h,
        cmd_base,
        ring,
        count_base: ring.y + ring_d / 2 + f.small.ascent / 3,
        hint_base: h - 36 * s,
    }
}

struct Menu {
    entries: Vec<entries::Entry>,
    items: Vec<Item>,
    sel: usize,
    sub: Option<usize>,
    countdown: bool,
    edit: Option<String>,
    message: Option<String>,
}

impl Menu {
    fn rows(&self) -> usize {
        if self.sub.is_some() { self.entries.len().max(1) } else { self.items.len() }
    }

    fn label(&self, i: usize) -> (String, String) {
        if self.sub.is_some() {
            let e = &self.entries[i];
            let tag = if i == 0 { String::from("(default)") } else { String::new() };
            return (format!("OchnaOS {}", e.version), tag);
        }
        match self.items[i] {
            Item::Ochna(k) => (String::from("OchnaOS"), format!("{}    (default)", self.entries[k].version)),
            Item::Other => (String::from("Other kernels"), String::from("›")),
            Item::Firmware => (String::from("UEFI firmware settings"), String::new()),
            Item::Ubuntu => (String::from("Ubuntu 26.04"), String::new()),
            Item::Reboot => (String::from("Reboot"), String::new()),
            Item::PowerOff => (String::from("Power off"), String::new()),
        }
    }

    /// The kernel entry the selection points at, if any.
    fn entry(&self) -> Option<usize> {
        match self.sub {
            Some(i) => Some(i),
            None => match self.items[self.sel] {
                Item::Ochna(k) => Some(k),
                _ => None,
            },
        }
    }

    fn cmdline(&self) -> String {
        match self.entry() {
            Some(k) => format!("> linux {} {}", self.entries[k].linux, self.entries[k].options),
            None => String::new(),
        }
    }
}

/// Draw every element of the menu into the canvas with `alpha` (255 = opaque); the logo is drawn separately.
fn draw_menu(c: &mut Canvas, f: &Fonts, l: &Layout, m: &Menu, left_ms: u64, alpha: u32) {
    let s = c.s;
    let title = "OchnaOS";
    let tw = Canvas::text_width(f.title, title);
    c.text(f.title, (c.w as i32 - tw) / 2, l.title_base, title, HEADING, alpha);

    c.panel(l.panel, 20 * s, WHITE, 148, BORDER, s.max(1), alpha);
    let head = if m.sub.is_some() { "Other kernels" } else { "OchnaOS boot menu" };
    let hw = Canvas::text_width(f.head, head);
    c.text(f.head, l.panel.x + (l.panel.w - hw) / 2, l.head_base, head, HEADING, alpha);

    let pad = 24 * s;
    for i in 0..m.rows() {
        let y = l.row0 + i as i32 * l.row_h;
        let selected = match m.sub {
            Some(k) => k == i,
            None => m.sel == i,
        };
        let row = Rect::new(l.panel.x + 10 * s, y + 4 * s, l.panel.w - 20 * s, l.row_h - 8 * s);
        if selected {
            c.panel(row, 12 * s, ACCENT, 255, ACCENT, 0, alpha);
        }
        let color = if selected { WHITE } else { TEXT };
        let base = y + l.row_h / 2 + f.body.ascent / 3;
        if m.sub.is_some() && m.entries.is_empty() {
            c.text(f.body, l.panel.x + pad, base, "No kernel found on the ESP", color, alpha);
            continue;
        }
        let (left, right) = m.label(i);
        let marker = if selected { "▶ " } else { "   " };
        let lw = c.text(f.body, l.panel.x + pad, base, marker, color, alpha);
        c.text(f.body, l.panel.x + pad + lw, base, &left, color, alpha);
        let rw = Canvas::text_width(f.body, &right);
        c.text(f.body, l.panel.x + l.panel.w - pad - rw, base, &right, color, alpha);
    }

    // Command line of the selection, the edit field, or the last error.
    let (line, color) = match (&m.edit, &m.message) {
        (Some(e), _) => (format!("> {e}_"), TEXT),
        (None, Some(msg)) => (msg.clone(), ERROR),
        _ => (m.cmdline(), MUTED),
    };
    let lw = Canvas::text_width(f.mono, &line);
    let x = ((c.w as i32 - lw) / 2).max(16 * s);
    c.text(f.mono, x, l.cmd_base, &line, color, alpha);

    if m.countdown && m.edit.is_none() {
        let left = (left_ms * 256 / COUNTDOWN_MS) as u32;
        c.ring(f.ring, l.ring.x, l.ring.y, left, ACCENT, 0xc8d8ec);
        let secs = (left_ms + 999) / 1000;
        let n = format!("{secs}");
        let nw = Canvas::text_width(f.small, &n);
        c.text(f.small, l.ring.x + (l.ring.w - nw) / 2, l.count_base, &n, HEADING, alpha);
        c.text(f.small, l.ring.x + l.ring.w + 14 * s, l.count_base, &format!("Booting OchnaOS in {secs} s"), TEXT, alpha);
    }

    let hints = if m.edit.is_some() {
        "Enter Boot with this command line   Esc Cancel"
    } else {
        "↑↓ Select   Enter Boot   E Edit   Esc Stop"
    };
    let hw = Canvas::text_width(f.small, hints);
    c.text(f.small, (c.w as i32 - hw) / 2, l.hint_base, hints, MUTED, alpha);
}

/// Everything below the logo that the menu repaints.
fn menu_rect(c: &Canvas, l: &Layout) -> Rect {
    Rect::new(0, l.title_base - 80 * c.s, c.w as i32, c.h as i32 - (l.title_base - 80 * c.s))
}

fn ticks_per_ms() -> u64 {
    let t0 = unsafe { _rdtsc() };
    uboot::stall(Duration::from_millis(50));
    ((unsafe { _rdtsc() } - t0) / 50).max(1)
}

/// Logo flies from its menu place to the screen centre and grows to the splash size while the menu fades out.
fn transition(c: &mut Canvas, gop: &mut GraphicsOutput, f: &Fonts, l: &Layout, m: &Menu, tpm: u64) {
    let start = unsafe { _rdtsc() };
    let (cx0, cy0) = (l.logo.x + l.logo.w / 2, l.logo.y + l.logo.h / 2);
    let (cx1, cy1) = (c.w as i32 / 2, c.h as i32 / 2);
    let mut prev = l.logo.union(menu_rect(c, l));
    loop {
        let ms = (unsafe { _rdtsc() } - start) / tpm;
        let t = ms.min(TRANSITION_MS) as i64 * 1024 / TRANSITION_MS as i64;
        // Ease-out cubic in fixed point: 1 - (1 - t)^3.
        let u = 1024 - t;
        let e = 1024 - u * u / 1024 * u / 1024;
        let img = &f.logos[(e as usize * (f.logos.len() - 1) + 512) / 1024];
        let cx = cx0 + ((cx1 - cx0) as i64 * e / 1024) as i32;
        let cy = cy0 + ((cy1 - cy0) as i64 * e / 1024) as i32;
        let lr = Rect::new(cx - img.w as i32 / 2, cy - img.h as i32 / 2, img.w as i32, img.h as i32);
        c.restore(prev);
        let alpha = (255 - e * 255 / 1024) as u32;
        if alpha > 0 {
            draw_menu(c, f, l, m, 0, alpha);
        }
        c.image(img, lr.x, lr.y, 255);
        c.present(gop, prev.union(lr));
        prev = if alpha > 0 { lr.union(menu_rect(c, l)) } else { lr };
        if ms >= TRANSITION_MS {
            break;
        }
    }
}

fn read_key() -> Option<Key> {
    system::with_stdin(|s| s.read_key().ok().flatten())
}

#[entry]
fn main() -> Status {
    uefi::helpers::init().unwrap();
    let Ok(sfs) = uboot::get_image_file_system(uboot::image_handle()) else { return Status::NOT_FOUND };
    let mut fs = FileSystem::new(sfs);
    let found = entries::load(&mut fs);
    if found.is_empty() {
        // Nothing to boot: hand back to systemd-boot, which still lists the OchnaOS entries it knows.
        return Status::NOT_FOUND;
    }
    let Ok(gh) = uboot::get_handle_for_protocol::<GraphicsOutput>() else { return Status::UNSUPPORTED };
    let Ok(mut gop) = uboot::open_protocol_exclusive::<GraphicsOutput>(gh) else { return Status::UNSUPPORTED };
    // OCHNA-D6: kept in an Option so `act` can close it before starting another image (see there).
    // QEMU starts at 1280x800; a 1080p mode keeps the 1x layout on screen. The P50 runs 3840x2160 and stays as is.
    if gop.current_mode_info().resolution().1 < 1000 {
        let mode = gop.modes().find(|m| m.info().resolution() == (1920, 1080));
        if let Some(m) = mode {
            let _ = gop.set_mode(&m);
        }
    }
    let (w, h) = gop.current_mode_info().resolution();
    let mut gop = Some(gop);
    let tpm = ticks_per_ms();

    let mut items: Vec<Item> = Vec::from([Item::Ochna(0)]);
    if found.len() > 1 {
        items.push(Item::Other);
    }
    items.extend([Item::Firmware, Item::Ubuntu, Item::Reboot, Item::PowerOff]);
    let mut m = Menu { entries: found, items, sel: 0, sub: None, countdown: true, edit: None, message: None };

    let mut c = Canvas::new(w, h);
    let f = fonts(c.s);
    let rows = m.items.len().max(m.entries.len());
    let l = layout(&c, &f, rows);
    c.image(&f.logos[0], l.logo.x, l.logo.y, 255);
    draw_menu(&mut c, &f, &l, &m, COUNTDOWN_MS, 255);
    c.present(gop.as_mut().unwrap(), Rect::new(0, 0, w as i32, h as i32));

    let timer = unsafe { uboot::create_event(EventType::TIMER, Tpl::CALLBACK, None, None) }.unwrap();
    let _ = uboot::set_timer(&timer, TimerTrigger::Periodic(Duration::from_millis(33)));
    let key_ev = system::with_stdin(|s| s.wait_for_key_event()).unwrap();
    let started = unsafe { _rdtsc() };
    let mut last_secs = u64::MAX;

    loop {
        let mut events = [unsafe { key_ev.unsafe_clone() }, unsafe { timer.unsafe_clone() }];
        let _ = uboot::wait_for_event(&mut events);
        let mut redraw = false;
        let mut boot_now = false;

        if m.countdown {
            let elapsed = (unsafe { _rdtsc() } - started) / tpm;
            if elapsed >= COUNTDOWN_MS {
                m.sel = 0;
                boot_now = true;
            } else {
                let left = COUNTDOWN_MS - elapsed;
                // The ring moves every tick: repaint only the countdown band.
                let band = Rect::new(0, l.ring.y - 4 * c.s, c.w as i32, l.ring.h + 8 * c.s);
                c.restore(band);
                draw_band(&mut c, &f, &l, &m, left);
                c.present(gop.as_mut().unwrap(), band);
                if left / 1000 != last_secs {
                    last_secs = left / 1000;
                }
            }
        }

        while let Some(key) = read_key() {
            let had_countdown = m.countdown;
            m.countdown = false;
            m.message = None;
            redraw = true;
            if let Some(buf) = m.edit.as_mut() {
                match key {
                    Key::Printable(ch) if ch == Char16::try_from('\r').unwrap() => boot_now = true,
                    Key::Printable(ch) if ch == Char16::try_from('\u{8}').unwrap() => {
                        buf.pop();
                    }
                    Key::Printable(ch) => buf.push(char::from(ch)),
                    Key::Special(ScanCode::ESCAPE) => m.edit = None,
                    _ => {}
                }
                continue;
            }
            match key {
                Key::Special(ScanCode::UP) => match m.sub.as_mut() {
                    Some(k) => *k = k.saturating_sub(1),
                    None => m.sel = m.sel.saturating_sub(1),
                },
                Key::Special(ScanCode::DOWN) => match m.sub.as_mut() {
                    Some(k) => *k = (*k + 1).min(m.entries.len() - 1),
                    None => m.sel = (m.sel + 1).min(m.items.len() - 1),
                },
                Key::Special(ScanCode::ESCAPE) => {
                    if m.sub.is_some() {
                        m.sub = None;
                    } else if !had_countdown {
                        redraw = true;
                    }
                }
                Key::Printable(ch) if ch == Char16::try_from('\r').unwrap() => {
                    if m.sub.is_none() && m.items[m.sel] == Item::Other {
                        m.sub = Some(0);
                    } else {
                        boot_now = true;
                    }
                }
                Key::Printable(ch) if char::from(ch) == 'e' || char::from(ch) == 'E' => {
                    if let Some(k) = m.entry() {
                        m.edit = Some(format!("{} {}", m.entries[k].linux, m.entries[k].options));
                    }
                }
                _ => {}
            }
        }

        if boot_now {
            let msg = act(&mut c, &mut gop, gh, &f, &l, &mut m, &mut fs, tpm);
            m.message = Some(msg);
            m.edit = None;
            c.restore(Rect::new(0, 0, w as i32, h as i32));
            c.image(&f.logos[0], l.logo.x, l.logo.y, 255);
            redraw = true;
        }
        if redraw {
            // The panel keeps the height of the longer list, so the logo and title never move.
            let r = menu_rect(&c, &l);
            c.restore(r);
            draw_menu(&mut c, &f, &l, &m, 0, 255);
            c.present(gop.as_mut().unwrap(), r);
        }
    }
}

/// Countdown band only: ring, seconds, caption.
fn draw_band(c: &mut Canvas, f: &Fonts, l: &Layout, m: &Menu, left_ms: u64) {
    let s = c.s;
    let left = (left_ms * 256 / COUNTDOWN_MS) as u32;
    c.ring(f.ring, l.ring.x, l.ring.y, left, ACCENT, 0xc8d8ec);
    let secs = (left_ms + 999) / 1000;
    let n = format!("{secs}");
    let nw = Canvas::text_width(f.small, &n);
    c.text(f.small, l.ring.x + (l.ring.w - nw) / 2, l.count_base, &n, HEADING, 255);
    let caption = match m.items[0] {
        Item::Ochna(_) => format!("Booting OchnaOS in {secs} s"),
        _ => String::new(),
    };
    c.text(f.small, l.ring.x + l.ring.w + 14 * s, l.count_base, &caption, TEXT, 255);
}

/// Run the selected item. Linux items play the transition first. Returns a message when the action came back.
/// The GOP is opened exclusively by the menu; the image started next (kernel stub, shim, GRUB) may need it, so it is
/// closed before `start_image` and reopened if the image comes back.
#[allow(clippy::too_many_arguments)]
fn act(c: &mut Canvas, gop: &mut Option<ScopedProtocol<GraphicsOutput>>, gh: uefi::Handle, f: &Fonts, l: &Layout, m: &mut Menu, fs: &mut FileSystem, tpm: u64) -> String {
    if let Some(k) = m.entry() {
        let cmd = match &m.edit {
            Some(e) => e.split_once(' ').map(|(_, o)| String::from(o)).unwrap_or_default(),
            None => m.entries[k].options.clone(),
        };
        m.countdown = false;
        transition(c, gop.as_mut().unwrap(), f, l, m, tpm);
        *gop = None;
        let msg = boot::linux(fs, &m.entries[k], &cmd);
        *gop = uboot::open_protocol_exclusive::<GraphicsOutput>(gh).ok();
        return msg;
    }
    match m.items[m.sel] {
        Item::Firmware => boot::firmware_settings(),
        Item::Ubuntu => {
            *gop = None;
            let msg = boot::ubuntu();
            *gop = uboot::open_protocol_exclusive::<GraphicsOutput>(gh).ok();
            msg
        }
        Item::Reboot => boot::reboot(),
        Item::PowerOff => boot::power_off(),
        _ => String::new(),
    }
}
