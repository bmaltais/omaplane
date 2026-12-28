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

/// The entries of the level that is open: the menu's own, or those of its submenu. A submenu that takes a
/// sun's place has a way back first; one that opens beside a list or on the ring round the disk needs none.
pub fn level(app: &App) -> Vec<Entry> {
    let Some(m) = app.ui.menu.as_ref() else { return Vec::new() };
    let mut top = entries(app, m.thing.as_deref());
    match m.sub {
        None => top,
        Some(i) if m.ring => top.swap_remove(i).sub,
        Some(i) => under(top.swap_remove(i), m.sun || m.top_sun),
    }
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
    /// An entry of the level that is open.
    Entry(usize),
    /// An entry of a list that has its submenu open beside it.
    Parent(usize),
    /// The centre of the sun.
    Centre,
    /// The disk under the words, between them: part of the menu, and takes nothing.
    Disk,
    /// Anywhere on the first disk while the ring round it is open: goes back to it.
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
            What::Parent(i) => format!("m.p.{i}"),
            What::Centre => "m.c".into(),
            What::Disk => "m.d".into(),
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

/// The open menu.
pub struct Menu {
    pub thing: Option<String>,
    /// Where it was asked for, on the window.
    pub at: (f32, f32),
    /// The thing's bounds on the window: left, top, right, bottom.
    pub seat: Option<Rect>,
    /// The chosen entry is `turn` modulo the count; it runs on, so that the sun turns the short way.
    pub turn: i32,
    /// The level that is open is a sun; so is, or would be, the menu's own.
    pub sun: bool,
    pub top_sun: bool,
    /// The entry whose submenu is open.
    pub sub: Option<usize>,
    /// The submenu lies on a ring round the menu's disk, which stands still turned to its entry; else the
    /// submenu takes the menu's place in a sun, or opens beside a list.
    pub ring: bool,
    /// Where the menu's own disk was turned to when the ring opened.
    pub before: i32,
    /// What was drawn, for the pointer.
    pub spots: Vec<Spot>,
}
impl Menu {
    pub fn chosen(&self, n: usize) -> usize {
        self.turn.rem_euclid(n.max(1) as i32) as usize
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
    app.ui.menu = Some(Menu { thing: thing.map(str::to_owned), at, seat, turn, sun, top_sun: sun, sub: None, ring: false, before: 0, spots: Vec::new() });
    (app.hover, app.pressed) = (None, None);
}

/// The form of the submenu of entry `i`: on a ring round a sun where that fits, else its own form in the
/// menu's place; beside a list a list. Returns whether it is a sun, and whether on the ring.
fn below(app: &mut App, i: usize, top_sun: bool, form: f32) -> (bool, bool) {
    let Some(m) = app.ui.menu.as_ref() else { return (false, false) };
    if !top_sun {
        return (false, false);
    }
    let first = entries(app, m.thing.as_deref());
    let e = entries(app, m.thing.as_deref()).swap_remove(i);
    if menuview::suits_ring(app, &first, i, &e.sub, form) {
        return (true, true);
    }
    let list = under(e, true);
    (menuview::suits(app, &list, form), false)
}

/// Forgets how the dials were turned and what they showed: the next level starts where it is.
fn settle(app: &mut App) {
    for id in ["menu.turn", "menu.first", "menu.ring", "mv."] {
        app.anim.forget(id);
    }
    (app.hover, app.pressed) = (None, None);
}

/// Opens the submenu of entry `i` of the menu's own level, on the one in use.
fn enter(app: &mut App, i: usize) {
    let Some(m) = app.ui.menu.as_ref() else { return };
    let (top_sun, before) = (m.top_sun, m.turn);
    if entries(app, m.thing.as_deref()).get(i).is_none_or(|e| e.sub.is_empty()) {
        return;
    }
    let (sun, ring) = below(app, i, top_sun, app.habit.form);
    if let Some(m) = app.ui.menu.as_mut() {
        (m.sub, m.sun, m.ring, m.before) = (Some(i), sun, ring, before);
    }
    let list = level(app);
    let start = list.iter().position(|e| e.mark).or_else(|| list.iter().position(|e| e.verb != Verb::Back)).unwrap_or(0);
    if let Some(m) = app.ui.menu.as_mut() {
        m.turn = start as i32;
    }
    settle(app);
}

/// Back from a submenu, its entry chosen again. False where none was open.
pub fn leave(app: &mut App) -> bool {
    let Some(m) = app.ui.menu.as_mut() else { return false };
    let Some(i) = m.sub.take() else { return false };
    (m.turn, m.sun, m.ring) = (i as i32, m.top_sun, false);
    settle(app);
    true
}

/// The form of an open menu changes under it: from a list to a sun or back. The setting returns to automatic
/// where that is what automatic would show. With none open, the setting goes to its next value.
fn reshape(app: &mut App) {
    let Some(setting) = settings::find("menu.form") else { return };
    let Some(m) = app.ui.menu.as_ref() else {
        app.set_value(setting, (app.habit.form + 1.0) % 3.0);
        return;
    };
    let (shown, sub, thing) = (m.sun, m.sub, m.thing.clone());
    let was = level(app);
    let chosen = was.get(m.chosen(was.len())).map(|e| e.verb);
    // the forms of both levels under a setting of `form`
    let forms = |app: &mut App, form: f32| {
        let top = entries(app, thing.as_deref());
        let top_sun = menuview::suits(app, &top, form);
        let (sun, ring) = sub.map_or((top_sun, false), |i| below(app, i, top_sun, form));
        (top_sun, sun, ring)
    };
    let form = if forms(app, 2.0).1 != shown { 2.0 } else { f32::from(u8::from(!shown)) };
    app.set_value(setting, form);
    let (top_sun, sun, ring) = forms(app, form);
    if let Some(m) = app.ui.menu.as_mut() {
        (m.sun, m.top_sun, m.ring) = (sun, top_sun, ring);
    }
    let now = level(app);
    if let Some(m) = app.ui.menu.as_mut() {
        (m.turn, m.before) = (now.iter().position(|e| Some(e.verb) == chosen).unwrap_or(0) as i32, sub.map_or(0, |i| i as i32));
    }
    settle(app);
}

pub fn close(app: &mut App) -> bool {
    let open = app.ui.menu.take().is_some();
    if open {
        (app.hover, app.pressed) = (None, None);
    }
    open
}

/// Whether the open level's fan has a first and a last entry: one that fills the circle goes round.
fn ends(app: &mut App, list: &[Entry]) -> bool {
    let round = app.ui.menu.as_ref().filter(|m| m.ring).and_then(|m| m.sub.map(|i| (m.thing.clone(), i)));
    let size = match round {
        Some((thing, i)) => {
            let first = entries(app, thing.as_deref());
            menuview::ring_size(app, &first, i)
        }
        None => FIRST,
    };
    !menuview::fan_of(list, size).wraps()
}

/// The arrows and the wheel: `by` entries further, round and round.
pub fn turn(app: &mut App, by: i32) {
    let list = level(app);
    // a fan that does not fill the circle stops at its ends
    let ends = ends(app, &list);
    if let Some(m) = app.ui.menu.as_mut() {
        m.turn = if m.sun && ends { (m.chosen(list.len()) as i32 + by).clamp(0, list.len() as i32 - 1) } else { m.turn + by };
    }
}

/// Makes entry `i` the chosen one, the short way round where the level goes round.
pub fn choose(app: &mut App, i: usize) {
    let list = level(app);
    let n = list.len().max(1) as i32;
    let ends = ends(app, &list);
    if let Some(m) = app.ui.menu.as_mut() {
        let d = (i as i32 - m.turn).rem_euclid(n);
        m.turn = if m.sun && ends { i as i32 } else { m.turn + if d > n / 2 { d - n } else { d } };
    }
}

/// Chooses entry `i` of the level that is open. One that is off does nothing.
pub fn take(app: &mut App, i: usize) {
    let Some(e) = level(app).into_iter().nth(i).filter(|e| e.on) else { return };
    match e.verb {
        Verb::Back => _ = leave(app),
        _ if !e.sub.is_empty() => enter(app, i),
        verb => finish(app, verb),
    }
}

/// An entry of a list whose submenu is open beside it.
pub fn take_parent(app: &mut App, i: usize) {
    let Some(m) = app.ui.menu.as_ref() else { return };
    let sub = m.sub;
    let Some(e) = entries(app, m.thing.as_deref()).into_iter().nth(i).filter(|e| e.on) else { return };
    if e.sub.is_empty() {
        finish(app, e.verb);
    } else {
        // its own entry closes the submenu again
        leave(app);
        if sub != Some(i) {
            enter(app, i);
        }
    }
}

/// The entry with this key, on the level that is open or anywhere in the menu. False if the menu has none.
pub fn take_key(app: &mut App, verb: Verb) -> bool {
    if let Some(i) = level(app).iter().position(|e| e.verb == verb) {
        take(app, i);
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
