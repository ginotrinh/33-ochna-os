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
