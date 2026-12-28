//! What the page is showing.
use crate::atlas::Atlas;
use crate::camera::{Camera, LEAN};
use crate::curves::Curves;
use crate::field::Field;
use crate::list::{List, Row};
use crate::text::Text;

pub const SIZES: [f32; 4] = [11.0, 12.0, 13.0, 15.0];
pub const MODES: [&str; 3] = ["atlas", "curves", "mixed"];
/// Coverage is raised to this power before blending (sRGB values, as desktop text is): day, night.
/// Below 1 makes text heavier. Tuned until the ink over the first rows weighs what Chromium's does at
/// 11 and 13 px (`tools/evidence.sh` prints the figures).
pub const GAMMA: [f32; 2] = [1.2, 1.0];

#[derive(Clone, Copy, PartialEq)]
pub enum Focus {
    List,
    Field,
}

pub struct App {
    pub text: Text,
    pub atlas: Atlas,
    pub curves: Curves,
    pub list: List,
    pub field: Field,
    pub camera: Camera,
    pub focus: Focus,
    pub mode: usize,
    pub size: f32,
    pub night: bool,
    /// Curves mode: stretch outlines so that x-height is a whole number of pixels.
    pub snap: bool,
    /// Mixed mode: share of curves, 0 at rest, 1 while the camera is away from it.
    pub mix: f32,
    pub paused: bool,
    pub gamma: [f32; 2],
    pub win: (f32, f32),
}

impl App {
    pub fn new(win: (f32, f32), size: f32) -> App {
        let mut app = App {
            text: Text::new(),
            atlas: Atlas::default(),
            curves: Curves::default(),
            list: List::default(),
            field: Field::new(size, 0),
            camera: Camera::new(0.0, 1.0),
            focus: Focus::List,
            mode: 0,
            size,
            night: false,
            snap: true,
            mix: 0.0,
            paused: false,
            gamma: GAMMA,
            win,
        };
        app.relayout();
        app
    }

    pub fn row_h(&self) -> f32 {
        (self.size * 1.85).round()
    }

    pub fn relayout(&mut self) {
        let l = crate::page::geometry(self.win, self.row_h());
        self.list.resize(self.row_h(), l.list.h);
    }

    pub fn set_rows(&mut self, rows: Vec<Row>) {
        if self.paused && !self.list.rows.is_empty() {
            return;
        }
        let first = self.list.rows.is_empty();
        self.list.set_rows(rows);
        if first && self.list.selected.is_none() {
            self.list.selected = self.list.shown.get(3).map(|&i| self.list.rows[i].pid);
        }
    }

    pub fn set_size(&mut self, size: f32) {
        self.size = size;
        self.field.style(size, self.text.family);
        self.relayout();
    }

    pub fn set_family(&mut self, family: usize) {
        self.text.set_family(family);
        self.field.style(self.size, family);
    }

    pub fn lean(&mut self) {
        if self.camera.target() == (0.0, 1.0) {
            self.camera.go(LEAN.0, LEAN.1, 0.6);
        } else {
            self.camera.go(0.0, 1.0, 0.6);
        }
    }

    pub fn moving(&self) -> bool {
        self.camera.moving() || self.list.moving() || self.mix_target() != self.mix
    }

    fn mix_target(&self) -> f32 {
        if self.mode == 2 && !self.camera.at_rest() { 1.0 } else if self.mode == 2 { 0.0 } else { self.mix }
    }

    pub fn step(&mut self, dt: f32) {
        self.camera.step(dt);
        if self.list.moving() {
            self.list.step(dt);
        }
        // to curves at once as the camera leaves: motion hides the change, and a cross-fade would show the
        // bitmaps resampled off their grid. Back to the bitmaps gently once it has arrived, where they are exact.
        let to = self.mix_target();
        self.mix = if to > self.mix { to } else { (self.mix - dt / 0.18).max(to) };
    }
}
