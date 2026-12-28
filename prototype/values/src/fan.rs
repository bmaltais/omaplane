//! The geometry of the sun as a tight fan: where each ray lies, whether the fan stays readable, and the room
//! it needs. No drawing.
//!
//! Two rows of pitch `PITCH` whose inner ends lie `R0` from the centre just touch when their rays are
//! `2 atan(PITCH / 2 R0)` apart. With `R0` 96 that is 14.25 degrees: 7 entries stay within a quarter turn of
//! the chosen one (6 with three dividers), 25 fit the circle. A centre of 56 would hold 4 and 14, one of 72
//! 5 and 19, of 120 8 and 31; 96 holds the menus there are and reads most like a list without costing travel.
use std::f32::consts::{PI, TAU};

/// Where the words begin, from the centre.
pub const R0: f32 = 96.0;
/// The centre's own radius.
pub const CENTRE: f32 = R0 - 8.0;
/// Between the middles of neighbouring rows at their inner ends.
pub const PITCH: f32 = 24.0;
/// Extra room a divider takes, in steps.
const GAP: f32 = 0.4;

/// The angle between neighbouring rays.
pub fn step() -> f32 {
    2.0 * (PITCH * 0.5 / R0).atan()
}

pub struct Fan {
    /// Each ray's place, in steps from the first.
    pub at: Vec<f32>,
}
impl Fan {
    /// `breaks`: for each entry, whether a divider comes before it.
    pub fn new(breaks: impl IntoIterator<Item = bool>) -> Fan {
        let mut next = 0.0;
        let at = breaks.into_iter().enumerate().map(|(i, b)| {
            let here = if i > 0 && b { next + GAP } else { next };
            next = here + 1.0;
            here
        }).collect();
        Fan { at }
    }
    /// From the first ray to the last.
    pub fn span(&self) -> f32 {
        self.at.last().copied().unwrap_or(0.0) * step()
    }
    /// All rays fit the circle.
    pub fn fits(&self) -> bool {
        self.span() + step() <= TAU
    }
    /// The circle is full: the last entry goes on to the first.
    pub fn wraps(&self) -> bool {
        self.fits() && self.span() + 2.0 * step() > TAU
    }
    /// The place that lies at the right when the fan is turned to `turned` entries (between two, in between).
    fn place(&self, turned: f32) -> f32 {
        let n = self.at.len();
        if n == 0 {
            return 0.0;
        }
        let (round, t) = if self.wraps() {
            let k = (turned / n as f32).floor();
            (k * TAU / step(), turned - k * n as f32)
        } else {
            (0.0, turned.clamp(0.0, (n - 1) as f32))
        };
        let i = (t.floor() as usize).min(n - 1);
        let next = self.at.get(i + 1).copied().unwrap_or(TAU / step());
        round + self.at[i] + (next - self.at[i]) * (t - i as f32)
    }
    /// The angle of ray `i`, clockwise from level at the right.
    pub fn angle(&self, i: usize, turned: f32) -> f32 {
        ((self.at[i] - self.place(turned)) * step() + PI).rem_euclid(TAU) - PI
    }
    /// How far from the centre the fan reaches, whichever entry is chosen: left, top, right, bottom. `long`:
    /// each word's length from `R0`, when level.
    pub fn room(&self, long: &[f32]) -> [f32; 4] {
        let mut room = [-CENTRE, -CENTRE, CENTRE, CENTRE];
        for chosen in 0..self.at.len() {
            for (i, &len) in long.iter().enumerate() {
                let (s, c) = self.angle(i, chosen as f32).sin_cos();
                for (u, v) in [(R0, -PITCH * 0.6), (R0 + len, -PITCH * 0.6), (R0 + len, PITCH * 0.6), (R0, PITCH * 0.6)] {
                    let (x, y) = (u * c - v * s, u * s + v * c);
                    room = [room[0].min(x), room[1].min(y), room[2].max(x), room[3].max(y)];
                }
            }
        }
        room
    }
}
