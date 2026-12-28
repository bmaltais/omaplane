//! One frame: the surfaces, their solid faces, the elements that cast shadows, and the ink on them.
use crate::app::{App, Neon, Target};
use crate::scene::*;
use crate::text::Shaped;
use crate::trials::Kind;

#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
pub struct Vertex {
    pos: [f32; 3],
    normal: [f32; 3],
    /// Object (for self-shadowing), material + surface * 256.
    meta: [u32; 2],
}
/// kind: 0 card, 1 well, 4 solid, 5 crease.
#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
pub struct Elem {
    rect: [f32; 4],
    rz: [f32; 4],
    id: [u32; 4],
}
/// See `ink.wgsl`.
#[repr(C)]
#[derive(Clone, Copy, Default, bytemuck::Pod, bytemuck::Zeroable)]
pub struct Ink {
    quad: [f32; 4],
    atlas: [f32; 4],
    size: [f32; 4],
    em: [f32; 4],
    band: [f32; 4],
    ids: [u32; 4],
    clip: [f32; 4],
    misc: [f32; 4],
}

/// A surface as the shaders need it; its local-to-clip matrix is made with the camera.
pub struct Sheet {
    pub surface: Surface,
    pub first: u32,
    pub count: u32,
    /// x0, y0, x1, y1 of its elements, and the highest of them.
    pub bounds: [f32; 4],
    pub top: f32,
    /// Object of the console, of a leaning panel.
    pub body: u32,
    /// There is a wedge under it (it leans), and a light tube on it.
    pub wedge: bool,
    pub tube: bool,
}

/// Where a piece of text is, so that its contrast can be measured in a picture.
pub struct Probe {
    pub surface: Surface,
    pub rect: [f32; 4],
    pub what: &'static str,
}

pub struct Frame {
    pub verts: Vec<Vertex>,
    pub elems: Vec<Elem>,
    pub inks: Vec<Ink>,
    pub sheets: Vec<Sheet>,
    pub probes: Vec<Probe>,
}

// colour tokens of `common.wgsl`
const INK: u32 = 0;
const MUTE: u32 = 1;
const ACCENT_TEXT: u32 = 2;
const POINTED: u32 = 4;
const LINE: u32 = 5;
const FILL: u32 = 6;
const ON_ACCENT: u32 = 13;
// materials of `surface.wgsl`
const M_CANVAS: u32 = 0;
const M_PANEL: u32 = 1;
const M_WELL: u32 = 2;
const M_KNOB: u32 = 3;
const M_RIM: u32 = 4;
const M_ACCENT: u32 = 5;
const M_TUBE: u32 = 6;
const HOLES: u32 = 16;

const UP: [f32; 3] = [0.0, 0.0, 1.0];
/// Width of the bevel along a console's outer edges.
const B: f32 = 2.5;
/// Raster sizes used when the camera is away from rest, as multiples of the text size.
const BUCKETS: [f32; 7] = [1.0, 1.25, 1.5, 2.0, 2.5, 3.0, 4.0];
const TEXT: f32 = 13.0;
const NO_CLIP: [f32; 4] = [-1e5, -1e5, 1e5, 1e5];

/// Points round a rounded rectangle with their outward directions.
fn outline(r: Rect, radius: f32) -> Vec<([f32; 2], [f32; 2])> {
    const N: usize = 12;
    let radius = radius.min(r.w * 0.5).min(r.h * 0.5).max(0.0);
    let mut out = Vec::with_capacity(4 * (N + 1));
    let corners = [(r.x + r.w - radius, r.y + radius, -90.0f32), (r.x + r.w - radius, r.y + r.h - radius, 0.0), (r.x + radius, r.y + r.h - radius, 90.0), (r.x + radius, r.y + radius, 180.0)];
    for (cx, cy, from) in corners {
        for k in 0..=N {
            let a = (from + k as f32 * 90.0 / N as f32).to_radians();
            out.push(([cx + radius * a.cos(), cy + radius * a.sin()], [a.cos(), a.sin()]));
        }
    }
    out
}

struct Mesh {
    verts: Vec<Vertex>,
    meta: [u32; 2],
}

impl Mesh {
    fn of(&mut self, surface: usize, obj: u32, material: u32) -> &mut Mesh {
        self.meta = [obj, material | (surface as u32) << 8];
        self
    }
    fn tri(&mut self, p: [[f32; 3]; 3], n: [[f32; 3]; 3]) {
        for (pos, normal) in p.into_iter().zip(n) {
            self.verts.push(Vertex { pos, normal, meta: self.meta });
        }
    }
    /// A flat four-cornered piece; `na` for the first two corners, `nb` for the other two.
    fn quad(&mut self, p: [[f32; 3]; 4], na: [f32; 3], nb: [f32; 3]) {
        self.tri([p[0], p[1], p[2]], [na, na, nb]);
        self.tri([p[0], p[2], p[3]], [na, nb, nb]);
    }
    /// A band between two outlines of the same shape: (outline, radius, z, how the normal leans out).
    fn strip(&mut self, a: (Rect, f32, f32, [f32; 2]), b: (Rect, f32, f32, [f32; 2])) {
        let (pa, pb) = (outline(a.0, a.1), outline(b.0, b.1));
        let at = |p: &([f32; 2], [f32; 2]), z: f32| [p.0[0], p.0[1], z];
        let nm = |p: &([f32; 2], [f32; 2]), n: [f32; 2]| [p.1[0] * n[0], p.1[1] * n[0], n[1]];
        for i in 0..pa.len() {
            let j = (i + 1) % pa.len();
            self.tri([at(&pa[i], a.2), at(&pa[j], a.2), at(&pb[i], b.2)], [nm(&pa[i], a.3), nm(&pa[j], a.3), nm(&pb[i], b.3)]);
            self.tri([at(&pb[i], b.2), at(&pa[j], a.2), at(&pb[j], b.2)], [nm(&pb[i], b.3), nm(&pa[j], a.3), nm(&pb[j], b.3)]);
        }
    }
    fn face(&mut self, r: Rect, radius: f32, z: f32) {
        let p = outline(r, radius);
        let (cx, cy) = r.centre();
        for i in 0..p.len() {
            let j = (i + 1) % p.len();
            self.tri([[cx, cy, z], [p[i].0[0], p[i].0[1], z], [p[j].0[0], p[j].0[1], z]], [UP; 3]);
        }
    }
    /// A hole in a face: rounded lip, wall, floor.
    fn well(&mut self, surface: usize, obj: u32, r: Rect, radius: f32, floor: f32) {
        const LIP: f32 = 1.5;
        let inward = [-1.0, 0.0];
        self.of(surface, obj, M_RIM).strip((r.grow(LIP), radius + LIP, 0.0, [0.0, 1.0]), (r, radius, -LIP, inward));
        self.of(surface, obj, M_WELL).strip((r, radius, -LIP, inward), (r, radius, floor, inward));
        self.face(r, radius, floor);
    }
    /// A raised thing from z = 0: wall, rounded edge, flat top.
    fn solid(&mut self, r: Rect, radius: f32, top: f32, bevel: f32) {
        let bevel = bevel.min(top);
        let out = [1.0, 0.0];
        let inner = (radius - bevel).max(1.0);
        self.strip((r, radius, 0.0, out), (r, radius, top - bevel, out));
        self.strip((r, radius, top - bevel, out), (r.grow(-bevel), inner, top, [0.25, 0.97]));
        self.face(r.grow(-bevel), inner, top);
    }
    /// A round bar along u, with its two ends closed.
    fn rod(&mut self, (u0, u1): (f32, f32), (v, h): (f32, f32), r: f32) {
        const N: usize = 16;
        let at = |i: usize| {
            let a = i as f32 / N as f32 * std::f32::consts::TAU;
            ([0.0, a.cos(), a.sin()], [v + r * a.cos(), h + r * a.sin()])
        };
        for i in 0..N {
            let ((na, a), (nb, b)) = (at(i), at(i + 1));
            self.quad([[u0, a[0], a[1]], [u1, a[0], a[1]], [u1, b[0], b[1]], [u0, b[0], b[1]]], na, nb);
            for (u, n) in [(u0, [-1.0, 0.0, 0.0]), (u1, [1.0, 0.0, 0.0])] {
                self.tri([[u, v, h], [u, a[0], a[1]], [u, b[0], b[1]]], [n; 3]);
            }
        }
    }
}

fn elem(kind: u32, obj: u32, r: Rect, radius: f32, z0: f32, z1: f32, strength: f32) -> Elem {
    let (cx, cy) = r.centre();
    Elem { rect: [cx, cy, r.w * 0.5, r.h * 0.5], rz: [radius, z0, z1, strength], id: [kind, obj, 0, 0] }
}

/// What ink lies on.
#[derive(Clone, Copy)]
struct On {
    surface: usize,
    z: f32,
    obj: u32,
    /// Text on a leaning surface is always drawn from curves.
    leaning: bool,
}

struct Painter<'a> {
    app: &'a mut App,
    inks: Vec<Ink>,
}

impl Painter<'_> {
    /// `em` and `band` are the shape's own numbers, by kind (see `ink.wgsl`).
    fn push(&mut self, on: On, kind: u32, quad: [f32; 4], (colour, extra): (u32, f32), (em, band): ([f32; 4], [f32; 4])) {
        self.inks.push(Ink { quad, em, band, ids: [0, 0, 0, kind | (on.surface as u32) << 8], clip: NO_CLIP, misc: [on.z, on.obj as f32, colour as f32, extra], ..Ink::default() });
    }
    fn rect(&mut self, on: On, r: Rect, radius: f32, colour: u32) {
        self.push(on, 5, r.corners(), (colour, radius), ([0.0; 4], [0.0; 4]));
    }
    /// A ring 2 px wide inside the edge of `r`.
    fn ring(&mut self, on: On, r: Rect, radius: f32, colour: u32) {
        self.push(on, 6, r.corners(), (colour, radius), ([0.0; 4], [0.0; 4]));
    }
    fn arc(&mut self, on: On, c: (f32, f32), radius: f32, width: f32, (from, to): (f32, f32), colour: u32) {
        self.push(on, 7, Rect::round(c, radius + width * 0.5 + 1.0).corners(), (colour, width), ([from, to, radius, 0.0], [0.0; 4]));
    }
    fn line(&mut self, on: On, a: (f32, f32), b: (f32, f32), width: f32, colour: u32) {
        let q = [a.0.min(b.0) - width, a.1.min(b.1) - width, a.0.max(b.0) + width, a.1.max(b.1) + width];
        self.push(on, 8, q, (colour, width * 0.5), ([a.0, a.1, b.0, b.1], [0.0; 4]));
    }
    fn triangle(&mut self, on: On, p: [(f32, f32); 3], colour: u32) {
        let lo = |v: [f32; 3]| v[0].min(v[1]).min(v[2]) - 1.0;
        let hi = |v: [f32; 3]| v[0].max(v[1]).max(v[2]) + 1.0;
        let (xs, ys) = (p.map(|q| q.0), p.map(|q| q.1));
        self.push(on, 9, [lo(xs), lo(ys), hi(xs), hi(ys)], (colour, 0.0), ([p[0].0, p[0].1, p[1].0, p[1].1], [p[2].0, p[2].1, 0.0, 0.0]));
    }
    /// The painted glow round a lit tube: no light of its own, not shaded.
    fn glow(&mut self, on: On, a: (f32, f32), b: (f32, f32), reach: f32) {
        let q = [a.0 - reach, a.1 - reach, b.0 + reach, b.1 + reach];
        self.push(on, 10, q, (0, reach), ([a.0, a.1, b.0, b.1], [0.0; 4]));
    }

    /// `x`, `baseline`: the pen. Each glyph becomes one quad that knows its bitmap or its outlines, or both
    /// while level text changes over. Returns the ink's bounds.
    fn glyphs(&mut self, on: On, s: &Shaped, size: f32, x: f32, baseline: f32, colour: u32) -> [f32; 4] {
        let app = &mut *self.app;
        let rest = app.camera.at_rest();
        let curve_share = if on.leaning { 1.0 } else { app.mix };
        let x_height = app.text.metrics().x * size;
        let stretch = x_height.round() / x_height;
        let mut all = [f32::MAX, f32::MAX, f32::MIN, f32::MIN];
        let join = |a: &mut [f32; 4], q: [f32; 4]| *a = [a[0].min(q[0]), a[1].min(q[1]), a[2].max(q[2]), a[3].max(q[3])];
        for g in &s.glyphs {
            let (px, py) = (x + g.x, baseline + g.y);
            let colour_face = app.text.faces[g.face as usize].colour;
            let mut ink = Ink { clip: NO_CLIP, misc: [on.z, on.obj as f32, colour as f32, 0.0], ..Ink::default() };
            let mut quad = [f32::MAX, f32::MAX, f32::MIN, f32::MIN];
            let mut has_bitmap = false;
            let mut kind = 0;
            if curve_share < 1.0 || colour_face {
                // at rest: hinted, on whole rows, at quarter-pixel positions
                let hinted = !colour_face;
                let (bucket, bin, pen) = if hinted {
                    let q = (px * 4.0).round() * 0.25;
                    (1.0, ((q - q.floor()) * 4.0) as u8, (q.floor(), py.round()))
                } else {
                    let zoom = app.camera.zoom;
                    (BUCKETS.into_iter().find(|&b| b >= zoom - 1e-3).unwrap_or(4.0), 0, (px, py))
                };
                if let Some(a) = app.atlas.get(&app.text.faces, g.face, g.id, size * bucket, bin, hinted) {
                    let (x0, y0) = (pen.0 + a.left as f32 / bucket, pen.1 - a.top as f32 / bucket);
                    ink.atlas = [x0, y0, a.x as f32, a.y as f32];
                    ink.size = [a.w as f32, a.h as f32, bucket, curve_share];
                    kind = if a.colour { 4 } else if rest { 0 } else { 1 };
                    join(&mut quad, [x0, y0, x0 + a.w as f32 / bucket, y0 + a.h as f32 / bucket]);
                    has_bitmap = true;
                }
            }
            if curve_share > 0.0
                && kind != 4
                && let Some(c) = app.curves.get(&app.text.faces, g.face, g.id)
            {
                let (sx, sy) = (size, size * stretch);
                ink.em = [px, py, sx, sy];
                ink.band = c.band;
                ink.ids = [c.start, c.nh, c.nv, 0];
                kind = if has_bitmap { 3 } else { 2 };
                ink.size[3] = curve_share;
                join(&mut quad, [px + c.bbox[0] * sx, py - c.bbox[3] * sy, px + c.bbox[2] * sx, py - c.bbox[1] * sy]);
            }
            if quad[0] > quad[2] {
                continue;
            }
            ink.ids[3] = kind | (on.surface as u32) << 8;
            ink.quad = quad;
            join(&mut all, quad);
            self.inks.push(ink);
        }
        all
    }

    fn text(&mut self, on: On, text: &str, size: f32, weight: u16, at: (f32, f32), colour: u32) -> [f32; 4] {
        let s = self.app.text.line(text, size, weight, 1e4);
        self.glyphs(on, &s, size, at.0, at.1, colour)
    }
    /// Centred on `mid`, starting on a whole pixel.
    fn centred(&mut self, on: On, text: &str, size: f32, weight: u16, (mid, baseline): (f32, f32), colour: u32) -> [f32; 4] {
        let s = self.app.text.line(text, size, weight, 1e4);
        self.glyphs(on, &s, size, (mid - s.width * 0.5).round(), baseline, colour)
    }
    /// The same with figures of one width.
    fn figures(&mut self, on: On, text: &str, (mid, baseline): (f32, f32), colour: u32) -> [f32; 4] {
        let s = self.app.text.number(text, TEXT);
        self.glyphs(on, &s, TEXT, (mid - s.width * 0.5).round(), baseline, colour)
    }
}

/// Everything being collected.
struct Page<'a> {
    mesh: Mesh,
    elems: Vec<Elem>,
    sheets: Vec<Sheet>,
    probes: Vec<Probe>,
    paint: Painter<'a>,
    /// The last object number given out.
    obj: u32,
}

impl Page<'_> {
    fn object(&mut self) -> u32 {
        self.obj += 1;
        self.obj
    }
    /// Gives the elements added since `first` to the sheet `s`.
    fn close(&mut self, s: usize, first: usize) {
        let mut b = [f32::MAX, f32::MAX, f32::MIN, f32::MIN];
        let mut top = 0.0f32;
        for e in &self.elems[first..] {
            let [cx, cy, hx, hy] = e.rect;
            b = [b[0].min(cx - hx), b[1].min(cy - hy), b[2].max(cx + hx), b[3].max(cy + hy)];
            top = top.max(e.rz[2]);
        }
        let sheet = &mut self.sheets[s];
        (sheet.first, sheet.count, sheet.bounds, sheet.top) = (first as u32, (self.elems.len() - first) as u32, b, top);
    }
    fn probe(&mut self, console: usize, s: usize, rect: [f32; 4], what: &'static str) {
        if console == 0 {
            self.probes.push(Probe { surface: self.sheets[s].surface, rect, what });
        }
    }

    /// A raised thing with its shadow: returns its object.
    fn solid(&mut self, s: usize, r: Rect, radius: f32, top: f32, bevel: f32, material: u32) -> u32 {
        let obj = self.object();
        self.mesh.of(s, obj, material).solid(r, radius, top, bevel);
        self.elems.push(elem(4, obj, r, radius, 0.0, top, 0.0));
        obj
    }

    fn well(&mut self, s: usize, body: u32, r: Rect, radius: f32) {
        let obj = self.object();
        self.mesh.well(s, body, r, radius, WELL_Z);
        self.elems.push(elem(1, obj, r, radius, WELL_Z, 0.0, 0.0));
    }

    /// A key of the level panel; returns where its lettering goes.
    fn key(&mut self, s: usize, r: Rect, t: Target, on: bool) -> On {
        let down = self.paint.app.pressed == Some(t);
        let h = if down { 2.0 } else if on { 3.0 } else { KEY_H };
        let obj = self.solid(s, r, 9.0, h, 3.0, if on { M_ACCENT } else { M_KNOB });
        let face = On { surface: s, z: h + 0.05, obj, leaning: false };
        if self.paint.app.hover == Some(t) && !on {
            self.paint.rect(face, r.grow(-3.0), 6.0, POINTED);
        }
        face
    }

    fn console(&mut self, i: usize, c: Console) {
        let body = 10 + i as u32;
        let (front, back) = (c.front(), c.back());
        let (fs, bs) = (self.sheets.len(), self.sheets.len() + 1);
        let lit = self.paint.app.neon != Neon::Off;
        for (surface, wedge, tube) in [(front, false, false), (back, c.angle > 0.0, lit)] {
            self.sheets.push(Sheet { surface, first: 0, count: 0, bounds: [0.0; 4], top: 0.0, body, wedge, tube });
        }
        let (sin, cos) = c.angle.sin_cos();

        // the two faces with their bevelled outer edges
        let (w, f, l) = (WIDTH, FRONT, BACK);
        let (left, right, towards, away) = ([-1.0, 0.0, 0.0], [1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, -1.0, 0.0]);
        let m = self.mesh.of(fs, body, M_PANEL);
        m.quad([[B, 0.0, 0.0], [w - B, 0.0, 0.0], [w - B, f - B, 0.0], [B, f - B, 0.0]], UP, UP);
        m.quad([[B, 0.0, 0.0], [B, f - B, 0.0], [0.0, f, -B], [0.0, 0.0, -B]], UP, left);
        m.quad([[w - B, f - B, 0.0], [w - B, 0.0, 0.0], [w, 0.0, -B], [w, f, -B]], UP, right);
        m.quad([[B, f - B, 0.0], [w - B, f - B, 0.0], [w, f, -B], [0.0, f, -B]], UP, towards);
        let m = self.mesh.of(bs, body, M_PANEL | HOLES);
        m.quad([[B, B, 0.0], [w - B, B, 0.0], [w - B, l, 0.0], [B, l, 0.0]], UP, UP);
        let m = self.mesh.of(bs, body, M_PANEL);
        m.quad([[B, B, 0.0], [B, l, 0.0], [0.0, l, -B], [0.0, 0.0, -B]], UP, left);
        m.quad([[w - B, l, 0.0], [w - B, B, 0.0], [w, 0.0, -B], [w, l, -B]], UP, right);
        m.quad([[w - B, B, 0.0], [B, B, 0.0], [0.0, 0.0, -B], [w, 0.0, -B]], UP, away);

        // the sides of the whole console, down to the canvas
        let down = |p: [f32; 3]| [p[0], p[1], CANVAS_Z];
        let m = self.mesh.of(0, body, M_PANEL);
        for (x, n) in [(0.0, left), (w, right)] {
            let (a, b) = (back.world([x, 0.0, -B]), back.world([x, l, -B]));
            m.quad([a, b, down(b), down(a)], n, n);
            let (a, b) = (front.world([x, 0.0, -B]), front.world([x, f, -B]));
            m.quad([a, b, down(b), down(a)], n, n);
        }
        let (a, b) = (back.world([0.0, 0.0, -B]), back.world([w, 0.0, -B]));
        m.quad([a, b, down(b), down(a)], away, away);
        let (a, b) = (front.world([0.0, f, -B]), front.world([w, f, -B]));
        m.quad([a, b, down(b), down(a)], towards, towards);

        self.front_panel(i, fs, body, Rect::new(0.0, -l * cos, w, l * cos + f), 0.5 * sin);
        self.back_panel(i, bs, body, 0.5 * sin);
    }

    fn front_panel(&mut self, console: usize, s: usize, body: u32, footprint: Rect, crease: f32) {
        let first = self.elems.len();
        self.elems.push(elem(0, body, footprint, 0.0, CANVAS_Z, 0.0, 0.0));
        self.elems.push(elem(5, body, Rect::new(0.0, 0.0, WIDTH, 0.0), 0.0, 0.0, 0.0, crease));
        let level = On { surface: s, z: 0.05, obj: body, leaning: false };
        let cap = self.paint.app.text.metrics().cap * TEXT;
        let baseline = |r: Rect| (r.y + (r.h + cap) * 0.5).round();
        for i in 0..STRIPS {
            let r = mute_key(i);
            let on = self.paint.app.mute[i];
            let face = self.key(s, r, Target::Mute(i), on);
            let at = (r.centre().0, baseline(r));
            let rect = self.paint.centred(face, if on { "Muted" } else { "Mute" }, TEXT, if on { 700 } else { 400 }, at, if on { ON_ACCENT } else { INK });
            if on {
                self.probe(console, s, rect, "muted key");
            }
        }
        for k in 0..3 {
            let r = transport_key(k);
            let face = self.key(s, r, Target::Transport(k), false);
            let (x, y) = r.centre();
            let playing = self.paint.app.playing;
            let p = &mut self.paint;
            match k {
                0 => {
                    p.rect(face, Rect::new(x - 8.0, y - 6.0, 2.0, 12.0), 0.0, INK);
                    p.triangle(face, [(x - 6.0, y), (x + 1.0, y - 6.0), (x + 1.0, y + 6.0)], INK);
                    p.triangle(face, [(x + 1.0, y), (x + 8.0, y - 6.0), (x + 8.0, y + 6.0)], INK);
                }
                1 if playing => {
                    p.rect(face, Rect::new(x - 5.0, y - 6.0, 4.0, 12.0), 1.0, INK);
                    p.rect(face, Rect::new(x + 2.0, y - 6.0, 4.0, 12.0), 1.0, INK);
                }
                1 => p.triangle(face, [(x - 4.0, y - 7.0), (x + 7.0, y), (x - 4.0, y + 7.0)], INK),
                _ => {
                    p.triangle(face, [(x - 8.0, y - 6.0), (x - 1.0, y), (x - 8.0, y + 6.0)], INK);
                    p.triangle(face, [(x - 1.0, y - 6.0), (x + 6.0, y), (x - 1.0, y + 6.0)], INK);
                    p.rect(face, Rect::new(x + 6.0, y - 6.0, 2.0, 12.0), 0.0, INK);
                }
            }
        }
        if self.paint.app.trial.as_ref().is_some_and(|t| t.kind == Kind::Set) {
            let r = done_key();
            let face = self.key(s, r, Target::Done, false);
            self.paint.centred(face, "Done", TEXT, 700, (r.centre().0, baseline(r)), INK);
        }
        let rect = self.paint.text(level, "Level text, 13 px: Browser Music Speakers Microphone 0123456789 %", TEXT, 400, (20.0, LINE_V), INK);
        self.probe(console, s, rect, "level line");
        self.focus_ring(level, false);
        self.close(s, first);
    }

    fn back_panel(&mut self, console: usize, s: usize, body: u32, crease: f32) {
        let first = self.elems.len();
        self.elems.push(elem(5, body, Rect::new(0.0, BACK, WIDTH, 0.0), 0.0, 0.0, 0.0, crease));
        let on = On { surface: s, z: 0.05, obj: body, leaning: self.sheets[s].surface.angle > 0.0 };
        let floor = On { z: FILL_Z, ..on };
        if self.sheets[s].tube {
            self.tube(s, body, on);
        }
        for i in 0..STRIPS {
            let app = &*self.paint.app;
            let (volume, muted, level, controls) = (app.volume[i], app.mute[i], app.level(i), app.controls);
            let hidden = app.trial.as_ref().is_some_and(|t| t.kind == Kind::Read);
            let lit = if muted { MUTE } else { FILL };
            let mid = strip_mid(i);
            let rect = self.paint.centred(on, NAMES[i], TEXT, 600, (mid, LABEL_V), INK);
            self.probe(console, s, rect, "label");
            if !hidden {
                let rect = self.paint.figures(on, &format!("{volume} %"), (mid, VALUE_V), INK);
                self.probe(console, s, rect, "value");
            }
            if self.paint.app.probe_bottom {
                let rect = self.paint.figures(on, "Ab 72", (strip_u(i) + 30.0, BACK - 8.0), INK);
                self.probe(console, s, rect, "bottom");
            }
            if controls.dials() {
                let c = dial_centre(i);
                let angle = SWEEP.0 + (SWEEP.1 - SWEEP.0) * volume as f32 / 100.0;
                self.paint.arc(on, c, ARC_R, 4.0, SWEEP, LINE);
                if volume > 0 {
                    self.paint.arc(on, c, ARC_R, 4.0, (SWEEP.0, angle), lit);
                }
                let obj = self.solid(s, Rect::round(c, DIAL_R), DIAL_R, DIAL_H, 4.0, M_KNOB);
                let top = On { z: DIAL_H + 0.05, obj, ..on };
                let at = |r: f32| (c.0 + r * angle.cos(), c.1 + r * angle.sin());
                self.paint.line(top, at(9.0), at(DIAL_R - 6.0), 4.0, lit);
            }
            if controls.sliders() {
                let g = groove(i);
                self.well(s, body, g, 5.0);
                let k = knob(i, volume);
                let v = knob_v(volume);
                self.paint.rect(floor, Rect::new(g.x + 2.0, v, g.w - 4.0, (g.y + g.h - 2.0 - v).max(0.0)), 3.0, lit);
                for t in 0..=4 {
                    let y = knob_v(t * 25);
                    self.paint.rect(on, Rect::new(g.x - 22.0, y, if t % 2 == 0 { 9.0 } else { 6.0 }, 1.0), 0.0, MUTE);
                }
                let obj = self.solid(s, k, 5.0, KNOB_H, 3.0, M_KNOB);
                let top = On { z: KNOB_H + 0.05, obj, ..on };
                self.paint.rect(top, Rect::new(k.x + 6.0, v - 1.0, k.w - 12.0, 2.0), 1.0, lit);
            }
            let mt = meter(i);
            self.well(s, body, mt, 3.0);
            let h = ((mt.h - 4.0) * level).round();
            if h > 0.0 {
                self.paint.rect(floor, Rect::new(mt.x + 2.0, mt.y + mt.h - 2.0 - h, mt.w - 4.0, h), 1.5, FILL);
            }
        }
        self.focus_ring(on, true);
        self.close(s, first);
    }

    /// The light tube held just proud of the far edge, on two brackets, with its painted glow.
    fn tube(&mut self, s: usize, body: u32, on: On) {
        let (u0, u1) = (TUBE_U, WIDTH - TUBE_U);
        for u in [u0 - 6.0, u1] {
            self.solid(s, Rect::new(u, TUBE_V - 4.0, 6.0, 8.0), 2.0, TUBE_H + 2.0, 1.5, M_KNOB);
        }
        // no element for the tube itself: its sun shadow fell across the labels
        self.mesh.of(s, body, M_TUBE).rod((u0, u1), (TUBE_V, TUBE_H), TUBE_R);
        self.paint.glow(On { z: TUBE_H, ..on }, (u0, TUBE_V), (u1, TUBE_V), 14.0);
    }

    /// Exactly one: round the control last used.
    fn focus_ring(&mut self, on: On, leaning_panel: bool) {
        let app = &*self.paint.app;
        let (controls, focus) = (app.controls, app.focus);
        match focus {
            Target::Dial(i) if leaning_panel && controls.dials() => self.paint.arc(on, dial_centre(i), ARC_R + 6.0, 2.0, (0.0, std::f32::consts::TAU), ACCENT_TEXT),
            Target::Slider(i) if leaning_panel && controls.sliders() => self.paint.ring(on, slider_area(i), 9.0, ACCENT_TEXT),
            Target::Mute(i) if !leaning_panel => self.paint.ring(on, mute_key(i).grow(4.0), 13.0, ACCENT_TEXT),
            Target::Transport(k) if !leaning_panel => self.paint.ring(on, transport_key(k).grow(4.0), 13.0, ACCENT_TEXT),
            _ => {}
        }
    }

    /// Words on the canvas: what to do, how it went, the keys.
    fn words(&mut self) {
        let (w, h) = self.paint.app.win;
        let on = On { surface: 0, z: 0.05, obj: 0, leaning: false };
        let app = &*self.paint.app;
        let status = format!(
            "angle {}\u{b0}   light {}   neon {}   {}   {}   dial drag {}   eye {} px{}   H keys",
            app.angle,
            app.light.name(),
            app.neon.name(),
            if app.night { "night" } else { "day" },
            app.place_name(),
            if app.updown { "up and down" } else { "round the dial" },
            app.camera.eye,
            if app.frozen { "   frozen" } else { "" },
        );
        let prompt = app.trial.as_ref().map(|t| t.prompt());
        let results = app.results.clone();
        let help = app.help && app.count <= 2;
        self.paint.text(on, &status, TEXT, 600, (16.0, 24.0), MUTE);
        if let Some(p) = prompt {
            self.paint.centred(on, &p, 22.0, 600, ((w * 0.5).floor(), 70.0), INK);
        }
        for (i, line) in results.iter().enumerate() {
            self.paint.centred(on, line, 18.0, 600, ((w * 0.5).floor(), 60.0 + 26.0 * i as f32), INK);
        }
        if help {
            for (i, line) in HELP.iter().enumerate() {
                self.paint.text(on, line, TEXT, 400, (16.0, h - 16.0 - 18.0 * (HELP.len() - 1 - i) as f32), MUTE);
            }
        }
    }
}

const HELP: [&str; 3] = [
    "1-6 angle 0 10 15 20 30 40   T light   M neon   N night   Q W E left middle right   drag canvas, arrows: move   C consoles 1 2 4 6",
    "V both, dial, slider   D dial drag   [ ] eye distance   P freeze meters   Space lean camera   I K tilt   O L zoom   0 rest",
    "R trial: set a value   F trial: click the loudest   Esc leave   wheel: 1 step   Tab focus   + - change",
];

pub fn build(app: &mut App) -> Frame {
    let consoles = app.consoles();
    let (w, h) = app.win;
    let level = Surface { origin: [0.0; 3], angle: 0.0 };
    let canvas = Sheet { surface: level, first: 0, count: 0, bounds: [0.0; 4], top: 0.0, body: 0, wedge: false, tube: false };
    let mut page = Page { mesh: Mesh { verts: Vec::new(), meta: [0; 2] }, elems: Vec::new(), sheets: vec![canvas], probes: Vec::new(), paint: Painter { app, inks: Vec::new() }, obj: 100 };
    page.mesh.of(0, 0, M_CANVAS).face(Rect::new(-500.0, -500.0, w + 1000.0, h + 1000.0), 0.0, CANVAS_Z);
    for (i, c) in consoles.into_iter().enumerate() {
        page.console(i, c);
    }
    page.words();
    Frame { verts: page.mesh.verts, elems: page.elems, inks: page.paint.inks, sheets: page.sheets, probes: page.probes }
}
