//! What the page is showing.
use crate::anim::{Anim, St};
use crate::atlas::Atlas;
use crate::camera::{Camera, LEAN};
use crate::colour::ACCENTS;
use crate::curves::Curves;
use crate::page::Hot;
use crate::sets::{Over, Set, load_all};
use crate::text::Text;
use std::path::PathBuf;

/// Coverage is raised to this power before blending: day, night (from the text prototype).
const GAMMA: [f32; 2] = [1.2, 1.0];
/// Meters of the desk move at this rate while it plays.
pub const METER_HZ: f32 = 30.0;
/// Viewer's distance from the plane: far on the board, so that heights show by light alone, and the desk's
/// as the leaning-surface prototype had it.
pub const EYE_BOARD: f32 = 9000.0;
pub const EYE_DESK: f32 = 2500.0;

#[derive(Clone, Copy, PartialEq)]
pub enum View {
    Board,
    Desk,
}

/// The values of the live copies on the board.
pub struct Live {
    pub key: bool,
    pub icon: bool,
    pub switch: bool,
    pub check: bool,
    pub radio: usize,
    pub strip: usize,
    pub slider: i32,
    pub dial: i32,
    pub chip: bool,
    pub tab: usize,
    pub list: usize,
    pub table: usize,
    pub scroll: i32,
    pub menu: usize,
}
impl Default for Live {
    fn default() -> Live {
        Live { key: false, icon: false, switch: true, check: true, radio: 0, strip: 1, slider: 40, dial: 65, chip: false, tab: 0, list: 1, table: 0, scroll: 30, menu: 1 }
    }
}

pub struct Desk {
    pub volume: [i32; 4],
    pub mute: [bool; 4],
    pub playing: bool,
    /// Seconds of meter movement.
    pub clock: f32,
    /// Degrees of the leaning panel.
    pub angle: f32,
}

pub struct App {
    pub text: Text,
    pub atlas: Atlas,
    pub curves: Curves,
    pub camera: Camera,
    /// Share of curves in level text: 0 at rest, 1 while the camera is away from it.
    pub mix: f32,
    pub gamma: [f32; 2],
    pub win: (f32, f32),
    /// The sets as tuned now, and as their files have them.
    pub sets: Vec<Set>,
    loaded: Vec<Set>,
    pub cur: usize,
    pub mine: PathBuf,
    pub view: View,
    pub night: bool,
    pub accent: usize,
    pub tuner: bool,
    /// Glass covers on the gauges; velvet where a part names it.
    pub glass: bool,
    pub velvet: bool,
    /// The page is 1920 by 1080, so the window starts full screen: a tiled one would cut it off.
    pub fullscreen: bool,
    pub quit: bool,
    /// The role whose numbers the tuner shows.
    pub role: &'static str,
    pub anim: Anim,
    pub live: Live,
    pub desk: Desk,
    pub focus: String,
    pub hover: Option<String>,
    pub pressed: Option<String>,
    /// The last number the tuner set, for the headless checks.
    pub tuned: String,
    pub note: String,
    /// From the last frame.
    pub hots: Vec<Hot>,
}

impl App {
    pub fn new(win: (f32, f32), mine: PathBuf) -> Result<App, String> {
        let loaded = load_all(&mine)?;
        Ok(App {
            text: Text::new(),
            atlas: Atlas::default(),
            curves: Curves::default(),
            camera: Camera::new(EYE_BOARD),
            mix: 0.0,
            gamma: GAMMA,
            win,
            sets: loaded.clone(),
            loaded,
            cur: 0,
            mine,
            view: View::Board,
            night: false,
            accent: 0,
            tuner: true,
            glass: true,
            velvet: false,
            fullscreen: true,
            quit: false,
            role: "key",
            anim: Anim::default(),
            live: Live::default(),
            desk: Desk { volume: [72, 45, 60, 30], mute: [false, false, false, true], playing: false, clock: 1.3, angle: 20.0 },
            focus: "live.slider".into(),
            hover: None,
            pressed: None,
            tuned: "none".into(),
            note: String::new(),
            hots: Vec::new(),
        })
    }

    pub fn set(&self) -> &Set {
        &self.sets[self.cur]
    }
    pub fn pick_set(&mut self, i: usize) -> bool {
        if i >= self.sets.len() {
            self.note = "no saved set yet: S saves one".into();
            return true;
        }
        self.cur = i;
        self.anim.clear();
        self.note.clear();
        true
    }
    /// Writes the numbers as they are to `mine`, which becomes the fourth set; the set they came from goes
    /// back to what its file has.
    pub fn save(&mut self) {
        if let Err(e) = self.set().save(&self.mine) {
            self.note = format!("not saved: {e}");
            return;
        }
        let mut mine = self.set().clone();
        mine.name = "mine".into();
        self.sets[self.cur] = self.loaded[self.cur].clone();
        self.sets.truncate(3);
        self.loaded.truncate(3);
        self.sets.push(mine.clone());
        self.loaded.push(mine);
        self.cur = 3;
        self.note = format!("saved to {}", self.mine.display());
    }
    pub fn reset(&mut self) {
        self.sets[self.cur] = self.loaded[self.cur].clone();
        self.anim.clear();
        self.note = format!("{} as loaded", self.set().name);
    }
    pub fn tune(&mut self, section: &str, key: &str, v: f32) -> bool {
        let cur = self.cur;
        let was = self.sets[cur].v(section, key);
        self.sets[cur].put(section, key, v);
        self.tuned = format!("{section}.{key}={v}");
        was != v
    }
    pub fn over(&mut self, o: Over, v: f32) -> bool {
        self.tune("overall", o.key(), v)
    }

    /// The state of something that can be pointed at and pressed. `on` wins over pointed.
    pub fn state(&self, id: &str, on: bool) -> St {
        let hover = self.hover.as_deref() == Some(id);
        if self.pressed.as_deref() == Some(id) {
            St::Pressed
        } else if on {
            St::On
        } else if hover {
            St::Pointed
        } else {
            St::Rest
        }
    }

    pub fn set_view(&mut self, view: View) {
        self.view = view;
        self.camera.eye = if view == View::Board { EYE_BOARD } else { EYE_DESK };
        self.camera.go(0.0, 1.0, 0.0);
        self.anim.clear();
        (self.hover, self.pressed) = (None, None);
        self.focus = if view == View::Board { "live.slider".into() } else { "desk.dial.1".into() };
    }
    pub fn lean_camera(&mut self) {
        let seconds = if self.anim.reduced { 0.0 } else { 0.6 };
        if self.camera.target() == (0.0, 1.0) {
            self.camera.go(LEAN.0, LEAN.1, seconds);
        } else {
            self.camera.go(0.0, 1.0, seconds);
        }
    }

    /// The level of a desk meter, 0 to 1.
    pub fn level(&self, i: usize) -> f32 {
        if self.desk.mute[i] {
            return 0.0;
        }
        let (t, k) = (self.desk.clock, i as f32);
        let wave = 0.62 + 0.24 * (t * 7.1 + k * 2.1).sin() * (t * 1.3 + k).cos() + 0.14 * (t * 17.3 + k * 4.0).sin();
        (self.desk.volume[i] as f32 / 100.0 * wave).clamp(0.0, 1.0)
    }
    pub fn meters_move(&self) -> bool {
        self.view == View::Desk && self.desk.playing
    }

    pub fn moving(&self) -> bool {
        self.camera.moving() || self.mix_target() != self.mix || self.anim.moving()
    }
    fn mix_target(&self) -> f32 {
        if self.camera.at_rest() { 0.0 } else { 1.0 }
    }
    pub fn step(&mut self, dt: f32) {
        self.anim.now += dt;
        self.camera.step(dt);
        // to curves at once as the camera leaves, back to the bitmaps over 180 ms once it has arrived
        let to = self.mix_target();
        self.mix = if to > self.mix { to } else { (self.mix - dt / 0.18).max(to) };
    }

    /// One line about the state, for the headless checks.
    pub fn line(&self) -> String {
        let l = &self.live;
        let b = u8::from;
        let over: Vec<String> = Over::ALL.iter().map(|&o| format!("{}={}", o.key(), self.set().over(o))).collect();
        format!(
            "set {} sets {} view {} night {} glass {} velvet {} accent {} tuner {} reduced {} role {} focus {} key {} icon {} switch {} check {} radio {} strip {} slider {} dial {} chip {} tab {} list {} table {} scroll {} menu {} volume {:?} mute {:?} playing {} tilt {} hover {} pressed {} tuned {} {}",
            self.set().name,
            self.sets.len(),
            if self.view == View::Board { "board" } else { "desk" },
            b(self.night),
            b(self.glass),
            b(self.velvet),
            ACCENTS[self.accent].0,
            b(self.tuner),
            b(self.anim.reduced),
            self.role,
            self.focus,
            b(l.key),
            b(l.icon),
            b(l.switch),
            b(l.check),
            l.radio,
            l.strip,
            l.slider,
            l.dial,
            b(l.chip),
            l.tab,
            l.list,
            l.table,
            l.scroll,
            l.menu,
            self.desk.volume,
            self.desk.mute.map(u8::from),
            b(self.desk.playing),
            self.camera.target().0,
            self.hover.as_deref().unwrap_or("none"),
            self.pressed.as_deref().unwrap_or("none"),
            self.tuned,
            over.join(" "),
        )
    }
}
