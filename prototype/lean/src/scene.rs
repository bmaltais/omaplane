//! Where everything is: surfaces (level or leaning), consoles on them, and each control in its surface's
//! own coordinates (u to the right, v down the surface, h out of it). The page draws from this and the
//! pointer is tested against it.

/// A plane that elements sit on square: a point of it, and how far its far edge is raised.
#[derive(Clone, Copy)]
pub struct Surface {
    pub origin: [f32; 3],
    /// Radians. Turns about the horizontal axis; 0 is level.
    pub angle: f32,
}

impl Surface {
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

#[derive(Clone, Copy)]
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
}

pub const STRIPS: usize = 4;
pub const NAMES: [&str; STRIPS] = ["Browser", "Music", "Speakers", "Microphone"];
const STRIP_W: f32 = 145.0;
const SIDE: f32 = 10.0;
/// The console: width, length of the leaning panel along its slope, depth of the level panel.
pub const WIDTH: f32 = SIDE * 2.0 + STRIP_W * STRIPS as f32;
pub const BACK: f32 = 352.0;
pub const FRONT: f32 = 124.0;
/// The canvas lies this far under the level faces.
pub const CANVAS_Z: f32 = -10.0;

pub const DIAL_R: f32 = 28.0;
pub const DIAL_H: f32 = 16.0;
/// Radius of the arc round the dial.
pub const ARC_R: f32 = 39.0;
/// The arc's ends, radians clockwise from "right": bottom left to bottom right, 270 degrees.
pub const SWEEP: (f32, f32) = (std::f32::consts::PI * 0.75, std::f32::consts::PI * 2.25);
pub const KNOB_H: f32 = 12.0;
pub const KEY_H: f32 = 8.0;
pub const WELL_Z: f32 = -4.0;
/// The accent fill stands in its well up to here, so that the well's shadow does not turn it brown.
pub const FILL_Z: f32 = -1.5;
/// Pointer travel of a slider's knob from 0 to 100, along the surface; also of the up-and-down dial drag.
pub const TRAVEL: f32 = 150.0;
const KNOB_AT_0: f32 = 330.0;

pub const LABEL_V: f32 = 38.0;
/// The light tube: along the far edge, this far down the panel and out of it.
pub const TUBE_V: f32 = 8.0;
pub const TUBE_H: f32 = 14.0;
pub const TUBE_R: f32 = 3.5;
/// The tube ends this far from the panel's sides.
pub const TUBE_U: f32 = 14.0;
pub const DIAL_V: f32 = 94.0;
pub const VALUE_V: f32 = 154.0;

pub fn strip_u(i: usize) -> f32 {
    SIDE + STRIP_W * i as f32
}
pub fn strip_mid(i: usize) -> f32 {
    (strip_u(i) + STRIP_W * 0.5).floor()
}
/// On the leaning panel.
pub fn strip_area(i: usize) -> Rect {
    Rect::new(strip_u(i), 0.0, STRIP_W, BACK)
}
pub fn dial_centre(i: usize) -> (f32, f32) {
    (strip_mid(i), DIAL_V)
}
pub fn groove(i: usize) -> Rect {
    Rect::new(strip_mid(i) - 5.0, 170.0, 10.0, 172.0)
}
/// Where a click or drag counts as the slider.
pub fn slider_area(i: usize) -> Rect {
    Rect::new(strip_mid(i) - 19.0, 168.0, 38.0, 176.0)
}
pub fn meter(i: usize) -> Rect {
    Rect::new(strip_mid(i) + 28.0, 170.0, 9.0, 172.0)
}
pub fn knob_v(value: i32) -> f32 {
    (KNOB_AT_0 - value as f32 / 100.0 * TRAVEL).round()
}
pub fn knob(i: usize, value: i32) -> Rect {
    Rect::new(strip_mid(i) - 17.0, knob_v(value) - 9.0, 34.0, 18.0)
}
/// The slider's value for a knob at `v`.
pub fn value_at(v: f32) -> i32 {
    ((KNOB_AT_0 - v) / TRAVEL * 100.0).round().clamp(0.0, 100.0) as i32
}

// on the level panel; v from the hinge towards the user
pub fn mute_key(i: usize) -> Rect {
    Rect::new(strip_mid(i) - 36.0, 14.0, 72.0, 28.0)
}
/// Previous, play or pause, next.
pub fn transport_key(k: usize) -> Rect {
    Rect::new(20.0 + 48.0 * k as f32, 54.0, 40.0, 28.0)
}
pub fn done_key() -> Rect {
    Rect::new(WIDTH - 110.0, 54.0, 90.0, 28.0)
}
pub const LINE_V: f32 = 107.0;

/// One console: the left end of its hinge in the world (z = 0) and the angle of its back panel.
#[derive(Clone, Copy)]
pub struct Console {
    pub x: f32,
    pub y: f32,
    pub angle: f32,
}

impl Console {
    pub fn front(&self) -> Surface {
        Surface { origin: [self.x, self.y, 0.0], angle: 0.0 }
    }
    /// v runs from the far edge (0) down to the hinge (`BACK`).
    pub fn back(&self) -> Surface {
        let (s, c) = self.angle.sin_cos();
        Surface { origin: [self.x, self.y - BACK * c, BACK * s], angle: self.angle }
    }
}

const GAP: f32 = 16.0;
const MARGIN: f32 = 24.0;
/// The hinge lies this far below the window's middle, so that one console is about centred.
const HINGE: f32 = 114.0;
const ROW: f32 = BACK + FRONT + 24.0;

pub fn grid(count: usize) -> (usize, usize) {
    match count {
        1 => (1, 1),
        2 => (2, 1),
        4 => (2, 2),
        _ => (3, 2),
    }
}
fn block_width(count: usize) -> f32 {
    let cols = grid(count).0 as f32;
    cols * WIDTH + (cols - 1.0) * GAP
}
/// How far sideways the block must go from the middle to stand at a side of the window. A raised far edge
/// is seen larger, so it, not the hinge, must stay inside the window.
fn side_shift(win_w: f32, count: usize, angle: f32, eye: f32) -> f32 {
    let half = win_w * 0.5;
    let swell = eye / (eye - BACK * angle.sin());
    (half - (half - MARGIN) / swell).max(MARGIN).mul_add(-1.0, half - block_width(count) * 0.5).max(0.0).floor()
}

/// The consoles of a window: the block at the middle or a side (-1, 0, 1), then moved by `pan`. Whole
/// pixels, so level text stays sharp.
pub fn consoles(win: (f32, f32), count: usize, side: f32, pan: (f32, f32), angle: f32, eye: f32) -> Vec<Console> {
    let (cols, rows) = grid(count);
    let x0 = ((win.0 - block_width(count)) * 0.5 + side * side_shift(win.0, count, angle, eye) + pan.0).round();
    let y0 = ((win.1 * 0.5).floor() + HINGE - (rows as f32 - 1.0) * ROW * 0.5 + pan.1).round();
    (0..count).map(|i| Console { x: x0 + (i % cols) as f32 * (WIDTH + GAP), y: y0 + (i / cols) as f32 * ROW, angle }).collect()
}
