// OCHNA-D6: the splash frame, the last frame of the boot menu transition.
//! `page_bg`, `mix` and `blend_image` repeat `Canvas::new`, `mix` and `Canvas::image` of
//! `tools/ochna-boot/src/gfx.rs` with the same integer maths; the two must produce the same pixels
//! (SPEC stage 6 round 2 criterion 2). `ochna-splash --dump` writes this frame for comparison with a screenshot.

/// Premultiplied B, G, R, A logo baked by build.rs.
pub struct Image {
    pub w: u32,
    pub h: u32,
    pub bgra: &'static [u8],
}

include!(concat!(env!("OUT_DIR"), "/assets.rs"));

/// UI scale of the boot menu: 2 on the P50 4K panel, 1 below 2560 px wide.
pub fn scale(w: usize) -> i64 {
    if w >= 2560 { 2 } else { 1 }
}

pub fn mix(d: u32, c: u32, a: u32) -> u32 {
    if a == 0 {
        return d;
    }
    if a >= 255 {
        return c;
    }
    let ia = 255 - a;
    let r = (((c >> 16) & 0xff) * a + ((d >> 16) & 0xff) * ia) / 255;
    let g = (((c >> 8) & 0xff) * a + ((d >> 8) & 0xff) * ia) / 255;
    let b = ((c & 0xff) * a + (d & 0xff) * ia) / 255;
    (r << 16) | (g << 8) | b
}

/// gino-style `--page-bg` as 0x00RRGGBB pixels: a vertical gradient plus three soft colour blobs.
fn page_bg(w: usize, h: usize) -> Vec<u32> {
    let s = scale(w);
    let mut bg = vec![0u32; w * h];
    // Vertical stops at 0, 16rem, 36rem, 64rem (16 px per rem at scale 1).
    let stops: [(i64, u32); 4] = [(0, 0x4a90d6), (256, 0x96c6ef), (576, 0xd8eaf9), (1024, 0xeef6fd)];
    for y in 0..h {
        let ly = y as i64 / s;
        let mut c = stops[3].1;
        for k in 0..3 {
            let (y0, c0) = stops[k];
            let (y1, c1) = stops[k + 1];
            if ly >= y0 && ly < y1 {
                c = mix(c0, c1, ((ly - y0) * 255 / (y1 - y0)) as u32);
                break;
            }
        }
        bg[y * w..(y + 1) * w].fill(c);
    }
    // Blobs, bottom layer first: (centre x as % of width, centre y px, radius px, colour, alpha 0..255).
    let blobs = [(30i64, 960i64, 480i64, 0x6edcd2u32, 77u32), (88, 352, 352, 0xa08cff, 89), (12, 128, 416, 0x78c8ff, 140)];
    for (px_pct, cy, r, col, a0) in blobs {
        let cx = w as i64 * px_pct / 100;
        let (cy, reach) = (cy * s, r * s * 7 / 10);
        let (x0, x1) = ((cx - reach).max(0), (cx + reach).min(w as i64));
        let (y0, y1) = ((cy - reach).max(0), (cy + reach).min(h as i64));
        for y in y0..y1 {
            let dy = y - cy;
            for x in x0..x1 {
                let dx = x - cx;
                let d = ((dx * dx + dy * dy) as u64).isqrt() as i64;
                if d < reach {
                    let a = a0 as i64 * (reach - d) / reach;
                    let i = y as usize * w + x as usize;
                    bg[i] = mix(bg[i], col, a as u32);
                }
            }
        }
    }
    bg
}

fn blend_image(px: &mut [u32], w: usize, h: usize, img: &Image, x: i32, y: i32) {
    for row in 0..img.h as i32 {
        let py = y + row;
        if py < 0 || py >= h as i32 {
            continue;
        }
        for col in 0..img.w as i32 {
            let qx = x + col;
            if qx < 0 || qx >= w as i32 {
                continue;
            }
            let o = ((row as u32 * img.w + col as u32) * 4) as usize;
            let sa = img.bgra[o + 3] as u32;
            if sa == 0 {
                continue;
            }
            let i = py as usize * w + qx as usize;
            let d = px[i];
            let ia = 255 - sa;
            let ch = |k: usize, sh: u32| -> u32 { (img.bgra[o + k] as u32 + ((d >> sh) & 0xff) * ia / 255).min(255) };
            px[i] = (ch(2, 16) << 16) | (ch(1, 8) << 8) | ch(0, 0);
        }
    }
}

/// The full splash frame for a `w` x `h` screen: page background with the splash logo centred, as the boot menu
/// transition ends (`transition` in `tools/ochna-boot/src/main.rs`: centre at w/2, h/2, top-left at centre - size/2).
pub fn frame(w: usize, h: usize) -> Vec<u32> {
    let mut px = page_bg(w, h);
    let logo = if scale(w) == 2 { &LOGO_2 } else { &LOGO_1 };
    let (cx, cy) = (w as i32 / 2, h as i32 / 2);
    blend_image(&mut px, w, h, logo, cx - logo.w as i32 / 2, cy - logo.h as i32 / 2);
    px
}

/// Accent colour of the boot menu (`ACCENT` in `tools/ochna-boot/src/main.rs`): the filled part of the bar.
pub const ACCENT: u32 = 0x1559a8;

/// Where the progress bar goes on a `w` x `h` screen, as (x, y, width, height) in pixels: centred, under the logo,
/// which stays where the boot menu's last frame has it (SPEC phase 6 round 2 criterion 2). 320 x 6 logical px,
/// 12 logical px under the logo box (its transparent margin adds more); scale 2 on the 4K panel.
pub fn bar_rect(w: usize, h: usize) -> (usize, usize, usize, usize) {
    let s = scale(w) as usize;
    let logo = if scale(w) == 2 { &LOGO_2 } else { &LOGO_1 };
    let (bw, bh) = (320 * s, 6 * s);
    let y = h / 2 + logo.h as usize / 2 + 12 * s;
    ((w - bw) / 2, y.min(h - bh), bw, bh)
}

/// Coverage 0..=255 of a pill (rounded ends, radius bh / 2) of `bw` x `bh` pixels at pixel (px, py), with a one pixel
/// soft edge. Distance to the centre segment, so the ends are exact half circles.
fn pill_coverage(px: usize, py: usize, bw: usize, bh: usize) -> u32 {
    let r = bh as f32 / 2.0;
    let cx = (px as f32 + 0.5).clamp(r, bw as f32 - r);
    let (dx, dy) = (px as f32 + 0.5 - cx, py as f32 + 0.5 - r);
    let d = (dx * dx + dy * dy).sqrt();
    ((r - d + 0.5).clamp(0.0, 1.0) * 255.0) as u32
}

/// The pixels of the bar's rectangle over `base` (the splash frame without a bar, `w` pixels per row): a track in
/// the accent colour at about 20 % and, from the left, `progress` (0..=1) of it filled with the accent. `visible`
/// (0..=1) fades the whole bar in, so the first frame after the boot menu still equals the menu's last frame.
/// `shine` (0..=1), when set, puts a soft light band at that share of the filled part: a slow boot whose bar has
/// stopped for a moment still shows that the machine is alive.
pub fn draw_bar(
    base: &[u32],
    w: usize,
    rect: (usize, usize, usize, usize),
    progress: f32,
    visible: f32,
    shine: Option<f32>,
) -> Vec<u32> {
    let (x, y, bw, bh) = rect;
    let fill_w = ((bw as f32 * progress.clamp(0.0, 1.0)).round() as usize).min(bw);
    let vis = (visible.clamp(0.0, 1.0) * 255.0) as u32;
    let band = (bh * 6) as f32;
    let mut out = Vec::with_capacity(bw * bh);
    for ry in 0..bh {
        for rx in 0..bw {
            let under = base[(y + ry) * w + x + rx];
            let cover = pill_coverage(rx, ry, bw, bh) * vis / 255;
            let paint = if rx < fill_w {
                let light = shine.map_or(0.0, |s| (1.0 - ((rx as f32 - s * fill_w as f32).abs() / band)).clamp(0.0, 1.0));
                mix(ACCENT, 0xffffff, (light * 90.0) as u32)
            } else {
                mix(under, ACCENT, 51)
            };
            out.push(mix(under, paint, cover));
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn bar_sits_under_the_logo_inside_the_screen() {
        for (w, h) in [(3840usize, 2160usize), (1920, 1080), (1280, 800)] {
            let (x, y, bw, bh) = bar_rect(w, h);
            assert!(x + bw <= w && y + bh <= h, "{w}x{h}: bar outside the screen");
            assert_eq!(x, (w - bw) / 2, "{w}x{h}: bar not centred");
            let logo = if scale(w) == 2 { &LOGO_2 } else { &LOGO_1 };
            assert!(y >= h / 2 + logo.h as usize / 2, "{w}x{h}: bar overlaps the logo");
        }
    }

    #[test]
    fn fill_follows_progress_and_an_invisible_bar_changes_nothing() {
        let (w, h) = (1280usize, 800usize);
        let base = vec![0x96c6efu32; w * h];
        let rect = bar_rect(w, h);
        let (bw, bh) = (rect.2, rect.3);
        let filled = |p: f32| {
            let px = draw_bar(&base, w, rect, p, 1.0, None);
            // The middle row, away from the rounded ends: filled pixels are the accent exactly.
            (0..bw).filter(|&rx| px[bh / 2 * bw + rx] == ACCENT).count()
        };
        assert_eq!(filled(0.0), 0);
        let half = filled(0.5);
        assert!((half as i64 - (bw as i64 / 2 - bh as i64 / 2)).abs() <= bh as i64, "half full: {half} of {bw}");
        assert!(filled(1.0) > filled(0.5) && filled(0.5) > filled(0.1));
        assert_eq!(draw_bar(&base, w, rect, 0.7, 0.0, Some(0.5)), (0..bw * bh).map(|_| 0x96c6ef).collect::<Vec<u32>>());
    }

    #[test]
    fn shine_lightens_the_fill_near_its_position_only() {
        let (w, h) = (1280usize, 800usize);
        let base = vec![0x96c6efu32; w * h];
        let rect = bar_rect(w, h);
        let (bw, bh) = (rect.2, rect.3);
        let plain = draw_bar(&base, w, rect, 1.0, 1.0, None);
        let lit = draw_bar(&base, w, rect, 1.0, 1.0, Some(0.5));
        let mid = bh / 2 * bw;
        assert_ne!(plain[mid + bw / 2], lit[mid + bw / 2], "the band does not show where it is placed");
        assert_eq!(plain[mid + bw / 10], lit[mid + bw / 10], "the band reaches the far end of the bar");
    }

    #[test]
    fn ends_are_round() {
        let (bw, bh) = (640usize, 12usize);
        assert_eq!(pill_coverage(0, 0, bw, bh), 0, "the corner is outside the pill");
        assert_eq!(pill_coverage(bw / 2, bh / 2, bw, bh), 255);
        assert!(pill_coverage(2, bh / 2, bw, bh) > 200, "the middle of the end is inside");
    }
}
