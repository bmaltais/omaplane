//! The body builder: any part is a profile (height against distance inward from its outline) swept round a
//! rounded rectangle, with normals from the profile, so that edges, domes, dishes and fillets are smooth.
//! A positive rise is a raised thing, a negative one a dent; a slot or well is a dent with a flat floor.
use crate::scene::Rect;

#[repr(C)]
#[derive(Clone, Copy, bytemuck::Pod, bytemuck::Zeroable)]
pub struct Vertex {
    pub pos: [f32; 3],
    pub normal: [f32; 3],
    /// Object (for self-shadowing), colour token + 64 if cut away where things sit + sheet * 256 + glass
    /// cover * 65536 + surface material * 2^24.
    pub tag: [u32; 2],
}

/// One ring of the profile: inward from the outline, height over the base, slope (radians, rising inward).
#[derive(Clone, Copy, Debug)]
pub struct Ring {
    pub s: f32,
    pub z: f32,
    pub a: f32,
}

pub struct Profile {
    /// From the face it starts flush with to where the top begins.
    pub side: Vec<Ring>,
    /// The domed or dished top, empty for a flat one.
    pub top: Vec<Ring>,
}

impl Profile {
    /// The highest point over the base.
    pub fn highest(&self) -> f32 {
        self.side.iter().chain(&self.top).map(|g| g.z).fold(f32::MIN, f32::max)
    }
    /// How far outside the outline it starts: what has to be cut out of the face round it.
    pub fn out(&self) -> f32 {
        -self.side[0].s
    }
    /// How far inside the outline its turned edge ends.
    pub fn inward(&self) -> f32 {
        self.side[self.side.len() - 1].s
    }
}

/// `rise` over the base (negative: below), concave `fillet` at the foot, rounding of the `edge`, `dome` of
/// the middle against the rim (negative: dished), `half` the outline's lesser half size. `n` steps per arc.
pub fn profile(rise: f32, fillet: f32, edge: f32, dome: f32, half: f32, n: usize) -> Profile {
    use std::f32::consts::FRAC_PI_2 as QUARTER;
    // neither the edge nor the fillet is larger than the part is high, or than half its width
    let e = edge.min(rise.abs()).min(half * 0.9).max(0.0);
    let f = fillet.min(rise.abs()).min(half).max(0.0);
    // a dome or dish is never more than the part is high, so it goes flat as the heights do
    let dome = dome.clamp(-rise.abs() * 0.8, rise.abs() * 0.8);
    // A dished top's rim is the crest of the edge, which the edge then runs down from: what it drops counts
    // as part of the dish, so that the middle lies `dome` under the crest.
    let dished = dome < 0.0 && rise > 0.0;
    let span = (half - e * 0.7).max(2.0);
    let (mut hollow, mut phi) = (dome, (2.0 * dome / span).atan());
    if dished {
        for _ in 0..3 {
            hollow = (dome + e * (1.0 - phi.cos())).min(0.0);
            phi = (2.0 * hollow / span).atan();
        }
    }
    // the slope at which the edge hands over to the dome is `phi`; the rise is reached at the crest
    let peak = if dished { 0.0 } else { phi };
    let turn = |a: f32| f * a.signum() * (1.0 - a.cos()) + e * (peak - a).signum() * (a.cos() - peak.cos());
    // the wall's slope that reaches the rise; upright with a straight piece when the arcs are not enough
    let (a, straight) = if f + e < 1e-3 {
        (QUARTER.copysign(rise), rise.abs())
    } else if rise >= turn(QUARTER) {
        (QUARTER, rise - turn(QUARTER))
    } else if rise <= turn(-QUARTER) {
        (-QUARTER, turn(-QUARTER) - rise)
    } else {
        let (mut lo, mut hi) = (-QUARTER, QUARTER);
        for _ in 0..30 {
            let mid = (lo + hi) * 0.5;
            if turn(mid) < rise { lo = mid } else { hi = mid }
        }
        ((lo + hi) * 0.5, 0.0)
    };
    let mut side = Vec::new();
    let start = -f * a.sin().abs();
    for k in 0..=n {
        let t = a * k as f32 / n as f32;
        side.push(Ring { s: start + f * t.sin().abs(), z: f * a.signum() * (1.0 - t.cos()), a: t });
    }
    let foot = side[n].z + straight * a.signum();
    side.push(Ring { s: 0.0, z: foot, a });
    for k in 1..=n {
        let t = a + (phi - a) * k as f32 / n as f32;
        side.push(Ring { s: e * (t.sin() - a.sin()).abs(), z: foot + e * (phi - a).signum() * (a.cos() - t.cos()), a: t });
    }
    let join = side[side.len() - 1];
    let mut top = Vec::new();
    if hollow.abs() > 0.01 && half - join.s > 0.5 {
        let len = half - join.s;
        for k in 0..=n {
            let u = k as f32 / n as f32;
            top.push(Ring { s: join.s + len * u, z: join.z + hollow * (1.0 - (1.0 - u) * (1.0 - u)), a: (2.0 * hollow * (1.0 - u) / len).atan() });
        }
    }
    Profile { side, top }
}

/// The outline at `s` inward. Offsets outward are exact; inward the corners stay round, fading, so that
/// an edge or dome wider than the corner leaves no crease.
pub fn contour(r: Rect, radius: f32, s: f32) -> (Rect, f32) {
    let s = s.min(r.half_least());
    let radius = radius.min(r.half_least()).max(0.0);
    let inner = r.grow(-s);
    let at = if s <= 0.0 { radius - s } else if radius > 0.0 { radius * (-s / radius).exp() } else { 0.0 };
    (inner, at.min(inner.half_least()).max(0.0))
}

/// Points round a rounded rectangle with their outward directions.
fn outline(r: Rect, radius: f32, n: usize) -> Vec<([f32; 2], [f32; 2])> {
    let mut out = Vec::with_capacity(4 * (n + 1));
    let corners = [(r.x + r.w - radius, r.y + radius, -90.0f32), (r.x + r.w - radius, r.y + r.h - radius, 0.0), (r.x + radius, r.y + r.h - radius, 90.0), (r.x + radius, r.y + radius, 180.0)];
    for (cx, cy, from) in corners {
        for k in 0..=n {
            let (sin, cos) = (from + k as f32 * 90.0 / n as f32).to_radians().sin_cos();
            out.push(([cx + radius * cos, cy + radius * sin], [cos, sin]));
        }
    }
    out
}

/// Part of a ring round `c`: between two radii and two angles (clockwise from level at the right). Angles a
/// whole turn apart make it the whole ring.
#[derive(Clone, Copy)]
pub struct Sector {
    pub c: (f32, f32),
    pub inner: f32,
    pub outer: f32,
    pub from: f32,
    pub to: f32,
}
/// Points of a sector's outline with their outward directions: along the outer side and along the inner one,
/// in step with each other.
type Sides = [Vec<([f32; 2], [f32; 2])>; 2];
/// How far a sector's corners are rounded.
const CORNER: f32 = 9.0;

impl Sector {
    pub fn whole(&self) -> bool {
        self.to - self.from >= std::f32::consts::TAU - 1e-3
    }
    pub fn half_width(&self) -> f32 {
        (self.outer - self.inner) * 0.5
    }
    pub fn has(&self, p: (f32, f32)) -> bool {
        let (dx, dy) = (p.0 - self.c.0, p.1 - self.c.1);
        let r = dx.hypot(dy);
        r >= self.inner && r <= self.outer && (self.whole() || (dy.atan2(dx) - self.from).rem_euclid(std::f32::consts::TAU) <= self.to - self.from)
    }
    /// The outline `s` inward, `n` steps round a corner and `m` along an arc.
    fn sides(&self, s: f32, n: usize, m: usize) -> Sides {
        use std::f32::consts::{FRAC_PI_2 as QUARTER, PI};
        let (ri, ro) = (self.inner + s, (self.outer - s).max(self.inner + s));
        let c = (CORNER - s).max(0.3).min((ro - ri) * 0.5);
        let polar = |r: f32, a: f32| (self.c.0 + r * a.cos(), self.c.1 + r * a.sin());
        let push = |out: &mut Vec<([f32; 2], [f32; 2])>, at: (f32, f32), r: f32, a: f32| out.push(([at.0 + r * a.cos(), at.1 + r * a.sin()], [a.cos(), a.sin()]));
        let mut sides: Sides = [Vec::new(), Vec::new()];
        for (side, out) in sides.iter_mut().enumerate() {
            let (radius, towards) = if side == 0 { (ro, 0.0) } else { (ri, PI) };
            if self.whole() {
                for k in 0..=m + 2 * n + 2 {
                    let a = self.from + std::f32::consts::TAU * k as f32 / (m + 2 * n + 2) as f32;
                    push(out, polar(radius, a), 0.0, a + towards);
                }
                continue;
            }
            // the corner's centre, and the angle it takes from the end
            let d = if side == 0 { ro - c } else { ri + c };
            let t = ((s + c) / d).min(0.9).asin().min((self.to - self.from) * 0.5);
            let (first, last) = (self.from + t, self.to - t);
            let turn = if side == 0 { QUARTER + t } else { -(QUARTER - t) };
            for k in 0..=n {
                push(out, polar(d, first), c, first + towards - turn * (1.0 - k as f32 / n as f32));
            }
            for k in 0..=m {
                let a = first + (last - first) * k as f32 / m as f32;
                push(out, polar(radius, a), 0.0, a + towards);
            }
            for k in 0..=n {
                push(out, polar(d, last), c, last + towards + turn * k as f32 / n as f32);
            }
        }
        sides
    }
}

#[derive(Default)]
pub struct Mesh {
    pub verts: Vec<Vertex>,
    pub index: Vec<u32>,
    pub tag: [u32; 2],
    /// The glass cover what is built now lies under, and what it is made of: 0 plastic, 1 velvet.
    pub under: u32,
    pub mat: u32,
    /// Screen pixels per unit, for how finely curves are cut.
    pub detail: f32,
}

impl Mesh {
    pub fn of(&mut self, sheet: usize, obj: u32, token: u32) -> &mut Mesh {
        self.tag = [obj, token | (sheet as u32) << 8];
        self
    }
    /// Cut away where things sit in this face.
    pub fn cut(&mut self) -> &mut Mesh {
        self.tag[1] |= 64;
        self
    }
    pub fn corners(&self, radius: f32) -> usize {
        ((radius * self.detail).sqrt() * 3.0).clamp(6.0, 48.0) as usize
    }
    pub fn steps(&self) -> usize {
        (6.0 * self.detail.sqrt()).clamp(6.0, 14.0) as usize
    }
    fn push(&mut self, pos: [f32; 3], normal: [f32; 3]) -> u32 {
        let tag = [self.tag[0], self.tag[1] | self.under << 16 | self.mat << 24];
        self.verts.push(Vertex { pos, normal, tag });
        self.verts.len() as u32 - 1
    }
    /// A flat three-cornered piece.
    pub fn triangle(&mut self, p: [[f32; 3]; 3], normal: [f32; 3]) {
        let i = p.map(|p| self.push(p, normal));
        self.index.extend(i);
    }
    /// A four-cornered piece with a normal at each corner.
    pub fn quad(&mut self, p: [[f32; 3]; 4], n: [[f32; 3]; 4]) {
        let i = [0, 1, 2, 3].map(|k| self.push(p[k], n[k]));
        self.index.extend([i[0], i[1], i[2], i[0], i[2], i[3]]);
    }
    /// A flat face.
    pub fn face(&mut self, r: Rect, radius: f32, z: f32) {
        let pts = outline(r, radius.min(r.half_least()).max(0.0), self.corners(radius));
        let (cx, cy) = r.centre();
        let mid = self.push([cx, cy, z], [0.0, 0.0, 1.0]);
        let first = self.verts.len() as u32;
        for p in &pts {
            self.push([p.0[0], p.0[1], z], [0.0, 0.0, 1.0]);
        }
        let n = pts.len() as u32;
        for i in 0..n {
            self.index.extend([mid, first + i, first + (i + 1) % n]);
        }
    }
    /// The bands between rings of a profile swept round an outline, over `base`.
    pub fn sweep(&mut self, r: Rect, radius: f32, base: f32, rings: &[Ring]) {
        let n = self.corners(radius + rings.first().map_or(0.0, |g| (-g.s).max(0.0)));
        let count = 4 * (n + 1) as u32;
        let mut last: Option<u32> = None;
        for g in rings {
            let (rect, rad) = contour(r, radius, g.s);
            let (sin, cos) = g.a.sin_cos();
            let first = self.verts.len() as u32;
            for (p, out) in outline(rect, rad, n) {
                self.push([p[0], p[1], base + g.z], [out[0] * sin, out[1] * sin, cos]);
            }
            if let Some(prev) = last {
                for i in 0..count {
                    let j = (i + 1) % count;
                    self.index.extend([prev + i, prev + j, first + i, first + i, prev + j, first + j]);
                }
            }
            last = Some(first);
        }
    }
    fn arc_steps(&self, s: &Sector) -> usize {
        ((s.outer * (s.to - s.from) * self.detail / 5.0) as usize).clamp(8, 160)
    }
    /// The sides and flat top of a slab that is part of a ring.
    pub fn ring_body(&mut self, sector: Sector, base: f32, p: &Profile) {
        let (n, m) = (self.corners(CORNER), self.arc_steps(&sector));
        let mut last: Option<[u32; 2]> = None;
        for g in &p.side {
            let sides = sector.sides(g.s, n, m);
            let (sin, cos) = g.a.sin_cos();
            let mut first = [0; 2];
            for (k, side) in sides.iter().enumerate() {
                first[k] = self.verts.len() as u32;
                for (at, out) in side {
                    self.push([at[0], at[1], base + g.z], [out[0] * sin, out[1] * sin, cos]);
                }
            }
            if let Some(prev) = last {
                let count = sides[0].len() as u32;
                for i in 0..count - 1 {
                    for k in 0..2 {
                        let (a, b) = (prev[k] + i, first[k] + i);
                        self.index.extend([a, a + 1, b, b, a + 1, b + 1]);
                    }
                }
                // the straight ends
                if !sector.whole() {
                    for i in [0, count - 1] {
                        self.index.extend([prev[0] + i, prev[1] + i, first[0] + i, first[0] + i, prev[1] + i, first[1] + i]);
                    }
                }
            }
            last = Some(first);
        }
        let end = p.side[p.side.len() - 1];
        self.ring_face(sector, end.s, base + end.z);
    }
    /// A flat part of a ring, `s` inside its outline.
    pub fn ring_face(&mut self, sector: Sector, s: f32, z: f32) {
        let (n, m) = (self.corners(CORNER), self.arc_steps(&sector));
        let [outer, inner] = sector.sides(s, n, m);
        for i in 0..outer.len() - 1 {
            let [a, b, c, d] = [outer[i].0, outer[i + 1].0, inner[i + 1].0, inner[i].0].map(|q| [q[0], q[1], z]);
            self.quad([a, b, c, d], [[0.0, 0.0, 1.0]; 4]);
        }
    }

    /// A level line round a part of a ring, from `s0` to `s1` inside its outline.
    pub fn ring_line(&mut self, sector: Sector, (s0, s1): (f32, f32), z: f32) {
        let (n, m) = (self.corners(CORNER), self.arc_steps(&sector));
        let (from, to) = (sector.sides(s0, n, m), sector.sides(s1, n, m));
        let at = |q: ([f32; 2], [f32; 2])| [q.0[0], q.0[1], z];
        let up = [[0.0, 0.0, 1.0]; 4];
        for k in 0..2 {
            for i in 0..from[k].len() - 1 {
                self.quad([at(from[k][i]), at(from[k][i + 1]), at(to[k][i + 1]), at(to[k][i])], up);
            }
        }
        // the straight ends
        if !sector.whole() {
            for i in [0, from[0].len() - 1] {
                self.quad([at(from[0][i]), at(from[1][i]), at(to[1][i]), at(to[0][i])], up);
            }
        }
    }

    /// A level band from the outline grown by `out` to the outline grown by `inner`.
    pub fn band(&mut self, r: Rect, radius: f32, z: f32, out: f32, inner: f32) {
        self.sweep(r, radius, z, &[Ring { s: -out, z: 0.0, a: 0.0 }, Ring { s: -inner, z: 0.0, a: 0.0 }]);
    }
    /// The sides and top of a body. A flat top is one face, in `top` colour if it differs.
    pub fn body(&mut self, r: Rect, radius: f32, base: f32, p: &Profile) {
        self.sweep(r, radius, base, &p.side);
        if p.top.is_empty() {
            let end = p.side[p.side.len() - 1];
            let (rect, rad) = contour(r, radius, end.s);
            self.face(rect, rad, base + end.z);
        } else {
            self.sweep(r, radius, base, &p.top);
        }
    }
}
