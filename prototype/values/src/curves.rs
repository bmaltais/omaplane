//! The "curves" glyph step, processor side: skrifa outlines as quadratic Béziers, sorted into bands,
//! in the two lists the Slug shader reads. A glyph is built once and serves every size.
use crate::text::Face;
use skrifa::instance::{LocationRef, NormalizedCoord, Size};
use skrifa::outline::{DrawSettings, OutlinePen};
use skrifa::{GlyphId, MetadataProvider};
use std::collections::HashMap;

#[derive(Clone, Copy)]
pub struct CurveGlyph {
    /// min x, min y, max x, max y, in ems, y up.
    pub bbox: [f32; 4],
    pub band: [f32; 4],
    pub start: u32,
    pub nh: u32,
    pub nv: u32,
}

type Quad = [[f32; 2]; 3];

struct Pen {
    scale: f32,
    at: [f32; 2],
    first: [f32; 2],
    quads: Vec<Quad>,
}
impl Pen {
    fn p(&self, x: f32, y: f32) -> [f32; 2] {
        [x * self.scale, y * self.scale]
    }
    fn push(&mut self, c: [f32; 2], to: [f32; 2]) {
        self.quads.push([self.at, c, to]);
        self.at = to;
    }
    fn line(&mut self, to: [f32; 2]) {
        if to != self.at {
            self.push([(self.at[0] + to[0]) * 0.5, (self.at[1] + to[1]) * 0.5], to);
        }
    }
}
impl OutlinePen for Pen {
    fn move_to(&mut self, x: f32, y: f32) {
        self.at = self.p(x, y);
        self.first = self.at;
    }
    fn line_to(&mut self, x: f32, y: f32) {
        self.line(self.p(x, y));
    }
    fn quad_to(&mut self, cx: f32, cy: f32, x: f32, y: f32) {
        self.push(self.p(cx, cy), self.p(x, y));
    }
    // CFF fonts (the CJK ones) have cubics: four quadratics each.
    fn curve_to(&mut self, ax: f32, ay: f32, bx: f32, by: f32, x: f32, y: f32) {
        let (p0, p1, p2, p3) = (self.at, self.p(ax, ay), self.p(bx, by), self.p(x, y));
        let point = |t: f32, i: usize| {
            let u = 1.0 - t;
            u * u * u * p0[i] + 3.0 * u * u * t * p1[i] + 3.0 * u * t * t * p2[i] + t * t * t * p3[i]
        };
        let slope = |t: f32, i: usize| {
            let u = 1.0 - t;
            3.0 * (u * u * (p1[i] - p0[i]) + 2.0 * u * t * (p2[i] - p1[i]) + t * t * (p3[i] - p2[i]))
        };
        for k in 0..4 {
            let (a, b) = (k as f32 * 0.25, (k + 1) as f32 * 0.25);
            let c = [0, 1].map(|i| {
                let c1 = point(a, i) + slope(a, i) / 12.0;
                let c2 = point(b, i) - slope(b, i) / 12.0;
                (3.0 * (c1 + c2) - point(a, i) - point(b, i)) * 0.25
            });
            self.push(c, [point(b, 0), point(b, 1)]);
        }
    }
    fn close(&mut self) {
        self.line(self.first);
    }
}

#[derive(Default)]
pub struct Curves {
    /// Two vec4 per curve.
    pub curves: Vec<[f32; 4]>,
    pub bands: Vec<u32>,
    map: HashMap<(u32, u16), Option<CurveGlyph>>,
}

impl Curves {
    pub fn get(&mut self, faces: &[Face], face: u32, id: u16) -> Option<CurveGlyph> {
        if let Some(g) = self.map.get(&(face, id)) {
            return *g;
        }
        let g = self.build(&faces[face as usize], id);
        self.map.insert((face, id), g);
        g
    }

    fn build(&mut self, face: &Face, id: u16) -> Option<CurveGlyph> {
        let font = skrifa::FontRef::from_index(face.data.data.data(), face.data.index).ok()?;
        let outline = font.outline_glyphs().get(GlyphId::new(id as u32))?;
        let coords: Vec<NormalizedCoord> = face.coords.iter().map(|&c| NormalizedCoord::from_bits(c)).collect();
        let upem = font.metrics(Size::unscaled(), LocationRef::default()).units_per_em;
        let mut pen = Pen { scale: 1.0 / upem as f32, at: [0.0; 2], first: [0.0; 2], quads: Vec::new() };
        outline.draw(DrawSettings::unhinted(Size::unscaled(), LocationRef::new(&coords)), &mut pen).ok()?;
        let mut quads = pen.quads;
        if quads.is_empty() {
            return None;
        }
        // fake italic; fake bold is not done here
        let lean = face.skew.to_radians().tan();
        for q in &mut quads {
            for p in q {
                p[0] += p[1] * lean;
            }
        }
        let lo = |q: &Quad, i: usize| q[0][i].min(q[1][i]).min(q[2][i]);
        let hi = |q: &Quad, i: usize| q[0][i].max(q[1][i]).max(q[2][i]);
        let mut bbox = [f32::MAX, f32::MAX, f32::MIN, f32::MIN];
        for q in &quads {
            for i in 0..2 {
                bbox[i] = bbox[i].min(lo(q, i));
                bbox[i + 2] = bbox[i + 2].max(hi(q, i));
            }
        }
        let number = self.curves.len() as u32 / 2;
        for q in &quads {
            self.curves.push([q[0][0], q[0][1], q[1][0], q[1][1]]);
            self.curves.push([q[2][0], q[2][1], 0.0, 0.0]);
        }
        let n = (quads.len() / 2).clamp(1, 16) as u32;
        let start = self.bands.len() as u32;
        self.bands.resize(self.bands.len() + 4 * n as usize, 0);
        // first the horizontal bands (slices of y, sorted by x), then the vertical ones
        for (dir, axis) in [1usize, 0].into_iter().enumerate() {
            let other = 1 - axis;
            let size = (bbox[axis + 2] - bbox[axis]).max(1e-4) / n as f32;
            for b in 0..n {
                let (from, to) = (bbox[axis] + size * b as f32 - 1e-3, bbox[axis] + size * (b + 1) as f32 + 1e-3);
                let mut in_band: Vec<usize> = (0..quads.len())
                    .filter(|&k| {
                        let q = &quads[k];
                        // a curve parallel to the ray never counts
                        let flat = q[0][axis] == q[1][axis] && q[1][axis] == q[2][axis];
                        !flat && hi(q, axis) >= from && lo(q, axis) <= to
                    })
                    .collect();
                in_band.sort_by(|&a, &b| hi(&quads[b], other).total_cmp(&hi(&quads[a], other)));
                let header = start as usize + (dir * n as usize + b as usize) * 2;
                self.bands[header] = in_band.len() as u32;
                self.bands[header + 1] = self.bands.len() as u32 - start;
                self.bands.extend(in_band.into_iter().map(|k| number + k as u32));
            }
        }
        let scale = |axis: usize| n as f32 / (bbox[axis + 2] - bbox[axis]).max(1e-4);
        let (sx, sy) = (scale(0), scale(1));
        Some(CurveGlyph { bbox, band: [sx, sy, -bbox[0] * sx, -bbox[1] * sy], start, nh: n, nv: n })
    }
}
