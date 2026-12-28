//! What the page is showing.
use crate::menu::Form;
use crate::anim::{Anim, St};
use crate::atlas::Atlas;
use crate::camera::{Camera, LEAN};
use crate::colour::ACCENTS;
use crate::curves::Curves;
use crate::look::{self, BUILT_IN, OFF_SHELF, Preset, Store};
use crate::page::Hot;
use crate::sets::{Over, Set};
use crate::settings::{self, ALL};
use crate::text::Text;
use std::path::PathBuf;
use std::time::Instant;

/// Coverage is raised to this power before blending: day, night (from the text prototype).
const GAMMA: [f32; 2] = [1.2, 1.0];
/// Meters of the desk move at this rate while it plays.
pub const METER_HZ: f32 = 30.0;
/// Viewer's distance from the plane: far on the board, so that heights show by light alone, and the desk's
/// as the leaning-surface prototype had it.
pub const EYE_BOARD: f32 = 9000.0;
pub const EYE_DESK: f32 = 2500.0;
/// The desk's dials at start, and what a reset goes back to.
pub const DESK_VOLUME: [i32; 4] = [72, 45, 60, 30];

#[derive(Clone, Copy, PartialEq)]
pub enum View {
    Settings,
    Board,
    Desk,
}

/// How a group of settings opens.
#[derive(Clone, Copy, PartialEq)]
pub enum Way {
    Flat,
    Unfold,
    Spill,
    Tray,
}
impl Way {
    pub const ALL: [Way; 4] = [Way::Flat, Way::Unfold, Way::Spill, Way::Tray];
    pub fn name(self) -> &'static str {
        match self {
            Way::Flat => "flat",
            Way::Unfold => "unfold",
            Way::Spill => "spill",
            Way::Tray => "tray",
        }
    }
}

/// What the name field is for.
#[derive(Clone, Copy, PartialEq)]
pub enum Naming {
    SaveAs,
    Rename,
}

pub struct Name {
    pub what: Naming,
    pub text: String,
    /// The whole text is marked: the next letter replaces it.
    pub marked: bool,
}

/// Where the settings panel is: nothing here is a setting, so none of it is undone.
pub struct Ui {
    pub way: Way,
    /// The open groups, in the order they were opened; in spill and tray a path from the top.
    pub open: Vec<&'static str>,
    /// The first item of the list that is shown, and the last that can be.
    pub scroll: usize,
    pub scroll_max: usize,
    pub query: String,
    pub naming: Option<Name>,
    /// The next frame scrolls the focused thing into sight.
    pub reveal: bool,
    /// The panel is put away: the things are where the settings are.
    pub panel_away: bool,
    /// The card raised over a thing or the surface.
    pub card: Option<crate::things::Card>,
    /// Groups that are closed and still going in.
    pub shutting: Vec<&'static str>,
    /// A movement held part of the way, for pictures.
    pub progress: Option<f32>,
    /// The open menu.
    pub menu: Option<crate::menu::Menu>,
    /// The last choice for each kind of thing.
    pub last: Vec<(&'static str, crate::menu::Verb)>,
    /// Menus wait this much longer before a submenu comes or goes, to give a busy machine time in the checks.
    pub patience: f32,
    /// The surface's menu has this many entries (0: its own), to try a short or a crowded one.
    pub more_entries: usize,
    /// Settings mode.
    pub mode: crate::mode::Mode,
    /// A sun's submenu takes its place even where an outer ring fits: for pictures of that form.
    pub in_place: bool,
}

/// How menus are shown: the person's habit, so choosing another look leaves it alone, like day and night.
#[derive(Clone, Copy, PartialEq)]
pub struct Habit {
    /// 0 a list, 1 a sun, 2 a sun while it stays readable.
    pub form: f32,
    /// A disk under the sun's words: 0 none, 1 under.
    pub disk: f32,
    /// The colours of a menu's groups, percent; 0 none.
    pub tint: f32,
    /// The sun's left-hand words: 0 as they turn, 1 upright.
    pub upright: f32,
    /// How much higher a submenu's outer ring lies than the disk, and how far it reaches over that disk's rim.
    pub lift: f32,
    pub overlap: f32,
}
impl Default for Habit {
    fn default() -> Habit {
        Habit { form: 2.0, disk: 1.0, tint: 60.0, upright: 0.0, lift: 18.0, overlap: 16.0 }
    }
}

/// Everything a change can touch.
#[derive(Clone, PartialEq)]
struct Snap {
    look: String,
    work: Set,
    user: Vec<Preset>,
    accent: usize,
    night: bool,
    reduced: bool,
    habit: Habit,
}

/// One step of undo.
enum Step {
    /// The page's settings as they were.
    Page(Snap),
    /// A thing's own value as it was before a reset. Alone, so that undoing a setting does not move a dial.
    Value(String, i32),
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

#[derive(Clone, Copy, PartialEq)]
pub enum Lettering {
    Letters,
    Boxes,
    Hidden,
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
    /// The presets' files, and the user's presets.
    pub store: Store,
    pub user: Vec<Preset>,
    /// The name of the preset in use, its numbers, and the numbers as changed since.
    pub look: String,
    pub kept: Set,
    pub work: Set,
    /// The preset is shown without the changes, while C is held.
    pub compare: bool,
    /// How text is drawn: as letters, or for the measure as boxes of its colour or not at all.
    pub lettering: Lettering,
    undo: Vec<Step>,
    redo: Vec<Step>,
    /// As things stood when a drag began: the whole drag is one step.
    gesture: Option<Snap>,
    /// The setting the keys last moved, and when: a run of steps is one step back.
    nudged: Option<(usize, Instant)>,
    pub ui: Ui,
    pub view: View,
    pub night: bool,
    pub habit: Habit,
    pub accent: usize,
    pub tuner: bool,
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
    pub fn new(win: (f32, f32), presets: PathBuf) -> Result<App, String> {
        let (store, user, said) = Store::open(presets)?;
        for line in &said {
            eprintln!("{line}");
        }
        let kept = store.base(BUILT_IN[0].1).clone();
        let mut kept = kept;
        BUILT_IN[0].0.clone_into(&mut kept.name);
        Ok(App {
            text: Text::new(),
            atlas: Atlas::default(),
            curves: Curves::default(),
            camera: Camera::new(EYE_DESK),
            mix: 0.0,
            gamma: GAMMA,
            win,
            store,
            user,
            look: BUILT_IN[0].0.into(),
            work: kept.clone(),
            kept,
            compare: false,
            lettering: Lettering::Letters,
            undo: Vec::new(),
            redo: Vec::new(),
            gesture: None,
            nudged: None,
            ui: Ui { way: Way::Flat, open: Vec::new(), scroll: 0, scroll_max: 0, query: String::new(), naming: None, reveal: false, panel_away: false, card: None, shutting: Vec::new(), progress: None, menu: None, last: Vec::new(), more_entries: 0, mode: Default::default(), in_place: false, patience: 1.0 },
            view: View::Settings,
            night: false,
            habit: Habit::default(),
            accent: 0,
            tuner: true,
            fullscreen: true,
            quit: false,
            role: "key",
            anim: Anim::default(),
            live: Live::default(),
            desk: Desk { volume: DESK_VOLUME, mute: [false, false, false, true], playing: false, clock: 1.3, angle: 20.0 },
            focus: "look.0".into(),
            hover: None,
            pressed: None,
            tuned: "none".into(),
            note: said.join("; "),
            hots: Vec::new(),
        })
    }

    /// The numbers the page is drawn with.
    pub fn set(&self) -> &Set {
        if self.compare { &self.kept } else { &self.work }
    }
    pub fn glass(&self) -> bool {
        self.set().v("use", "glass") > 0.5
    }
    pub fn velvet(&self) -> bool {
        self.set().v("use", "velvet") > 0.5
    }
    /// The materials in use, for pictures and timings: no change of a setting, nothing to undo.
    pub fn force_materials(&mut self, glass: bool, velvet: bool) {
        for set in [&mut self.work, &mut self.kept] {
            set.put("use", "glass", u8::from(glass).into());
            set.put("use", "velvet", u8::from(velvet).into());
        }
    }

    // ---- presets ----

    /// A preset by name.
    pub fn preset(&self, name: &str) -> Option<Preset> {
        let built = BUILT_IN.iter().find(|b| b.0 == name).map(|b| Preset { name: b.0.into(), base: b.1, diff: Vec::new(), file: String::new() });
        built.or_else(|| self.user.iter().find(|p| p.name == name).cloned())
    }
    pub fn current(&self) -> Preset {
        self.preset(&self.look).unwrap_or_else(|| Preset { name: BUILT_IN[0].0.into(), base: BUILT_IN[0].1, diff: Vec::new(), file: String::new() })
    }
    /// What the shelf shows.
    pub fn shelf(&self) -> Vec<Preset> {
        BUILT_IN.iter().filter(|b| b.0 != OFF_SHELF).filter_map(|b| self.preset(b.0)).chain(self.user.iter().cloned()).collect()
    }
    /// The preset in use and its numbers follow `name`; the changes are dropped.
    fn take(&mut self, name: &str) {
        let Some(p) = self.preset(name) else { return };
        self.look.clone_from(&p.name);
        self.kept = self.store.numbers(&p);
        self.work = self.kept.clone();
    }

    pub fn pick_look(&mut self, name: &str) -> bool {
        let lost = self.changes() > 0;
        let from = self.look.clone();
        let changed = self.edit(|app| app.take(name));
        if changed && lost {
            self.note = format!("changes to {from} put away: Ctrl+Z brings them back");
        }
        changed
    }
    /// The nth built-in (Keycaps too), then the user's first: the board's keys 1 to 5.
    pub fn pick_nth(&mut self, i: usize) -> bool {
        let name = BUILT_IN.get(i).map(|b| b.0.to_owned()).or_else(|| self.user.get(i - BUILT_IN.len()).map(|p| p.name.clone()));
        match name {
            Some(n) => self.pick_look(&n),
            None => {
                self.note = "no preset of your own yet".into();
                true
            }
        }
    }
    /// Back to the start: Moulded and no changes.
    pub fn home(&mut self) -> bool {
        self.note.clear();
        self.pick_look(BUILT_IN[0].0)
    }

    pub fn save_as(&mut self, name: &str) -> bool {
        let name = name.trim();
        if name.is_empty() {
            self.note = "a preset needs a name".into();
            return false;
        }
        let name = look::free_name(name, &self.user, None);
        let changed = self.edit(|app| {
            let file = app.store.free_file(&name, &app.user);
            let p = app.store.preset(name.clone(), app.current().base, &app.work, file);
            app.user.push(p);
            app.take(&name);
        });
        if changed {
            self.note = format!("saved as {name}");
        }
        changed
    }
    pub fn overwrite(&mut self) -> bool {
        let p = self.current();
        if p.built_in() {
            self.note = format!("{} is built in: save it as a new preset", p.name);
            return false;
        }
        let changed = self.edit(|app| {
            let new = app.store.preset(p.name.clone(), p.base, &app.work, p.file.clone());
            if let Some(old) = app.user.iter_mut().find(|u| u.file == p.file) {
                *old = new;
            }
            app.take(&p.name);
        });
        if changed {
            self.note = format!("{} overwritten", self.look);
        }
        changed
    }
    pub fn rename(&mut self, name: &str) -> bool {
        let p = self.current();
        let name = name.trim();
        if p.built_in() || name.is_empty() {
            return false;
        }
        let name = look::free_name(name, &self.user, Some(&p.file));
        self.edit(|app| {
            if let Some(old) = app.user.iter_mut().find(|u| u.file == p.file) {
                old.name.clone_from(&name);
            }
            app.look.clone_from(&name);
            app.kept.name.clone_from(&name);
            app.work.name.clone_from(&name);
        })
    }
    /// A preset of the user's own like the one in use; it is then the one in use, the changes as they were.
    pub fn copy(&mut self) -> bool {
        let p = self.current();
        let name = look::free_name(&format!("{} copy", p.name), &self.user, None);
        let changed = self.edit(|app| {
            let file = app.store.free_file(&name, &app.user);
            app.user.push(Preset { name: name.clone(), file, ..p });
            app.look.clone_from(&name);
            app.kept.name.clone_from(&name);
            app.work.name.clone_from(&name);
        });
        if changed {
            self.note = format!("copied to {name}");
        }
        changed
    }
    /// Removes the preset in use. The page stays as it looks: what the preset held are now changes to its
    /// built-in.
    pub fn delete(&mut self) -> bool {
        let p = self.current();
        if p.built_in() {
            self.note = format!("{} is built in: it cannot be deleted", p.name);
            return false;
        }
        let changed = self.edit(|app| {
            app.user.retain(|u| u.file != p.file);
            let work = app.work.clone();
            let base = BUILT_IN.iter().find(|b| b.1 == p.base).map_or(BUILT_IN[0].0, |b| b.0);
            app.take(base);
            app.work = work;
            app.work.name.clone_from(&app.kept.name);
        });
        if changed {
            self.note = format!("{} deleted: Ctrl+Z brings it back", p.name);
        }
        changed
    }

    // ---- changes: every one goes through `edit` ----

    fn snap(&self) -> Snap {
        Snap { look: self.look.clone(), work: self.work.clone(), user: self.user.clone(), accent: self.accent, night: self.night, reduced: self.anim.reduced, habit: self.habit }
    }
    fn restore(&mut self, s: Snap) {
        self.user = s.user;
        self.take(&s.look);
        self.work = s.work;
        (self.accent, self.night, self.anim.reduced, self.habit) = (s.accent, s.night, s.reduced, s.habit);
        self.sync();
    }
    fn sync(&mut self) {
        if let Err(e) = self.store.sync(&self.user) {
            self.note = format!("not saved: {e}");
        }
    }
    /// The one way anything is changed. True if something was.
    fn edit(&mut self, change: impl FnOnce(&mut App)) -> bool {
        if self.compare {
            self.note = "let go of C to change things".into();
            return false;
        }
        let before = self.snap();
        self.note.clear();
        self.nudged = None;
        change(self);
        if self.snap() == before {
            return false;
        }
        if self.gesture.is_none() {
            self.remember(Step::Page(before));
        }
        self.sync();
        true
    }
    fn remember(&mut self, step: Step) {
        self.undo.push(step);
        self.redo.clear();
        if self.undo.len() > 500 {
            self.undo.remove(0);
        }
    }
    /// The value of a thing that holds one: a slider or a dial.
    pub fn value_mut(&mut self, id: &str) -> Option<&mut i32> {
        match id {
            "live.slider" => Some(&mut self.live.slider),
            "live.scroll" => Some(&mut self.live.scroll),
            "live.dial" => Some(&mut self.live.dial),
            _ => id.strip_prefix("desk.dial.").and_then(|i| i.parse::<usize>().ok()).and_then(|i| self.desk.volume.get_mut(i)),
        }
    }
    /// Puts a thing's value back to `to`, so that undo can bring the old one again.
    pub fn reset_value(&mut self, id: &str, to: i32) {
        let Some(was) = self.value_mut(id).map(|v| std::mem::replace(v, to)) else { return };
        if was != to {
            self.note.clear();
            self.nudged = None;
            self.remember(Step::Value(id.to_owned(), was));
        }
    }
    /// Takes a step; returns the one that takes it back.
    fn apply(&mut self, step: Step) -> Step {
        match step {
            Step::Page(s) => {
                let now = self.snap();
                self.restore(s);
                Step::Page(now)
            }
            Step::Value(id, v) => {
                let now = self.value_mut(&id).map_or(v, |t| std::mem::replace(t, v));
                Step::Value(id, now)
            }
        }
    }
    /// A drag begins: until `end`, its changes are one.
    pub fn begin(&mut self) {
        self.gesture = Some(self.snap());
        self.nudged = None;
    }
    pub fn end(&mut self) {
        if let Some(before) = self.gesture.take()
            && before != self.snap()
        {
            self.remember(Step::Page(before));
        }
    }
    pub fn undo(&mut self) -> bool {
        self.end();
        let Some(s) = self.undo.pop() else {
            self.note = "nothing to undo".into();
            return true;
        };
        self.nudged = None;
        self.note = "undone".into();
        let back = self.apply(s);
        self.redo.push(back);
        true
    }
    pub fn redo(&mut self) -> bool {
        let Some(s) = self.redo.pop() else {
            self.note = "nothing to redo".into();
            return true;
        };
        self.nudged = None;
        self.note = "done again".into();
        let back = self.apply(s);
        self.undo.push(back);
        true
    }
    pub fn can_undo(&self) -> bool {
        !self.undo.is_empty()
    }
    pub fn can_redo(&self) -> bool {
        !self.redo.is_empty()
    }

    /// Setting `i` as the page has it.
    pub fn value(&self, i: usize) -> f32 {
        let s = &ALL[i];
        match (s.section, s.key) {
            ("app", "accent") => self.accent as f32,
            ("app", "night") => u8::from(self.night).into(),
            ("app", "reduced") => u8::from(self.anim.reduced).into(),
            ("menu", "form") => self.habit.form,
            ("menu", "disk") => self.habit.disk,
            ("menu", "tint") => self.habit.tint,
            ("menu", "upright") => self.habit.upright,
            ("menu", "lift") => self.habit.lift,
            ("menu", "overlap") => self.habit.overlap,
            _ => self.set().v(s.section, s.key),
        }
    }
    fn write(&mut self, i: usize, v: f32) {
        let s = &ALL[i];
        match (s.section, s.key) {
            ("app", "accent") => self.accent = v as usize % ACCENTS.len(),
            ("app", "night") => self.night = v > 0.5,
            ("app", "reduced") => self.anim.reduced = v > 0.5,
            ("menu", "form") => self.habit.form = v,
            ("menu", "disk") => self.habit.disk = v,
            ("menu", "tint") => self.habit.tint = v,
            ("menu", "upright") => self.habit.upright = v,
            ("menu", "lift") => self.habit.lift = v,
            ("menu", "overlap") => self.habit.overlap = v,
            _ => self.work.put(s.section, s.key, v),
        }
    }
    pub fn set_value(&mut self, i: usize, v: f32) -> bool {
        let v = ALL[i].snap(v);
        let changed = self.edit(|app| {
            if app.value(i) != v {
                app.write(i, v);
            }
        });
        if changed {
            self.tuned = format!("{}={v}", ALL[i].id());
        }
        changed
    }
    /// Some steps of the keys or the wheel; a run of them on one setting is undone at once.
    pub fn step_value(&mut self, i: usize, steps: i32) -> bool {
        let s = &ALL[i];
        let (lo, hi, step) = s.range;
        let v = match s.kind {
            settings::Kind::Accent => (self.value(i) + steps as f32).rem_euclid(hi + 1.0),
            _ => (self.value(i) + step * steps as f32).clamp(lo, hi),
        };
        let run = self.nudged.is_some_and(|(n, t)| n == i && t.elapsed().as_secs_f32() < 0.8);
        let depth = self.undo.len();
        let changed = self.set_value(i, v);
        if changed && run && self.undo.len() > depth {
            self.undo.pop();
        }
        if changed {
            self.nudged = Some((i, Instant::now()));
        }
        changed
    }
    pub fn tune(&mut self, section: &str, key: &str, v: f32) -> bool {
        settings::find(&format!("{section}.{key}")).is_some_and(|i| self.set_value(i, v))
    }
    pub fn over(&mut self, o: Over, v: f32) -> bool {
        self.tune("overall", o.key(), v)
    }

    /// Whether setting `i` differs from its preset.
    pub fn changed(&self, i: usize) -> bool {
        let s = &ALL[i];
        !s.outside_presets() && (self.work.v(s.section, s.key) - self.kept.v(s.section, s.key)).abs() > 1e-4
    }
    pub fn changes(&self) -> usize {
        (0..ALL.len()).filter(|&i| self.changed(i)).count()
    }
    /// How many settings in a group, and in the groups in it, differ.
    pub fn changes_in(&self, group: &str) -> usize {
        (0..ALL.len()).filter(|&i| settings::within(ALL[i].group, group) && self.changed(i)).count()
    }
    /// What the preset has for setting `i`.
    pub fn kept_value(&self, i: usize) -> f32 {
        let s = &ALL[i];
        if s.outside_presets() { self.value(i) } else { self.kept.v(s.section, s.key) }
    }
    pub fn put_back(&mut self, i: usize) -> bool {
        let v = self.kept_value(i);
        self.edit(|app| app.write(i, v))
    }
    pub fn put_back_group(&mut self, group: &str) -> bool {
        let all: Vec<(usize, f32)> = (0..ALL.len()).filter(|&i| settings::within(ALL[i].group, group) && self.changed(i)).map(|i| (i, self.kept_value(i))).collect();
        self.edit(|app| all.iter().for_each(|&(i, v)| app.write(i, v)))
    }
    /// The preset as it is: every change dropped.
    pub fn reset(&mut self) -> bool {
        let name = self.look.clone();
        let changed = self.edit(|app| app.take(&name));
        self.note = format!("{name} as it is");
        changed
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
        self.ui.naming = None;
        self.ui.menu = None;
        self.ui.mode.leave();
        self.focus = match view {
            View::Settings => "look.0",
            View::Board => "live.slider",
            View::Desk => "desk.dial.1",
        }
        .into();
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
        self.view != View::Board && self.desk.playing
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
        let changed: Vec<String> = (0..ALL.len()).filter(|&i| self.changed(i)).map(|i| ALL[i].id()).collect();
        let user: Vec<String> = self.user.iter().map(|p| p.name.replace(' ', "_")).collect();
        format!(
            "pop {} pick {} as {} in {} within {} ring {} moving {} shown {} away {} card {} look {} view {} way {} open {} scroll {} query {} naming {} compare {} changes {} [{}] mine {} [{}] undo {} redo {} night {} glass {} velvet {} accent {} habit {},{},{},{} rise {},{} tuner {} reduced {} role {} focus {} key {} icon {} switch {} check {} radio {} strip {} slider {} dial {} chip {} tab {} list {} table {} bar {} menu {} volume {:?} mute {:?} playing {} tilt {} hover {} pressed {} tuned {} {} mode {} note {}",
            self.ui.menu.as_ref().map_or("none", |m| m.thing.as_deref().unwrap_or("surface")),
            self.ui.menu.as_ref().and_then(|m| {
                let list = crate::menu::level(self);
                list.get(m.chosen(list.len())).map(|e| format!("{:?}", e.verb).to_lowercase())
            }).unwrap_or_else(|| "none".into()),
            self.ui.menu.as_ref().map_or("none", |m| if m.is_sun() { "sun" } else { "list" }),
            self.ui.menu.as_ref().and_then(|m| m.entered().map(|_| "look")).unwrap_or("none"),
            u8::from(crate::menu::within_window(self)),
            u8::from(self.ui.menu.as_ref().and_then(|m| m.entered()).is_some_and(|s| s.form == Form::Ring)),
            u8::from(self.anim.moving()),
            self.ui.menu.as_ref().and_then(|m| m.sub.as_ref()).map_or("none", |s| match s.form {
                Form::Ring => "ring",
                Form::Beside => "list",
                Form::Place(_) => "place",
            }),
            u8::from(self.ui.panel_away),
            self.ui.card.as_ref().filter(|c| c.open).map_or("none", |c| c.role.unwrap_or("surface")),
            self.look.replace(' ', "_"),
            match self.view {
                View::Settings => "settings",
                View::Board => "board",
                View::Desk => "desk",
            },
            self.ui.way.name(),
            if self.ui.open.is_empty() { "none".to_owned() } else { self.ui.open.join(",") },
            self.ui.scroll,
            if self.ui.query.is_empty() { "none" } else { &self.ui.query },
            self.ui.naming.as_ref().map_or("none", |n| n.text.as_str()),
            b(self.compare),
            changed.len(),
            changed.join(","),
            user.len(),
            user.join(","),
            self.undo.len(),
            self.redo.len(),
            b(self.night),
            b(self.glass()),
            b(self.velvet()),
            ACCENTS[self.accent].0,
            self.habit.form,
            self.habit.disk,
            self.habit.tint,
            self.habit.upright,
            self.habit.lift,
            self.habit.overlap,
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
            self.ui.mode.name(),
            self.note,
        )
    }
}
