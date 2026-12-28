//! Sheets that things sit on square, and rectangles on them (u to the right, v down the sheet, h out of it).

/// A plane that elements sit on square: a point of it, and how far its far edge is raised.
#[derive(Clone, Copy)]
pub struct Surface {
    pub origin: [f32; 3],
    /// Radians. Turns about the horizontal axis; 0 is level.
    pub angle: f32,
}

impl Surface {
    pub const LEVEL: Surface = Surface { origin: [0.0; 3], angle: 0.0 };
    fn turn(v: [f32; 3], a: f32) -> [f32; 3] {
        let (s, c) = a.sin_cos();
        [v[0], v[1] * c + v[2] * s, v[2] * c - v[1] * s]
    }
    pub fn world(&self, p: [f32; 3]) -> [f32; 3] {
        let q = Surface::turn(p, self.angle);
        [q[0] + self.origin[0], q[1] + self.origin[1], q[2] + self.origin[2]]
    }
    pub fn local(&self, p: [f32; 3]) -> [f32; 3] {
        let o = self.origin;
        Surface::turn([p[0] - o[0], p[1] - o[1], p[2] - o[2]], -self.angle)
    }
    pub fn local_dir(&self, d: [f32; 3]) -> [f32; 3] {
        Surface::turn(d, -self.angle)
    }
    /// Local to world, column major.
    pub fn matrix(&self) -> [[f32; 4]; 4] {
        let col = |v: [f32; 3], w: f32| [v[0], v[1], v[2], w];
        [col(Surface::turn([1.0, 0.0, 0.0], self.angle), 0.0), col(Surface::turn([0.0, 1.0, 0.0], self.angle), 0.0), col(Surface::turn([0.0, 0.0, 1.0], self.angle), 0.0), col(self.origin, 1.0)]
    }
}

#[derive(Clone, Copy, Debug)]
pub struct Rect {
    pub x: f32,
    pub y: f32,
    pub w: f32,
    pub h: f32,
}
impl Rect {
    pub fn new(x: f32, y: f32, w: f32, h: f32) -> Rect {
        Rect { x, y, w, h }
    }
    /// A square round a centre.
    pub fn round(c: (f32, f32), r: f32) -> Rect {
        Rect::new(c.0 - r, c.1 - r, 2.0 * r, 2.0 * r)
    }
    /// Of a size round a centre.
    pub fn mid(c: (f32, f32), w: f32, h: f32) -> Rect {
        Rect::new((c.0 - w * 0.5).round(), (c.1 - h * 0.5).round(), w, h)
    }
    pub fn has(&self, p: (f32, f32)) -> bool {
        p.0 >= self.x && p.0 < self.x + self.w && p.1 >= self.y && p.1 < self.y + self.h
    }
    pub fn grow(&self, d: f32) -> Rect {
        Rect::new(self.x - d, self.y - d, self.w + 2.0 * d, self.h + 2.0 * d)
    }
    pub fn corners(&self) -> [f32; 4] {
        [self.x, self.y, self.x + self.w, self.y + self.h]
    }
    pub fn centre(&self) -> (f32, f32) {
        (self.x + self.w * 0.5, self.y + self.h * 0.5)
    }
    pub fn half_least(&self) -> f32 {
        self.w.min(self.h) * 0.5
    }
}
