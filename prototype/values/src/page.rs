//! One frame's collection: faces, the elements that cast shadows, ink, and what the pointer can be on.
//! The primitives every role is made of are here; the roles are in `board.rs`, `desk.rs`, `tuner.rs` and
//! `panel.rs` (the settings app).
use crate::anim::St;
use crate::app::{App, View, Lettering};
use crate::body::{Mesh, Ring, Sector, profile};
use crate::colour::{self, Rgb};
use crate::scene::{Rect, Surface};
use crate::sets::{Material, Set};
use crate::text::Shaped;

// colours, as indices into the palette
pub const INK: u32 = 0;
pub const MUTE: u32 = 1;
pub const ACCENT_TEXT: u32 = 2;
pub const DISABLED: u32 = 3;
pub const TINT: u32 = 4;
pub const LINE: u32 = 5;
pub const FILL: u32 = 6;
pub const RIM: u32 = 7;
pub const THUMB: u32 = 8;
pub const CANVAS: u32 = 9;
pub const RAISED: u32 = 10;
pub const WELL: u32 = 11;
pub const ON_FILL: u32 = 12;
pub const INFO: u32 = 13;
pub const DIM_FILL: u32 = 14;
pub const PRESS_FILL: u32 = 15;
pub const OUTLINE: u32 = 16;
pub const SCRIM: u32 = 17;
/// Captions and accent lettering where a surface is in shade: darker by day, the same at night.
pub const SHADE_MUTE: u32 = 18;
pub const SHADE_ACCENT: u32 = 19;
/// The velvet lining and the lettering on it.
pub const VELVET: u32 = 20;
pub const VELVET_INK: u32 = 21;
/// One fill per accent, for the swatches: eight from here.
pub const SWATCH: u32 = 22;
/// One per glow colour, for its swatches: four from here.
pub const GLOW_SWATCH: u32 = 32;
/// The colours of a menu's groups, three, taken in turn.
pub const SECTION: u32 = 36;
pub const PALETTE: usize = 39;

/// The colours of a theme and accent, with their alpha.
pub fn palette(set: &Set, accent: usize, night: bool, tint: f32) -> [[f32; 4]; PALETTE] {
    let t = colour::theme(night);
    let a = colour::accent(accent, night);
    let dim = set.v("ink", "dim");
    let k = set.v("ink", "press_fill");
    let mut p = [[0.0; 4]; PALETTE];
    let mut put = |i: u32, c: Rgb, alpha: f32| p[i as usize] = [c[0], c[1], c[2], alpha];
    put(INK, t.ink, 1.0);
    put(MUTE, t.mute, 1.0);
    put(SHADE_MUTE, if night { t.mute } else { colour::mix(t.mute, t.ink, 0.6) }, 1.0);
    put(SHADE_ACCENT, if night { a.text } else { colour::mix(a.text, t.ink, 0.25) }, 1.0);
    put(ACCENT_TEXT, a.text, 1.0);
    put(DISABLED, t.disabled, 1.0);
    put(TINT, t.ink, set.v("ink", "tint"));
    put(LINE, t.line, 1.0);
    put(FILL, a.fill, 1.0);
    // the line round a recess: none of it is the face it lies on, more than all of it goes towards the ink
    let rim = colour::mix(t.well, t.outline, set.v("ink", "rim"));
    let strength = set.v("ink", "recess_line") / 100.0;
    let rim = if strength < 1.0 { colour::mix(t.raised, rim, strength) } else if strength > 1.0 { colour::mix(rim, t.ink, (strength - 1.0) * 0.35) } else { rim };
    put(RIM, rim, 1.0);
    put(THUMB, t.thumb, 1.0);
    put(CANVAS, t.canvas, 1.0);
    put(RAISED, t.raised, 1.0);
    put(WELL, t.well, 1.0);
    put(ON_FILL, a.ink, 1.0);
    put(INFO, t.info, 1.0);
    put(DIM_FILL, colour::mix(a.fill, t.raised, dim), 1.0);
    put(PRESS_FILL, a.fill.map(|v| v * k), 1.0);
    put(OUTLINE, t.outline, 1.0);
    put(SCRIM, t.ink, 0.0);
    let theme = if night { "night" } else { "day" };
    let velvet = ["r", "g", "b"].map(|c| set.v("velvet", &format!("{theme}_{c}")));
    put(VELVET, velvet, 1.0);
    for i in 0..colour::ACCENTS.len() {
        put(SWATCH + i as u32, colour::accent(i, night).fill, 1.0);
    }
    for i in 0..4 {
        put(GLOW_SWATCH + i as u32, colour::glow(i, a.fill), 1.0);
    }
    // from the accent, the neutral ink and the standard's second colour, all pale: none reads as on or chosen.
    // A grey accent has no hue to tell it from the ink, so the neutral one is then the bare face.
    let strength = tint / 100.0;
    let grey = colour::oklch(a.fill)[1] < 0.04;
    let [first, second] = if grey { [(t.ink, 0.16), (t.ink, 0.0)] } else { [(a.fill, 0.30), (t.ink, 0.10)] };
    for (i, (towards, share)) in [first, second, (t.info, 0.22)].into_iter().enumerate() {
        put(SECTION + i as u32, colour::mix(t.raised, towards, share * strength), 1.0);
    }
    // the theme's dark or light ink, whichever reads better on the lining as tuned
    let [dark, light] = [colour::theme(false).ink, colour::theme(true).ink];
    put(VELVET_INK, if colour::contrast(dark, velvet) > colour::contrast(light, velvet) { dark } else { light }, 1.0);
    p
}

/// An outline: a rectangle and its corner radius.
pub type Shape = (Rect, f32);

/// kind: 1 well, 4 solid, 5 crease, 6 the leaning desk's solid, 7 part of a ring, 8 lettering. See `common.wgsl`.
#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
pub struct Elem {
    pub rect: [f32; 4],
    pub rz: [f32; 4],
    pub id: [u32; 4],
}
const NO_HOLE: f32 = -1e4;
/// See `common.wgsl`.
const RAISED_BIT: u32 = 1 << 20;

/// A glass cover, for what is seen through it. See `common.wgsl`.
#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
pub struct Cover {
    /// Centre, half size.
    pub rect: [f32; 4],
    /// Corner radius, width of the curved rim, bend at the rim, height of the dome.
    pub k: [f32; 4],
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
    /// Cosine and sine of the angle it is turned by in its surface, and the point it turns about.
    turn: [f32; 4],
    misc: [f32; 4],
}

pub struct Sheet {
    pub surface: Surface,
    pub elems: Vec<Elem>,
    /// Object of the console, of a leaning panel.
    pub body: u32,
    /// It leans and there is a desk's solid under it: corner radius, height of the canvas, depth of the level
    /// panel.
    pub wedge: Option<[f32; 4]>,
    /// Text on it is drawn from curves.
    pub leaning: bool,
    /// It lies over everything, whatever its height: a menu's.
    pub over: bool,
}

/// Where a piece of text is and what it is, so that its contrast can be measured in a picture.
pub struct Probe {
    pub surface: Surface,
    pub rect: [f32; 4],
    pub z: f32,
    pub what: &'static str,
}

/// Something the pointer can be on: a rectangle (or disc) at height `z` over a sheet.
#[derive(Clone)]
pub struct Hot {
    pub id: String,
    pub sheet: usize,
    pub surface: Surface,
    pub rect: Rect,
    pub z: f32,
    pub round: bool,
}

pub struct Frame {
    pub mesh: Mesh,
    pub inks: Vec<Ink>,
    pub sheets: Vec<Sheet>,
    pub probes: Vec<Probe>,
    pub hots: Vec<Hot>,
    pub covers: Vec<Cover>,
}

/// What ink lies on.
#[derive(Clone, Copy)]
pub struct On {
    pub sheet: usize,
    pub z: f32,
    pub obj: u32,
}

/// A face things sit on: the level round it (which holes are cut in it), the height things stand on, and its
/// colour. For the floor of a well `z` is under `level`.
#[derive(Clone, Copy)]
pub struct Face {
    pub sheet: usize,
    pub level: f32,
    pub z: f32,
    pub token: u32,
}
impl Face {
    pub fn on(&self) -> On {
        On { sheet: self.sheet, z: self.z + 0.05, obj: 0 }
    }
}

pub const UNTURNED: [f32; 4] = [1.0, 0.0, 0.0, 0.0];
/// Ink kind of a glass cover itself.
const GLASS: u32 = 10;
/// Raster sizes used when the camera is away from rest, as multiples of the text size.
const BUCKETS: [f32; 7] = [1.0, 1.25, 1.5, 2.0, 2.5, 3.0, 4.0];
pub const TEXT: f32 = 13.0;

pub struct Kit<'a> {
    pub app: &'a mut App,
    pub set: Set,
    pub frame: Frame,
    /// The last object number given out.
    obj: u32,
    /// The number of the glass cover that what is drawn now lies under; 0 for none.
    under: u32,
    /// What is drawn now is on a floating card, where things round it throw shade: captions are darker.
    pub shade: bool,
    /// Ink drawn now is turned: see `turned`.
    turn: [f32; 4],
    /// Where the pointer's tint has been laid: sheet and place.
    tinted: Vec<(usize, Rect)>,
}

impl Kit<'_> {
    pub fn new(app: &mut App) -> Kit<'_> {
        let set = app.set().clone();
        let mesh = Mesh { detail: app.camera.zoom.max(1.0), ..Mesh::default() };
        let level = Sheet { surface: Surface::LEVEL, elems: Vec::new(), body: 0, wedge: None, leaning: false, over: false };
        Kit { app, set, frame: Frame { mesh, inks: Vec::new(), sheets: vec![level], probes: Vec::new(), hots: Vec::new(), covers: Vec::new() }, obj: 100, under: 0, shade: false, turn: UNTURNED, tinted: Vec::new() }
    }
    /// Draws with `what` turned by `angle` (clockwise, seen from above) about `about`: ink only, for faces that
    /// lie level in plain light.
    pub fn turned(&mut self, angle: f32, about: (f32, f32), what: impl FnOnce(&mut Kit)) {
        let was = self.turn;
        // near enough level is level: its text is drawn from bitmaps
        let angle = (angle + std::f32::consts::PI).rem_euclid(std::f32::consts::TAU) - std::f32::consts::PI;
        self.turn = if angle.abs() < 0.001 { UNTURNED } else { [angle.cos(), angle.sin(), about.0, about.1] };
        what(self);
        self.turn = was;
    }
    fn object(&mut self) -> u32 {
        self.obj += 1;
        self.obj
    }

    /// An element the shader shades by: on which sheet, its kind and object; its outline; its two heights.
    pub fn elem(&mut self, (sheet, kind, obj): (usize, u32, u32), (r, radius): Shape, (z0, z1): (f32, f32), hole: Option<(f32, f32)>, fade: f32) {
        let (cx, cy) = r.centre();
        let (hole, level) = hole.unwrap_or((NO_HOLE, 0.0));
        let radius = radius.min(r.half_least()).max(0.0);
        self.frame.sheets[sheet].elems.push(Elem {
            rect: [cx, cy, r.w * 0.5, r.h * 0.5],
            rz: [radius, z0, z1, hole],
            id: [kind, obj, (fade * 16.0).max(0.0) as u32, (level * 16.0).round() as i32 as u32],
        });
    }

    /// The thin flat ring that runs on under the face round a cut, so that no crack shows.
    fn skirt(&mut self, r: Rect, radius: f32, z: f32, out: f32) {
        self.frame.mesh.sweep(r, radius, z, &[Ring { s: -out - 1.0, z: -0.06, a: 0.0 }, Ring { s: -out, z: 0.0, a: 0.0 }]);
    }

    /// A dent with a flat floor `floor` under the face: a slot, groove, strip or field. `outlined` draws the
    /// soft line round it. Returns the floor as a face.
    pub fn well(&mut self, face: Face, shape: Shape, floor: f32, lip: f32, outlined: bool, token: u32) -> Face {
        self.dent(face, shape, floor, (lip, 0.0), outlined, token)
    }

    /// A well whose floor also rounds up into its wall, by `foot`.
    pub fn dent(&mut self, face: Face, (r, radius): Shape, floor: f32, (lip, foot): (f32, f32), outlined: bool, token: u32) -> Face {
        let floor = floor.min(0.0);
        let radius = radius.min(r.half_least()).max(0.0);
        let n = self.frame.mesh.steps();
        let p = profile(floor, lip, foot, 0.0, r.half_least(), n);
        let line = if outlined && self.set.v("ink", "recess_line") > 0.0 { self.set.v("ink", "outline") } else { 0.0 };
        let hole = p.out() + line;
        self.frame.mesh.of(face.sheet, 0, face.token);
        self.skirt(r, radius, face.z, hole);
        if line > 0.0 {
            self.frame.mesh.of(face.sheet, 0, RIM).band(r, radius, face.z + 0.01, hole, p.out());
        }
        self.frame.mesh.mat = u32::from(token == VELVET);
        self.frame.mesh.of(face.sheet, 0, token).body(r, radius, face.z, &p);
        self.frame.mesh.mat = 0;
        let obj = self.object();
        self.elem((face.sheet, 1, obj), (r, radius), (face.z + floor, face.z), Some((hole - 0.4, face.z)), 0.0);
        Face { sheet: face.sheet, level: face.z + floor, z: face.z + floor, token }
    }

    /// A gauge: a shallow recess whose content lies under a clear cover, where its material is glass and glass is
    /// on. The cover fills the recess's opening and is painted after the content.
    pub fn gauge(&mut self, face: Face, (r, radius): Shape, outlined: bool, content: impl FnOnce(&mut Kit, Face)) {
        let (floor, lip) = (self.set.h("gauge", "floor"), self.set.round("gauge", "lip"));
        // a cover's number is a byte in the shader: past that, a plain recess (many desks only)
        if self.set.v("use", "glass") < 0.5 || self.set.material("gauge") != Material::Glass || self.frame.covers.len() >= 255 {
            let inside = self.well(face, (r, radius), floor, lip, outlined, WELL);
            content(self, inside);
            return;
        }
        let out = profile(floor.min(0.0), lip, 0.0, 0.0, r.half_least(), self.frame.mesh.steps()).out();
        let glass = r.grow(out);
        let corner = (radius + out).min(glass.half_least()).max(0.0);
        let band = self.set.v("glass", "band").min(glass.half_least() * 0.45);
        let (cx, cy) = glass.centre();
        let cover = Cover { rect: [cx, cy, glass.w * 0.5, glass.h * 0.5], k: [corner, band, self.set.v("glass", "bend"), self.set.round("glass", "dome")] };
        self.frame.covers.push(cover);
        let under = self.frame.covers.len() as u32;
        (self.under, self.frame.mesh.under) = (under, under);
        let inside = self.well(face, (r, radius), floor, lip, outlined, WELL);
        content(self, inside);
        // the cover itself: its own number goes where the content's went
        self.push(On { sheet: face.sheet, z: face.z + 0.1, obj: 0 }, GLASS, glass.corners(), (INK, 0.0), ([0.0; 4], [0.0; 4]));
        (self.under, self.frame.mesh.under) = (0, 0);
    }

    /// A part whose numbers are in `section`: its height follows its state, and it may sit in its own recess.
    /// `face`: what it stands on; `from`: what its height is measured from. Returns its top.
    pub fn part(&mut self, id: &str, section: &str, st: St, r: Rect, on: (Face, f32), token: u32) -> On {
        let top = self.body_of(id, section, st, r, on, token);
        // at low depth a key still reads as a key: by an edge line, not by depth
        if self.set.over(crate::sets::Over::Depth) < 50.0 && matches!(section, "key" | "primary" | "icon_key" | "badge") {
            let radius = self.set.corner(section, "radius").min(r.half_least()).max(0.0);
            let width = self.set.v("ink", "outline");
            self.ring(top, r, radius, width, OUTLINE);
        }
        top
    }

    fn body_of(&mut self, id: &str, section: &str, st: St, r: Rect, (face, from): (Face, f32), token: u32) -> On {
        let set = &self.set;
        let target = set.h(section, st.key());
        let h = self.app.anim.value(id, target, st, set);
        let (mut fillet, edge, dome) = (set.round(section, "fillet"), set.round(section, "edge"), set.round(section, "dome"));
        let gap = set.v(section, "gap");
        let token = if set.v("use", "velvet") > 0.5 && set.material(section) == Material::Velvet { VELVET } else { token };
        // nothing blends into a velvet lining
        if face.token == VELVET {
            fillet = 0.0;
        }
        // a circle stays one whatever the corners are set to: dials, radios, round keys and thumbs
        let circle = r.w == r.h && set.v(section, "radius") >= r.half_least();
        let radius = if circle { r.half_least() } else { set.corner(section, "radius").min(r.half_least()).max(0.0) };
        let (slot, lip) = (set.h(section, "slot"), set.round(section, "lip"));
        let open = (face.z - face.level).abs() < 0.01 && face.token != WELL;
        let mut stand = face.z;
        let mut own = face;
        if gap > 0.0 && open {
            // the part has its own recess: it stands on that floor, without a fillet
            own = self.well(face, (r.grow(gap), radius + gap), -slot, lip, false, WELL);
            stand = own.z;
            fillet = 0.0;
        }
        let mut rise = from + h - stand;
        if gap > 0.0 && open {
            rise = rise.max(0.3);
        }
        if rise.abs() < 0.05 {
            // no body: a part with a colour of its own is still painted
            let on = On { sheet: face.sheet, z: stand + 0.05, obj: 0 };
            if token != face.token {
                self.rect(on, r, radius, token);
            }
            return on;
        }
        let n = self.frame.mesh.steps();
        let p = profile(rise, fillet, edge, dome, r.half_least(), n);
        let obj = self.object() | if rise > 0.0 { RAISED_BIT } else { 0 };
        // part of the face itself: the face is cut away where it sits
        let flush = open && gap <= 0.0;
        self.frame.mesh.of(own.sheet, obj, token);
        if flush {
            self.skirt(r, radius, stand, p.out());
        }
        self.frame.mesh.mat = u32::from(token == VELVET);
        self.frame.mesh.body(r, radius, stand, &p);
        self.frame.mesh.mat = 0;
        let cut = flush.then(|| (p.out() - 0.4, stand));
        let e = edge.min(rise.abs());
        if rise > 0.0 {
            let top = stand + rise - 0.3 * e + 0.5 * dome.max(0.0);
            self.elem((face.sheet, 4, obj), (r, radius), (stand, top), cut, p.inward().max(1.0));
        } else {
            let well = self.object();
            self.elem((face.sheet, 1, well), (r, radius), (stand + rise, stand), cut, 0.0);
        }
        // lettering lies over the highest point of a raised thing, on the floor of a dent
        let over = if rise > 0.0 { p.highest() } else { rise + dome.max(0.0) };
        On { sheet: face.sheet, z: stand + over + 0.05, obj }
    }

    /// A slab from `from` to `from + thick` over the face under it (the panel, a floating thing); returns its
    /// top face, which can be cut.
    pub fn slab(&mut self, under: Face, (r, radius): Shape, from: f32, thick: f32, edge: f32, token: u32) -> Face {
        let radius = radius.min(r.half_least()).max(0.0);
        let n = self.frame.mesh.steps();
        let mut p = profile(thick, 0.0, edge, 0.0, r.half_least(), n);
        // the outline is the outside of the slab
        let shift = p.side[0].s;
        for g in p.side.iter_mut() {
            g.s -= shift;
        }
        let obj = self.object();
        let base = under.z + from;
        self.frame.mesh.of(under.sheet, obj, token).sweep(r, radius, base, &p.side);
        let top = base + thick;
        let (inner, rad) = crate::body::contour(r, radius, p.inward());
        self.frame.mesh.of(under.sheet, obj, token).cut().face(inner, rad, top);
        self.elem((under.sheet, 4, obj), (r, radius), (base, top - 0.3 * edge.min(thick)), None, p.inward().max(1.0));
        Face { sheet: under.sheet, level: top, z: top, token }
    }

    /// A slab that is part of a ring (`sector`), from `from` to `from + thick` over the face under it, its
    /// outer and inner corners rounded; returns its top face.
    pub fn disk(&mut self, under: Face, sector: Sector, from: f32, thick: f32, edge: f32, token: u32) -> Face {
        let n = self.frame.mesh.steps();
        let mut p = profile(thick, 0.0, edge, 0.0, sector.half_width(), n);
        let shift = p.side[0].s;
        for g in p.side.iter_mut() {
            g.s -= shift;
        }
        let obj = self.object();
        let base = under.z + from;
        self.frame.mesh.of(under.sheet, obj, token).ring_body(sector, base, &p);
        let (mid, half) = (((sector.from + sector.to) * 0.5).rem_euclid(std::f32::consts::TAU), (sector.to - sector.from) * 0.5);
        let top = base + thick;
        self.frame.sheets[under.sheet].elems.push(Elem {
            rect: [sector.c.0, sector.c.1, sector.outer, sector.outer],
            rz: [sector.inner, base, top - 0.3 * edge.min(thick), NO_HOLE],
            id: [7, obj, (mid * 1e4) as u32, (half * 1e4) as u32],
        });
        Face { sheet: under.sheet, level: top, z: top, token }
    }

    pub fn hot(&mut self, face_z: (usize, f32), id: &str, rect: Rect, round: bool) {
        let surface = self.frame.sheets[face_z.0].surface;
        self.frame.hots.push(Hot { id: id.to_owned(), sheet: face_z.0, surface, rect, z: face_z.1, round });
    }
    pub fn probe(&mut self, on: On, rect: [f32; 4], what: &'static str, colour: u32) {
        let colour = self.shaded(on, colour);
        let surface = self.frame.sheets[on.sheet].surface;
        let what = if self.under != 0 { "under glass" } else if colour == VELVET_INK { "on velvet" } else { what };
        // turned text: the box round where it has gone
        let rect = if self.turn == UNTURNED {
            rect
        } else {
            let [c, s, px, py] = self.turn;
            let [x0, y0, x1, y1] = rect;
            let at = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)].map(|(x, y)| (px + (x - px) * c - (y - py) * s, py + (x - px) * s + (y - py) * c));
            let least = |f: fn((f32, f32)) -> f32| at.iter().map(|&p| f(p)).fold(f32::MAX, f32::min);
            let most = |f: fn((f32, f32)) -> f32| at.iter().map(|&p| f(p)).fold(f32::MIN, f32::max);
            [least(|p| p.0), least(|p| p.1), most(|p| p.0), most(|p| p.1)]
        };
        self.frame.probes.push(Probe { surface, rect, z: on.z, what });
    }

    // ---- ink ----

    /// `em` and `band` are the shape's own numbers, by kind (see `ink.wgsl`).
    fn push(&mut self, on: On, kind: u32, quad: [f32; 4], (colour, extra): (u32, f32), (em, band): ([f32; 4], [f32; 4])) {
        self.frame.inks.push(Ink { quad, em, band, ids: [0, 0, 0, kind | (on.sheet as u32) << 8 | self.under << 16], turn: self.turn, misc: [on.z, on.obj as f32, colour as f32, extra], ..Ink::default() });
    }
    /// Whether a wash lies over text there: the pointer's tint, or the glass cover it is under.
    fn washed(&self, sheet: usize, [x0, y0, x1, y1]: [f32; 4]) -> bool {
        self.under != 0 || self.tinted.iter().any(|(s, r)| *s == sheet && r.x < x1 && x0 < r.x + r.w && r.y < y1 && y0 < r.y + r.h)
    }
    pub fn rect(&mut self, on: On, r: Rect, radius: f32, colour: u32) {
        if colour == TINT {
            self.tinted.push((on.sheet, r));
        }
        self.push(on, 5, r.corners(), (colour, radius.min(r.half_least()).max(0.0)), ([0.0; 4], [0.0; 4]));
    }
    /// A ring inside the edge of `r`, `width` wide.
    pub fn ring(&mut self, on: On, r: Rect, radius: f32, width: f32, colour: u32) {
        self.push(on, 6, r.corners(), (colour, radius.min(r.half_least()).max(0.0)), ([width, 0.0, 0.0, 0.0], [0.0; 4]));
    }
    pub fn arc(&mut self, on: On, c: (f32, f32), radius: f32, width: f32, (from, to): (f32, f32), colour: u32) {
        self.push(on, 7, Rect::round(c, radius + width * 0.5 + 1.0).corners(), (colour, width), ([from, to, radius, 0.0], [0.0; 4]));
    }
    pub fn line(&mut self, on: On, a: (f32, f32), b: (f32, f32), width: f32, colour: u32) {
        let q = [a.0.min(b.0) - width, a.1.min(b.1) - width, a.0.max(b.0) + width, a.1.max(b.1) + width];
        self.push(on, 8, q, (colour, width * 0.5), ([a.0, a.1, b.0, b.1], [0.0; 4]));
    }
    pub fn triangle(&mut self, on: On, p: [(f32, f32); 3], colour: u32) {
        let lo = |v: [f32; 3]| v[0].min(v[1]).min(v[2]) - 1.0;
        let hi = |v: [f32; 3]| v[0].max(v[1]).max(v[2]) + 1.0;
        let (xs, ys) = (p.map(|q| q.0), p.map(|q| q.1));
        self.push(on, 9, [lo(xs), lo(ys), hi(xs), hi(ys)], (colour, 0.0), ([p[0].0, p[0].1, p[1].0, p[1].1], [p[2].0, p[2].1, 0.0, 0.0]));
    }

    /// `x`, `baseline`: the pen. Each glyph becomes one quad that knows its bitmap or its outlines, or both
    /// while level text changes over. Returns the ink's bounds.
    fn glyphs(&mut self, on: On, s: &Shaped, size: f32, x: f32, baseline: f32, colour: u32) -> [f32; 4] {
        let colour = self.shaded(on, colour);
        let drawn = self.frame.inks.len();
        let leaning = self.frame.sheets[on.sheet].leaning;
        let app = &mut *self.app;
        let rest = app.camera.at_rest();
        // turned text is drawn from curves, as leaning text is, and is not hinted to rows it does not lie on
        let turned = self.turn != UNTURNED;
        let curve_share = if leaning || turned { 1.0 } else { app.mix };
        let x_height = app.text.metrics().x * size;
        // How much larger than on the plane a thing at this height is seen from straight above. At rest the
        // pen and the bitmap are placed so that texels still fall on screen pixels.
        let k = app.camera.eye / (app.camera.eye - on.z);
        let centre = ((app.win.0 * 0.5).floor(), (app.win.1 * 0.5).floor());
        let seen = |v: f32, c: f32| c + (v - c) * k;
        let back = |v: f32, c: f32| c + (v - c) / k;
        let stretch = if turned { 1.0 } else { x_height.round() / x_height };
        let mut all = [f32::MAX, f32::MAX, f32::MIN, f32::MIN];
        let join = |a: &mut [f32; 4], q: [f32; 4]| *a = [a[0].min(q[0]), a[1].min(q[1]), a[2].max(q[2]), a[3].max(q[3])];
        for g in &s.glyphs {
            let (px, py) = (x + g.x, baseline + g.y);
            let colour_face = app.text.faces[g.face as usize].colour;
            let mut ink = Ink { turn: self.turn, misc: [on.z, on.obj as f32, colour as f32, 0.0], ..Ink::default() };
            let mut quad = [f32::MAX, f32::MAX, f32::MIN, f32::MIN];
            let mut has_bitmap = false;
            let mut kind = 0;
            if curve_share < 1.0 || colour_face {
                // at rest: hinted, on whole rows, at quarter-pixel positions
                let hinted = !colour_face;
                let (bucket, bin, pen) = if hinted {
                    let q = (seen(px, centre.0) * 4.0).round() * 0.25;
                    (1.0, ((q - q.floor()) * 4.0) as u8, (q.floor(), seen(py, centre.1).round()))
                } else {
                    let zoom = app.camera.zoom;
                    (BUCKETS.into_iter().find(|&b| b >= zoom - 1e-3).unwrap_or(4.0), 0, (seen(px, centre.0), seen(py, centre.1)))
                };
                if let Some(a) = app.atlas.get(&app.text.faces, g.face, g.id, size * bucket, bin, hinted) {
                    let (x0, y0) = (back(pen.0 + a.left as f32 / bucket, centre.0), back(pen.1 - a.top as f32 / bucket, centre.1));
                    ink.atlas = [x0, y0, a.x as f32, a.y as f32];
                    ink.size = [a.w as f32, a.h as f32, bucket * k, curve_share];
                    kind = if a.colour { 4 } else if rest { 0 } else { 1 };
                    join(&mut quad, [x0, y0, x0 + a.w as f32 / (bucket * k), y0 + a.h as f32 / (bucket * k)]);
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
            ink.ids[3] = kind | (on.sheet as u32) << 8 | self.under << 16;
            ink.quad = quad;
            join(&mut all, quad);
            self.frame.inks.push(ink);
        }
        // the ground under them is held where they can be read (`readable` in common.wgsl)
        // (turned text lies on a level face in plain light: nothing to hold)
        if all[0] < all[2] && !turned {
            let (w, h) = (all[2] - all[0], all[3] - all[1]);
            let washed = u32::from(self.washed(on.sheet, all));
            self.frame.sheets[on.sheet].elems.push(Elem {
                rect: [all[0] + w * 0.5, all[1] + h * 0.5, w * 0.5 + 1.0, h * 0.5 + 1.0],
                rz: [4.0, on.z, on.z, NO_HOLE],
                id: [8, on.obj, colour, washed],
            });
        }
        // for the measure: nothing, or the letters' box filled with their colour, lit as they are
        if self.app.lettering != Lettering::Letters && all[0] < all[2] {
            self.frame.inks.truncate(drawn);
            if self.app.lettering == Lettering::Boxes {
                // wider than the text on every side: the box's own edge is soft
                let boxed = Rect::new(all[0], all[1], all[2] - all[0], all[3] - all[1]).grow(2.0);
                self.push(on, 11, boxed.corners(), (colour, 0.0), ([0.0; 4], [0.0; 4]));
            }
        }
        all
    }

    /// The token a text is written in: what lies under the panel's face is in the shade of its walls.
    fn shaded(&self, on: On, colour: u32) -> u32 {
        match colour {
            MUTE if on.z < -0.5 || self.shade => SHADE_MUTE,
            ACCENT_TEXT if on.z < -8.0 => SHADE_ACCENT,
            _ => colour,
        }
    }

    pub fn text(&mut self, on: On, text: &str, size: f32, weight: u16, at: (f32, f32), colour: u32) -> [f32; 4] {
        if self.app.no_text {
            return [0.0; 4];
        }
        let s = self.app.text.line(text, size, weight, 1e4);
        self.glyphs(on, &s, size, at.0.round(), at.1.round(), colour)
    }
    /// Text from `at`, cut with an ellipsis at `max`, and probed by its colour.
    pub fn fit(&mut self, on: On, text: &str, (size, weight): (f32, u16), max: f32, at: (f32, f32), colour: u32) -> [f32; 4] {
        let s = self.app.text.line(text, size, weight, max);
        let rect = self.glyphs(on, &s, size, at.0.round(), at.1.round(), colour);
        let what = match colour {
            ACCENT_TEXT => "accent text",
            MUTE => "caption",
            INK => "label",
            _ => "",
        };
        if !what.is_empty() && !s.glyphs.is_empty() {
            self.probe(on, rect, what, colour);
        }
        rect
    }
    pub fn width(&mut self, text: &str, size: f32, weight: u16) -> f32 {
        self.app.text.line(text, size, weight, 1e4).width
    }
    /// Centred on a point, both ways by the capitals' height, and probed as `what`.
    pub fn label(&mut self, on: On, text: &str, size: f32, weight: u16, at: (f32, f32), colour: u32) -> [f32; 4] {
        if self.app.no_text {
            return [0.0; 4];
        }
        let s = self.app.text.line(text, size, weight, 1e4);
        let cap = self.app.text.metrics().cap * size;
        let rect = self.glyphs(on, &s, size, (at.0 - s.width * 0.5).round(), (at.1 + cap * 0.5).round(), colour);
        let what = match colour {
            ACCENT_TEXT => "accent text",
            ON_FILL => "ink on accent",
            MUTE => "caption",
            INK => "label",
            _ => "",
        };
        if !what.is_empty() {
            self.probe(on, rect, what, colour);
        }
        rect
    }
    /// A value shown as text: figures of one width, centred.
    pub fn value(&mut self, on: On, text: &str, at: (f32, f32), colour: u32) {
        if self.app.no_text {
            return;
        }
        let s = self.app.text.number(text, TEXT);
        let cap = self.app.text.metrics().cap * TEXT;
        let rect = self.glyphs(on, &s, TEXT, (at.0 - s.width * 0.5).round(), (at.1 + cap * 0.5).round(), colour);
        match colour {
            INK | VELVET_INK => self.probe(on, rect, "value", colour),
            ACCENT_TEXT => self.probe(on, rect, "accent text", colour),
            _ => {}
        }
    }
}

/// The page as the app stands.
pub fn build(app: &mut App) -> Frame {
    let mut kit = Kit::new(app);
    // the panel's height is how far the canvas lies under the faces; the settings app has grooves in its
    // cards and panels at any height, which must stay above the canvas
    let mut below = kit.set.h("panel", "rest").max(0.02);
    if kit.app.view == View::Settings {
        below = below.max(crate::panel::deepest(&kit) + 1.0);
    }
    let canvas = Face { sheet: 0, level: -below, z: -below, token: CANVAS };
    let [left, top, right, bottom] = crate::desk::seen(kit.app, 600.0);
    kit.frame.mesh.of(0, 0, CANVAS).face(Rect::new(left, top, right - left, bottom - top), 0.0, -below);
    match kit.app.view {
        View::Settings => crate::panel::draw(&mut kit, canvas),
        View::Board => {
            header(&mut kit, canvas);
            crate::board::draw(&mut kit, canvas);
        }
        View::Desk => {
            header(&mut kit, canvas);
            crate::desk::draw(&mut kit, canvas);
        }
    }
    if kit.app.tuner && kit.app.view != View::Settings {
        crate::tuner::draw(&mut kit, canvas);
    }
    kit.frame
}

fn header(kit: &mut Kit, canvas: Face) {
    let app = &*kit.app;
    let status = format!(
        "{}{}   {}   accent {}{}",
        app.look,
        if app.changes() > 0 { " (changed)" } else { "" },
        if app.night { "night" } else { "day" },
        crate::colour::ACCENTS[app.accent].0,
        if app.anim.reduced { "   reduced motion" } else { "" },
    );
    let keys = format!("1 moulded 2 keycaps 3 low 4 recessed 5 yours    B settings/board/desk    D day or night    A accent    T tuner    R put back    Ctrl+Z undo    M motion    G glass    V velvet    Space lean    F11 full screen    Ctrl+Q close    {}", app.note);
    let on = canvas.on();
    let t = kit.text(on, &status, TEXT, 700, (24.0, 22.0), INK);
    kit.probe(on, t, "label", INK);
    let t = kit.text(on, &keys, TEXT, 400, (400.0, 22.0), MUTE);
    kit.probe(on, t, "caption", MUTE);
}
