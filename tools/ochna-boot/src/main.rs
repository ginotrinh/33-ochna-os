// OCHNA-D6: OchnaOS boot menu, a UEFI application started by systemd-boot (SPEC stage 6 round 1).
//! Shows the approved layout (logo, "OchnaOS", glass panel with six items, the selected item's command line, a 5 s
//! countdown ring, key hints) on the gino-style background, then boots the chosen item. Any failure before the menu
//! can run returns an error status, so systemd-boot shows its own menu with the OchnaOS entries (criterion 6).
#![no_main]
#![no_std]

extern crate alloc;

mod boot;
mod cmdline;
mod entries;
mod gfx;
mod wc;

#[allow(dead_code)]
mod assets {
    include!(concat!(env!("OUT_DIR"), "/assets.rs"));
}

use alloc::format;
use alloc::string::String;
use alloc::vec::Vec;
use core::arch::x86_64::_rdtsc;
use core::time::Duration;
use gfx::{Canvas, Font, Image, Layer, Rect, Ring, Saved};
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
const WHITE: u32 = 0xffffff;
const ERROR: u32 = 0xb3261e;
const COUNTDOWN_MS: u64 = 5000;
const TRANSITION_MS: u64 = 400;
// OCHNA-D6 criterion 5: the menu shrinks to this size (of 1024) while it fades in the transition.
const RECEDE: i32 = 840;
// OCHNA-D6 criterion 8: selection bar slide time, alpha of the rows that are not selected, shadow colour.
const SLIDE_MS: u64 = 120;
const DIM: u32 = 200;
const SHADOW: u32 = 0x0b2a55;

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
    /// The L key: boot the selected kernel with the text console and the log on screen instead of the splash.
    text_log: bool,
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

    /// Index of the selected row in the list on screen (main menu or Other kernels).
    fn cur(&self) -> usize {
        self.sub.unwrap_or(self.sel)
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

}

/// Draw every element of the menu into the canvas with `alpha` (255 = opaque); the logo is drawn separately.
fn draw_menu(c: &mut Canvas, f: &Fonts, l: &Layout, m: &Menu, left_ms: u64, alpha: u32) {
    draw_frame(c, f, l, m, alpha);
    draw_rows(c, f, l, m, row_y(l, m.cur()), 0..m.rows(), alpha);
    draw_footer(c, f, l, m, left_ms, alpha);
}

/// Title, glass panel and panel heading: everything of the menu that does not depend on the selection.
fn draw_frame(c: &mut Canvas, f: &Fonts, l: &Layout, m: &Menu, alpha: u32) {
    let s = c.s;
    let title = "OchnaOS";
    let tw = Canvas::text_width(f.title, title);
    c.text(f.title, (c.w as i32 - tw) / 2, l.title_base, title, HEADING, alpha);

    // OCHNA-D6: glass panel like the iOS folder: frosted white fill, a sheen on the upper part and a lit rim with a
    // pink and blue edge, instead of the flat --border line.
    c.panel(l.panel, 20 * s, WHITE, 120, WHITE, 0, alpha);
    c.sheen(l.panel, 20 * s, 60, 380, alpha);
    c.glass_rim(l.panel, 20 * s, s + 1, 235, alpha);
    let head = if m.sub.is_some() { "Other kernels" } else { "OchnaOS boot menu" };
    let hw = Canvas::text_width(f.head, head);
    c.text(f.head, l.panel.x + (l.panel.w - hw) / 2, l.head_base, head, HEADING, alpha);
}

/// Top of row slot `i`.
fn row_y(l: &Layout, i: usize) -> i32 {
    l.row0 + i as i32 * l.row_h
}

/// The rows area of the panel, down to its bottom edge (the bar's shadow can reach the bottom padding).
fn rows_rect(l: &Layout) -> Rect {
    Rect::new(l.panel.x, l.row0, l.panel.w, l.panel.y + l.panel.h - l.row0)
}

/// OCHNA-D6 criterion 8: the selection bar for the row slot at `y`. It is a few percent larger than the row and sits
/// on a soft shadow, so the selected row looks lifted off the glass; the other rows are drawn slightly faded.
fn bar_rect(c: &Canvas, l: &Layout, y: i32) -> Rect {
    let s = c.s;
    Rect::new(l.panel.x + 4 * s, y + s, l.panel.w - 8 * s, l.row_h - 2 * s)
}

/// Selection bar (at slot top `bar_y`, which moves during the slide), its shadow and marker, and the labels of the
/// rows in `rows`. Label pixels under the bar are white, the rest dark and faded.
fn draw_rows(c: &mut Canvas, f: &Fonts, l: &Layout, m: &Menu, bar_y: i32, rows: core::ops::Range<usize>, alpha: u32) {
    let s = c.s;
    let bar = bar_rect(c, l, bar_y);
    // Shadow: three fainter, wider-offset layers below the bar, largest first, like a blurred drop shadow.
    for (k, a) in [(8, 14u32), (5, 22), (2, 34)] {
        let r = Rect::new(bar.x + k * s / 2, bar.y + k * s, bar.w - k * s, bar.h);
        c.panel(r, 14 * s, SHADOW, a, SHADOW, 0, alpha);
    }
    // Glass bar: the accent at 205 of 255 lets the panel glass show through a little (white text stays above 4.5:1
    // contrast, Estimated), with its own sheen and rim.
    c.panel(bar, 14 * s, ACCENT, 205, ACCENT, 0, alpha);
    c.sheen(bar, 14 * s, 40, 500, alpha);
    c.glass_rim(bar, 14 * s, s + 1, 200, alpha);

    let pad = 24 * s;
    // Labels share one x, so the marker can travel with the bar without moving any text.
    let lx = l.panel.x + pad + Canvas::text_width(f.body, "▶ ");
    c.text(f.body, l.panel.x + pad, bar.y + bar.h / 2 + f.body.ascent / 3, "▶", WHITE, alpha);
    let out = (TEXT, alpha * DIM / 255);
    let ins = (WHITE, alpha);
    for i in rows {
        let base = row_y(l, i) + l.row_h / 2 + f.body.ascent / 3;
        if m.sub.is_some() && m.entries.is_empty() {
            c.text_in(f.body, lx, base, "No kernel found on the ESP", out, bar, ins);
            continue;
        }
        let (left, right) = m.label(i);
        c.text_in(f.body, lx, base, &left, out, bar, ins);
        let rw = Canvas::text_width(f.body, &right);
        c.text_in(f.body, l.panel.x + l.panel.w - pad - rw, base, &right, out, bar, ins);
    }
}

/// Command line (or edit field, or last error), countdown and key hints, below the panel.
fn draw_footer(c: &mut Canvas, f: &Fonts, l: &Layout, m: &Menu, left_ms: u64, alpha: u32) {
    let s = c.s;
    let (line, color) = match (&m.edit, &m.message) {
        (Some(e), _) => (format!("> {e}_"), TEXT),
        (None, Some(msg)) => (msg.clone(), ERROR),
        // OCHNA-D6: the selected item's command line is no longer shown (owner, 2026-12-02: it only added noise);
        // E still opens it for editing, and errors still use this line.
        _ => (String::new(), MUTED),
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
        // OCHNA-D6: the ring already shows the seconds left, so the caption does not repeat them (owner, 2026-12-01).
        c.text(f.small, l.ring.x + l.ring.w + 14 * s, l.count_base, "Booting OchnaOS", TEXT, alpha);
    }

    let hints = if m.edit.is_some() {
        "Enter Boot with this command line   Esc Cancel"
    } else {
        "↑↓ Select   Enter Boot   L Boot with log   E Edit   Esc Stop"
    };
    let hw = Canvas::text_width(f.small, hints);
    c.text(f.small, (c.w as i32 - hw) / 2, l.hint_base, hints, MUTED, alpha);
}

/// Everything under the panel that `draw_footer` paints.
fn footer_rect(c: &Canvas, l: &Layout) -> Rect {
    let y = l.panel.y + l.panel.h;
    Rect::new(0, y, c.w as i32, c.h as i32 - y)
}

/// Repaint the whole menu area; returns the panel without rows, which `slide` paints over on each frame.
fn redraw_all(c: &mut Canvas, f: &Fonts, l: &Layout, m: &Menu, left_ms: u64) -> Saved {
    c.restore(menu_rect(c, l));
    draw_frame(c, f, l, m, 255);
    let base = c.save(rows_rect(l));
    draw_rows(c, f, l, m, row_y(l, m.cur()), 0..m.rows(), 255);
    draw_footer(c, f, l, m, left_ms, 255);
    base
}

/// OCHNA-D6 criterion 8: move the selection bar from slot top `from_y` to row `to` in SLIDE_MS, ease-out cubic.
/// Only the row slots the bar and its shadow cross are repainted and sent, because a full 4K frame costs about 171 ms
/// on the P50 while two row slots cost a few ms (out/gop-bench/result.txt).
#[allow(clippy::too_many_arguments)]
fn slide(c: &mut Canvas, gop: &mut GraphicsOutput, f: &Fonts, l: &Layout, m: &Menu, base: &Saved, from_y: i32, to: usize, tpm: u64) {
    let to_y = row_y(l, to);
    let lo = ((from_y.min(to_y) - l.row0) / l.row_h).max(0) as usize;
    let hi = ((from_y.max(to_y) - l.row0) / l.row_h) as usize;
    // The shadow reaches into the next slot, or into the panel's bottom padding after the last row.
    let last = (hi + 1).min(m.rows() - 1);
    let bottom = if hi + 1 >= m.rows() { l.panel.y + l.panel.h } else { row_y(l, last + 1) };
    let span = Rect::new(l.panel.x, row_y(l, lo), l.panel.w, bottom - row_y(l, lo));
    let start = unsafe { _rdtsc() };
    loop {
        let ms = (unsafe { _rdtsc() } - start) / tpm;
        let t = ms.min(SLIDE_MS) as i64 * 1024 / SLIDE_MS as i64;
        let u = 1024 - t;
        let e = 1024 - u * u / 1024 * u / 1024;
        let y = from_y + ((to_y - from_y) as i64 * e / 1024) as i32;
        c.put_back(base, span);
        draw_rows(c, f, l, m, y, lo..last + 1, 255);
        c.present(gop, span);
        if ms >= SLIDE_MS {
            break;
        }
    }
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

/// Logo flies from its menu place to the screen centre and grows to the splash size while the menu recedes (shrinks
/// toward the panel centre to RECEDE/1024 of its size) and fades out, ease-out cubic over TRANSITION_MS.
/// OCHNA-D6 criterion 5: the menu is drawn once into a transparent layer (on a black and a white canvas, see
/// `gfx::Layer`) and each frame only scales and blends that layer; redrawing the panel, glass and text per frame would
/// cost more than a frame. A full 4K frame is cheap only with write-combining on (wc.rs); without it the scaled area
/// still repaints, just at a lower frame rate.
fn transition(c: &mut Canvas, gop: &mut GraphicsOutput, f: &Fonts, l: &Layout, m: &Menu, tpm: u64) {
    let layer = {
        let mut black = Canvas::solid(c.w, c.h, c.s, 0x000000);
        let mut white = Canvas::solid(c.w, c.h, c.s, 0xffffff);
        draw_menu(&mut black, f, l, m, 0, 255);
        draw_menu(&mut white, f, l, m, 0, 255);
        Layer::from_pair(&black, &white, menu_rect(c, l))
    };
    let (px, py) = (l.panel.x + l.panel.w / 2, l.panel.y + l.panel.h / 2);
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
        let k = 1024 - ((1024 - RECEDE) as i64 * e / 1024) as i32;
        c.layer(&layer, px, py, k, alpha);
        c.image(img, lr.x, lr.y, 255);
        let menu = if alpha > 0 { layer.bounds(px, py, k) } else { Rect::default() };
        c.present(gop, prev.union(lr).union(menu));
        prev = lr.union(menu);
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
    // OCHNA-D6: write-combining on the frame buffer for the menu's lifetime (wc.rs); `act` turns it off before
    // another image starts. If the firmware state is not the expected one it stays off and the menu still runs.
    let mut wc = {
        let mut fb = gop.frame_buffer();
        wc::Wc::new(fb.as_mut_ptr() as u64, fb.size() as u64)
    };
    wc.on();
    let mut gop = Some(gop);
    let tpm = ticks_per_ms();

    let mut items: Vec<Item> = Vec::from([Item::Ochna(0)]);
    if found.len() > 1 {
        items.push(Item::Other);
    }
    // OCHNA-G8: the Ubuntu line exists only when a loader of Ubuntu is on another ESP. Before this the line was always
    // there, so after Ubuntu is erased from the NVMe the menu would still offer a boot that can only fail.
    // Looked up once, at menu build; find_ubuntu only reads the other file systems.
    items.push(Item::Firmware);
    if boot::find_ubuntu().is_some() {
        items.push(Item::Ubuntu);
    }
    items.extend([Item::Reboot, Item::PowerOff]);
    let mut m = Menu { entries: found, items, sel: 0, sub: None, countdown: true, edit: None, message: None, text_log: false };

    let mut c = Canvas::new(w, h);
    let f = fonts(c.s);
    let rows = m.items.len().max(m.entries.len());
    let l = layout(&c, &f, rows);
    c.image(&f.logos[0], l.logo.x, l.logo.y, 255);
    let mut base = redraw_all(&mut c, &f, &l, &m, COUNTDOWN_MS);
    let mut bar_y = row_y(&l, m.cur());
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
        // OCHNA-D6 criterion 8: arrow keys slide the bar and repaint only the footer, not the whole menu.
        let mut moved = false;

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
            // An arrow key keeps a full redraw that an earlier key in the same batch asked for.
            let redraw_before = redraw;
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
                Key::Special(ScanCode::UP) => {
                    match m.sub.as_mut() {
                        Some(k) => *k = k.saturating_sub(1),
                        None => m.sel = m.sel.saturating_sub(1),
                    }
                    redraw = redraw_before;
                    moved = true;
                }
                Key::Special(ScanCode::DOWN) => {
                    match m.sub.as_mut() {
                        Some(k) => *k = (*k + 1).min(m.entries.len().max(1) - 1),
                        None => m.sel = (m.sel + 1).min(m.items.len() - 1),
                    }
                    redraw = redraw_before;
                    moved = true;
                }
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
                // OCHNA-D6: L boots the selected kernel with the quiet-boot parameters taken off and no splash, so the
                // text console and the log are on the screen (SPEC round 2 criterion 5). Only on a kernel row.
                Key::Printable(ch) if char::from(ch) == 'l' || char::from(ch) == 'L' => {
                    if m.entry().is_some() {
                        m.text_log = true;
                        boot_now = true;
                    }
                }
                _ => {}
            }
        }

        if boot_now {
            let msg = act(&mut c, &mut gop, gh, &mut wc, &f, &l, &mut m, &mut fs, tpm);
            m.message = Some(msg);
            m.edit = None;
            c.restore(Rect::new(0, 0, w as i32, h as i32));
            c.image(&f.logos[0], l.logo.x, l.logo.y, 255);
            redraw = true;
        }
        if redraw {
            // The panel keeps the height of the longer list, so the logo and title never move.
            let r = menu_rect(&c, &l);
            base = redraw_all(&mut c, &f, &l, &m, 0);
            bar_y = row_y(&l, m.cur());
            c.present(gop.as_mut().unwrap(), r);
        } else if moved {
            let to = m.cur();
            if row_y(&l, to) != bar_y {
                slide(&mut c, gop.as_mut().unwrap(), &f, &l, &m, &base, bar_y, to, tpm);
                bar_y = row_y(&l, to);
            }
            // The command line follows the selection, and the first key also removes the countdown.
            let r = footer_rect(&c, &l);
            c.restore(r);
            draw_footer(&mut c, &f, &l, &m, 0, 255);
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
        Item::Ochna(_) => String::from("Booting OchnaOS"),
        _ => String::new(),
    };
    c.text(f.small, l.ring.x + l.ring.w + 14 * s, l.count_base, &caption, TEXT, 255);
}

/// Run the selected item. Linux items play the transition first. Returns a message when the action came back.
/// The GOP is opened exclusively by the menu; the image started next (kernel stub, shim, GRUB) may need it, so it is
/// closed before `start_image` and reopened if the image comes back.
#[allow(clippy::too_many_arguments)]
fn act(c: &mut Canvas, gop: &mut Option<ScopedProtocol<GraphicsOutput>>, gh: uefi::Handle, wc: &mut wc::Wc, f: &Fonts, l: &Layout, m: &mut Menu, fs: &mut FileSystem, tpm: u64) -> String {
    if let Some(k) = m.entry() {
        let cmd = match &m.edit {
            Some(e) => e.split_once(' ').map(|(_, o)| String::from(o)).unwrap_or_default(),
            None if m.text_log => cmdline::text_log(&m.entries[k].options),
            None => m.entries[k].options.clone(),
        };
        m.text_log = false;
        m.countdown = false;
        transition(c, gop.as_mut().unwrap(), f, l, m, tpm);
        wc.off();
        *gop = None;
        let msg = boot::linux(fs, &m.entries[k], &cmd);
        *gop = uboot::open_protocol_exclusive::<GraphicsOutput>(gh).ok();
        wc.on();
        return msg;
    }
    match m.items[m.sel] {
        Item::Firmware => {
            wc.off();
            boot::firmware_settings()
        }
        Item::Ubuntu => {
            wc.off();
            *gop = None;
            let msg = boot::ubuntu();
            *gop = uboot::open_protocol_exclusive::<GraphicsOutput>(gh).ok();
            wc.on();
            msg
        }
        Item::Reboot => {
            wc.off();
            boot::reboot()
        }
        Item::PowerOff => {
            wc.off();
            boot::power_off()
        }
        _ => String::new(),
    }
}
