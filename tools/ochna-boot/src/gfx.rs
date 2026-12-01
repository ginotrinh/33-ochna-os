// OCHNA-D6: integer compositor for the boot menu (no floats: the UEFI target has no SSE).
//! A RAM canvas of 0x00RRGGBB pixels (the GOP Bgr layout), a cached copy of the background, and drawing helpers
//! for baked glyphs, baked logo frames, rounded glass panels and the countdown ring. `present` sends one rectangle
//! to the screen, because full 4K frames take about 171 ms through the P50 firmware (out/gop-bench/result.txt).
use alloc::vec::Vec;
use uefi::proto::console::gop::{BltOp, BltPixel, BltRegion, GraphicsOutput};

pub struct Font {
    pub ascent: i32,
    pub alpha: &'static [u8],
    /// (char, width, height, xmin, ymin, advance, offset)
    pub glyphs: &'static [(char, usize, usize, i32, i32, i32, usize)],
}

pub struct Image {
    pub w: u32,
    pub h: u32,
    /// Premultiplied B, G, R, A bytes.
    pub bgra: &'static [u8],
}

pub struct Ring {
    pub d: u32,
    /// Two bytes per pixel: coverage, clockwise angle from 12 o'clock (0..255).
    pub map: &'static [u8],
}

#[derive(Clone, Copy, Default)]
pub struct Rect {
    pub x: i32,
    pub y: i32,
    pub w: i32,
    pub h: i32,
}

impl Rect {
    pub const fn new(x: i32, y: i32, w: i32, h: i32) -> Self {
        Rect { x, y, w, h }
    }
    pub fn union(self, o: Rect) -> Rect {
        if self.w <= 0 || self.h <= 0 {
            return o;
        }
        let x = self.x.min(o.x);
        let y = self.y.min(o.y);
        Rect { x, y, w: (self.x + self.w).max(o.x + o.w) - x, h: (self.y + self.h).max(o.y + o.h) - y }
    }
}

/// OCHNA-D6 criterion 5: the menu as a transparent layer (premultiplied colour plus alpha) so the transition can
/// shrink and fade it over the background. Built from the same drawing on a black and a white canvas: for a pixel
/// drawn with coverage a over background b, black gives c*a and white gives c*a + 255*(1-a), so a = 255 - (white -
/// black) per channel and black is the premultiplied colour. Exact for the linear `mix` every drawing helper uses.
pub struct Layer {
    r: Rect,
    /// Premultiplied 0x00RRGGBB.
    px: Vec<u32>,
    a: Vec<u8>,
}

impl Layer {
    /// Layer from `black` and `white` (same drawing, different solid backgrounds) inside `r`, cropped to the pixels
    /// that have any coverage.
    pub fn from_pair(black: &Canvas, white: &Canvas, r: Rect) -> Layer {
        let r = black.clip(r);
        let (mut x0, mut y0, mut x1, mut y1) = (i32::MAX, i32::MAX, i32::MIN, i32::MIN);
        for y in r.y..r.y + r.h {
            for x in r.x..r.x + r.w {
                let i = y as usize * black.w + x as usize;
                // Uncovered pixels are 0x000000 on black and 0xffffff on white; any coverage narrows the gap.
                let g = ((white.px[i] >> 8) & 0xff).saturating_sub((black.px[i] >> 8) & 0xff);
                if g < 255 {
                    x0 = x0.min(x);
                    y0 = y0.min(y);
                    x1 = x1.max(x);
                    y1 = y1.max(y);
                }
            }
        }
        if x1 < x0 {
            return Layer { r: Rect::default(), px: Vec::new(), a: Vec::new() };
        }
        let b = Rect::new(x0, y0, x1 - x0 + 1, y1 - y0 + 1);
        let mut px = Vec::with_capacity((b.w * b.h) as usize);
        let mut a = Vec::with_capacity((b.w * b.h) as usize);
        for y in b.y..b.y + b.h {
            for x in b.x..b.x + b.w {
                let i = y as usize * black.w + x as usize;
                let (k, w) = (black.px[i], white.px[i]);
                let g = ((w >> 8) & 0xff).saturating_sub((k >> 8) & 0xff);
                px.push(k);
                a.push((255 - g.min(255)) as u8);
            }
        }
        Layer { r: b, px, a }
    }

    /// The layer's bounds after scaling by `k`/1024 about (`cx`, `cy`).
    pub fn bounds(&self, cx: i32, cy: i32, k: i32) -> Rect {
        let sx = |x: i32| cx + ((x - cx) as i64 * k as i64 / 1024) as i32;
        let sy = |y: i32| cy + ((y - cy) as i64 * k as i64 / 1024) as i32;
        let (x0, y0) = (sx(self.r.x), sy(self.r.y));
        let (x1, y1) = (sx(self.r.x + self.r.w), sy(self.r.y + self.r.h));
        Rect::new(x0, y0, x1 - x0 + 1, y1 - y0 + 1)
    }
}

/// A saved rectangle of canvas pixels (see `Canvas::save`).
pub struct Saved {
    r: Rect,
    px: Vec<u32>,
}

/// Blend `c` over `d` with coverage `a` (0..255).
#[inline]
fn mix(d: u32, c: u32, a: u32) -> u32 {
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

pub struct Canvas {
    pub w: usize,
    pub h: usize,
    /// UI scale: 2 on the P50 4K panel, 1 below 2560 px wide.
    pub s: i32,
    pub px: Vec<u32>,
    bg: Vec<u32>,
}

impl Canvas {
    /// New canvas filled with the gino-style `--page-bg`: a vertical gradient plus three soft colour blobs.
    pub fn new(w: usize, h: usize) -> Self {
        let s = if w >= 2560 { 2 } else { 1 };
        let mut bg = alloc::vec![0u32; w * h];
        // Vertical stops at 0, 16rem, 36rem, 64rem (16 px per rem at scale 1).
        let stops: [(i64, u32); 4] = [(0, 0x4a90d6), (256, 0x96c6ef), (576, 0xd8eaf9), (1024, 0xeef6fd)];
        for y in 0..h {
            let ly = y as i64 / s as i64;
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
            let (cy, reach) = (cy * s as i64, r * s as i64 * 7 / 10);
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
        Canvas { w, h, s, px: bg.clone(), bg }
    }

    fn clip(&self, r: Rect) -> Rect {
        let x0 = r.x.max(0);
        let y0 = r.y.max(0);
        let x1 = (r.x + r.w).min(self.w as i32);
        let y1 = (r.y + r.h).min(self.h as i32);
        Rect::new(x0, y0, (x1 - x0).max(0), (y1 - y0).max(0))
    }

    /// Put the background back inside `r`.
    pub fn restore(&mut self, r: Rect) {
        let r = self.clip(r);
        for y in r.y..r.y + r.h {
            let i = y as usize * self.w + r.x as usize;
            self.px[i..i + r.w as usize].copy_from_slice(&self.bg[i..i + r.w as usize]);
        }
    }

    /// Coverage (0..16) of pixel (x, y) inside a rounded rectangle, 4x4 samples only near the corners.
    fn rr_cov(x: i32, y: i32, r: Rect, rad: i32) -> u32 {
        if x < r.x || y < r.y || x >= r.x + r.w || y >= r.y + r.h {
            return 0;
        }
        let cx = if x < r.x + rad { r.x + rad } else if x >= r.x + r.w - rad { r.x + r.w - rad } else { return 16 };
        let cy = if y < r.y + rad { r.y + rad } else if y >= r.y + r.h - rad { r.y + r.h - rad } else { return 16 };
        let mut hit = 0;
        let r2 = (rad * 8) * (rad * 8);
        for sy in 0..4 {
            for sx in 0..4 {
                let dx = (x * 8 + sx * 2 + 1) - cx * 8;
                let dy = (y * 8 + sy * 2 + 1) - cy * 8;
                if dx * dx + dy * dy <= r2 {
                    hit += 1;
                }
            }
        }
        hit
    }

    /// Rounded rectangle filled with `fill` at `fill_a` (0..255), with a `border`-coloured edge of `bw` pixels.
    /// `alpha` (0..255) fades the whole panel, for the transition.
    pub fn panel(&mut self, r: Rect, rad: i32, fill: u32, fill_a: u32, border: u32, bw: i32, alpha: u32) {
        let c = self.clip(r);
        let inner = Rect::new(r.x + bw, r.y + bw, r.w - 2 * bw, r.h - 2 * bw);
        for y in c.y..c.y + c.h {
            for x in c.x..c.x + c.w {
                let co = Self::rr_cov(x, y, r, rad);
                if co == 0 {
                    continue;
                }
                let ci = Self::rr_cov(x, y, inner, (rad - bw).max(0));
                let i = y as usize * self.w + x as usize;
                let mut p = self.px[i];
                p = mix(p, fill, fill_a * ci * alpha / (16 * 255));
                p = mix(p, border, (co - ci.min(co)) * 255 / 16 * alpha / 255);
                self.px[i] = p;
            }
        }
    }

    /// OCHNA-D6: liquid-glass edge of rounded rect `r` (look taken from the iOS folder and dock the owner photographed).
    /// A `bw`-px rim, white toward the light at the top left and shaded darker blue at the bottom right, tinted pink
    /// toward the bottom left and blue toward the top right like light split at a glass edge, with a fainter line just
    /// inside it. `strength` (0..255) is the rim's strongest alpha; `alpha` fades it for the transition. No blur: the
    /// background under the menu is smooth gradients, so a blurred copy would look the same and cost a full pass.
    pub fn glass_rim(&mut self, r: Rect, rad: i32, bw: i32, strength: u32, alpha: u32) {
        const PINK: u32 = 0xff9ad5;
        const BLUE: u32 = 0x8ec5ff;
        const DARK: u32 = 0x4f6f9a;
        let c = self.clip(r);
        let inner = Rect::new(r.x + bw, r.y + bw, r.w - 2 * bw, r.h - 2 * bw);
        let inner2 = Rect::new(r.x + 2 * bw, r.y + 2 * bw, r.w - 4 * bw, r.h - 4 * bw);
        let (cx, cy) = (r.x + r.w / 2, r.y + r.h / 2);
        let (hw, hh) = ((r.w / 2).max(1) as i64, (r.h / 2).max(1) as i64);
        for y in c.y..c.y + c.h {
            for x in c.x..c.x + c.w {
                let co = Self::rr_cov(x, y, r, rad);
                if co == 0 {
                    continue;
                }
                let ci = Self::rr_cov(x, y, inner, (rad - bw).max(0)).min(co);
                let ci2 = Self::rr_cov(x, y, inner2, (rad - 2 * bw).max(0)).min(ci);
                let (edge, line) = (co - ci, ci - ci2);
                if edge == 0 && line == 0 {
                    continue;
                }
                // Position on the rim, -1024..1024 per axis (left/top negative).
                let dx = ((x - cx) as i64 * 1024 / hw).clamp(-1024, 1024);
                let dy = ((y - cy) as i64 * 1024 / hh).clamp(-1024, 1024);
                let light = (-dx - dy) / 2; // top left +1024, bottom right -1024
                // Bright white toward the light, a darker blue edge away from it: on a light background a white rim
                // alone disappears, real glass there reads by its shaded side.
                let a = strength as i64 * (614 + 410 * light.abs() / 1024) / 1024; // 60% .. 100% of strength
                let mut col = mix(0xffffff, DARK, ((-light).max(0) * 220 / 1024) as u32);
                col = mix(col, PINK, (((dy - dx) / 2).max(0) * 200 / 1024) as u32);
                col = mix(col, BLUE, (((dx - dy) / 2).max(0) * 200 / 1024) as u32);
                let i = y as usize * self.w + x as usize;
                let w = (edge as i64 * a + line as i64 * a / 3) / 16;
                self.px[i] = mix(self.px[i], col, w as u32 * alpha / 255);
            }
        }
    }

    /// White sheen over the top `frac`/1024 of rounded rect `r`, `top_a` alpha at the top edge fading to 0, the soft
    /// reflection along the upper part of iOS glass.
    pub fn sheen(&mut self, r: Rect, rad: i32, top_a: u32, frac: i32, alpha: u32) {
        let hgt = (r.h * frac / 1024).max(1);
        let c = self.clip(Rect::new(r.x, r.y, r.w, hgt));
        for y in c.y..c.y + c.h {
            let a = top_a * (hgt - (y - r.y)) as u32 / hgt as u32 * alpha / 255;
            for x in c.x..c.x + c.w {
                let co = Self::rr_cov(x, y, r, rad);
                if co == 0 {
                    continue;
                }
                let i = y as usize * self.w + x as usize;
                self.px[i] = mix(self.px[i], 0xffffff, a * co / 16);
            }
        }
    }

    /// Canvas of size `w` x `h` at UI scale `s` whose background is one solid colour (for `Layer::from_pair`).
    pub fn solid(w: usize, h: usize, s: i32, color: u32) -> Self {
        let bg = alloc::vec![color; w * h];
        Canvas { w, h, s, px: bg.clone(), bg }
    }

    /// Draw `layer` scaled by `k`/1024 about (`cx`, `cy`) and faded by `alpha`, nearest-neighbour sampling.
    pub fn layer(&mut self, layer: &Layer, cx: i32, cy: i32, k: i32, alpha: u32) {
        if layer.px.is_empty() || k <= 0 || alpha == 0 {
            return;
        }
        let d = self.clip(layer.bounds(cx, cy, k));
        let lr = layer.r;
        for y in d.y..d.y + d.h {
            let sy = cy + ((y - cy) as i64 * 1024 / k as i64) as i32;
            if sy < lr.y || sy >= lr.y + lr.h {
                continue;
            }
            let row = ((sy - lr.y) * lr.w) as usize;
            for x in d.x..d.x + d.w {
                let sx = cx + ((x - cx) as i64 * 1024 / k as i64) as i32;
                if sx < lr.x || sx >= lr.x + lr.w {
                    continue;
                }
                let j = row + (sx - lr.x) as usize;
                let a = layer.a[j] as u32 * alpha / 255;
                if a == 0 {
                    continue;
                }
                let i = y as usize * self.w + x as usize;
                let (p, q) = (layer.px[j], self.px[i]);
                let ch = |sh: u32| (((p >> sh) & 0xff) * alpha / 255 + ((q >> sh) & 0xff) * (255 - a) / 255).min(255);
                self.px[i] = (ch(16) << 16) | (ch(8) << 8) | ch(0);
            }
        }
    }

    /// Copy of the canvas inside `r`, to put back later with `put_back` (the panel without its rows).
    pub fn save(&self, r: Rect) -> Saved {
        let r = self.clip(r);
        let mut px = Vec::with_capacity((r.w * r.h) as usize);
        for y in r.y..r.y + r.h {
            let i = y as usize * self.w + r.x as usize;
            px.extend_from_slice(&self.px[i..i + r.w as usize]);
        }
        Saved { r, px }
    }

    /// Put the saved pixels back inside `r` (clipped to the saved area).
    pub fn put_back(&mut self, sv: &Saved, r: Rect) {
        let x0 = r.x.max(sv.r.x);
        let y0 = r.y.max(sv.r.y);
        let x1 = (r.x + r.w).min(sv.r.x + sv.r.w);
        let y1 = (r.y + r.h).min(sv.r.y + sv.r.h);
        if x1 <= x0 || y1 <= y0 {
            return;
        }
        let n = (x1 - x0) as usize;
        for y in y0..y1 {
            let d = y as usize * self.w + x0 as usize;
            let s = (y - sv.r.y) as usize * sv.r.w as usize + (x0 - sv.r.x) as usize;
            self.px[d..d + n].copy_from_slice(&sv.px[s..s + n]);
        }
    }

    pub fn text_width(font: &Font, text: &str) -> i32 {
        text.chars().map(|ch| Self::glyph(font, ch).5).sum()
    }

    fn glyph(font: &Font, ch: char) -> (char, usize, usize, i32, i32, i32, usize) {
        *font.glyphs.iter().find(|g| g.0 == ch).or_else(|| font.glyphs.iter().find(|g| g.0 == '?')).unwrap()
    }

    /// Draw `text` with its baseline at `base`; returns the advance width.
    pub fn text(&mut self, font: &Font, x: i32, base: i32, text: &str, color: u32, alpha: u32) -> i32 {
        self.text_in(font, x, base, text, (color, alpha), Rect::default(), (color, alpha))
    }

    /// Like `text`, but pixels inside `inside` use the second colour and alpha. The sliding selection bar crosses
    /// rows mid-glyph, so a row's text turns white exactly where the bar covers it.
    #[allow(clippy::too_many_arguments)]
    pub fn text_in(&mut self, font: &Font, x: i32, base: i32, text: &str, out: (u32, u32), inside: Rect, ins: (u32, u32)) -> i32 {
        let mut pen = x;
        for ch in text.chars() {
            let (_, gw, gh, xmin, ymin, adv, off) = Self::glyph(font, ch);
            let gx = pen + xmin;
            let gy = base - ymin - gh as i32;
            for row in 0..gh {
                let y = gy + row as i32;
                if y < 0 || y >= self.h as i32 {
                    continue;
                }
                for col in 0..gw {
                    let x = gx + col as i32;
                    if x < 0 || x >= self.w as i32 {
                        continue;
                    }
                    let hit = x >= inside.x && x < inside.x + inside.w && y >= inside.y && y < inside.y + inside.h;
                    let (color, alpha) = if hit { ins } else { out };
                    let a = font.alpha[off + row * gw + col] as u32 * alpha / 255;
                    let i = y as usize * self.w + x as usize;
                    self.px[i] = mix(self.px[i], color, a);
                }
            }
            pen += adv;
        }
        pen - x
    }

    /// Composite a premultiplied image at (x, y), faded by `alpha`.
    pub fn image(&mut self, img: &Image, x: i32, y: i32, alpha: u32) {
        for row in 0..img.h as i32 {
            let py = y + row;
            if py < 0 || py >= self.h as i32 {
                continue;
            }
            for col in 0..img.w as i32 {
                let px = x + col;
                if px < 0 || px >= self.w as i32 {
                    continue;
                }
                let o = ((row as u32 * img.w + col as u32) * 4) as usize;
                let sa = img.bgra[o + 3] as u32 * alpha / 255;
                if sa == 0 {
                    continue;
                }
                let i = py as usize * self.w + px as usize;
                let d = self.px[i];
                let ia = 255 - sa;
                let ch = |k: usize, sh: u32| -> u32 { (img.bgra[o + k] as u32 * alpha / 255 + ((d >> sh) & 0xff) * ia / 255).min(255) };
                self.px[i] = (ch(2, 16) << 16) | (ch(1, 8) << 8) | ch(0, 0);
            }
        }
    }

    /// Countdown ring at (x, y): `left` of 256 of the circle drawn in `color` clockwise from 12 o'clock, the rest in
    /// `track`.
    pub fn ring(&mut self, ring: &Ring, x: i32, y: i32, left: u32, color: u32, track: u32) {
        let d = ring.d as i32;
        for row in 0..d {
            for col in 0..d {
                let o = ((row * d + col) * 2) as usize;
                let cov = ring.map[o] as u32;
                if cov == 0 {
                    continue;
                }
                let c = if (ring.map[o + 1] as u32) < left { color } else { track };
                let (px, py) = (x + col, y + row);
                if px >= 0 && py >= 0 && (px as usize) < self.w && (py as usize) < self.h {
                    let i = py as usize * self.w + px as usize;
                    self.px[i] = mix(self.px[i], c, cov);
                }
            }
        }
    }

    /// Copy rectangle `r` of the canvas to the screen.
    pub fn present(&self, gop: &mut GraphicsOutput, r: Rect) {
        let r = self.clip(r);
        if r.w == 0 || r.h == 0 {
            return;
        }
        // SAFETY: BltPixel is 4 bytes (blue, green, red, reserved), the same layout as a little-endian 0x00RRGGBB u32.
        let buf: &[BltPixel] = unsafe { core::slice::from_raw_parts(self.px.as_ptr().cast(), self.px.len()) };
        let _ = gop.blt(BltOp::BufferToVideo {
            buffer: buf,
            src: BltRegion::SubRectangle { coords: (r.x as usize, r.y as usize), px_stride: self.w },
            dest: (r.x as usize, r.y as usize),
            dims: (r.w as usize, r.h as usize),
        });
    }
}
