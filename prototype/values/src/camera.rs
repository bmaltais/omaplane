//! The camera: straight-on and perspective at rest, with the plane z = 0 at exactly one unit per pixel
//! (clip w = 1 - p z, p constant). Lean and zoom move the plane, as the plane's navigation does.

/// The leaned view the lean key goes to: degrees, zoom.
pub const LEAN: (f32, f32) = (32.0, 0.92);

#[derive(Clone, Copy)]
pub struct Camera {
    pub tilt: f32,
    pub zoom: f32,
    /// Viewer's distance from the plane z = 0, px.
    pub eye: f32,
    from: (f32, f32),
    to: (f32, f32),
    t: f32,
    dur: f32,
    /// The point of the plane seen at the window's middle, for close pictures; else the middle itself.
    pub look: Option<(f32, f32)>,
}

impl Camera {
    pub fn new(eye: f32) -> Camera {
        Camera { tilt: 0.0, zoom: 1.0, eye, from: (0.0, 1.0), to: (0.0, 1.0), t: 1.0, dur: 1.0, look: None }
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
        // no time to move in: be there
        if seconds <= 0.0 {
            (self.tilt, self.zoom) = self.to;
        }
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
    fn centre(w: f32, h: f32) -> (f32, f32) {
        ((w * 0.5).floor(), (h * 0.5).floor())
    }
    /// World (x right, y down, z to the viewer; px) to clip space, column major. Depth: larger is nearer.
    pub fn matrix(&self, w: f32, h: f32) -> [[f32; 4]; 4] {
        let (s, c) = self.tilt.to_radians().sin_cos();
        let p = 1.0 / self.eye;
        let depth = (0.7 * self.eye).min(1500.0);
        let z = self.zoom;
        let (cx, cy) = Camera::centre(w, h);
        let (px, py) = self.look.unwrap_or((cx, cy));
        // rows acting on (x - px, y - py, z, 1)
        let vx = [z, 0.0, 0.0, 0.0];
        let vy = [0.0, z * c, -z * s, 0.0];
        let vz = [0.0, z * s, z * c, 0.0];
        let ww = [0.0, -p * vz[1], -p * vz[2], 1.0];
        let kz = (1.0 - p * depth) / (2.0 * depth);
        let ox = 2.0 * cx / w - 1.0;
        let oy = 2.0 * cy / h - 1.0;
        let rows = [
            [0, 1, 2, 3].map(|i| 2.0 * vx[i] / w + ox * ww[i]),
            [0, 1, 2, 3].map(|i| -(2.0 * vy[i] / h + oy * ww[i])),
            [0, 1, 2, 3].map(|i| kz * (vz[i] + if i == 3 { depth } else { 0.0 })),
            ww,
        ];
        let mut m = [[0.0; 4]; 4];
        for (r, row) in rows.iter().enumerate() {
            m[0][r] = row[0];
            m[1][r] = row[1];
            m[2][r] = row[2];
            m[3][r] = row[3] - row[0] * px - row[1] * py;
        }
        m
    }
    /// Direction to the viewer, in the world.
    pub fn view_dir(&self) -> [f32; 3] {
        let (s, c) = self.tilt.to_radians().sin_cos();
        [0.0, s, c]
    }
    /// Where on the window a point of the world is seen.
    pub fn project(&self, p: [f32; 3], w: f32, h: f32) -> (f32, f32) {
        let m = self.matrix(w, h);
        let at = |r: usize| m[0][r] * p[0] + m[1][r] * p[1] + m[2][r] * p[2] + m[3][r];
        ((at(0) / at(3) * 0.5 + 0.5) * w, (0.5 - at(1) / at(3) * 0.5) * h)
    }
    /// The ray from the viewer through a window position: a point and a direction in the world.
    pub fn ray(&self, at: (f32, f32), w: f32, h: f32) -> ([f32; 3], [f32; 3]) {
        let (s, c) = self.tilt.to_radians().sin_cos();
        let (cx, cy) = Camera::centre(w, h);
        // from the viewer's frame back to the world's (without the centre)
        let back = |v: [f32; 3]| [v[0] / self.zoom, (c * v[1] + s * v[2]) / self.zoom, (c * v[2] - s * v[1]) / self.zoom];
        let o = back([0.0, 0.0, self.eye]);
        let d = back([at.0 - cx, at.1 - cy, -self.eye]);
        let (px, py) = self.look.unwrap_or((cx, cy));
        ([o[0] + px, o[1] + py, o[2]], d)
    }
}
