//! The geometry of the sun as a tight fan: where each ray lies, whether the fan stays readable, and the room
//! it needs. No drawing.
//!
//! Two rows of pitch `PITCH` whose inner ends lie `R0` from the centre just touch when their rays are
//! `2 atan(PITCH / 2 R0)` apart. With `R0` 96 that is 14.25 degrees: 7 entries stay within a quarter turn of
//! the chosen one (6 with three dividers), 25 fit the circle. Words that began at 56 would hold 4 and 14, at 72
//! 5 and 19, at 120 8 and 31; 96 holds the menus there are and reads most like a list without costing travel.
//! The outer ring of a submenu starts its words just outside the first disk (at about 250 for the surface's
//! menu), so its rays lie only some 5.5 degrees apart, its words are almost level and many more stay readable:
//! 17 entries without dividers stay within a quarter turn of any chosen one.
use std::f32::consts::{PI, TAU};

/// The size of a dial.
#[derive(Clone, Copy, PartialEq)]
pub struct Size {
    /// Where the words begin, from the centre.
    pub r0: f32,
    /// The centre's own radius: as large as what it shows needs, and no larger.
    pub centre: f32,
}
/// A menu's own dial: its centre shows what the chosen entry would do.
pub const FIRST: Size = Size { r0: 96.0, centre: 54.0 };
/// Between the middles of neighbouring rows at their inner ends.
pub const PITCH: f32 = 24.0;
/// Extra room a divider takes, in steps.
const GAP: f32 = 0.4;
/// How far the disk under the words goes past the first and last ray, in steps.
pub const END: f32 = 0.75;

pub struct Fan {
    pub size: Size,
    /// Each ray's place, in steps from the first.
    pub at: Vec<f32>,
}
impl Fan {
    /// `breaks`: for each entry, whether a divider comes before it.
    pub fn new(breaks: impl IntoIterator<Item = bool>, size: Size) -> Fan {
        let mut next = 0.0;
        let at = breaks.into_iter().enumerate().map(|(i, b)| {
            let here = if i > 0 && b { next + GAP } else { next };
            next = here + 1.0;
            here
        }).collect();
        Fan { size, at }
    }
    /// The angle between neighbouring rays.
    pub fn step(&self) -> f32 {
        2.0 * (PITCH * 0.5 / self.size.r0).atan()
    }
    /// From the first ray to the last.
    pub fn span(&self) -> f32 {
        self.at.last().copied().unwrap_or(0.0) * self.step()
    }
    /// All rays fit the circle.
    pub fn fits(&self) -> bool {
        self.span() + self.step() <= TAU
    }
    /// No word goes past upright, whichever entry is chosen.
    pub fn readable(&self) -> bool {
        self.span() <= PI * 0.5 + 1e-3
    }
    /// The circle is full: the last entry goes on to the first.
    pub fn wraps(&self) -> bool {
        self.fits() && self.span() + 2.0 * self.step() > TAU
    }
    /// The place that lies at the right when the fan is turned to `turned` entries (between two, in between).
    fn place(&self, turned: f32) -> f32 {
        let n = self.at.len();
        if n == 0 {
            return 0.0;
        }
        let (round, t) = if self.wraps() {
            let k = (turned / n as f32).floor();
            (k * TAU / self.step(), turned - k * n as f32)
        } else {
            (0.0, turned.clamp(0.0, (n - 1) as f32))
        };
        let i = (t.floor() as usize).min(n - 1);
        let next = self.at.get(i + 1).copied().unwrap_or(TAU / self.step());
        round + self.at[i] + (next - self.at[i]) * (t - i as f32)
    }
    /// The angle of the first ray, not brought back into one turn.
    pub fn first(&self, turned: f32) -> f32 {
        -self.place(turned) * self.step()
    }
    /// The angle of ray `i`, clockwise from level at the right.
    pub fn angle(&self, i: usize, turned: f32) -> f32 {
        ((self.at[i] - self.place(turned)) * self.step() + PI).rem_euclid(TAU) - PI
    }
    /// The groups: for each, its first and last entry.
    pub fn groups(&self) -> Vec<(usize, usize)> {
        let mut out: Vec<(usize, usize)> = Vec::new();
        for i in 0..self.at.len() {
            match out.last_mut() {
                Some(g) if self.at[i] - self.at[i - 1] < 1.0 + GAP * 0.5 => g.1 = i,
                _ => out.push((i, i)),
            }
        }
        out
    }
    /// How far from the centre the fan reaches, whichever entry is chosen: left, top, right, bottom. `reach`:
    /// the outer radius; `axis`: the angle the chosen one lies at.
    pub fn room(&self, reach: f32, axis: f32) -> [f32; 4] {
        let most = self.span() + END * self.step();
        let most = if self.wraps() { PI } else { most.min(PI) };
        let mut room = [-self.size.centre, -self.size.centre, self.size.centre, self.size.centre];
        // the arc's two ends, and where it passes level or upright
        let passed = [-PI, -PI * 0.5, 0.0, PI * 0.5].into_iter().filter(|a| ((a - axis + PI).rem_euclid(TAU) - PI).abs() <= most);
        for a in passed.chain([axis - most, axis + most]) {
            let (s, c) = a.sin_cos();
            room = [room[0].min(reach * c), room[1].min(reach * s), room[2].max(reach * c), room[3].max(reach * s)];
        }
        room
    }
}
