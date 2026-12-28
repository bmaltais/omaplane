//! The tuner: the overall sliders, always there, and under them the numbers of the picked role. Made of the
//! prototype's own sliders.
use crate::app::App;
use crate::board::{self, ROLES};
use crate::page::*;
use crate::scene::Rect;
use crate::sets::Over;

const PANEL: Rect = Rect { x: 12.0, y: 920.0, w: 1896.0, h: 154.0 };
const COLUMNS: usize = 5;
const FIRST_X: f32 = 116.0;
const COL_W: f32 = 357.0;
const ROW_Y: f32 = 934.0;
const ROW_H: f32 = 27.0;

/// The numbers a role is made of: (section, names).
fn fields(role: &str) -> Vec<(&'static str, &'static str)> {
    let part = |s: &'static str, names: &[&'static str]| names.iter().map(|&n| (s, n)).collect::<Vec<_>>();
    let states = ["rest", "pointed", "pressed", "on", "disabled"];
    let held = ["rest", "pointed", "pressed", "disabled"];
    let body = ["edge", "dome", "fillet", "radius"];
    let slot = ["gap", "slot", "lip"];
    let well = |shape: &'static str| vec![("well", "floor"), ("well", "lip"), ("shape", shape)];
    let glass = || part("glass", &["dome", "rim", "tint", "highlight"]);
    let gauge = || vec![("gauge", "floor"), ("gauge", "lip"), ("shape", "readout")];
    let row = || [part("row", &["pointed", "pressed", "on", "edge", "fillet", "radius"]), part("divider", &["floor", "lip"])].concat();
    let mut f = match role {
        "key" => [part("key", &states), part("key", &body), part("key", &slot)].concat(),
        "primary" => [part("primary", &held), part("primary", &body), part("primary", &slot)].concat(),
        "icon" => [part("icon_key", &states), part("icon_key", &body), part("icon_key", &slot)].concat(),
        "switch" => [part("thumb", &states), part("thumb", &["edge", "dome"]), well("track")].concat(),
        "checkbox" => well("check"),
        "radio" => [part("thumb", &states), part("thumb", &["edge", "dome"]), vec![("well", "floor"), ("well", "lip")]].concat(),
        "strip" => [part("segment", &states), part("segment", &body), well("strip")].concat(),
        "slider" => [part("knob", &held), part("knob", &["edge", "dome", "radius"]), well("track"), part("fill", &["rest"])].concat(),
        "dial" => [part("dial", &held), part("dial", &["edge", "dome", "fillet"])].concat(),
        "meter" => [glass(), gauge(), part("fill", &["rest"])].concat(),
        "progress" => [well("track"), part("fill", &["rest"])].concat(),
        "lining" => return [part("velvet", &["glow", "nap"]), part("tray", &["floor", "lip", "foot", "radius"])].concat(),
        "field" => well("field"),
        "badge" => [part("badge", &states), part("badge", &body), part("badge", &["gap", "slot"])].concat(),
        "alert" => part("alert", &["rest", "edge", "radius", "fillet"]),
        "tabs" | "list" | "table" => row(),
        "scrollbar" => [part("scroll_thumb", &held), part("scroll_thumb", &["edge", "dome"]), well("track")].concat(),
        "divider" => part("divider", &["floor", "lip"]),
        "readout" => [glass(), gauge()].concat(),
        "panel" => part("panel", &["rest", "edge", "radius"]),
        _ => part("floating", &["tooltip", "menu", "dialog", "thickness", "radius", "edge"]),
    };
    f.truncate(13);
    f.extend([("plastic", "roughness"), ("plastic", "gloss")]);
    f
}

/// Lowest, highest and step of a number.
fn range(section: &str, key: &str) -> (f32, f32, f32) {
    match (section, key) {
        ("plastic", "roughness") => (0.05, 1.0, 0.05),
        ("plastic", "gloss") => (0.0, 1.0, 0.05),
        ("glass", "dome") => (0.0, 8.0, 0.25),
        ("glass", "rim") => (0.0, 1.0, 0.05),
        ("glass", "tint") => (0.0, 0.3, 0.01),
        ("glass", "highlight") => (0.0, 1.5, 0.05),
        ("velvet", "glow") => (0.0, 1.5, 0.05),
        ("velvet", "nap") => (0.0, 0.3, 0.01),
        ("tray", "floor") => (-20.0, 0.0, 0.5),
        ("gauge", "floor") => (-12.0, 0.0, 0.5),
        ("tray", "lip" | "foot") => (0.0, 16.0, 0.5),
        ("tray", "radius") => (0.0, 32.0, 1.0),
        ("floating", "radius") | ("panel", "radius") => (0.0, 32.0, 1.0),
        ("floating", "edge") => (0.0, 12.0, 0.5),
        ("floating", "thickness") => (0.0, 20.0, 0.5),
        ("floating", _) => (0.0, 48.0, 1.0),
        ("panel", "rest") => (0.0, 24.0, 0.5),
        ("shape", _) => (0.0, 24.0, 1.0),
        ("well" | "divider", "floor") => (-12.0, 0.0, 0.5),
        ("fill", _) => (0.0, 4.0, 0.25),
        (_, "rest" | "pointed" | "pressed" | "on" | "disabled") => (-8.0, 24.0, 0.5),
        (_, "radius") => (0.0, 24.0, 1.0),
        (_, "dome") => (-6.0, 6.0, 0.2),
        (_, "edge") => (0.0, 12.0, 0.5),
        (_, "gap") => (0.0, 6.0, 0.5),
        (_, "slot") => (0.0, 12.0, 0.5),
        _ => (0.0, 8.0, 0.5),
    }
}

/// The number a slider moves: section, key, lowest, highest, step.
fn number(id: &str) -> Option<(&str, &str, f32, f32, f32)> {
    if let Some(key) = id.strip_prefix("over.") {
        let o = Over::ALL.into_iter().find(|o| o.key() == key)?;
        let (lo, hi, step) = o.range();
        return Some(("overall", key, lo, hi, step));
    }
    let (section, key) = id.strip_prefix("tune.")?.split_once('.')?;
    let (lo, hi, step) = range(section, key);
    Some((section, key, lo, hi, step))
}

/// Where the knob of the slider `id` stands, 0 to 1.
pub fn share(app: &App, id: &str) -> f32 {
    number(id).map_or(0.0, |(s, k, lo, hi, _)| ((app.set().v(s, k) - lo) / (hi - lo)).clamp(0.0, 1.0))
}
fn put(app: &mut App, id: &str, v: f32) -> bool {
    let Some((section, key, lo, hi, step)) = number(id) else { return false };
    let v = ((v / step).round() * step * 1000.0).round() / 1000.0;
    app.tune(section, key, v.clamp(lo, hi))
}
pub fn slide(app: &mut App, id: &str, share: f32) -> bool {
    number(id).is_some_and(|(_, _, lo, hi, _)| put(app, id, lo + (hi - lo) * share))
}
pub fn nudge(app: &mut App, id: &str, steps: i32) -> bool {
    number(id).is_some_and(|(s, k, _, _, step)| {
        let v = app.set().v(s, k) + step * steps as f32;
        put(app, id, v)
    })
}

fn one(kit: &mut Kit, face: Face, cell: usize, id: &str, name: &str, shown: &str) {
    let x = FIRST_X + COL_W * (cell % COLUMNS) as f32;
    let y = ROW_Y + ROW_H * (cell / COLUMNS) as f32;
    let t = kit.text(face.on(), name, TEXT, 400, (x, y + 4.5), MUTE);
    kit.probe(face.on(), t, "caption", MUTE);
    let st = kit.app.state(id, false);
    let hit = Rect::new(x + 122.0, y - 13.0, 176.0, 26.0);
    let at = share(kit.app, id);
    board::slider(kit, id, st, face, hit, at);
    kit.value(face.on(), shown, (x + 327.0, y), board::lettering(st));
}

pub fn draw(kit: &mut Kit, canvas: Face) {
    let (radius, edge) = (kit.set.corner("panel", "radius"), kit.set.round("panel", "edge"));
    let face = kit.slab(canvas, (PANEL, radius), 0.0, -canvas.z, edge, RAISED);
    kit.hot((0, face.z - 0.01), "tuner", PANEL, false);
    let t = kit.text(face.on(), "All", TEXT, 700, (28.0, ROW_Y + 4.5), INK);
    kit.probe(face.on(), t, "label", INK);
    for (i, o) in Over::ALL.into_iter().enumerate() {
        let v = kit.set.over(o);
        let (name, shown) = match o {
            Over::Depth => ("Depth", format!("{v:.0} %")),
            Over::Roundness => ("Roundness", format!("{v:.0} %")),
            Over::Gloss => ("Gloss", format!("{v:.0} %")),
            Over::Softness => ("Shadow softness", format!("{v:.0} %")),
            Over::Corners => ("Corners", format!("{v:.0} %")),
            Over::LightDirection => ("Light direction", format!("{v:.0}\u{b0}")),
            Over::LightHeight => ("Light height", format!("{v:.0}\u{b0}")),
            Over::Speed => ("Movement speed", format!("{v:.0} %")),
        };
        one(kit, face, i, &format!("over.{}", o.key()), name, &shown);
    }
    let role = kit.app.role;
    let title = ROLES.iter().find(|r| r.0 == role).map_or(if role == "lining" { "velvet lining" } else { role }, |r| r.1);
    let t = kit.text(face.on(), title, TEXT, 700, (28.0, ROW_Y + 2.0 * ROW_H + 4.5), ACCENT_TEXT);
    kit.probe(face.on(), t, "accent text", ACCENT_TEXT);
    let t = kit.text(face.on(), "click a role", TEXT, 400, (28.0, ROW_Y + 3.0 * ROW_H + 4.5), MUTE);
    kit.probe(face.on(), t, "caption", MUTE);
    for (i, (section, key)) in fields(role).into_iter().enumerate() {
        let id = format!("tune.{section}.{key}");
        let v = kit.set.v(section, key);
        let name = match (section, key) {
            ("plastic", "gloss") => "plastic gloss".to_owned(),
            ("plastic", _) => format!("plastic {key}"),
            ("glass", "highlight") => "glass highlight".to_owned(),
            ("glass", _) => format!("glass {key}"),
            ("velvet", _) => format!("velvet {key}"),
            ("tray" | "gauge", "floor") => "recess floor".to_owned(),
            ("tray" | "gauge", "lip") => "recess lip".to_owned(),
            ("tray", "foot") => "floor rounding".to_owned(),
            ("tray", "radius") => "recess corner".to_owned(),
            ("well", "floor") => "well floor".to_owned(),
            ("well", "lip") => "well lip".to_owned(),
            ("shape", _) => "well corner".to_owned(),
            ("fill", _) => "fill above floor".to_owned(),
            ("divider", _) => format!("seam {key}"),
            (_, "rest" | "pointed" | "pressed" | "on" | "disabled") => format!("height {key}"),
            (_, "edge") => "edge rounding".to_owned(),
            (_, "slot") => "recess depth".to_owned(),
            (_, "lip") => "recess lip".to_owned(),
            _ => key.to_owned(),
        };
        one(kit, face, 2 * COLUMNS + i, &id, &name, &format!("{}", (v * 100.0).round() / 100.0));
    }
}
