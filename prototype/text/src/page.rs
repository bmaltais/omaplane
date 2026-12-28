//! One frame of the page: solid faces, the elements that cast shadows, and the ink on them.
use crate::app::{App, Focus, MODES};
use crate::camera::Camera;
use crate::text::{FAMILIES, Shaped};

#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
pub struct Vertex {
    pos: [f32; 3],
    normal: [f32; 3],
    meta: [u32; 2],
}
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

pub struct Frame {
    pub verts: Vec<Vertex>,
    pub elems: Vec<Elem>,
    pub inks: Vec<Ink>,
}

#[derive(Clone, Copy)]
pub struct Rect {
    pub x: f32,
    pub y: f32,
    pub w: f32,
    pub h: f32,
}
impl Rect {
    pub fn has(&self, p: (f32, f32)) -> bool {
        p.0 >= self.x && p.0 < self.x + self.w && p.1 >= self.y && p.1 < self.y + self.h
    }
    fn grow(&self, d: f32) -> Rect {
        Rect { x: self.x - d, y: self.y - d, w: self.w + 2.0 * d, h: self.h + 2.0 * d }
    }
    fn corners(&self) -> [f32; 4] {
        [self.x, self.y, self.x + self.w, self.y + self.h]
    }
}

pub struct Geometry {
    pub panel: Rect,
    pub field: Rect,
    pub header: Rect,
    pub list: Rect,
    pub groove: Rect,
}

const HELP: f32 = 70.0;
pub fn geometry(win: (f32, f32), row_h: f32) -> Geometry {
    let w = (win.0 - 32.0).clamp(520.0, 800.0);
    let panel = Rect { x: ((win.0 - w) * 0.5).floor(), y: 32.0, w, h: (win.1 - 64.0).max(300.0) };
    let field = Rect { x: panel.x + 20.0, y: panel.y + 46.0, w: 320.0, h: 30.0 };
    let header = Rect { x: panel.x + 8.0, y: field.y + field.h + 12.0, w: panel.w - 34.0, h: row_h };
    let top = header.y + header.h + 2.0;
    let list = Rect { x: header.x, y: top, w: header.w, h: (panel.y + panel.h - HELP - top).max(row_h) };
    let groove = Rect { x: panel.x + panel.w - 20.0, y: list.y, w: 10.0, h: list.h };
    Geometry { panel, field, header, list, groove }
}

// objects, for self-shadowing; materials of `surface.wgsl`
const PANEL: u32 = 0;
/// Right edges of the PID, CPU, memory and GPU memory columns.
pub fn columns(list: Rect) -> [f32; 4] {
    let gpu = list.x + list.w - 12.0;
    let mem = gpu - 104.0;
    let cpu = mem - 96.0;
    [cpu - 76.0, cpu, mem, gpu]
}
const KNOB: u32 = 1;
const CANVAS: u32 = 9;
const M_CANVAS: u32 = 0;
const M_PANEL: u32 = 1;
const M_WELL: u32 = 2;
const M_KNOB: u32 = 3;
const M_RIM: u32 = 4;
const HOLES: u32 = 16;

const CANVAS_Z: f32 = -10.0;
const FIELD_Z: f32 = -4.0;
const GROOVE_Z: f32 = -4.0;

/// Points round a rounded rectangle with their outward directions.
fn outline(r: Rect, radius: f32) -> Vec<([f32; 2], [f32; 2])> {
    let radius = radius.min(r.w * 0.5).min(r.h * 0.5).max(0.0);
    let mut out = Vec::with_capacity(36);
    let corners = [(r.x + r.w - radius, r.y + radius, -90.0f32), (r.x + r.w - radius, r.y + r.h - radius, 0.0), (r.x + radius, r.y + r.h - radius, 90.0), (r.x + radius, r.y + radius, 180.0)];
    for (cx, cy, from) in corners {
        for k in 0..=8 {
            let a = (from + k as f32 * 11.25).to_radians();
            out.push(([cx + radius * a.cos(), cy + radius * a.sin()], [a.cos(), a.sin()]));
        }
    }
    out
}

/// A band between two outlines of the same shape: (outline, z, how far the normal leans out).
fn strip(v: &mut Vec<Vertex>, a: (Rect, f32, f32, [f32; 2]), b: (Rect, f32, f32, [f32; 2]), meta: [u32; 2]) {
    let (pa, pb) = (outline(a.0, a.1), outline(b.0, b.1));
    let vert = |p: &([f32; 2], [f32; 2]), z: f32, n: [f32; 2]| Vertex { pos: [p.0[0], p.0[1], z], normal: [p.1[0] * n[0], p.1[1] * n[0], n[1]], meta };
    for i in 0..pa.len() {
        let j = (i + 1) % pa.len();
        let (a0, a1) = (vert(&pa[i], a.2, a.3), vert(&pa[j], a.2, a.3));
        let (b0, b1) = (vert(&pb[i], b.2, b.3), vert(&pb[j], b.2, b.3));
        v.extend_from_slice(&[a0, a1, b0, b0, a1, b1]);
    }
}
fn face(v: &mut Vec<Vertex>, r: Rect, radius: f32, z: f32, meta: [u32; 2]) {
    let p = outline(r, radius);
    let vert = |x: f32, y: f32| Vertex { pos: [x, y, z], normal: [0.0, 0.0, 1.0], meta };
    for i in 0..p.len() {
        let j = (i + 1) % p.len();
        v.extend_from_slice(&[vert(r.x + r.w * 0.5, r.y + r.h * 0.5), vert(p[i].0[0], p[i].0[1]), vert(p[j].0[0], p[j].0[1])]);
    }
}
/// A hole in the panel: rounded lip, wall, floor.
fn well(v: &mut Vec<Vertex>, r: Rect, radius: f32, floor: f32, rim: u32) {
    const LIP: f32 = 1.5;
    let (up, inward) = ([0.0, 1.0], [-1.0, 0.0]);
    strip(v, (r.grow(LIP), radius + LIP, 0.0, up), (r, radius, -LIP, inward), [PANEL, rim]);
    strip(v, (r, radius, -LIP, inward), (r, radius, floor, inward), [PANEL, M_WELL]);
    face(v, r, radius, floor, [PANEL, M_WELL]);
}
fn elem(kind: u32, obj: u32, r: Rect, radius: f32, z0: f32, z1: f32) -> Elem {
    Elem { rect: [r.x + r.w * 0.5, r.y + r.h * 0.5, r.w * 0.5, r.h * 0.5], rz: [radius, z0, z1, 0.0], id: [kind, obj, 0, 0] }
}

// colour tokens of `common.wgsl`
const INK: u32 = 0;
const MUTE: u32 = 1;
const ACCENT: u32 = 2;
const CURRENT: u32 = 3;
const POINTED: u32 = 4;
const LINE: u32 = 5;
const FILL: u32 = 6;
const SELECTION: u32 = 8;

const EVERYWHERE: [f32; 4] = [-1e5, -1e5, 1e5, 1e5];
/// Raster sizes used when the camera is away from rest, as multiples of the text size.
const BUCKETS: [f32; 7] = [1.0, 1.25, 1.5, 2.0, 2.5, 3.0, 4.0];

struct Painter<'a> {
    app: &'a mut App,
    cam: Camera,
    inks: Vec<Ink>,
    z: f32,
    clip: [f32; 4],
}

impl Painter<'_> {
    fn rect(&mut self, r: Rect, radius: f32, colour: u32, ring: bool) {
        self.inks.push(Ink { quad: r.corners(), ids: [0, 0, 0, if ring { 6 } else { 5 }], clip: self.clip, misc: [self.z, PANEL as f32, colour as f32, radius], ..Ink::default() });
    }

    /// `x`, `baseline`: the pen, on the face. Each glyph becomes one quad that knows both its bitmap and its
    /// outlines, as far as the mode needs them.
    fn text(&mut self, s: &Shaped, size: f32, x: f32, baseline: f32, colour: u32) {
        let app = &mut *self.app;
        let rest = self.cam.at_rest();
        let curve_share = match app.mode {
            0 => 0.0,
            1 => 1.0,
            _ => app.mix,
        };
        let x_height = app.text.metrics().x * size;
        let stretch = if app.snap { x_height.round() / x_height } else { 1.0 };
        for g in &s.glyphs {
            let (px, py) = (x + g.x, baseline + g.y);
            let face = &app.text.faces[g.face as usize];
            let colour_face = face.colour;
            let mut ink = Ink { clip: self.clip, misc: [self.z, PANEL as f32, colour as f32, 0.0], ..Ink::default() };
            let mut quad = [f32::MAX, f32::MAX, f32::MIN, f32::MIN];
            let mut join = |q: [f32; 4]| quad = [quad[0].min(q[0]), quad[1].min(q[1]), quad[2].max(q[2]), quad[3].max(q[3])];
            let mut has_bitmap = false;
            let mut emoji = false;
            if curve_share < 1.0 || colour_face {
                // at rest (and for mixed mode's half): hinted, on whole rows, at quarter-pixel positions
                let hinted = rest || (app.mode == 2 && !colour_face);
                let (bucket, bin, pen) = if hinted {
                    let q = (px * 4.0).round() * 0.25;
                    (1.0, ((q - q.floor()) * 4.0) as u8, (q.floor(), py.round()))
                } else {
                    let zoom = self.cam.zoom;
                    (BUCKETS.into_iter().find(|&b| b >= zoom - 1e-3).unwrap_or(4.0), 0, (px, py))
                };
                if let Some(a) = app.atlas.get(&app.text.faces, g.face, g.id, size * bucket, bin, hinted) {
                    let (x0, y0) = (pen.0 + a.left as f32 / bucket, pen.1 - a.top as f32 / bucket);
                    ink.atlas = [x0, y0, a.x as f32, a.y as f32];
                    ink.size = [a.w as f32, a.h as f32, bucket, curve_share];
                    ink.ids[3] = if a.colour { 4 } else if rest { 0 } else { 1 };
                    join([x0, y0, x0 + a.w as f32 / bucket, y0 + a.h as f32 / bucket]);
                    has_bitmap = true;
                    emoji = a.colour;
                }
            }
            if curve_share > 0.0
                && !emoji
                && let Some(c) = app.curves.get(&app.text.faces, g.face, g.id)
            {
                let (sx, sy) = (size, size * stretch);
                ink.em = [px, py, sx, sy];
                ink.band = c.band;
                ink.ids = [c.start, c.nh, c.nv, if has_bitmap { 3 } else { 2 }];
                ink.size[3] = curve_share;
                join([px + c.bbox[0] * sx, py - c.bbox[3] * sy, px + c.bbox[2] * sx, py - c.bbox[1] * sy]);
            }
            if quad[0] > quad[2] {
                continue;
            }
            ink.quad = quad;
            self.inks.push(ink);
        }
    }

    fn label(&mut self, text: &str, size: f32, weight: u16, (x, baseline): (f32, f32), colour: u32, max: f32) {
        let s = self.app.text.line(text, size, weight, max);
        self.text(&s, size, x, baseline, colour);
    }
    fn right(&mut self, text: &str, size: f32, x: f32, baseline: f32, colour: u32) {
        let s = self.app.text.number(text, size);
        self.text(&s, size, (x - s.width).floor(), baseline, colour);
    }
}

pub fn memory(kib: u64) -> String {
    let mib = kib as f64 / 1024.0;
    if kib == 0 { "\u{2014}".into() } else if mib >= 1024.0 { format!("{:.2} GB", mib / 1024.0) } else { format!("{mib:.1} MB") }
}

pub fn build(app: &mut App) -> Frame {
    let geo = geometry(app.win, app.row_h());
    let Geometry { panel, field, header, list, groove } = geo;
    let size = app.size;
    let row_h = app.row_h();
    let cap = app.text.metrics().cap * size;
    let base = |top: f32, h: f32| (top + (h + cap) * 0.5).round();
    let scroll = app.list.scroll.round();
    let (ty, tl) = app.list.thumb(groove.h);
    let knob = Rect { x: groove.x + 1.0, y: groove.y + ty.round(), w: groove.w - 2.0, h: tl.round() };

    // faces
    let mut verts = Vec::new();
    let c = (app.win.0 * 0.5, app.win.1 * 0.5);
    face(&mut verts, Rect { x: c.0 - 2600.0, y: c.1 - 2600.0, w: 5200.0, h: 5200.0 }, 0.0, CANVAS_Z, [CANVAS, M_CANVAS]);
    const R: f32 = 12.0;
    const B: f32 = 3.0;
    face(&mut verts, panel.grow(-B), R - B, 0.0, [PANEL, M_PANEL | HOLES]);
    let out = [1.0, 0.0];
    strip(&mut verts, (panel.grow(-B), R - B, 0.0, [0.0, 1.0]), (panel, R, -B, out), [PANEL, M_PANEL]);
    strip(&mut verts, (panel, R, -B, out), (panel, R, CANVAS_Z, out), [PANEL, M_PANEL]);
    well(&mut verts, field, 8.0, FIELD_Z, M_RIM);
    well(&mut verts, groove, 5.0, GROOVE_Z, M_WELL);
    strip(&mut verts, (knob.grow(-1.5), 2.5, 1.0, [0.0, 1.0]), (knob, 4.0, -0.5, out), [KNOB, M_KNOB]);
    strip(&mut verts, (knob, 4.0, -0.5, out), (knob, 4.0, GROOVE_Z, out), [KNOB, M_KNOB]);
    face(&mut verts, knob.grow(-1.5), 2.5, 1.0, [KNOB, M_KNOB]);

    let elems = vec![
        elem(0, PANEL, panel, R, CANVAS_Z, 0.0),
        elem(1, 20, field, 8.0, FIELD_Z, 0.0),
        elem(1, 21, groove, 5.0, GROOVE_Z, 0.0),
        elem(4, KNOB, knob, 4.0, GROOVE_Z, 1.0),
    ];

    // ink
    let cam = app.camera;
    let mut p = Painter { app, cam, inks: Vec::new(), z: 0.05, clip: EVERYWHERE };
    p.label("Processes", 18.0, 600, (panel.x + 20.0, panel.y + 30.0), INK, 1e4);
    let mode = p.app.mode;
    let status = format!(
        "{}  {}{}   \u{b7}   {} px   \u{b7}   {}   \u{b7}   {}{}",
        mode + 1,
        MODES[mode],
        if mode == 1 && !p.app.snap { " (x-height not snapped)" } else { "" },
        size,
        FAMILIES[p.app.text.family],
        if p.app.night { "night" } else { "day" },
        if p.app.paused { "   \u{b7}   frozen" } else { "" },
    );
    let s = p.app.text.line(&status, 13.0, 600, 1e4);
    p.text(&s, 13.0, (panel.x + panel.w - 20.0 - s.width).floor(), panel.y + 30.0, ACCENT);

    // the field
    let focused = p.app.focus == Focus::Field;
    let count = format!("{} of {}", p.app.list.shown.len(), p.app.list.rows.len());
    p.label(&count, size, 400, (field.x + field.w + 16.0, base(field.y, field.h)), MUTE, 1e4);
    {
        p.z = FIELD_Z + 0.05;
        let inner = Rect { x: field.x + 10.0, y: field.y + 1.0, w: field.w - 20.0, h: field.h - 2.0 };
        p.clip = inner.grow(1.0).corners();
        let app = &mut *p.app;
        let layout = app.field.editor.layout(&mut app.text.font_cx, &mut app.text.layout_cx).clone();
        let empty = app.field.editor.raw_text().is_empty();
        let preedit = app.field.editor.raw_compose().is_some();
        let selection = app.field.editor.selection_geometry();
        let caret = app.field.editor.cursor_geometry(1.0);
        let caret_x = caret.map_or(0.0, |c| c.x0 as f32);
        // keep the caret in view
        let full = layout.full_width();
        app.field.scroll = app.field.scroll.clamp(caret_x - inner.w + 2.0, caret_x).min((full - inner.w + 2.0).max(0.0)).max(0.0);
        let x = inner.x - app.field.scroll.round();
        let baseline = base(field.y, field.h);
        let line_base = layout.lines().next().map_or(0.0, |l| l.metrics().baseline);
        let top = baseline - line_base.round();
        let glyphs = app.text.glyphs(&layout);
        if focused {
            for (b, _) in selection {
                p.rect(Rect { x: x + b.x0 as f32, y: top + b.y0 as f32, w: (b.x1 - b.x0) as f32, h: (b.y1 - b.y0) as f32 }, 1.0, SELECTION, false);
            }
        }
        if empty && !preedit {
            p.label("Filter by name or PID", size, 400, (x, baseline), MUTE, inner.w);
        }
        if preedit && let Some(r) = p.app.field.editor.raw_compose().clone() {
            // the preedit is underlined
            let sel = parley::Selection::new(
                parley::Cursor::from_byte_index(&layout, r.start, parley::Affinity::Downstream),
                parley::Cursor::from_byte_index(&layout, r.end, parley::Affinity::Upstream),
            );
            for (b, _) in sel.geometry(&layout) {
                p.rect(Rect { x: x + b.x0 as f32, y: baseline + 3.0, w: (b.x1 - b.x0) as f32, h: 1.0 }, 0.0, INK, false);
            }
        }
        p.text(&Shaped { glyphs, width: full }, size, x, baseline, INK);
        if focused && p.app.field.caret_on() && let Some(c) = caret {
            p.rect(Rect { x: (x + c.x0 as f32).round(), y: top + c.y0 as f32, w: 1.0, h: (c.y1 - c.y0) as f32 }, 0.0, INK, false);
        }
        p.clip = EVERYWHERE;
        p.z = 0.05;
    }

    let [pid, cpu, mem, gpu] = columns(list);
    let name_x = list.x + 14.0;
    let name_w = pid - 70.0 - name_x;
    let hb = base(header.y, header.h);
    p.label("Name", size, 600, (name_x, hb), MUTE, name_w);
    for (label, at) in [("PID", pid), ("CPU %", cpu), ("Memory", mem), ("GPU memory", gpu)] {
        let s = p.app.text.line(label, size, 600, 1e4);
        p.text(&s, size, (at - s.width).floor(), hb, MUTE);
    }
    p.rect(Rect { x: list.x + 4.0, y: header.y + header.h, w: list.w - 8.0, h: 1.0 }, 0.0, LINE, false);

    // only the rows in view
    p.clip = list.corners();
    let first = (scroll / row_h) as usize;
    let last = (((scroll + list.h) / row_h).ceil() as usize).min(p.app.list.shown.len());
    for i in first..last {
        let row = p.app.list.rows[p.app.list.shown[i]].clone();
        let top = list.y + i as f32 * row_h - scroll;
        let at = Rect { x: list.x + 2.0, y: top + 1.0, w: list.w - 4.0, h: row_h - 2.0 };
        if Some(row.pid) == p.app.list.selected {
            // the current row: a tint and a bar, never depth
            p.rect(at, 5.0, CURRENT, false);
            p.rect(Rect { x: at.x + 2.0, y: at.y + 3.0, w: 3.0, h: at.h - 6.0 }, 1.5, FILL, false);
        } else if p.app.list.hover == Some(i) {
            p.rect(at, 5.0, POINTED, false);
        }
        let b = base(top, row_h);
        p.label(&row.name, size, 400, (name_x, b), INK, name_w);
        p.right(&row.pid.to_string(), size, pid, b, MUTE);
        p.right(&format!("{:.1}", row.cpu), size, cpu, b, if row.cpu > 0.0 { INK } else { MUTE });
        p.right(&memory(row.mem), size, mem, b, INK);
        p.right(&memory(row.gpu * 1024), size, gpu, b, if row.gpu > 0 { INK } else { MUTE });
    }
    p.clip = EVERYWHERE;

    // exactly one focus ring
    if focused {
        p.rect(field.grow(4.0), 11.0, ACCENT, true);
    } else {
        p.rect(list.grow(2.0), 8.0, ACCENT, true);
    }

    let help = [
        "1 2 3 text mode   4 5 6 7 size 11 12 13 15   N night   F font   X x-height snap   P freeze   (also F1-F3, F5-F9)",
        "Space lean to 30\u{b0} and 50 % and back   I K tilt   O L zoom   0 rest   (also F10, Ctrl+arrows, Ctrl + - 0)",
        "Arrows Page Home End move   / or click filter   Tab focus   Esc list, clear   Ctrl+A C X V",
    ];
    for (i, line) in help.iter().enumerate() {
        p.label(line, 11.5, 400, (panel.x + 20.0, panel.y + panel.h - 46.0 + i as f32 * 17.0), MUTE, panel.w - 40.0);
    }

    let inks = p.inks;
    Frame { verts, elems, inks }
}
