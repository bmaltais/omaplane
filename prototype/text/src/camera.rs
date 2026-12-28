//! Lean and zoom, like the plane's navigation. At rest the view is exactly one unit per pixel; the
//! perspective grows with the lean, so the resting view has none.

/// The leaned view the lean key goes to: degrees, zoom.
pub const LEAN: (f32, f32) = (30.0, 0.5);
const EYE: f32 = 2500.0; // viewer's distance at 30 degrees and beyond, px
const DEPTH: f32 = 1500.0;

#[derive(Clone, Copy)]
pub struct Camera {
    pub tilt: f32,
    pub zoom: f32,
    from: (f32, f32),
    to: (f32, f32),
    t: f32,
    dur: f32,
}

impl Camera {
    pub fn new(tilt: f32, zoom: f32) -> Camera {
        Camera { tilt, zoom, from: (tilt, zoom), to: (tilt, zoom), t: 1.0, dur: 1.0 }
    }
    pub fn moving(&self) -> bool {
        self.t < self.dur
    }
    pub fn at_rest(&self) -> bool {
        self.tilt == 0.0 && self.zoom == 1.0
    }
    pub fn target(&self) -> (f32, f32) {
        self.to
    }
    pub fn go(&mut self, tilt: f32, zoom: f32, seconds: f32) {
        let zoom = zoom.clamp(0.25, 4.0);
        // a step that lands near a whole number is that number: rest must be exact
        let zoom = if (zoom - 1.0).abs() < 0.03 { 1.0 } else { zoom };
        (self.from, self.to, self.t, self.dur) = ((self.tilt, self.zoom), (tilt.clamp(-50.0, 50.0), zoom), 0.0, seconds);
    }
    pub fn step(&mut self, dt: f32) {
        if !self.moving() {
            return;
        }
        self.t = (self.t + dt).min(self.dur);
        if self.t >= self.dur {
            (self.tilt, self.zoom) = self.to;
            return;
        }
        let x = self.t / self.dur;
        let e = x * x * (3.0 - 2.0 * x);
        self.tilt = self.from.0 + (self.to.0 - self.from.0) * e;
        self.zoom = self.from.1 * (self.to.1 / self.from.1).powf(e);
    }
    fn parts(&self) -> (f32, f32, f32) {
        let a = self.tilt.to_radians();
        (a.sin(), a.cos(), (self.tilt.abs() / 30.0).min(1.0) / EYE)
    }
    /// World (x right, y down, z to the viewer; px) to clip space, column major. Depth: larger is nearer.
    pub fn matrix(&self, w: f32, h: f32) -> [[f32; 4]; 4] {
        let (s, c, p) = self.parts();
        let z = self.zoom;
        let (cx, cy) = ((w * 0.5).floor(), (h * 0.5).floor());
        // rows acting on (x - cx, y - cy, z, 1)
        let vx = [z, 0.0, 0.0, 0.0];
        let vy = [0.0, z * c, -z * s, 0.0];
        let vz = [0.0, z * s, z * c, 0.0];
        let ww = [0.0, -p * vz[1], -p * vz[2], 1.0];
        let kz = (1.0 - p * DEPTH) / (2.0 * DEPTH);
        let ox = 2.0 * cx / w - 1.0;
        let oy = 2.0 * cy / h - 1.0;
        let rows = [
            [0, 1, 2, 3].map(|i| 2.0 * vx[i] / w + ox * ww[i]),
            [0, 1, 2, 3].map(|i| -(2.0 * vy[i] / h + oy * ww[i])),
            [0, 1, 2, 3].map(|i| kz * (vz[i] + if i == 3 { DEPTH } else { 0.0 })),
            ww,
        ];
        let mut m = [[0.0; 4]; 4];
        for (r, row) in rows.iter().enumerate() {
            m[0][r] = row[0];
            m[1][r] = row[1];
            m[2][r] = row[2];
            m[3][r] = row[3] - row[0] * cx - row[1] * cy;
        }
        m
    }
    pub fn eye(&self) -> [f32; 3] {
        let (s, c, _) = self.parts();
        [0.0, s, c]
    }
    /// Where on the panel's face (z = 0) a window position points.
    pub fn unproject(&self, at: (f32, f32), w: f32, h: f32) -> (f32, f32) {
        let (s, c, p) = self.parts();
        let (cx, cy) = ((w * 0.5).floor(), (h * 0.5).floor());
        let (x, y) = (at.0 - cx, at.1 - cy);
        let py = y / (self.zoom * (c + y * s * p));
        let px = x * (1.0 - self.zoom * py * s * p) / self.zoom;
        (px + cx, py + cy)
    }
}
