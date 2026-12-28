//! What the page is showing.
use crate::atlas::Atlas;
use crate::camera::{Camera, LEAN};
use crate::curves::Curves;
use crate::scene::{Console, STRIPS, consoles};
use crate::text::Text;
use crate::trials::Trial;

/// Coverage is raised to this power before blending: day, night (from the text prototype).
const GAMMA: [f32; 2] = [1.2, 1.0];
pub const ANGLES: [f32; 6] = [0.0, 10.0, 15.0, 20.0, 30.0, 40.0];
pub const COUNTS: [usize; 4] = [1, 2, 4, 6];
pub const EYES: [f32; 5] = [1200.0, 1800.0, 2500.0, 4000.0, 8000.0];
/// Meters move at this rate while not frozen.
pub const METER_HZ: f32 = 30.0;

/// How the sun treats a leaning surface.
#[derive(Clone, Copy, PartialEq)]
pub enum Light {
    Between,
    True,
    Evened,
}
impl Light {
    pub const ALL: [Light; 3] = [Light::Between, Light::True, Light::Evened];
    pub fn name(self) -> &'static str {
        match self {
            Light::Between => "between",
            Light::True => "true",
            Light::Evened => "evened",
        }
    }
    /// The share of a surface's angle by which the lights turn with it.
    pub fn follow(self) -> f32 {
        match self {
            Light::Between => 0.7,
            Light::True => 0.0,
            Light::Evened => 1.0,
        }
    }
}

/// The light strip along the far edge of a leaning panel.
#[derive(Clone, Copy, PartialEq)]
pub enum Neon {
    Off,
    White,
    Accent,
}
impl Neon {
    pub const ALL: [Neon; 3] = [Neon::Off, Neon::White, Neon::Accent];
    pub fn name(self) -> &'static str {
        match self {
            Neon::Off => "off",
            Neon::White => "white",
            Neon::Accent => "accent",
        }
    }
}

#[derive(Clone, Copy, PartialEq)]
pub enum Controls {
    Both,
    Dial,
    Slider,
}
impl Controls {
    pub fn dials(self) -> bool {
        self != Controls::Slider
    }
    pub fn sliders(self) -> bool {
        self != Controls::Dial
    }
}

/// Something the pointer can be on. `Strip` is the bare panel of a strip.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Target {
    Dial(usize),
    Slider(usize),
    Mute(usize),
    Transport(usize),
    Done,
    Strip(usize),
    Panel,
}

pub struct App {
    pub text: Text,
    pub atlas: Atlas,
    pub curves: Curves,
    pub camera: Camera,
    /// Share of curves in level text: 0 at rest, 1 while the camera is away from it.
    pub mix: f32,
    pub night: bool,
    pub gamma: [f32; 2],
    pub win: (f32, f32),
    /// Degrees.
    pub angle: f32,
    pub light: Light,
    pub neon: Neon,
    pub count: usize,
    /// Where the block of consoles stands: a side (-1, 0, 1), and how far it was moved from there.
    pub side: f32,
    pub pan: (f32, f32),
    pub controls: Controls,
    /// Dial drag: up and down instead of round the dial.
    pub updown: bool,
    pub frozen: bool,
    /// Seconds of meter movement.
    pub clock: f32,
    pub volume: [i32; STRIPS],
    pub mute: [bool; STRIPS],
    pub playing: bool,
    pub focus: Target,
    pub hover: Option<Target>,
    pub pressed: Option<Target>,
    pub trial: Option<Trial>,
    /// The last trial's summary, until Esc or the next trial.
    pub results: Vec<String>,
    pub help: bool,
    /// Measurements only: a line of text at the bottom of the leaning panel.
    pub probe_bottom: bool,
}

impl App {
    pub fn new(win: (f32, f32)) -> App {
        App {
            text: Text::new(),
            atlas: Atlas::default(),
            curves: Curves::default(),
            camera: Camera::new(2500.0),
            mix: 0.0,
            night: false,
            gamma: GAMMA,
            win,
            angle: 30.0,
            light: Light::Between,
            neon: Neon::Off,
            count: 1,
            side: 0.0,
            pan: (0.0, 0.0),
            controls: Controls::Both,
            updown: false,
            frozen: false,
            clock: 1.3,
            volume: [72, 45, 60, 30],
            mute: [false, false, false, true],
            playing: true,
            focus: Target::Slider(1),
            hover: None,
            pressed: None,
            trial: None,
            results: Vec::new(),
            help: true,
            probe_bottom: false,
        }
    }

    pub fn consoles(&self) -> Vec<Console> {
        consoles(self.win, self.count, self.side, self.pan, self.angle.to_radians(), self.camera.eye)
    }

    /// -1 left, 0 middle, 1 right.
    pub fn place(&mut self, side: f32) {
        (self.side, self.pan) = (side, (0.0, 0.0));
    }
    pub fn place_name(&self) -> &'static str {
        match (self.pan == (0.0, 0.0), self.side) {
            (false, _) => "moved",
            (_, s) if s < 0.0 => "left",
            (_, s) if s > 0.0 => "right",
            _ => "middle",
        }
    }

    /// The level of a meter, 0 to 1. Empty during a trial: it would give the volume away.
    pub fn level(&self, i: usize) -> f32 {
        if self.mute[i] || self.trial.is_some() {
            return 0.0;
        }
        let (t, k) = (self.clock, i as f32);
        let wave = 0.62 + 0.24 * (t * 7.1 + k * 2.1).sin() * (t * 1.3 + k).cos() + 0.14 * (t * 17.3 + k * 4.0).sin();
        (self.volume[i] as f32 / 100.0 * wave).clamp(0.0, 1.0)
    }
    pub fn meters_move(&self) -> bool {
        !self.frozen && self.trial.is_none()
    }

    pub fn lean_camera(&mut self) {
        if self.camera.target() == (0.0, 1.0) {
            self.camera.go(LEAN.0, LEAN.1, 0.6);
        } else {
            self.camera.go(0.0, 1.0, 0.6);
        }
    }

    pub fn moving(&self) -> bool {
        self.camera.moving() || self.mix_target() != self.mix
    }
    fn mix_target(&self) -> f32 {
        if self.camera.at_rest() { 0.0 } else { 1.0 }
    }
    pub fn step(&mut self, dt: f32) {
        self.camera.step(dt);
        // to curves at once as the camera leaves, back to the bitmaps over 180 ms once it has arrived
        let to = self.mix_target();
        self.mix = if to > self.mix { to } else { (self.mix - dt / 0.18).max(to) };
    }

    /// One line about the state, for the headless checks.
    pub fn state(&self) -> String {
        let trial = self.trial.as_ref().map_or("none".to_string(), |t| t.state());
        let (tilt, zoom) = self.camera.target();
        let controls = match self.controls {
            Controls::Both => "both",
            Controls::Dial => "dial",
            Controls::Slider => "slider",
        };
        format!(
            "volume {:?} mute {:?} playing {} focus {:?} angle {} light {} neon {} night {} place {} pan {} {} count {} controls {controls} updown {} eye {} frozen {} help {} tilt {tilt} zoom {zoom:.2} results {} trial {trial}",
            self.volume,
            self.mute.map(u8::from),
            self.playing,
            self.focus,
            self.angle,
            self.light.name(),
            self.neon.name(),
            u8::from(self.night),
            self.place_name(),
            self.pan.0,
            self.pan.1,
            self.count,
            u8::from(self.updown),
            self.camera.eye,
            u8::from(self.frozen),
            u8::from(self.help),
            self.results.len(),
        )
    }
}
