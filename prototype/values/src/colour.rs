//! The standard's colours per theme, OKLCH, contrast, and the colours of any accent.

pub type Rgb = [f32; 3];

pub fn hex(v: u32) -> Rgb {
    [(v >> 16 & 255) as f32 / 255.0, (v >> 8 & 255) as f32 / 255.0, (v & 255) as f32 / 255.0]
}
pub fn to_hex(c: Rgb) -> String {
    let b = c.map(|v| (v.clamp(0.0, 1.0) * 255.0).round() as u32);
    format!("#{:02x}{:02x}{:02x}", b[0], b[1], b[2])
}
fn lin(c: f32) -> f32 {
    if c <= 0.04045 { c / 12.92 } else { ((c + 0.055) / 1.055).powf(2.4) }
}
fn enc(c: f32) -> f32 {
    if c <= 0.0031308 { c * 12.92 } else { 1.055 * c.powf(1.0 / 2.4) - 0.055 }
}
pub fn luminance(c: Rgb) -> f32 {
    0.2126 * lin(c[0]) + 0.7152 * lin(c[1]) + 0.0722 * lin(c[2])
}
pub fn contrast(a: Rgb, b: Rgb) -> f32 {
    let (a, b) = (luminance(a), luminance(b));
    (a.max(b) + 0.05) / (a.min(b) + 0.05)
}
pub fn mix(a: Rgb, b: Rgb, t: f32) -> Rgb {
    [0, 1, 2].map(|i| a[i] + (b[i] - a[i]) * t)
}

/// L, C, h (radians) of an sRGB colour.
pub fn oklch(c: Rgb) -> [f32; 3] {
    let [r, g, b] = c.map(lin);
    let l = (0.412_221_46 * r + 0.536_332_55 * g + 0.051_445_995 * b).cbrt();
    let m = (0.211_903_5 * r + 0.680_699_5 * g + 0.107_396_96 * b).cbrt();
    let s = (0.088_302_46 * r + 0.281_718_85 * g + 0.629_978_7 * b).cbrt();
    let big = 0.210_454_26 * l + 0.793_617_8 * m - 0.004_072_047 * s;
    let a = 1.9779985 * l - 2.428_592_2 * m + 0.450_593_7 * s;
    let b = 0.025_904_037 * l + 0.782_771_77 * m - 0.808_675_77 * s;
    [big, a.hypot(b), b.atan2(a)]
}
fn linear_of(lch: [f32; 3]) -> Rgb {
    let [big, c, h] = lch;
    let (a, b) = (c * h.cos(), c * h.sin());
    let l = (big + 0.396_337_78 * a + 0.215_803_76 * b).powi(3);
    let m = (big - 0.105561346 * a - 0.063_854_17 * b).powi(3);
    let s = (big - 0.089_484_18 * a - 1.291_485_5 * b).powi(3);
    [
        4.076_741_7 * l - 3.307_711_6 * m + 0.230_969_94 * s,
        -1.268438 * l + 2.6097574 * m - 0.341_319_38 * s,
        -0.0041960863 * l - 0.703_418_6 * m + 1.699_232_8 * s,
    ]
}
/// sRGB of an OKLCH colour; chroma gives way until it is in gamut, so that hue and lightness stay. The
/// result is rounded to the 8 bits that are drawn, so that contrasts are of what is seen.
pub fn rgb(mut lch: [f32; 3]) -> Rgb {
    let inside = |c: Rgb| c.iter().all(|&v| (-0.001..=1.001).contains(&v));
    if !inside(linear_of(lch)) {
        let (mut lo, mut hi) = (0.0, lch[1]);
        for _ in 0..20 {
            lch[1] = (lo + hi) * 0.5;
            if inside(linear_of(lch)) { lo = lch[1] } else { hi = lch[1] }
        }
        lch[1] = lo;
    }
    linear_of(lch).map(|v| (enc(v.clamp(0.0, 1.0)) * 255.0).round() / 255.0)
}

/// The surfaces and inks of a theme (neumorphism-ui tokens).
pub struct Theme {
    pub canvas: Rgb,
    pub raised: Rgb,
    pub well: Rgb,
    pub face_hi: Rgb,
    pub face_lo: Rgb,
    pub ink: Rgb,
    pub mute: Rgb,
    pub disabled: Rgb,
    pub line: Rgb,
    pub outline: Rgb,
    pub thumb: Rgb,
    pub info: Rgb,
    dark_ink: Rgb,
    light_ink: Rgb,
}

pub fn theme(night: bool) -> Theme {
    let pick = |d: u32, n: u32| hex(if night { n } else { d });
    Theme {
        canvas: pick(0xe3e7ed, 0x1f2329),
        raised: pick(0xeceff3, 0x282c34),
        well: pick(0xe3e7ed, 0x1f2329),
        face_hi: pick(0xeceff4, 0x25282d),
        face_lo: pick(0xdbdfe5, 0x1a1e24),
        ink: pick(0x1f242b, 0xeceff4),
        mute: pick(0x566070, 0x9aa3b2),
        disabled: pick(0x7d8590, 0x6e7682),
        line: pick(0xa9b4c4, 0x4a515e),
        outline: pick(0xa9b4c4, 0x4a515e),
        thumb: pick(0xa3acba, 0x59626f),
        info: pick(0x1b5496, 0x7fb6f5),
        dark_ink: pick(0x1f242b, 0x1f2329),
        light_ink: hex(0xffffff),
    }
}
impl Theme {
    /// Everything text may lie on.
    pub fn surfaces(&self) -> [Rgb; 6] {
        [self.canvas, self.raised, self.well, self.face_hi, self.face_lo, mix(self.raised, self.ink, 0.06)]
    }
}

/// An accent: the fill, the ink on it, and the accent as text.
#[derive(Clone, Copy)]
pub struct Accent {
    pub fill: Rgb,
    pub ink: Rgb,
    pub text: Rgb,
}

pub const ACCENTS: [(&str, u32); 8] = [
    ("orange", 0xff6a2b),
    ("indigo", 0x3b5bdb),
    ("emerald", 0x0c7c59),
    ("amber", 0xf59f00),
    ("yellow", 0xffe14d),
    ("navy", 0x14213d),
    ("pink", 0xff5fa2),
    ("grey", 0xe3e7ed),
];

/// The least contrast a fill keeps against the surfaces, and text against them. Text aims above 4.5 so
/// that it still has it on a face that the light has shaded.
const FILL_MIN: f32 = 1.3;
const TEXT_MIN: f32 = 5.0;

/// Moves L by steps until `ok`, away from the surfaces: darker by day, lighter at night.
fn shift(c: Rgb, night: bool, ok: impl Fn(Rgb) -> bool) -> Rgb {
    let mut lch = oklch(c);
    let mut out = c;
    while !ok(out) && (0.0..=1.0).contains(&lch[0]) {
        lch[0] += if night { 0.004 } else { -0.004 };
        out = rgb(lch);
    }
    out
}

/// The glow's colours, in the order of `settings::TINTS`; the last is the accent's fill.
pub fn glow(index: usize, accent: Rgb) -> Rgb {
    match index {
        1 => hex(0xffe9c4),
        2 => hex(0xd3e4ff),
        3 => accent,
        _ => hex(0xffffff),
    }
}
/// The line round raised parts at full strength: its colour and how much of it covers what is under.
pub fn edge_line(night: bool) -> (Rgb, f32) {
    if night { (hex(0xffffff), 0.09) } else { (hex(0x5a6982), 0.22) }
}

/// Fill, ink on it and text accent for any colour.
pub fn derive(accent: Rgb, night: bool) -> Accent {
    let t = theme(night);
    let all = t.surfaces();
    let worst = |c: Rgb| all.iter().map(|&s| contrast(c, s)).fold(f32::MAX, f32::min);
    let fill = shift(accent, night, |c| [t.canvas, t.raised, t.well].iter().all(|&s| contrast(c, s) >= FILL_MIN));
    let text = shift(accent, night, |c| worst(c) >= TEXT_MIN);
    let best = |a: Rgb, b: Rgb| if contrast(a, fill) >= contrast(b, fill) { a } else { b };
    let mut ink = best(t.dark_ink, t.light_ink);
    // mid fills: neither of the theme's inks has 4.5, but black or white does
    if contrast(ink, fill) < 4.5 {
        ink = best(hex(0), t.light_ink);
    }
    Accent { fill, ink, text }
}

/// The accent of a theme: the standard's own values for its default, derived for any other.
pub fn accent(index: usize, night: bool) -> Accent {
    let pick = |d: u32, n: u32| hex(if night { n } else { d });
    match index % ACCENTS.len() {
        0 => Accent { fill: pick(0xff6a2b, 0xff7a3d), ink: pick(0x1f242b, 0x1f2329), text: pick(0xa93a0a, 0xff9a66) },
        i => derive(hex(ACCENTS[i].1), night),
    }
}
