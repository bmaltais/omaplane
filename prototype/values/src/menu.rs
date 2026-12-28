//! What a menu is, apart from how it is drawn: the entries of a thing or of the bare surface in order (name,
//! on or off, what it does), and the one table of keys that feeds the menus, the hints on the page and
//! the key handling. The forms are in `menuview.rs`; they only lay these entries out.
use crate::app::{App, DESK_VOLUME, Live, View};
use crate::body::Sector;
use crate::desk::NAMES;
use crate::fan::FIRST;
use crate::input;
use crate::look::{BUILT_IN, OFF_SHELF};
use crate::menuview;
use crate::scene::{Rect, Surface};
use crate::settings;
use crate::things;
use std::time::{Duration, Instant};

/// What an entry or a key does. The same verb is the same letter on every thing.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Verb {
    Press,
    Mute,
    Solo,
    Reset,
    Look,
    /// The submenu of looks, and the way back out of a submenu.
    Looks,
    Back,
    /// Settings mode.
    Shape,
    /// The nth preset, as `App::pick_nth` counts them.
    Preset(usize),
    Night,
    Undo,
    Redo,
    Search,
    Panel,
    Accent,
    Motion,
    Glass,
    Velvet,
    Form,
    Upright,
    Ways,
    Compare,
    Board,
    Full,
    Quit,
}

/// One row of the table of keys: the verb, the character as typed (none for a key with a name), how the key is
/// shown, and what it does in a few words.
pub struct Bind {
    pub verb: Verb,
    pub ch: &'static str,
    pub shown: &'static str,
    pub says: &'static str,
}
const fn bind(verb: Verb, ch: &'static str, shown: &'static str, says: &'static str) -> Bind {
    Bind { verb, ch, shown, says }
}
/// The one table of keys. F11 and Ctrl+Q are not letters and are looked up by `shown`.
pub const KEYS: &[Bind] = &[
    bind(Verb::Press, "f", "F", "press"),
    bind(Verb::Mute, "q", "Q", "mute"),
    bind(Verb::Solo, "x", "X", "solo"),
    bind(Verb::Reset, "r", "R", "reset"),
    bind(Verb::Look, "e", "E", "look"),
    bind(Verb::Shape, "s", "S", "settings mode (tap, or hold)"),
    bind(Verb::Preset(0), "1", "1", "first look"),
    bind(Verb::Preset(1), "2", "2", "second look"),
    bind(Verb::Preset(2), "3", "3", "third look"),
    bind(Verb::Preset(3), "4", "4", "fourth look"),
    bind(Verb::Preset(4), "5", "5", "your first look"),
    bind(Verb::Night, "d", "D", "day or night"),
    bind(Verb::Undo, "z", "Z", "undo"),
    bind(Verb::Redo, "", "Ctrl+Shift+Z", "redo"),
    bind(Verb::Search, "/", "/", "find a setting"),
    bind(Verb::Panel, "p", "P", "full list"),
    bind(Verb::Accent, "a", "A", "accent"),
    bind(Verb::Motion, "m", "M", "reduced motion"),
    bind(Verb::Glass, "g", "G", "glass"),
    bind(Verb::Velvet, "v", "V", "velvet"),
    bind(Verb::Form, "w", "W", "menus: list or sun"),
    bind(Verb::Upright, "t", "T", "sun words upright"),
    bind(Verb::Ways, "o", "O", "way of opening"),
    bind(Verb::Compare, "c", "C", "compare (held)"),
    bind(Verb::Board, "b", "B", "board and desk"),
    bind(Verb::Full, "", "F11", "full screen"),
    bind(Verb::Quit, "", "Ctrl+Q", "close"),
];

/// The key that does `verb`, as shown.
pub fn key_of(verb: Verb) -> &'static str {
    KEYS.iter().find(|b| b.verb == verb).map_or("", |b| b.shown)
}
/// The key as a menu entry shows it: with the other way to use it, where there is one.
pub fn cap(verb: Verb) -> &'static str {
    if verb == Verb::Shape { "S, or hold" } else { key_of(verb) }
}
/// What `verb` does, in a few words.
pub fn says(verb: Verb) -> &'static str {
    KEYS.iter().find(|b| b.verb == verb).map_or("", |b| b.says)
}
/// What the character `ch` does.
pub fn verb_of(ch: &str) -> Option<Verb> {
    KEYS.iter().find(|b| !b.ch.is_empty() && b.ch == ch).map(|b| b.verb)
}

/// One entry of a menu.
pub struct Entry {
    pub verb: Verb,
    pub name: String,
    /// Can be chosen now.
    pub on: bool,
    /// The one in use.
    pub mark: bool,
    /// A new group begins with it.
    pub divider: bool,
    /// The submenu it opens; empty for an entry that does something.
    pub sub: Vec<Entry>,
}
/// `e` as the first of a new group.
fn after_line(e: Entry) -> Entry {
    Entry { divider: true, ..e }
}
fn entry(verb: Verb, name: impl Into<String>) -> Entry {
    Entry { verb, name: name.into(), on: true, mark: false, divider: false, sub: Vec::new() }
}

/// A thing with a menu of its own; the rest of the page is the bare surface.
pub fn is_thing(id: &str) -> bool {
    things::role_of(id).is_some() && !id.starts_with("panel.")
}
/// The desk strip a thing belongs to.
pub fn strip(id: &str) -> Option<usize> {
    let tail = id.strip_prefix("desk.dial.").or_else(|| id.strip_prefix("desk.mute.")).or_else(|| id.strip_prefix("gauge."))?;
    tail.parse().ok().filter(|&i| i < DESK_VOLUME.len())
}
/// Every strip but `i` is muted and `i` is not.
pub fn alone(app: &App, i: usize) -> bool {
    app.desk.mute.iter().enumerate().all(|(n, &m)| m == (n != i))
}
/// The value of a thing that can be reset, and what it is reset to.
pub fn value_and_start(app: &App, id: &str) -> Option<(i32, i32)> {
    let start = Live::default();
    match id {
        "live.slider" => Some((app.live.slider, start.slider)),
        "live.scroll" => Some((app.live.scroll, start.scroll)),
        "live.dial" => Some((app.live.dial, start.dial)),
        _ => id.strip_prefix("desk.dial.").and(strip(id)).map(|i| (app.desk.volume[i], DESK_VOLUME[i])),
    }
}

/// What the thing itself can do, in order. "Change its look" is not among them: every thing has it.
fn actions(app: &App, id: &str) -> Vec<Entry> {
    let mut out = Vec::new();
    let mute = |i: usize| entry(Verb::Mute, if app.desk.mute[i] { "Unmute" } else { "Mute" });
    let reset = |out: &mut Vec<Entry>| {
        if let Some((v, start)) = value_and_start(app, id) {
            out.push(Entry { on: v != start, ..entry(Verb::Reset, format!("Reset to {start} %")) });
        }
    };
    let press = |name: &str| entry(Verb::Press, name);
    let l = &app.live;
    if let Some(i) = strip(id) {
        if id.starts_with("desk.dial.") {
            out.push(mute(i));
            out.push(entry(Verb::Solo, if alone(app, i) { "All back on" } else { "Only this one" }));
            reset(&mut out);
        } else if id.starts_with("desk.mute.") {
            out.push(mute(i));
        }
    } else if let Some(k) = id.strip_prefix("desk.key.") {
        out.push(press(match k {
            "0" => "Back",
            "1" if app.desk.playing => "Pause",
            "1" => "Play",
            _ => "Forward",
        }));
    } else {
        match id {
            "live.slider" | "live.scroll" | "live.dial" => reset(&mut out),
            "live.switch" => out.push(press(if l.switch { "Turn off" } else { "Turn on" })),
            "live.check" => out.push(press(if l.check { "Untick" } else { "Tick" })),
            "live.key" | "live.icon" | "live.badge" | "live.primary" => out.push(press("Press")),
            _ if ["live.radio.", "live.strip.", "live.tab.", "live.list.", "live.table."].iter().any(|p| id.starts_with(p)) => out.push(press("Choose")),
            _ => {}
        }
    }
    out
}

/// The looks of the shelf that have a key, in their submenu, then what else belongs to everything.
fn surface(app: &App, at_least: usize) -> Vec<Entry> {
    let own = (0..).map(|n| BUILT_IN.len() + n).zip(app.user.iter().map(|p| p.name.clone()));
    let built = BUILT_IN.iter().enumerate().filter(|b| b.1.0 != OFF_SHELF).map(|(n, b)| (n, b.0.to_owned()));
    let mut looks: Vec<Entry> = built.chain(own.take(1)).map(|(n, name)| Entry { mark: name == app.look, ..entry(Verb::Preset(n), name) }).collect();
    looks.push(after_line(entry(Verb::Look, "Change all looks")));
    let on = app.ui.mode.on();
    let mut out = vec![
        Entry { sub: looks, ..entry(Verb::Looks, "Look") },
        after_line(entry(Verb::Night, if app.night { "Day" } else { "Night" })),
        Entry { on: app.can_undo(), ..entry(Verb::Undo, "Undo") },
        after_line(entry(Verb::Search, "Find a setting")),
        entry(Verb::Panel, if app.ui.panel_away { "Full list" } else { "Put the list away" }),
        Entry { mark: on, ..entry(Verb::Shape, if on { "Leave settings mode" } else { "Settings mode" }) },
    ];
    // more entries, to try a crowded menu (--menu-entries)
    let more = [Entry { on: app.can_redo(), ..after_line(entry(Verb::Redo, "Redo")) }, entry(Verb::Accent, "Next accent"), entry(Verb::Form, "Menus: list or sun"), entry(Verb::Motion, "Reduced motion"), entry(Verb::Glass, "Glass"), entry(Verb::Velvet, "Velvet")];
    out.extend(more);
    // as many as were asked for, fewer or more; six where none were
    out.truncate(if at_least == 0 { 6 } else { at_least });
    out
}

/// The menu of a thing, or of the bare surface for none.
pub fn entries(app: &App, thing: Option<&str>) -> Vec<Entry> {
    match thing {
        Some(id) => {
            let mut out = actions(app, id);
            let look = entry(Verb::Look, "Change its look");
            out.push(if out.is_empty() { look } else { after_line(look) });
            out
        }
        None => surface(app, app.ui.more_entries),
    }
}

/// The entries of the level the keys act on: the submenu that was gone into, else the menu's own.
pub fn level(app: &App) -> Vec<Entry> {
    let Some(m) = app.ui.menu.as_ref() else { return Vec::new() };
    match m.entered() {
        Some(_) => sub_list(app),
        None => entries(app, m.thing.as_deref()),
    }
}
/// The entries of the submenu in sight; none without one.
pub fn sub_list(app: &App) -> Vec<Entry> {
    let Some((m, s)) = app.ui.menu.as_ref().and_then(|m| Some((m, m.sub.as_ref()?))) else { return Vec::new() };
    under(entries(app, m.thing.as_deref()).swap_remove(s.of), matches!(s.form, Form::Place(_)))
}
/// The submenu of `e`, with the way back first where it takes the menu's place.
fn under(e: Entry, back: bool) -> Vec<Entry> {
    let mut out = e.sub;
    if back && let Some(first) = out.first_mut() {
        first.divider = true;
        out.insert(0, entry(Verb::Back, "Back"));
    }
    out
}

/// What the menu belongs to, in words.
pub fn title(thing: Option<&str>) -> String {
    let Some(id) = thing else { return "Everything".into() };
    if let Some(i) = strip(id) {
        let what = if id.starts_with("desk.dial.") { "dial" } else if id.starts_with("desk.mute.") { "mute key" } else { "meter" };
        return format!("{} {what}", NAMES[i]);
    }
    if id.starts_with("desk.key.") {
        return "Transport key".into();
    }
    match things::role_of(id).unwrap_or("panel") {
        "lining" => "The dials' tray".into(),
        "strip" => "Segmented strip".into(),
        "icon" => "Icon key".into(),
        role => role[..1].to_uppercase() + &role[1..],
    }
}

/// Does what `verb` says to `thing` (the bare surface for none), seen at `at`.
pub fn act(app: &mut App, thing: Option<&str>, verb: Verb, at: (f32, f32)) {
    match verb {
        Verb::Press => {
            if let Some(id) = thing {
                input::activate(app, id);
            }
        }
        Verb::Mute => {
            if let Some(i) = thing.and_then(strip) {
                app.desk.mute[i] ^= true;
            }
        }
        Verb::Solo => {
            if let Some(i) = thing.and_then(strip) {
                app.desk.mute = if alone(app, i) { [false; 4] } else { std::array::from_fn(|n| n != i) };
            }
        }
        Verb::Reset => {
            if let Some(id) = thing
                && let Some((_, start)) = value_and_start(app, id)
            {
                app.reset_value(id, start);
            }
        }
        Verb::Look => things::open(app, thing, at),
        Verb::Shape => app.ui.mode.toggle(),
        Verb::Preset(n) => _ = app.pick_nth(n),
        Verb::Night => flip(app, "app.night"),
        Verb::Motion => flip(app, "app.reduced"),
        Verb::Glass => flip(app, "use.glass"),
        Verb::Velvet => flip(app, "use.velvet"),
        Verb::Form => reshape(app),
        // these open and close levels, which `take` does
        Verb::Looks | Verb::Back => {}
        Verb::Upright => flip(app, "menu.upright"),
        Verb::Undo => _ = app.undo(),
        Verb::Redo => _ = app.redo(),
        Verb::Accent => {
            if let Some(i) = settings::find("app.accent") {
                app.step_value(i, 1);
            }
        }
        Verb::Search => {
            app.ui.card = None;
            app.ui.scroll = 0;
            app.focus = "search".into();
        }
        Verb::Panel => input::activate(app, "putaway"),
        Verb::Ways => input::next_way(app),
        Verb::Compare => app.compare = true,
        Verb::Board => app.set_view(View::Board),
        Verb::Full => app.fullscreen ^= true,
        Verb::Quit => app.quit = true,
    }
}
fn flip(app: &mut App, id: &str) {
    if let Some(i) = settings::find(id) {
        app.set_value(i, 1.0 - app.value(i).round());
    }
}

// ---- the open menu ----

/// Whether all of the open menu, as last drawn, is inside the window.
pub fn within_window(app: &App) -> bool {
    let Some(m) = app.ui.menu.as_ref() else { return true };
    let inside = |p: (f32, f32), z: f32| {
        let q = app.camera.project(Surface::LEVEL.world([p.0, p.1, z]), app.win.0, app.win.1);
        q.0 >= 0.0 && q.1 >= 0.0 && q.0 <= app.win.0 && q.1 <= app.win.1
    };
    m.spots.iter().all(|s| match s.sector {
        Some(d) => (0..=48).all(|k| {
            let (sin, cos) = (d.from + (d.to - d.from) * k as f32 / 48.0).sin_cos();
            inside((d.c.0 + d.outer * cos, d.c.1 + d.outer * sin), s.z)
        }),
        None => {
            let (sin, cos) = s.turn.sin_cos();
            [(-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)].iter().all(|&(u, v)| {
                let (x, y) = (u * s.half.0, v * s.half.1);
                inside((s.mid.0 + x * cos - y * sin, s.mid.1 + x * sin + y * cos), s.z)
            })
        }
    })
}

/// What a drawn part of the menu is.
#[derive(Clone, Copy, PartialEq)]
pub enum What {
    /// An entry of the menu's own disk or list, or of the submenu that took its place.
    Entry(usize),
    /// An entry of the submenu in sight: on the ring round the disk, or beside the list.
    Sub(usize),
    /// An entry of the first disk behind a ring that was gone into: goes back to it.
    Behind(usize),
    /// The centre of the sun.
    Centre,
    /// The disk under the words, between them: part of the menu, and takes nothing.
    Disk,
    /// The same of the ring.
    SubDisk,
    /// The disk behind a ring that was gone into, between its words: goes back.
    First,
}

/// Where a part was drawn: its middle, half its size, and the turn about its middle, on the menu's level
/// surface at height `z`.
pub struct Spot {
    pub what: What,
    pub mid: (f32, f32),
    pub half: (f32, f32),
    pub turn: f32,
    /// The disk is no box.
    pub sector: Option<Sector>,
    pub z: f32,
}
impl Spot {
    pub fn id(&self) -> String {
        match self.what {
            What::Entry(i) => format!("m.{i}"),
            What::Sub(i) => format!("m.s.{i}"),
            What::Behind(i) => format!("m.b.{i}"),
            What::Centre => "m.c".into(),
            What::Disk => "m.d".into(),
            What::SubDisk => "m.s".into(),
            What::First => "m.b".into(),
        }
    }
    /// Whether a point of the surface is on it.
    pub fn has(&self, p: (f32, f32)) -> bool {
        if let Some(s) = self.sector {
            return s.has(p);
        }
        let (dx, dy) = (p.0 - self.mid.0, p.1 - self.mid.1);
        let (s, c) = self.turn.sin_cos();
        let (u, v) = (dx * c + dy * s, dy * c - dx * s);
        if self.what == What::Centre { u.hypot(v) <= self.half.0 } else { u.abs() <= self.half.0 && v.abs() <= self.half.1 }
    }
}

/// How long the pointer rests on an entry before its submenu comes, or another's goes.
const POINT: f32 = 0.15;
/// How long an entry stays level after a turn before its submenu comes: past the movement of the turn, so that
/// turning on never flickers.
const TURN: f32 = 0.3;
/// The pointer rests while it stays this near where it stopped.
const STILL: f32 = 3.0;
/// This near to where a menu was asked for, the pointer that has not left it since means the centre.
pub const SPOT: f32 = 6.0;

/// Where a submenu lies.
#[derive(Clone, Copy, PartialEq)]
pub enum Form {
    /// On a ring round the menu's disk, which stands.
    Ring,
    /// Beside a list.
    Beside,
    /// In the menu's place, with "Back" first: a sun or a list. It cannot be in sight without being gone into.
    Place(bool),
}

/// The submenu that is in sight.
pub struct Sub {
    /// The entry it belongs to.
    pub of: usize,
    /// Its own chosen entry, as `Menu::turn`.
    pub turn: i32,
    /// Gone into: the keys and the wheel act on it. Else it is only shown.
    pub entered: bool,
    /// Gone into, and the pointer is back on the menu's own disk or list, which has the wheel meanwhile.
    pub back: bool,
    pub form: Form,
}

/// What is to be in sight when a wait is over.
struct Wait {
    until: Instant,
    /// The submenu of this entry, or none.
    open: Option<usize>,
    by_pointer: bool,
}

/// The open menu.
pub struct Menu {
    pub thing: Option<String>,
    /// Where it was asked for, on the window.
    pub at: (f32, f32),
    /// The thing's bounds on the window: left, top, right, bottom.
    pub seat: Option<Rect>,
    /// The chosen entry of the menu's own disk or list is `turn` modulo the count; it runs on, so that the sun
    /// turns the short way.
    pub turn: i32,
    /// The menu's own form is a sun.
    pub sun: bool,
    pub sub: Option<Sub>,
    wait: Option<Wait>,
    /// Where the pointer last stopped.
    rest: (f32, f32),
    /// The pointer has left the spot the menu was asked for.
    pub moved: bool,
    /// What was drawn, for the pointer.
    pub spots: Vec<Spot>,
}
impl Menu {
    /// The submenu, if it was gone into.
    pub fn entered(&self) -> Option<&Sub> {
        self.sub.as_ref().filter(|s| s.entered)
    }
    /// Which of the `n` entries of the level the keys act on is chosen.
    pub fn chosen(&self, n: usize) -> usize {
        self.entered().map_or(self.turn, |s| s.turn).rem_euclid(n.max(1) as i32) as usize
    }
    /// The level the keys act on is a sun.
    pub fn is_sun(&self) -> bool {
        match self.entered().map(|s| s.form) {
            None | Some(Form::Ring) => self.sun,
            Some(Form::Beside) => false,
            Some(Form::Place(sun)) => sun,
        }
    }
}

/// The kind of thing a last choice is remembered for.
fn kind(thing: Option<&str>) -> &'static str {
    thing.and_then(things::role_of).unwrap_or("surface")
}

/// The bounds on the window of the thing with this id in the last frame.
pub fn seat(app: &App, id: &str) -> Option<Rect> {
    let h = app.hots.iter().find(|h| h.id == id)?;
    let r = h.rect;
    let corners = [(r.x, r.y), (r.x + r.w, r.y), (r.x + r.w, r.y + r.h), (r.x, r.y + r.h)].map(|(u, v)| app.camera.project(h.surface.world([u, v, h.z]), app.win.0, app.win.1));
    let least = |f: fn((f32, f32)) -> f32| corners.iter().map(|&c| f(c)).fold(f32::MAX, f32::min);
    let most = |f: fn((f32, f32)) -> f32| corners.iter().map(|&c| f(c)).fold(f32::MIN, f32::max);
    let (x, y) = (least(|c| c.0), least(|c| c.1));
    Some(Rect::new(x, y, most(|c| c.0) - x, most(|c| c.1) - y))
}

/// Opens the menu of a thing (the bare surface for none). `at`: where the pointer asked; none for the keys,
/// which open it at the thing.
pub fn open(app: &mut App, thing: Option<&str>, at: Option<(f32, f32)>) {
    let _ = things::close(app);
    let seat = thing.and_then(|id| seat(app, id));
    let at = at.or_else(|| seat.map(|r| r.centre())).unwrap_or((app.win.0 * 0.5, app.win.1 * 0.5));
    if let Some(id) = thing {
        app.focus = input::stop_of(id);
    }
    // the sun opens with the last choice for this kind of thing at the right, unless that is off
    let list = entries(app, thing);
    let sun = menuview::suits(app, &list, app.habit.form);
    let last = app.ui.last.iter().find(|l| l.0 == kind(thing)).map(|l| l.1);
    let is = |e: &Entry, v: Verb| e.verb == v || e.sub.iter().any(|s| s.verb == v);
    let turn = if sun { last.and_then(|v| list.iter().position(|e| is(e, v) && e.on)).unwrap_or(0) as i32 } else { 0 };
    app.anim.forget("menu");
    app.anim.forget("mv.");
    app.ui.menu = Some(Menu { thing: thing.map(str::to_owned), at, seat, turn, sun, sub: None, wait: None, rest: at, moved: false, spots: Vec::new() });
    (app.hover, app.pressed) = (None, None);
    preview_level(app);
}

// ---- the submenu: shown, gone into, left ----

/// The form of the submenu of entry `i`: on a ring round a sun where that fits, else its own form in the
/// menu's place; beside a list a list. None for an entry that has none, or is off.
fn form_of(app: &mut App, i: usize, own_sun: bool, form: f32) -> Option<Form> {
    let thing = app.ui.menu.as_ref()?.thing.clone();
    let first = entries(app, thing.as_deref());
    let e = entries(app, thing.as_deref()).into_iter().nth(i).filter(|e| e.on && !e.sub.is_empty())?;
    Some(if !own_sun {
        Form::Beside
    } else if menuview::suits_ring(app, &first, &e.sub, form) {
        Form::Ring
    } else {
        let list = under(e, true);
        Form::Place(menuview::suits(app, &list, form))
    })
}

/// Forgets how the submenu was turned and what it showed: the next one starts where it is.
fn settle(app: &mut App) {
    for id in ["menu.sub", "menu.ring", "mv."] {
        app.anim.forget(id);
    }
}

/// The submenu of entry `i`, on the one in use, not yet gone into.
fn sub_of(app: &mut App, i: usize) -> Option<Sub> {
    let (sun, thing) = app.ui.menu.as_ref().map(|m| (m.sun, m.thing.clone()))?;
    let form = form_of(app, i, sun, app.habit.form)?;
    let list = under(entries(app, thing.as_deref()).swap_remove(i), matches!(form, Form::Place(_)));
    let start = list.iter().position(|e| e.mark).or_else(|| list.iter().position(|e| e.verb != Verb::Back)).unwrap_or(0);
    Some(Sub { of: i, turn: start as i32, entered: false, back: false, form })
}

/// Puts the submenu of entry `i` in sight, without going into it; none in sight for an entry that has none, or
/// whose submenu would take the menu's place.
pub fn show(app: &mut App, i: usize) {
    if app.ui.menu.as_ref().is_some_and(|m| m.sub.as_ref().is_some_and(|s| s.of == i)) {
        return;
    }
    let sub = sub_of(app, i).filter(|s| !matches!(s.form, Form::Place(_)));
    hide(app);
    if let Some(m) = app.ui.menu.as_mut() {
        m.sub = sub;
    }
}
fn hide(app: &mut App) {
    if let Some(m) = app.ui.menu.as_mut() {
        m.sub = None;
    }
    settle(app);
}

/// In a sun, what is level shows its submenu at once. A list opens no submenu until it is asked to.
pub fn preview_level(app: &mut App) {
    let Some(m) = app.ui.menu.as_mut() else { return };
    m.wait = None;
    if !m.sun || m.entered().is_some() {
        return;
    }
    let turn = m.turn;
    let n = level(app).len();
    show(app, turn.rem_euclid(n.max(1) as i32) as usize);
}

/// Goes into the submenu of entry `i`, which may be in sight already.
fn enter(app: &mut App, i: usize) {
    let shown = app.ui.menu.as_ref().is_some_and(|m| m.sub.as_ref().is_some_and(|s| s.of == i));
    let sub = if shown { None } else { sub_of(app, i) };
    if let Some(sub) = sub {
        hide(app);
        if let Some(m) = app.ui.menu.as_mut() {
            m.sub = Some(sub);
        }
    } else if !shown {
        return;
    }
    let Some(m) = app.ui.menu.as_mut() else { return };
    m.wait = None;
    if let Some(s) = m.sub.as_mut() {
        (s.entered, s.back) = (true, false);
        // another level in the same place: what was pointed at is gone
        if matches!(s.form, Form::Place(_)) {
            (app.hover, app.pressed) = (None, None);
        }
    }
}

/// Goes into the submenu that is only in sight. False where there is none.
pub fn enter_shown(app: &mut App) -> bool {
    let Some(i) = app.ui.menu.as_ref().and_then(|m| m.sub.as_ref().filter(|s| !s.entered).map(|s| s.of)) else { return false };
    enter(app, i);
    true
}

/// Back from a submenu that was gone into. By the keys its entry is chosen again; a click turns nothing under
/// the pointer. The submenu stays in sight where its entry is level. False where none was gone into.
pub fn leave(app: &mut App, by_keys: bool) -> bool {
    let Some(m) = app.ui.menu.as_mut() else { return false };
    let Some(s) = m.sub.as_mut().filter(|s| s.entered) else { return false };
    (s.entered, s.back) = (false, false);
    let (of, place) = (s.of, matches!(s.form, Form::Place(_)));
    m.wait = None;
    if by_keys || place {
        m.turn = of as i32;
    }
    let turn = m.turn;
    let n = level(app).len();
    if place || turn.rem_euclid(n.max(1) as i32) as usize != of {
        hide(app);
    }
    if place {
        (app.hover, app.pressed) = (None, None);
    }
    rename_hover(app);
    true
}
/// The disk that was behind is the menu's own again, and so is what is pointed at on it.
fn rename_hover(app: &mut App) {
    if let Some(i) = app.hover.as_deref().and_then(|h| h.strip_prefix("m.b.")) {
        app.hover = Some(format!("m.{i}"));
    }
}

/// The form of an open menu changes under it: from a list to a sun or back. The setting returns to automatic
/// where that is what automatic would show. With none open, the setting goes to its next value.
fn reshape(app: &mut App) {
    let Some(setting) = settings::find("menu.form") else { return };
    let Some(m) = app.ui.menu.as_ref() else {
        app.set_value(setting, (app.habit.form + 1.0) % 3.0);
        return;
    };
    let (shown, entered, thing) = (m.is_sun(), m.entered().map(|s| s.of), m.thing.clone());
    let was = level(app);
    let chosen = was.get(m.chosen(was.len())).map(|e| e.verb);
    // the forms of the menu and of the level that is open under a setting of `form`
    let forms = |app: &mut App, form: f32| {
        let top = entries(app, thing.as_deref());
        let own = menuview::suits(app, &top, form);
        let sun = match entered.and_then(|i| form_of(app, i, own, form)) {
            Some(Form::Beside) => false,
            Some(Form::Place(sun)) => sun,
            _ => own,
        };
        (own, sun)
    };
    let form = if forms(app, 2.0).1 != shown { 2.0 } else { f32::from(u8::from(!shown)) };
    app.set_value(setting, form);
    let (own, _) = forms(app, form);
    hide(app);
    if let Some(m) = app.ui.menu.as_mut() {
        m.sun = own;
        m.turn = entered.map_or(m.turn, |i| i as i32);
    }
    if let Some(i) = entered {
        enter(app, i);
    }
    let now = level(app);
    let at = now.iter().position(|e| Some(e.verb) == chosen).unwrap_or(0);
    choose(app, at);
    preview_level(app);
    (app.hover, app.pressed) = (None, None);
}

pub fn close(app: &mut App) -> bool {
    let open = app.ui.menu.take().is_some();
    if open {
        (app.hover, app.pressed) = (None, None);
    }
    open
}

// ---- turning and choosing ----

/// Whether the fan of the level the keys act on has a first and a last entry: one that fills the circle goes
/// round.
fn ends(app: &mut App, list: &[Entry]) -> bool {
    let round = app.ui.menu.as_ref().filter(|m| m.entered().is_some_and(|s| s.form == Form::Ring)).map(|m| m.thing.clone());
    let size = match round {
        Some(thing) => {
            let first = entries(app, thing.as_deref());
            menuview::ring_size(app, &first)
        }
        None => FIRST,
    };
    !menuview::fan_of(list, size).wraps()
}

/// The arrows and Tab: `by` entries further on the level they act on. A submenu only in sight goes as soon as
/// another entry is level, and that one's comes after a moment.
pub fn turn(app: &mut App, by: i32) {
    let list = level(app);
    let n = list.len().max(1) as i32;
    // a fan that does not fill the circle stops at its ends
    let ends = ends(app, &list);
    let Some(m) = app.ui.menu.as_mut() else { return };
    let sun = m.is_sun();
    let was = m.chosen(list.len());
    let to = if sun && ends { (was as i32 + by).clamp(0, n - 1) } else { m.entered().map_or(m.turn, |s| s.turn) + by };
    if let Some(s) = m.sub.as_mut().filter(|s| s.entered) {
        (s.turn, s.back) = (to, false);
        return;
    }
    m.turn = to;
    let now = m.chosen(list.len());
    if now == was {
        return;
    }
    let open = (!list[now].sub.is_empty() && list[now].on).then_some(now);
    m.wait = open.map(|_| Wait { until: wait_of(app.ui.patience, TURN), open, by_pointer: false });
    if m.sub.is_some() {
        hide(app);
    }
}
fn wait_of(patience: f32, seconds: f32) -> Instant {
    Instant::now() + Duration::from_secs_f32(seconds * patience)
}

/// The wheel turns the disk the pointer is on; elsewhere the one gone into last.
pub fn wheel(app: &mut App, by: i32) {
    if let Some(s) = app.ui.menu.as_mut().and_then(|m| m.sub.as_mut()).filter(|s| s.back) {
        (s.entered, s.back) = (false, false);
        rename_hover(app);
    }
    turn(app, by);
}

/// A key: it acts on what was gone into, wherever the pointer is, and nothing the pointer waited for comes.
pub fn keyboard(app: &mut App) {
    let Some(m) = app.ui.menu.as_mut() else { return };
    m.wait.take_if(|w| w.by_pointer);
    if let Some(s) = m.sub.as_mut() {
        s.back = false;
    }
}

/// Makes entry `i` of the level the keys act on the chosen one, the short way round where it goes round.
pub fn choose(app: &mut App, i: usize) {
    let list = level(app);
    let n = list.len().max(1) as i32;
    let ends = ends(app, &list);
    let Some(m) = app.ui.menu.as_mut() else { return };
    let sun = m.is_sun();
    let own = m.entered().is_none();
    let was = m.entered().map_or(m.turn, |s| s.turn);
    let d = (i as i32 - was).rem_euclid(n);
    let to = if sun && ends { i as i32 } else { was + if d > n / 2 { d - n } else { d } };
    match m.sub.as_mut().filter(|s| s.entered) {
        Some(s) => s.turn = to,
        None => m.turn = to,
    }
    if own && m.sub.as_ref().is_some_and(|s| s.of != i) {
        hide(app);
    }
}

// ---- the pointer and the waits ----

/// The part of a menu under the pointer.
enum Part {
    /// The menu's own disk or list, and the entry there.
    Own(Option<usize>),
    /// The submenu in sight.
    Sub(Option<usize>),
    Centre,
    /// None of the menu.
    Beside,
}
fn part(id: Option<&str>) -> Part {
    let number = |s: &str| s.parse::<usize>().ok();
    let Some(rest) = id.and_then(|i| i.strip_prefix("m.")) else { return Part::Beside };
    match rest.split_once('.') {
        Some(("s", i)) => Part::Sub(number(i)),
        Some((_, i)) => Part::Own(number(i)),
        None if rest == "c" => Part::Centre,
        None if rest == "s" => Part::Sub(None),
        None => Part::Own(number(rest)),
    }
}

/// The pointer is now at `at`, on the part `id`; `app.hover` still holds the part it was on. Moving onto a
/// submenu goes into it; resting on an entry puts its submenu in sight, or takes another's away. True if the
/// page must be drawn again.
pub fn point(app: &mut App, at: (f32, f32), id: Option<&str>) -> bool {
    // an entry is the same place with its disk behind a ring or not
    let place_of = |id: &str| id.replacen("m.b.", "m.", 1);
    let fresh = app.hover.as_deref() != id;
    let came = app.hover.as_deref().map(place_of) != id.map(place_of);
    let Some(m) = app.ui.menu.as_mut() else { return false };
    let far = |a: (f32, f32), b: (f32, f32), d: f32| (a.0 - b.0).hypot(a.1 - b.1) > d;
    if !m.moved {
        if !far(at, m.at, SPOT) {
            return false;
        }
        m.moved = true;
    }
    let stopped_here = !fresh && !far(at, m.rest, STILL);
    if !stopped_here {
        m.rest = at;
    }
    let (sun, place) = (m.is_sun(), matches!(m.entered().map(|s| s.form), Some(Form::Place(_))));
    let by_pointer = |w: &Wait| w.by_pointer;
    match part(id) {
        // a submenu in the menu's place is the menu to the pointer
        Part::Own(i) if place => {
            if let (false, true, Some(i), Some(s)) = (sun, fresh, i, m.sub.as_mut()) {
                s.turn = i as i32;
                return true;
            }
        }
        Part::Own(i) => {
            let mut changed = false;
            // only coming onto it gives it the wheel: going in by a click on an entry leaves the pointer there
            if let Some(s) = m.sub.as_mut().filter(|s| s.entered && came) {
                changed = !s.back;
                s.back = true;
            }
            let Some(i) = i else {
                m.wait.take_if(|w| by_pointer(w));
                return changed;
            };
            // in a list the pointer chooses; a sun keeps its chosen one at the right
            if !m.sun && fresh {
                changed |= m.turn != i as i32;
                m.turn = i as i32;
            }
            if stopped_here {
                return changed;
            }
            let (own_sun, shown) = (m.sun, m.sub.as_ref().map(|s| s.of));
            let opens = form_of(app, i, own_sun, app.habit.form).is_some_and(|f| !matches!(f, Form::Place(_)));
            let open = opens.then_some(i);
            let until = wait_of(app.ui.patience, POINT);
            let Some(m) = app.ui.menu.as_mut() else { return changed };
            if open == shown {
                // nothing to do, and nothing that was on its way either, unless a turn asked for it
                m.wait.take_if(|w| w.by_pointer || open.is_some());
            } else {
                m.wait = Some(Wait { until, open, by_pointer: true });
            }
            return changed;
        }
        Part::Sub(i) => {
            let Some(s) = m.sub.as_mut() else { return false };
            let mut changed = !s.entered || s.back;
            (s.entered, s.back) = (true, false);
            if let (false, Some(i)) = (m.sun, i) {
                changed |= s.turn != i as i32;
                s.turn = i as i32;
            }
            m.wait = None;
            return changed;
        }
        // on neither disk: the wheel is with the one gone into last
        Part::Centre | Part::Beside => {
            m.wait.take_if(|w| by_pointer(w));
            if let Some(s) = m.sub.as_mut() {
                return std::mem::take(&mut s.back);
            }
        }
    }
    false
}

/// A button went down, or the pointer left the window: nothing on its way comes under it.
pub fn hold(app: &mut App) {
    if let Some(m) = app.ui.menu.as_mut() {
        m.wait = None;
    }
}

/// When the wait that is running ends.
pub fn deadline(app: &App) -> Option<Instant> {
    app.ui.menu.as_ref()?.wait.as_ref().map(|w| w.until)
}

/// Does what was waited for, once the wait is over. True if the page must be drawn again.
pub fn due(app: &mut App) -> bool {
    if deadline(app).is_none_or(|t| Instant::now() < t) {
        return false;
    }
    let Some(wait) = app.ui.menu.as_mut().and_then(|m| m.wait.take()) else { return false };
    match wait.open {
        Some(i) => show(app, i),
        None => hide(app),
    }
    rename_hover(app);
    true
}

// ---- taking ----

/// Chooses entry `i` of the menu's own disk or list, or of the submenu that took its place. One that is off does
/// nothing.
pub fn take(app: &mut App, i: usize) {
    let Some(m) = app.ui.menu.as_ref() else { return };
    let place = matches!(m.entered().map(|s| s.form), Some(Form::Place(_)));
    let list = if place { sub_list(app) } else { entries(app, m.thing.as_deref()) };
    let Some(e) = list.into_iter().nth(i).filter(|e| e.on) else { return };
    match e.verb {
        Verb::Back => _ = leave(app, true),
        _ if !e.sub.is_empty() => enter(app, i),
        verb => finish(app, verb),
    }
}

/// An entry of the submenu in sight is taken at once, gone into or not.
pub fn take_sub(app: &mut App, i: usize) {
    if let Some(e) = sub_list(app).into_iter().nth(i).filter(|e| e.on) {
        finish(app, e.verb);
    }
}

/// The centre, or Enter: the chosen entry of the level the keys act on.
pub fn take_chosen(app: &mut App) {
    let n = level(app).len();
    if let Some(i) = app.ui.menu.as_ref().map(|m| m.chosen(n)) {
        take_level(app, i);
    }
}
fn take_level(app: &mut App, i: usize) {
    let Some(m) = app.ui.menu.as_ref() else { return };
    match m.entered().map(|s| s.form) {
        Some(Form::Ring | Form::Beside) => take_sub(app, i),
        _ => take(app, i),
    }
}

/// The entry with this key, on the level that is open or anywhere in the menu. False if the menu has none.
pub fn take_key(app: &mut App, verb: Verb) -> bool {
    if let Some(i) = level(app).iter().position(|e| e.verb == verb) {
        take_level(app, i);
        return true;
    }
    let Some(m) = app.ui.menu.as_ref() else { return false };
    let all = entries(app, m.thing.as_deref());
    let found = all.iter().chain(all.iter().flat_map(|e| &e.sub)).find(|e| e.verb == verb);
    if found.is_some_and(|e| e.on) {
        finish(app, verb);
    }
    found.is_some()
}

/// Does what was chosen, and puts the menu away.
fn finish(app: &mut App, verb: Verb) {
    let Some(m) = app.ui.menu.as_ref() else { return };
    let (thing, at) = (m.thing.clone(), m.at);
    // how the menus look can be changed from one, which stays open
    if !matches!(verb, Verb::Form | Verb::Upright) {
        let kind = kind(thing.as_deref());
        app.ui.last.retain(|l| l.0 != kind);
        app.ui.last.push((kind, verb));
        close(app);
    }
    act(app, thing.as_deref(), verb, at);
}
