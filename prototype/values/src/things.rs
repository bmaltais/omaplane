//! Settings on the things themselves: a right click (or E) on a thing raises an enlarged copy of it with
//! handles on what they change; on the bare surface it gives what belongs to everything. The light is a sun on
//! a dome. The same table and `App::edit` as the panel: no second copy of a value.
use crate::anim::St;
use crate::app::App;
use crate::board;
use crate::menu::{self, Verb};
use crate::menuview;
use crate::body::profile;
use crate::page::*;
use crate::panel::{self, Item};
use crate::scene::{Rect, Surface};
use crate::settings::{self, ALL};

/// The card raised over a thing (or the surface), and where it came from.
pub struct Card {
    /// The role; none for the bare surface.
    pub role: Option<&'static str>,
    pub open: bool,
    /// Which state's height is shown and set.
    pub state: usize,
    pub more: bool,
    /// Where it rises from, and the id that gets the focus back.
    pub from: (f32, f32),
    pub thing: String,
}

const STATES: [(&str, &str, St); 4] = [("rest", "Rest", St::Rest), ("pointed", "Pointed", St::Pointed), ("pressed", "Pressed", St::Pressed), ("on", "On", St::On)];
const LEAN: f32 = 0.52;
const CARD_W: f32 = 464.0;
const MORE_W: f32 = 436.0;

/// Role, its section of numbers, its group, its name.
const ROLES: [(&str, &str, &str, &str); 21] = [
    ("key", "key", "key", "Keys"),
    ("primary", "primary", "primary", "Primary key"),
    ("icon", "icon_key", "icon", "Icon keys"),
    ("switch", "thumb", "thumb", "Switches"),
    ("radio", "thumb", "thumb", "Radio buttons"),
    ("strip", "segment", "segment", "Segmented strips"),
    ("slider", "knob", "knob", "Slider knobs"),
    ("dial", "dial", "dial", "Dials"),
    ("badge", "badge", "badge", "Badges"),
    ("alert", "alert", "alert", "Alerts"),
    ("tabs", "row", "row", "Tabs and rows"),
    ("list", "row", "row", "Tabs and rows"),
    ("scrollbar", "scroll_thumb", "scroll", "Scrollbars"),
    ("divider", "divider", "divider", "Dividers"),
    ("meter", "gauge", "gauge", "Meters and readouts"),
    ("progress", "well", "grooves", "Grooves and fields"),
    ("field", "well", "grooves", "Grooves and fields"),
    ("checkbox", "well", "grooves", "Grooves and fields"),
    ("lining", "tray", "tray", "The dials' tray"),
    ("tooltip", "floating", "floating", "Floating things"),
    ("panel", "panel", "panel", "Panels"),
];
fn role(name: &str) -> (&'static str, &'static str, &'static str, &'static str) {
    ROLES.iter().copied().find(|r| r.0 == name).unwrap_or(ROLES[0])
}

/// The role of the thing with this id; none if it is not a thing that can be shaped.
pub fn role_of(id: &str) -> Option<&'static str> {
    let name = if id.starts_with("desk.mute.") || id.starts_with("desk.key.") {
        "key"
    } else if id.starts_with("desk.dial.") {
        "dial"
    } else if id.starts_with("gauge.") || id.starts_with("live.readout") {
        "meter"
    } else if id == "lining" {
        "lining"
    } else if id == "panel.settings" || id == "panel.samples" {
        "panel"
    } else if let Some(r) = id.strip_prefix("thing.") {
        let r = r.split('.').next()?;
        if r == "readout" { "meter" } else { r }
    } else if id.starts_with("live.") {
        let r = board::role_of(id).or_else(|| id.strip_prefix("live.check").map(|_| "checkbox"))?;
        if r == "readout" { "meter" } else { r }
    } else {
        return None;
    };
    ROLES.iter().find(|r| r.0 == name).map(|r| r.0)
}

/// The number of a section that a state's height is: recesses have a floor, floating things their lift.
fn height_key(section: &str, state: usize) -> String {
    let key = match section {
        "well" | "gauge" | "tray" | "divider" => "floor",
        "floating" => "tooltip",
        "row" if state == 0 => "on",
        "panel" | "alert" => "rest",
        _ => STATES[state].0,
    };
    format!("{section}.{key}")
}
/// The states a role can be shown in.
fn states(section: &str) -> Vec<usize> {
    let has = |k: &str| settings::find(&format!("{section}.{k}")).is_some();
    let all: Vec<usize> = (0..4).filter(|&n| has(STATES[n].0)).collect();
    if matches!(section, "alert" | "panel") || all.len() < 2 { Vec::new() } else { all }
}

/// What the handles change: (which handle, setting, name, the way a drag makes it larger).
fn handles(name: &str, state: usize) -> Vec<(u8, usize, &'static str, (f32, f32))> {
    let section = role(name).1;
    let find = |id: String| settings::find(&id);
    let mut out = Vec::new();
    let height = if matches!(section, "well" | "gauge" | "tray" | "divider") { "Floor" } else { "Height" };
    if let Some(i) = find(height_key(section, state)) {
        out.push((0, i, height, (0.0, -1.0)));
    }
    if let Some(i) = find(format!("{section}.edge")).or_else(|| find(format!("{section}.lip"))) {
        out.push((1, i, if ALL[i].key == "lip" { "Lip" } else { "Edge" }, (-1.0, 0.0)));
    }
    let corner = match name {
        "checkbox" => Some("shape.check".to_owned()),
        "field" => Some("shape.field".to_owned()),
        "progress" => Some("shape.track".to_owned()),
        "meter" => Some("shape.readout".to_owned()),
        _ => Some(format!("{section}.radius")),
    };
    if let Some(i) = corner.and_then(find) {
        out.push((2, i, "Corner", (0.7, 0.7)));
    }
    if let Some(i) = find(format!("{section}.gap")) {
        out.push((3, i, "Gap", (-1.0, 0.0)));
    }
    out
}

/// The drag direction of the handle that moves setting `i`, and how much a pixel of it is worth.
pub fn pull(app: &App, i: usize) -> Option<((f32, f32), f32)> {
    let card = app.ui.card.as_ref()?;
    let dir = handles(card.role?, card.state).into_iter().find(|h| h.1 == i)?.3;
    let (lo, hi, _) = ALL[i].range;
    Some((dir, (hi - lo) / 150.0))
}

/// The numbers of a role that have no handle: its group's, and what its material holds.
fn rest_of(name: &str, state: usize) -> Vec<usize> {
    let shown: Vec<usize> = handles(name, state).iter().map(|h| h.1).collect();
    let group = role(name).2;
    let also = match name {
        "meter" => "glass",
        "lining" => "velvet",
        _ => "",
    };
    // where the accent goes on this kind of thing lies in the Colour group
    let accent: &[&str] = match name {
        "switch" => &["accent.switch"],
        "slider" => &["accent.slider", "size.track"],
        "checkbox" | "radio" => &["accent.check"],
        _ => &[],
    };
    let accent = accent.iter().filter_map(|id| settings::find(id));
    settings::own(group).chain(settings::own(also)).chain(accent).filter(|i| !shown.contains(i)).collect()
}

/// What belongs to everything, in the surface's card.
const EVERYTHING: [&str; 22] = ["app.accent", "app.night", "overall.depth", "overall.corners", "overall.roundness", "overall.gloss", "overall.softness", "overall.contact", "glow.day", "glow.night", "glow.width", "glow.day_tint", "glow.night_tint", "ink.edge_line", "overall.speed", "app.reduced", "use.glass", "use.velvet", "plastic.gloss", "plastic.roughness", "menu.form", "menu.upright"];

// ---- opening, closing, finding ----

/// Raises the card of the thing `id` (the bare surface for none), seen at `from`.
pub fn open(app: &mut App, id: Option<&str>, from: (f32, f32)) {
    let role = id.and_then(role_of);
    let thing = id.unwrap_or("surface").to_owned();
    app.ui.query.clear();
    app.ui.naming = None;
    app.ui.card = Some(Card { role, open: true, state: 0, more: false, from, thing });
    app.focus = match role {
        Some(r) => handles(r, 0).first().map_or_else(|| "cardx".to_owned(), |h| format!("h.{}", ALL[h.1].id())),
        None => "look.0".into(),
    };
}
pub fn close(app: &mut App) -> bool {
    let Some(c) = app.ui.card.as_mut().filter(|c| c.open) else { return false };
    c.open = false;
    app.focus.clone_from(&c.thing);
    app.ui.naming = None;
    true
}
pub fn is_open(app: &App) -> bool {
    app.ui.card.as_ref().is_some_and(|c| c.open)
}

/// Where a role's thing is seen in the last frame.
fn seat(app: &App, name: &str) -> Option<(String, (f32, f32))> {
    let hot = app.hots.iter().find(|h| role_of(&h.id) == Some(role(name).0) && h.id != "panel.settings" && h.id != "panel.samples")?;
    let (u, v) = hot.rect.centre();
    Some((hot.id.clone(), app.camera.project(hot.surface.world([u, v, hot.z]), app.win.0, app.win.1)))
}

/// A search result with the panel away leads to the thing itself; what has no thing is on the surface or is
/// the sun.
pub fn lead_to(app: &mut App, i: usize) {
    let s = &ALL[i];
    app.ui.query.clear();
    app.ui.scroll = 0;
    if matches!((s.section, s.key), ("overall", "light_direction" | "light_height")) {
        app.ui.card = None;
        app.focus = "sun".into();
        app.note = "drag the sun, or use the arrows".into();
        return;
    }
    let id = s.id();
    if EVERYTHING.contains(&id.as_str()) {
        open(app, None, (app.win.0 * 0.5, app.win.1 * 0.5));
        app.focus = format!("a.{id}");
        return;
    }
    let by_group = |g: &str| ROLES.iter().find(|r| r.2 == g).map(|r| r.0);
    let name = match s.group {
        "glass" => "meter",
        "velvet" => "lining",
        g => match (s.section, s.key) {
            ("accent", "switch") => "switch",
            ("accent", "slider") => "slider",
            ("shape" | "accent", "check") => "checkbox",
            ("shape", "field") => "field",
            ("shape", "track") => "progress",
            _ => by_group(g).unwrap_or("panel"),
        },
    };
    let (thing, from) = seat(app, name).unwrap_or_else(|| (format!("thing.{name}"), (app.win.0 * 0.5, app.win.1 * 0.5)));
    open_role(app, name, &thing, from);
    let state = STATES.iter().position(|st| height_key(s.section, states(s.section).iter().copied().find(|&n| STATES[n].0 == s.key).unwrap_or(0)) == id && st.0 == s.key);
    if let Some(c) = app.ui.card.as_mut() {
        c.state = state.unwrap_or(0);
    }
    if handles(name, state.unwrap_or(0)).iter().any(|h| h.1 == i) {
        app.focus = format!("h.{id}");
    } else {
        if let Some(c) = app.ui.card.as_mut() {
            c.more = true;
        }
        app.focus = format!("a.{id}");
    }
}
pub fn open_role(app: &mut App, name: &'static str, thing: &str, from: (f32, f32)) {
    open(app, None, from);
    if let Some(c) = app.ui.card.as_mut() {
        (c.role, c.thing) = (Some(role(name).0), thing.to_owned());
    }
    app.focus = handles(name, 0).first().map_or_else(|| "cardx".to_owned(), |h| format!("h.{}", ALL[h.1].id()));
}

/// The things Tab goes through while a card or the search card is up: what was drawn on it.
pub fn card_stops(app: &App) -> Option<Vec<String>> {
    let at = app.hots.iter().position(|h| h.id == "float.card")?;
    let mut out: Vec<String> = Vec::new();
    for h in &app.hots[at + 1..] {
        let id = crate::input::stop_of(&h.id);
        if crate::input::interactive(&id) && !out.contains(&id) && id != "scroll.bar" {
            out.push(id);
        }
    }
    Some(out)
}

// ---- drawing ----

/// A floating card: what it covers is not to be pointed at.
fn card_face(kit: &mut Kit, canvas: Face, r: Rect) -> Face {
    let (app, win) = (&*kit.app, kit.app.win);
    let camera = app.camera;
    kit.frame.hots.retain(|h| {
        let (u, v) = h.rect.centre();
        !r.has(camera.project(h.surface.world([u, v, h.z]), win.0, win.1))
    });
    let radius = kit.set.corner("floating", "radius").min(18.0);
    let thick = kit.set.h("floating", "thickness").max(panel::deepest(kit) + 2.0);
    let face = kit.slab(canvas, (r, radius), -canvas.z + 2.0 + kit.set.h("floating", "menu") * 0.2, thick, kit.set.round("floating", "edge"), RAISED);
    kit.hot((face.sheet, face.z - 0.05), "float.card", r, false);
    if kit.set.over(crate::sets::Over::Depth) < 50.0 {
        kit.ring(face.on(), r, radius, kit.set.v("ink", "outline"), OUTLINE);
    }
    face
}

/// The set with the section's sizes `k` times as large.
fn enlarge(kit: &mut Kit, section: &str, k: f32) {
    for key in ["rest", "pointed", "pressed", "on", "disabled", "edge", "fillet", "radius", "dome", "gap", "slot", "lip", "floor", "foot", "tooltip", "thickness"] {
        if kit.set.has(section, key) {
            let v = kit.set.v(section, key);
            kit.set.put(section, key, v * k);
        }
    }
    if matches!(section, "well" | "gauge") {
        for key in ["check", "field", "track", "readout", "strip"] {
            let v = kit.set.v("shape", key);
            kit.set.put("shape", key, v * k);
        }
    }
}

/// The footprint of a role's copy, and how much larger than the thing it is.
fn footprint(name: &str) -> ((f32, f32), f32) {
    match name {
        "key" => ((192.0, 76.0), 2.7),
        "primary" => ((210.0, 80.0), 2.5),
        "icon" => ((100.0, 100.0), 2.7),
        "switch" | "radio" => ((60.0, 60.0), 3.0),
        "strip" => ((120.0, 72.0), 3.0),
        "slider" => ((48.0, 72.0), 3.0),
        "dial" => ((124.0, 124.0), 2.2),
        "badge" => ((150.0, 66.0), 2.7),
        "alert" => ((230.0, 110.0), 2.0),
        "tabs" | "list" => ((220.0, 66.0), 3.0),
        "scrollbar" => ((180.0, 30.0), 3.0),
        "divider" => ((230.0, 10.0), 3.0),
        "meter" => ((90.0, 130.0), 2.0),
        "checkbox" => ((90.0, 90.0), 3.0),
        "progress" => ((220.0, 30.0), 3.0),
        "field" => ((220.0, 90.0), 2.5),
        "lining" => ((220.0, 120.0), 2.0),
        "tooltip" => ((210.0, 76.0), 2.0),
        _ => ((220.0, 110.0), 2.0),
    }
}

/// The enlarged copy on its leaning plate, the plate's far left corner at `(x, y)` and `lift` above the
/// canvas. Returns the plate's face, the copy's footprint on it and the height of its top.
fn copy(kit: &mut Kit, name: &'static str, st: St, (x, y, z): (f32, f32, f32), (w, h): (f32, f32), p: f32) -> (Face, Rect, f32) {
    let (_, section, _, _) = role(name);
    let ((cw, ch), k) = footprint(name);
    let s = 1.0 + (k - 1.0) * p;
    let q = 1.0 / k * s;
    let r = Rect::mid((w * 0.5, h * 0.5 + 8.0), cw * q, ch * q);
    let was = kit.set.clone();
    enlarge(kit, section, s);
    let sheet = kit.frame.sheets.len();
    kit.frame.sheets.push(Sheet { surface: Surface { origin: [x, y, z + h * (LEAN * p).sin()], angle: LEAN * p }, elems: Vec::new(), body: 0, wedge: None, leaning: true, over: false });
    let deep = if kit.set.has(section, "floor") { -kit.set.h(section, "floor") } else { 0.0 };
    let under = Face { sheet, level: 0.0, z: 0.0, token: RAISED };
    let plate = kit.slab(under, (Rect::new(0.0, 0.0, w, h), 14.0), 0.0, deep.max(6.0) + 4.0, 3.0, CANVAS);
    let id = format!("copy.{name}");
    let radius = |kit: &Kit, sec: &str, key: &str| kit.set.corner(sec, key).min(r.half_least());
    let mut high = plate.z;
    match section {
        "well" | "gauge" | "tray" | "divider" => {
            let corner = match name {
                "checkbox" => radius(kit, "shape", "check"),
                "field" => radius(kit, "shape", "field"),
                "progress" => radius(kit, "shape", "track"),
                "meter" => radius(kit, "shape", "readout"),
                "lining" => radius(kit, "tray", "radius"),
                _ => r.half_least(),
            };
            let foot = if section == "tray" { kit.set.round("tray", "foot") } else { 0.0 };
            let token = if section == "tray" && kit.set.v("use", "velvet") > 0.5 { VELVET } else { WELL };
            let (floor, lip) = (kit.set.h(section, "floor"), kit.set.round(section, "lip"));
            let inside = kit.dent(plate, (r, corner), floor, (lip, foot), true, token);
            if name == "meter" {
                let z = board::fill_z(kit, inside);
                kit.rect(z, Rect::new(r.x + r.w * 0.35, r.y + r.h * 0.4, r.w * 0.3, r.h * 0.52), 6.0, FILL);
            }
            if name == "progress" {
                let z = board::fill_z(kit, inside);
                kit.rect(z, Rect::new(r.x + 4.0, r.y + 6.0, r.w * 0.5, r.h - 12.0), corner, FILL);
            }
        }
        "floating" | "panel" => {
            let corner = radius(kit, section, "radius");
            let (from, thick) = if section == "floating" { (kit.set.h("floating", "tooltip"), kit.set.h("floating", "thickness").max(1.0)) } else { (0.0, kit.set.h("panel", "rest").max(1.0)) };
            let top = kit.slab(plate, (r, corner), from, thick, kit.set.round(section, "edge"), RAISED);
            high = top.z;
            kit.label(top.on(), if section == "panel" { "Panel" } else { "Tooltip" }, 13.0 * s, 500, r.centre(), INK);
        }
        _ => {
            let token = if section == "primary" { FILL } else { RAISED };
            let top = kit.part(&id, section, st, r, (plate, plate.z), token);
            high = top.z.max(plate.z);
            let colour = match section {
                "primary" => ON_FILL,
                _ => board::lettering(st),
            };
            let text = match name {
                "key" => "Mute",
                "primary" => "Send",
                "strip" => "Wk",
                "badge" => "New",
                "tabs" | "list" => "Drafts",
                "alert" => "Saved",
                _ => "",
            };
            if !text.is_empty() {
                kit.label(top, text, 13.0 * s, 500, r.centre(), colour);
            }
            if name == "dial" {
                let c = r.centre();
                kit.line(top, (c.0 + r.w * 0.12, c.1 - r.w * 0.12), (c.0 + r.w * 0.3, c.1 - r.w * 0.3), 3.5 * s, ACCENT_TEXT);
            }
        }
    }
    kit.set = was;
    (plate, r, high)
}

/// A handle: a grip on the feature it changes, a line, and a tag that shows the number. Both are dragged.
fn handle(kit: &mut Kit, plate: Face, (r, high): (Rect, f32), size: (f32, f32), (which, i, name, _): (u8, usize, &str, (f32, f32))) {
    let s = &ALL[i];
    let id = format!("h.{}", s.id());
    let inset = r.half_least().min(14.0);
    // where on the copy, and where the tag stands
    let (grip, tag) = match which {
        0 => ((r.centre().0, r.y + 2.0), (size.0 * 0.5 - 62.0, 10.0)),
        1 => ((r.x + r.w - 2.0, r.centre().1), (size.0 - 114.0, size.1 - 38.0)),
        2 => ((r.x + inset * 0.3, r.y + inset * 0.3), (10.0, 10.0)),
        _ => ((r.x - 6.0, r.centre().1), (10.0, size.1 - 38.0)),
    };
    let tag = Rect::new(tag.0, tag.1, if which == 0 { 124.0 } else { 104.0 }, 28.0);
    let over = On { sheet: plate.sheet, z: high + 1.0, obj: 0 };
    let near = (grip.0.clamp(tag.x + 8.0, tag.x + tag.w - 8.0), if grip.1 < tag.y { tag.y } else { (tag.y + tag.h).min(grip.1) });
    kit.line(over, near, grip, 1.5, ACCENT_TEXT);
    let dot = Rect::round(grip, 8.0);
    let hot = kit.app.hover.as_deref() == Some(id.as_str()) || kit.app.pressed.as_deref() == Some(id.as_str()) || kit.app.focus == id;
    kit.rect(over, dot, 8.0, if hot { ACCENT_TEXT } else { RAISED });
    kit.ring(over, dot, 8.0, 2.5, ACCENT_TEXT);
    let (top, colour) = panel::key(kit, plate, &id, tag, false, false);
    let changed = kit.app.changed(i);
    let text = format!("{name} {}", s.shown(kit.app.value(i)));
    let (cx, cy) = tag.centre();
    kit.label(top, &text, TEXT, if changed { 700 } else { 500 }, (cx + 7.0, cy), if changed { ACCENT_TEXT } else { colour });
    // which way to drag
    let x = tag.x + 12.0;
    if which == 0 {
        kit.triangle(top, [(x - 4.0, cy - 2.0), (x, cy - 8.0), (x + 4.0, cy - 2.0)], colour);
        kit.triangle(top, [(x - 4.0, cy + 2.0), (x, cy + 8.0), (x + 4.0, cy + 2.0)], colour);
    } else {
        kit.triangle(top, [(x - 2.0, cy - 4.0), (x - 8.0, cy), (x - 2.0, cy + 4.0)], colour);
        kit.triangle(top, [(x + 2.0, cy - 4.0), (x + 8.0, cy), (x + 2.0, cy + 4.0)], colour);
    }
    kit.hot((plate.sheet, over.z), &id, dot.grow(5.0), true);
}

fn title(kit: &mut Kit, face: Face, r: Rect, text: &str, sub: &str) {
    let t = kit.fit(face.on(), text, (17.0, 700), 260.0, (r.x + 18.0, r.y + 30.0), INK);
    kit.fit(face.on(), sub, (TEXT, 400), r.x + CARD_W - 56.0 - t[2] - 12.0, (t[2] + 12.0, r.y + 30.0), MUTE);
    let close = Rect::new(r.x + CARD_W - 44.0, r.y + 11.0, 30.0, 28.0);
    let (top, colour) = panel::key(kit, face, "cardx", close, false, false);
    panel::cross(kit, top, close.centre(), colour);
}

fn rows(kit: &mut Kit, face: Face, list: &[usize], (x, mut y): (f32, f32)) {
    for &i in list {
        panel::row(kit, face, i, "a", (x, y, MORE_W - 16.0), false);
        y += 32.0;
    }
}

/// The card of a role or of the surface, `p` of the way out.
fn card(kit: &mut Kit, canvas: Face, p: f32) {
    let c = kit.app.ui.card.as_ref().expect("a card");
    let (role_name, state, more, from) = (c.role, c.state, c.more, c.from);
    let away = kit.app.ui.panel_away;
    let shelf_x: f32 = if away { 944.0 } else { 790.0 };
    let extra: Vec<usize> = match role_name {
        Some(n) if more => rest_of(n, state),
        Some(_) => Vec::new(),
        // the accent has the wider left column
        None => EVERYTHING.iter().skip(1).filter_map(|id| settings::find(id)).collect(),
    };
    let w = CARD_W + if extra.is_empty() { 0.0 } else { MORE_W };
    let x = shelf_x.min(kit.app.win.0 - w - 12.0);
    let tall = if role_name.is_some() { 392.0 } else { 370.0 };
    let h = f32::max(tall, 60.0 + 32.0 * extra.len() as f32);
    // beside the thing, the thing itself left in sight
    let lowest = if away && from.1 > 600.0 { 616.0 - h } else { kit.app.win.1 - h - 12.0 };
    // the sun stays in sight
    let top = if away && x + w > SUN.0 .0 - SUN.1 { 268.0 } else { 112.0 };
    let y = (from.1 - h * 0.5).min(lowest).max(top).min(kit.app.win.1 - h - 8.0).round();
    let full = Rect::new(x, y, w, h);
    let lerp = |a: f32, b: f32| a + (b - a) * p;
    let r = Rect::new(lerp(from.0 - 40.0, full.x), lerp(from.1 - 30.0, full.y), lerp(80.0, full.w), lerp(60.0, full.h)).grow(0.0);
    let face = card_face(kit, canvas, r);
    let done = p > 0.999;
    if let Some(n) = role_name {
        let (_, section, group, shown) = role(n);
        let size = (444.0, 224.0);
        let st = STATES[state].2;
        let pw = (lerp(80.0, size.0), lerp(60.0, size.1));
        let at = (r.x + (r.w.min(CARD_W) - pw.0) * 0.5, lerp(r.y, r.y + 56.0), face.z + 2.0);
        let (plate, spot, high) = copy(kit, n, st, at, pw, p);
        if !done {
            return;
        }
        title(kit, face, full, shown, "every one changes");
        for hd in handles(n, state) {
            handle(kit, plate, (spot, high), size, hd);
        }
        let list = states(section);
        let by = full.y + 292.0;
        if !list.is_empty() {
            panel::words(kit, face, (x + 18.0, by + 18.5), "Height of", 600, MUTE, 80.0);
            let items: Vec<(String, &str)> = list.iter().map(|&n| (format!("state.{n}"), STATES[n].1)).collect();
            let chosen = list.iter().position(|&n| n == state).unwrap_or(0);
            let sr = Rect::new(x + 96.0, by, 82.0 * list.len() as f32, 28.0);
            panel::segments(kit, face, sr, &items, chosen);
            if let Some(i) = items.iter().position(|i| i.0 == kit.app.focus) {
                panel::focus(kit, face, &items[i].0, sr, 10.0);
            }
        }
        let count = rest_of(n, state).len();
        if count > 0 {
            let text = if more { "Fewer numbers".to_owned() } else { format!("{count} more numbers") };
            panel::button(kit, face, "more", Rect::new(x + 18.0, by + 46.0, 148.0, 28.0), &text, more, false);
        }
        let changed = kit.app.changes_in(group);
        if changed > 0 {
            panel::button(kit, face, &format!("groupback.{group}"), Rect::new(x + 180.0, by + 46.0, 176.0, 28.0), &format!("Put back {changed} changed"), false, false);
        }
        if more {
            rows(kit, face, &extra, (x + CARD_W + 8.0, full.y + 46.0));
        }
    } else {
        if !done {
            return;
        }
        title(kit, face, full, "Everything", "the whole surface");
        panel::shelf(kit, face, (x + 16.0, full.y + 52.0), 3);
        panel::preset_row(kit, face, (x + 16.0, full.y + 160.0, CARD_W - 32.0));
        let by = full.y + 204.0;
        panel::history_keys(kit, face, (x + 16.0, by));
        if let Some(i) = settings::find(EVERYTHING[0]) {
            panel::words(kit, face, (x + 18.0, by + 56.5), "Accent", 600, MUTE, 80.0);
            panel::control(kit, face, i, "a", Rect::new(x + 84.0, by + 38.0, 270.0, 28.0), x + 390.0);
        }
        let light = if away { "Light: drag the sun at the top right." } else { "Light: drag the sun in the panel." };
        let own = format!("A thing's own shape: hold {} and click it, or point and press {}.", menu::key_of(Verb::Shape), menu::key_of(Verb::Look));
        let find = format!("{} finds any setting.", menu::key_of(Verb::Search));
        for (n, text) in [light, own.as_str(), find.as_str()].into_iter().enumerate() {
            panel::words(kit, face, (x + 18.0, by + 96.0 + 22.0 * n as f32), text, 400, MUTE, CARD_W - 36.0);
        }
        rows(kit, face, &extra, (x + CARD_W + 8.0, full.y + 46.0));
    }
}

/// Where the sun's dome stands, and its radius.
pub const SUN: ((f32, f32), f32) = ((1792.0, 150.0), 76.0);

/// The sky seen from above: the sun stands where the light comes from, further in the higher it is.
pub fn sun(kit: &mut Kit, under: Face, (c, radius): ((f32, f32), f32), caption: bool) {
    let r = Rect::round(c, radius);
    let id = "sun";
    let rise = radius * 0.26;
    let n = kit.frame.mesh.steps();
    let pr = profile(3.0, 2.0, 3.0, rise, radius, n);
    let obj = kit.frame.sheets.iter().map(|s| s.elems.len() as u32).sum::<u32>() + 5000;
    kit.frame.mesh.of(under.sheet, obj, WELL);
    kit.frame.mesh.body(r, radius, under.z, &pr);
    kit.elem((under.sheet, 4, obj), (r, radius), (under.z, under.z + 3.0), None, radius);
    let height = kit.set.over(crate::sets::Over::LightHeight);
    let turn = kit.set.over(crate::sets::Over::LightDirection).to_radians();
    let far = radius * height.to_radians().cos();
    let at = (c.0 + far * turn.sin(), c.1 - far * turn.cos());
    let lift = 3.0 + rise * (1.0 - (far / radius).powi(2));
    let size = (radius * 0.18).clamp(7.0, 13.0);
    let disc = Rect::round(at, size);
    let knob = kit.slab(under, (disc, size), lift, 6.0, 4.0, RAISED);
    kit.rect(knob.on(), disc.grow(-2.0), size, SWATCH + 4);
    kit.ring(knob.on(), disc, size, 1.5, INK);
    if kit.app.focus == id {
        kit.ring(On { sheet: under.sheet, z: under.z + rise + 4.0, obj: 0 }, r.grow(6.0), radius + 6.0, 2.0, ACCENT_TEXT);
    } else if kit.app.hover.as_deref() == Some(id) {
        kit.ring(On { sheet: under.sheet, z: under.z + rise + 4.0, obj: 0 }, r.grow(5.0), radius + 5.0, 1.5, MUTE);
    }
    kit.hot((under.sheet, under.z + 3.0), id, r.grow(4.0), true);
    if caption {
        let text = format!("Light {:.0}\u{b0}, {:.0}\u{b0} high", kit.set.over(crate::sets::Over::LightDirection), height);
        let w = kit.width(&text, TEXT, 600);
        panel::words(kit, under, (c.0 - w * 0.5, c.1 + radius + 28.0), &text, 600, INK, 220.0);
    }
}
/// The light a pointer at `at` on the dome means: direction and height.
pub fn sun_at(c: (f32, f32), radius: f32, at: (f32, f32)) -> (f32, f32) {
    let (dx, dy) = (at.0 - c.0, at.1 - c.1);
    let direction = dx.atan2(-dy).to_degrees().rem_euclid(360.0);
    (direction, (dx.hypot(dy) / radius).min(1.0).acos().to_degrees())
}

/// What stays in sight with the panel away.
fn bar(kit: &mut Kit, canvas: Face) {
    let mut x = 24.0;
    for (id, text, w, off) in [("putaway", "Settings panel  P", 144.0, false), ("surface", "Everything  E", 122.0, false), ("search.open", "Find  /", 80.0, false), ("undo", "Undo", 66.0, !kit.app.can_undo()), ("redo", "Redo", 66.0, !kit.app.can_redo())] {
        panel::button(kit, canvas, id, Rect::new(x, 84.0, w, 28.0), text, false, off);
        x += w + 10.0;
    }
}

/// The search card with the panel away.
fn finder(kit: &mut Kit, canvas: Face) {
    let list = panel::items(kit.app);
    let mut h = 56.0;
    let shown: Vec<&Item> = list.iter().take_while(|i| {
        h += i.height();
        h < 640.0
    }).collect();
    let h = shown.iter().map(|i| i.height()).sum::<f32>() + 62.0;
    let r = Rect::new(940.0, 100.0, 540.0, h);
    let face = card_face(kit, canvas, r);
    let query = kit.app.ui.query.clone();
    panel::field(kit, face, "search", Rect::new(r.x + 12.0, r.y + 12.0, r.w - 24.0, 30.0), &query, "Find a setting", false);
    let at = (r.x + 28.0, r.y + 26.0);
    let on = On { sheet: face.sheet, z: face.z + 0.1, obj: 0 };
    kit.arc(on, at, 5.0, 1.8, (0.0, std::f32::consts::TAU), MUTE);
    kit.line(on, (at.0 + 3.5, at.1 + 3.5), (at.0 + 7.5, at.1 + 7.5), 2.0, MUTE);
    let mut y = r.y + 50.0;
    for what in shown {
        panel::item(kit, face, what, (r.x + 8.0, y, r.w - 16.0));
        y += what.height();
    }
}

/// Where the thing under the pointer (or the keys) can be shaped, say how.
fn hint(kit: &mut Kit, canvas: Face) {
    let app = &*kit.app;
    let Some(id) = app.hover.clone().filter(|h| role_of(h).is_some()).or_else(|| Some(app.focus.clone()).filter(|f| role_of(f).is_some())) else { return };
    let by_key = app.hover.as_deref() != Some(id.as_str());
    let Some(hot) = kit.frame.hots.iter().find(|h| h.id == id).cloned() else { return };
    let at = kit.app.camera.project(hot.surface.world([hot.rect.centre().0, hot.rect.y + hot.rect.h, hot.z]), kit.app.win.0, kit.app.win.1);
    // the thing's keys, from the one table, and how to open its menu
    let keys: Vec<String> = menu::entries(kit.app, Some(&id)).iter().map(|e| format!("{} {}", menu::key_of(e.verb), menu::says(e.verb))).collect();
    let text = format!("{}    {}: menu    {}: settings mode", keys.join("    "), if by_key { "Menu key" } else { "Right click" }, menu::cap(Verb::Shape));
    // under a dial's number, not on it
    let down = if id.starts_with("desk.dial.") { 34.0 } else { 10.0 };
    menuview::tag(kit, canvas, (at.0, at.1 + down), &text);
}

/// Everything of this file on the page, over the desk and the other parts.
pub fn draw(kit: &mut Kit, canvas: Face) {
    let away = kit.app.ui.panel_away;
    if away {
        bar(kit, canvas);
        sun(kit, canvas, SUN, true);
    }
    // how far the card is out; asked every frame, so that a card just opened starts from its thing
    let open = is_open(kit.app);
    let st = if open { St::On } else { St::Rest };
    let mut p = kit.app.anim.value("card.out", f32::from(u8::from(open)), st, &kit.set);
    if let Some(forced) = kit.app.ui.progress {
        p = forced;
    }
    if kit.app.ui.card.is_some() && p <= 0.001 && !open {
        kit.app.ui.card = None;
    }
    if kit.app.ui.card.is_some() {
        kit.shade = true;
        card(kit, canvas, p.max(0.0));
    } else if away && panel::searching(kit.app) {
        kit.shade = true;
        finder(kit, canvas);
    } else if kit.app.ui.menu.is_none() && !kit.app.ui.mode.on() {
        hint(kit, canvas);
    }
    kit.shade = false;
}
