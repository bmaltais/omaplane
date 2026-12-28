//! Text layout: parley and fontique choose fonts, shape and reorder; this keeps the result per string.
use parley::{FontContext, FontData, FontFamily, FontFeatures, FontWeight, Layout, LayoutContext, PositionedLayoutItem, StyleProperty};
use std::collections::HashMap;
use std::rc::Rc;

pub const FAMILIES: [&str; 2] = ["Adwaita Sans", "Liberation Sans"];

/// One face as a run uses it: the file, the point in its variation space, and what has to be faked.
pub struct Face {
    pub data: FontData,
    pub coords: Vec<i16>,
    pub embolden: bool,
    pub skew: f32,
    /// Has colour glyphs (emoji).
    pub colour: bool,
}

#[derive(Clone, Copy)]
pub struct Glyph {
    pub face: u32,
    pub id: u16,
    pub x: f32,
    /// From the baseline, down.
    pub y: f32,
}

pub struct Shaped {
    pub glyphs: Vec<Glyph>,
    pub width: f32,
}

/// Height of capitals and of x above the baseline, in ems, of the UI font.
#[derive(Clone, Copy)]
pub struct Metrics {
    pub cap: f32,
    pub x: f32,
}

pub struct Text {
    pub font_cx: FontContext,
    pub layout_cx: LayoutContext<()>,
    pub faces: Vec<Face>,
    face_of: HashMap<(u64, u32, Vec<i16>, bool, i32), u32>,
    cache: HashMap<(String, u32, u16, u32, bool), Rc<Shaped>>,
    pub family: usize,
    metrics: [Option<Metrics>; 2],
    /// Strings shaped since the start.
    pub shaped: u64,
}

impl Text {
    pub fn new() -> Text {
        Text { font_cx: FontContext::new(), layout_cx: LayoutContext::new(), faces: Vec::new(), face_of: HashMap::new(), cache: HashMap::new(), family: 0, metrics: [None; 2], shaped: 0 }
    }

    pub fn set_family(&mut self, family: usize) {
        self.family = family;
        self.cache.clear();
    }

    /// The glyphs of a parley layout, relative to the left end of the first line's baseline.
    pub fn glyphs(&mut self, layout: &Layout<()>) -> Vec<Glyph> {
        let mut out = Vec::new();
        let Some(base) = layout.lines().next().map(|l| l.metrics().baseline) else { return out };
        for line in layout.lines() {
            for item in line.items() {
                let PositionedLayoutItem::GlyphRun(run) = item else { continue };
                let r = run.run();
                let synth = r.synthesis();
                let (font, coords) = (r.font(), r.normalized_coords());
                let coords: Vec<i16> = coords.iter().map(|c| c.to_bits()).collect();
                let skew = synth.skew().unwrap_or(0.0);
                let key = (font.data.id(), font.index, coords, synth.embolden(), skew as i32);
                let face = match self.face_of.get(&key) {
                    Some(&f) => f,
                    None => {
                        let f = self.faces.len() as u32;
                        let file = swash::FontRef::from_index(font.data.data(), font.index as usize);
                        let colour = file.is_some_and(|f| [b"CBDT", b"sbix", b"COLR"].iter().any(|t| f.table(swash::tag_from_bytes(t)).is_some()));
                        self.faces.push(Face { data: font.clone(), coords: key.2.clone(), embolden: synth.embolden(), skew, colour });
                        self.face_of.insert(key, f);
                        f
                    }
                };
                out.extend(run.positioned_glyphs().map(|g| Glyph { face, id: g.id as u16, x: g.x, y: g.y - base }));
            }
        }
        out
    }

    fn build(&mut self, text: &str, size: f32, weight: u16, figures: bool) -> Shaped {
        let mut b = self.layout_cx.ranged_builder(&mut self.font_cx, text, 1.0, false);
        b.push_default(StyleProperty::FontFamily(FontFamily::named(FAMILIES[self.family])));
        b.push_default(StyleProperty::FontSize(size));
        b.push_default(StyleProperty::FontWeight(FontWeight::new(weight as f32)));
        // figures of one width, so that numbers line up
        if figures {
            b.push_default(StyleProperty::FontFeatures(FontFeatures::from("\"tnum\" 1")));
        }
        let mut layout: Layout<()> = b.build(text);
        layout.break_all_lines(None);
        self.shaped += 1;
        let width = layout.full_width();
        Shaped { glyphs: self.glyphs(&layout), width }
    }

    /// A single line, cut with an ellipsis if it is wider than `max`.
    pub fn line(&mut self, text: &str, size: f32, weight: u16, max: f32) -> Rc<Shaped> {
        self.cached(text, size, weight, max, false)
    }
    /// A number: figures of one width.
    pub fn number(&mut self, text: &str, size: f32) -> Rc<Shaped> {
        self.cached(text, size, 400, 1e4, true)
    }
    fn cached(&mut self, text: &str, size: f32, weight: u16, max: f32, figures: bool) -> Rc<Shaped> {
        let key = (text.to_owned(), size.to_bits(), weight, max.to_bits(), figures);
        if let Some(s) = self.cache.get(&key) {
            return s.clone();
        }
        let mut s = self.build(text, size, weight, figures);
        if s.width > max {
            // Cuts glyphs from the right end, which for a right-to-left name is its start.
            let dots = self.build("\u{2026}", size, weight, false);
            let room = max - dots.width;
            let mut end = 0.0f32;
            s.glyphs.sort_by(|a, b| a.x.total_cmp(&b.x));
            let keep = s.glyphs.windows(2).take_while(|w| w[1].x <= room).count();
            if let Some(next) = s.glyphs.get(keep) {
                end = next.x;
            }
            s.glyphs.truncate(keep);
            s.glyphs.extend(dots.glyphs.iter().map(|g| Glyph { x: g.x + end, ..*g }));
            s.width = end + dots.width;
        }
        if self.cache.len() > 6000 {
            self.cache.clear();
        }
        let s = Rc::new(s);
        self.cache.insert(key, s.clone());
        s
    }

    pub fn metrics(&mut self) -> Metrics {
        if let Some(m) = self.metrics[self.family] {
            return m;
        }
        let s = self.build("x", 100.0, 400, false);
        let face = &self.faces[s.glyphs[0].face as usize];
        let font = swash::FontRef::from_index(face.data.data.data(), face.data.index as usize).unwrap();
        let v = font.metrics(&face.coords);
        let upem = v.units_per_em as f32;
        let m = Metrics { cap: v.cap_height / upem, x: v.x_height / upem };
        self.metrics[self.family] = Some(m);
        m
    }
}
