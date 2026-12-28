//! The one table of settings: every value the user can change, where it lives, what it is called, what
//! people would type to find it, its range and the one group that holds it. The panel, the search, the tuner
//! and the preset files all read this table.
use std::sync::LazyLock;

#[derive(Clone, Copy, PartialEq)]
pub enum Kind {
    Percent,
    Degrees,
    Number,
    /// Off and on, with their names.
    Switch([&'static str; 2]),
    /// One of a few, named side by side.
    Choice(&'static [&'static str]),
    /// One of the glow's colours.
    Tint,
    /// One of the accents.
    Accent,
}

pub struct Setting {
    pub section: &'static str,
    pub key: &'static str,
    pub name: &'static str,
    /// On a group's closed face, where there is less room.
    pub short: &'static str,
    /// Everyday words the search also finds it by.
    pub words: &'static str,
    pub range: (f32, f32, f32),
    pub kind: Kind,
    pub group: &'static str,
}

impl Setting {
    pub fn id(&self) -> String {
        format!("{}.{}", self.section, self.key)
    }
    /// Lives in the app, not in the look: no preset holds it. Day or night, accent, reduced motion, and how
    /// menus are shown.
    pub fn outside_presets(&self) -> bool {
        matches!(self.section, "app" | "menu")
    }
    pub fn shown(&self, v: f32) -> String {
        match self.kind {
            Kind::Percent => format!("{v:.0} %"),
            Kind::Degrees => format!("{v:.0}\u{b0}"),
            Kind::Number => format!("{}", (v * 100.0).round() / 100.0),
            Kind::Switch(names) => names[usize::from(v > 0.5)].to_owned(),
            Kind::Choice(names) => names[(v as usize).min(names.len() - 1)].to_owned(),
            Kind::Tint => TINTS[(v as usize).min(TINTS.len() - 1)].to_owned(),
            Kind::Accent => crate::colour::ACCENTS[v as usize % crate::colour::ACCENTS.len()].0.to_owned(),
        }
    }
    /// The nearest value the setting can have.
    pub fn snap(&self, v: f32) -> f32 {
        let (lo, hi, step) = self.range;
        ((((v / step).round() * step) * 1000.0).round() / 1000.0).clamp(lo, hi)
    }
}

/// The colours the glow can have.
pub const TINTS: [&str; 4] = ["white", "warm", "cool", "accent"];

pub struct Group {
    pub id: &'static str,
    pub name: &'static str,
    pub parent: Option<&'static str>,
    /// The one or two settings the closed face carries.
    pub face: &'static [&'static str],
}

const fn top(id: &'static str, name: &'static str, face: &'static [&'static str]) -> Group {
    Group { id, name, parent: None, face }
}
const fn sub(id: &'static str, name: &'static str, parent: &'static str, face: &'static [&'static str]) -> Group {
    Group { id, name, parent: Some(parent), face }
}

/// Everyday groups first; a group may hold groups.
pub const GROUPS: [Group; 28] = [
    top("colour", "Colour", &["app.accent", "app.night"]),
    top("light", "Light", &["overall.light_direction", "overall.light_height"]),
    top("shape", "Shape", &["overall.depth", "overall.corners"]),
    top("movement", "Movement", &["overall.speed", "app.reduced"]),
    top("materials", "Materials", &["use.glass", "use.velvet"]),
    top("menus", "Menus", &["menu.form"]),
    top("parts", "Parts", &["key.rest", "dial.rest"]),
    sub("glow", "Glow", "light", &["glow.day", "glow.night"]),
    sub("glass", "Glass", "materials", &["use.glass"]),
    sub("velvet", "Velvet", "materials", &["use.velvet"]),
    sub("plastic", "Plastic", "materials", &["plastic.gloss"]),
    sub("key", "Keys", "parts", &["key.rest"]),
    sub("primary", "Primary key", "parts", &["primary.rest"]),
    sub("icon", "Icon keys", "parts", &["icon_key.rest"]),
    sub("thumb", "Switch and radio", "parts", &["thumb.rest"]),
    sub("segment", "Segmented", "parts", &["segment.on"]),
    sub("knob", "Slider knob", "parts", &["knob.rest"]),
    sub("dial", "Dials", "parts", &["dial.rest"]),
    sub("gauge", "Meters, readouts", "parts", &["gauge.floor"]),
    sub("tray", "Dial tray", "parts", &["tray.floor"]),
    sub("grooves", "Grooves, fields", "parts", &["well.floor"]),
    sub("badge", "Badges, chips", "parts", &["badge.rest"]),
    sub("alert", "Alerts", "parts", &["alert.rest"]),
    sub("row", "Tabs and rows", "parts", &["row.on"]),
    sub("divider", "Dividers", "parts", &["divider.floor"]),
    sub("scroll", "Scrollbar", "parts", &["scroll_thumb.rest"]),
    sub("panel", "Panels", "parts", &["panel.rest"]),
    sub("floating", "Floating things", "parts", &["floating.menu"]),
];

pub fn group(id: &str) -> &'static Group {
    GROUPS.iter().find(|g| g.id == id).unwrap_or(&GROUPS[0])
}
pub fn children(id: &str) -> impl Iterator<Item = &'static Group> + use<'_> {
    GROUPS.iter().filter(move |g| g.parent == Some(id))
}
/// The groups from the top down to `id`.
pub fn path(id: &str) -> Vec<&'static str> {
    let g = group(id);
    let mut p = g.parent.map(path).unwrap_or_default();
    p.push(g.id);
    p
}
/// "Parts \u{203a} Keys".
pub fn path_name(id: &str) -> String {
    path(id).iter().map(|g| group(g).name).collect::<Vec<_>>().join(" \u{203a} ")
}
/// Whether `inner` is `outer` or lies in it.
pub fn within(inner: &str, outer: &str) -> bool {
    path(inner).contains(&outer)
}

pub static ALL: LazyLock<Vec<Setting>> = LazyLock::new(table);

/// The setting `section.key`.
pub fn find(id: &str) -> Option<usize> {
    let (section, key) = id.split_once('.')?;
    ALL.iter().position(|s| s.section == section && s.key == key)
}
/// The settings a group holds itself, in the table's order.
pub fn own(group: &str) -> impl Iterator<Item = usize> + use<'_> {
    ALL.iter().enumerate().filter(move |s| s.1.group == group).map(|s| s.0)
}

/// Lowest, highest and step of a part's number.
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
        ("tray" | "floating" | "panel", "radius") => (0.0, 32.0, 1.0),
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

/// Name, short name and everyday words of a part's number.
fn called(key: &str) -> (&'static str, &'static str, &'static str) {
    match key {
        "rest" => ("Height", "Height", "taller lower deeper raised stands out depth 3d"),
        "pointed" => ("Height pointed", "Pointed", "hover mouse over taller lift"),
        "pressed" => ("Height pressed", "Pressed", "click push down sink travel"),
        "on" => ("Height when on", "When on", "chosen selected toggled latched sunk"),
        "disabled" => ("Height disabled", "Disabled", "greyed inactive flat"),
        "edge" => ("Edge rounding", "Edge", "rounder softer sharper bevel smooth"),
        "dome" => ("Dome or dish", "Dome", "curved bulge hollow concave convex domed dished"),
        "fillet" => ("Foot rounding", "Foot", "softer join blend moulded smooth"),
        "radius" => ("Corner", "Corner", "rounder square rounded pill circle corners"),
        "gap" => ("Gap round it", "Gap", "slot spacing separate"),
        "slot" => ("Recess depth", "Recess", "hole sunk deeper"),
        "lip" => ("Recess lip", "Lip", "rounder softer rim"),
        _ => ("", "", ""),
    }
}

fn table() -> Vec<Setting> {
    use Kind::{Accent, Choice, Degrees, Number, Percent, Switch, Tint};
    let mut t: Vec<Setting> = Vec::new();
    let mut put = |group, section, key, name, short, kind, words, range| t.push(Setting { section, key, name, short, words, range, kind, group });
    let pct = (0.0, 200.0, 5.0);
    let bit = (0.0, 1.0, 1.0);
    put("colour", "app", "accent", "Accent colour", "Accent", Accent, "color colour tint orange blue green highlight theme", (0.0, 7.0, 1.0));
    put("colour", "app", "night", "Day or night", "Theme", Choice(&["Day", "Night"]), "dark light mode theme black white", bit);
    put("colour", "accent", "switch", "Switch accent", "Switch", Choice(&["Track", "Thumb"]), "colour switch toggle where orange", bit);
    put("colour", "accent", "slider", "Slider accent", "Slider", Choice(&["Fill", "Both", "Mark"]), "colour fill mark line bar where orange", (0.0, 2.0, 1.0));
    put("colour", "accent", "check", "Checkbox accent", "Boxes", Choice(&["Fill", "Mark"]), "colour checkbox radio tick dot where orange", bit);
    put("light", "overall", "light_direction", "Light direction", "Direction", Degrees, "sun angle from left right top shadow side", (0.0, 360.0, 3.0));
    put("light", "overall", "light_height", "Light height", "Height", Degrees, "sun low high shadow long short length", (20.0, 70.0, 1.0));
    put("light", "overall", "softness", "Shadow softness", "Softness", Percent, "softer sharper blur shadow hard edge", (0.0, 400.0, 5.0));
    put("light", "overall", "contact", "Contact shading", "Contact", Percent, "darker corners crease where things meet shadow dirty clean", pct);
    put("glow", "glow", "day", "Glow by day", "Day", Percent, "halo soft white light neumorphism pale strength", (0.0, 100.0, 5.0));
    put("glow", "glow", "night", "Glow at night", "Night", Percent, "halo soft light neumorphism dark strength", (0.0, 100.0, 1.0));
    put("glow", "glow", "width", "Glow width", "Width", Number, "halo spread softer wider", (0.0, 32.0, 1.0));
    put("glow", "glow", "day_tint", "Glow colour by day", "Colour", Tint, "color halo white warm cool accent", (0.0, 3.0, 1.0));
    put("glow", "glow", "night_tint", "Glow colour at night", "Colour", Tint, "color halo white warm cool accent", (0.0, 3.0, 1.0));
    put("shape", "overall", "depth", "Depth", "Depth", Percent, "3d flat flatter taller higher raised shadow deeper strong", pct);
    put("shape", "overall", "roundness", "Roundness", "Roundness", Percent, "rounder softer edges smooth sharp bevel pillowy", pct);
    put("shape", "overall", "corners", "Corners", "Corners", Percent, "rounder square rounded corner radius pill", pct);
    put("shape", "overall", "gloss", "Gloss", "Gloss", Percent, "shiny shine matte glossy reflection highlight", pct);
    put("shape", "ink", "edge_line", "Edge line", "Edge", Percent, "outline border ring rim round raised parts", pct);
    put("movement", "overall", "speed", "Movement speed", "Speed", Percent, "faster slower quick snappy animation", pct);
    put("movement", "app", "reduced", "Reduced motion", "Motion", Switch(["Off", "On"]), "animation still calm accessibility stop", bit);

    put("menus", "menu", "form", "Menus open as", "Form", Choice(&["List", "Sun", "Auto"]), "menu menus right click context sun ring rays list automatic", (0.0, 2.0, 1.0));
    put("menus", "menu", "disk", "Disk under the words", "Disk", Switch(["None", "Under"]), "menu menus sun disc plate arc under words groups", bit);
    put("menus", "menu", "tint", "Group colours", "Colours", Percent, "menu menus sun disk sections colour tint strength groups dividers", (0.0, 100.0, 5.0));
    put("menus", "menu", "upright", "Sun words", "Words", Switch(["As turned", "Upright"]), "menu menus sun words readable upside down turned", bit);
    put("menus", "menu", "lift", "Outer ring height", "Rise", Number, "menu menus sun submenu ring slice higher raised depth shadow", (2.0, 40.0, 2.0));
    put("menus", "menu", "overlap", "Outer ring overlap", "Overlap", Number, "menu menus sun submenu ring slice over the rim", (0.0, 32.0, 2.0));

    put("glass", "use", "glass", "Glass covers", "Glass", Switch(["Off", "On"]), "cover lens shiny meter gauge", bit);
    for (key, name, words) in [
        ("dome", "Glass dome", "curved bulge lens thick"),
        ("rim", "Glass rim", "edge bright line border"),
        ("tint", "Glass tint", "colour color darker green"),
        ("highlight", "Glass highlight", "shiny shine reflection glint bright"),
    ] {
        put("glass", "glass", key, name, name, Number, words, range("glass", key));
    }
    put("velvet", "use", "velvet", "Velvet lining", "Velvet", Switch(["Off", "On"]), "cloth fabric soft tray felt", bit);
    put("velvet", "velvet", "glow", "Velvet glow", "Glow", Number, "sheen softer brighter cloth", range("velvet", "glow"));
    put("velvet", "velvet", "nap", "Velvet nap", "Nap", Number, "grain pile texture rough", range("velvet", "nap"));
    put("plastic", "plastic", "gloss", "Plastic gloss", "Gloss", Number, "shiny shine matte glossy reflection", range("plastic", "gloss"));
    put("plastic", "plastic", "roughness", "Plastic roughness", "Rough", Number, "shiny matte satin smooth glossy", range("plastic", "roughness"));

    const STATES: [&str; 5] = ["rest", "pointed", "pressed", "on", "disabled"];
    const HELD: [&str; 4] = ["rest", "pointed", "pressed", "disabled"];
    const BODY: [&str; 4] = ["edge", "dome", "fillet", "radius"];
    const SLOT: [&str; 3] = ["gap", "slot", "lip"];
    let mut part = |group, section: &'static str, keys: &[&'static str], words: &'static str| {
        for &key in keys {
            let (name, short, more) = called(key);
            // words of the part and of the number, kept as one
            put(group, section, key, name, short, Number, Box::leak(format!("{words} {more}").into_boxed_str()), range(section, key));
        }
    };
    let key_keys: Vec<&str> = [&STATES[..], &BODY[..], &SLOT[..]].concat();
    part("key", "key", &key_keys, "button buttons key keys mute play");
    part("primary", "primary", &[&HELD[..], &BODY[..], &SLOT[..]].concat(), "button main send accent key");
    part("icon", "icon_key", &key_keys, "button round icon key toolbar");
    part("thumb", "thumb", &[&STATES[..], &["edge", "dome"]].concat(), "switch toggle radio thumb");
    part("segment", "segment", &[&STATES[..], &BODY[..]].concat(), "segmented strip tabs one of several button");
    part("knob", "knob", &[&HELD[..], &["edge", "dome", "radius"]].concat(), "slider knob handle");
    part("dial", "dial", &[&HELD[..], &["edge", "dome", "fillet"]].concat(), "dial knob rotary volume");
    part("badge", "badge", &[&STATES[..], &BODY[..], &["gap", "slot"]].concat(), "badge chip label pill");
    part("alert", "alert", &["rest", "edge", "radius", "fillet"], "alert message toast notification");
    part("row", "row", &["pointed", "pressed", "on", "edge", "fillet", "radius"], "tabs list table row menu item current");
    part("scroll", "scroll_thumb", &[&HELD[..], &["edge", "dome"]].concat(), "scrollbar scroll thumb");
    part("panel", "panel", &["rest", "edge", "radius"], "panel card window background surface");

    put("knob", "size", "knob_w", "Knob width", "Width", Number, "slider size bigger smaller wide handle", (12.0, 32.0, 1.0));
    put("knob", "size", "knob_h", "Knob height", "Tall", Number, "slider size bigger smaller tall handle", (14.0, 30.0, 1.0));
    put("knob", "knob", "line", "Knob line", "Line", Switch(["Off", "On"]), "slider mark stripe handle", bit);
    put("thumb", "size", "switch_w", "Switch width", "Width", Number, "toggle size bigger smaller wide", (44.0, 64.0, 1.0));
    put("thumb", "size", "switch_h", "Switch height", "Tall", Number, "toggle size bigger smaller tall", (18.0, 30.0, 1.0));
    put("grooves", "size", "track", "Track thickness", "Track", Number, "slider progress switch groove thick thin bar", (4.0, 20.0, 1.0));
    put("grooves", "ink", "recess_line", "Recess outline", "Outline", Percent, "border line round wells fields strength", pct);
    put("panel", "panel", "desk", "Desk corners", "Desk", Switch(["Square", "Round"]), "rounder rounded mixing desk console leaning", bit);
    let mut one = |group, section: &'static str, key: &'static str, name: &'static str, short: &'static str, words| put(group, section, key, name, short, Number, words, range(section, key));
    one("floating", "floating", "tooltip", "Tooltip height", "Tooltip", "floating hover hint shadow above");
    one("floating", "floating", "menu", "Menu height", "Menu", "floating popup dropdown shadow above");
    one("floating", "floating", "dialog", "Dialog height", "Dialog", "floating popup window shadow above");
    one("floating", "floating", "thickness", "Thickness", "Thick", "floating thick slab menu dialog tooltip");
    one("floating", "floating", "radius", "Floating corner", "Corner", "rounder rounded menu dialog tooltip corners");
    one("floating", "floating", "edge", "Floating edge", "Edge", "rounder softer menu dialog tooltip");
    one("gauge", "gauge", "floor", "Recess floor", "Floor", "meter readout gauge depth deeper sunk");
    one("gauge", "gauge", "lip", "Recess lip", "Lip", "meter readout gauge rounder softer");
    one("gauge", "shape", "readout", "Gauge corner", "Corner", "meter readout rounder rounded corners");
    one("gauge", "fill", "rest", "Fill above floor", "Fill", "meter progress slider bar level accent");
    one("tray", "tray", "floor", "Tray floor", "Floor", "dials recess deeper sunk depth");
    one("tray", "tray", "lip", "Tray lip", "Lip", "dials recess rounder softer");
    one("tray", "tray", "foot", "Floor rounding", "Round", "dials recess rounder softer curved");
    one("tray", "tray", "radius", "Tray corner", "Corner", "dials recess rounder rounded corners");
    one("grooves", "well", "floor", "Groove depth", "Depth", "well field checkbox radio switch slider track deeper sunk");
    one("grooves", "well", "lip", "Groove lip", "Lip", "well field checkbox rounder softer");
    one("grooves", "shape", "field", "Field corner", "Field", "input text box rounder rounded corners");
    one("grooves", "shape", "check", "Checkbox corner", "Check", "tick box rounder rounded square corners");
    one("grooves", "shape", "strip", "Strip corner", "Strip", "segmented rounder rounded corners");
    one("grooves", "shape", "track", "Track corner", "Track", "slider progress switch groove rounder rounded corners");
    one("divider", "divider", "floor", "Seam depth", "Depth", "divider line separator deeper");
    one("divider", "divider", "lip", "Seam lip", "Lip", "divider line separator rounder softer");
    t
}

/// The settings that answer a search, best first. Every word typed must begin a word of the setting's name,
/// its everyday words or its groups' names.
pub fn search(query: &str) -> Vec<usize> {
    let asked: Vec<String> = query.split_whitespace().map(str::to_lowercase).collect();
    if asked.is_empty() {
        return Vec::new();
    }
    let split = |s: &str| s.to_lowercase().split(|c: char| !c.is_alphanumeric()).filter(|w| !w.is_empty()).map(str::to_owned).collect::<Vec<_>>();
    let mut found: Vec<(u32, usize)> = Vec::new();
    for (i, s) in ALL.iter().enumerate() {
        let (name, words, groups) = (split(s.name), split(s.words), split(&path_name(s.group)));
        let mut score = 0;
        let all = asked.iter().all(|a| {
            let hit = |list: &[String]| list.iter().any(|w| w.starts_with(a.as_str()));
            let rank = if hit(&name) {
                0
            } else if hit(&words) {
                2
            } else if hit(&groups) {
                4
            } else {
                return false;
            };
            score += rank;
            true
        });
        if all {
            // what moves the whole look comes before one part's number
            found.push((score * 2 + u32::from(path(s.group)[0] == "parts"), i));
        }
    }
    found.sort_unstable();
    found.into_iter().map(|f| f.1).collect()
}

/// What on the page a setting changes: beginnings of ids on the desk, and roles among the other parts.
/// `console` is the whole desk.
pub fn marks(s: &Setting) -> &'static [&'static str] {
    const KEYS: &[&str] = &["desk.mute.", "desk.key."];
    const EVERY: &[&str] = &["console", "others"];
    match (s.section, s.key) {
        ("app", "accent") => &["desk.dial.", "gauge.", "primary", "switch", "checkbox", "slider", "progress"],
        ("accent", "switch") | ("size", "switch_w" | "switch_h") => &["switch"],
        ("accent", "slider") | ("size", "knob_w" | "knob_h") => &["slider"],
        ("accent", "check") => &["checkbox", "radio"],
        ("size", "track") => &["switch", "slider", "progress"],
        ("app", "reduced") | ("overall", "speed") => &["desk.dial.", "desk.mute.", "desk.key.", "switch"],
        ("key", _) => KEYS,
        ("dial", _) => &["desk.dial."],
        ("use" | "glass", "glass" | "dome" | "rim" | "tint" | "highlight") | ("gauge", _) => &["gauge.", "readout"],
        ("shape", "readout") => &["gauge.", "readout"],
        ("use" | "velvet" | "tray", _) => &["lining"],
        ("fill", _) => &["gauge.", "progress", "slider"],
        ("primary", _) => &["primary"],
        ("icon_key", _) => &["icon"],
        ("thumb", _) => &["switch", "radio"],
        ("segment", _) | ("shape", "strip") => &["strip"],
        ("knob", _) => &["slider"],
        ("badge", _) => &["badge"],
        ("alert", _) => &["alert"],
        ("row", _) => &["tabs", "list"],
        ("divider", _) => &["divider", "tabs"],
        ("scroll_thumb", _) => &["scrollbar"],
        ("well", _) => &["switch", "checkbox", "radio", "slider", "progress", "field", "scrollbar"],
        ("shape", "track") => &["switch", "slider", "progress", "scrollbar"],
        ("shape", "check") => &["checkbox"],
        ("shape", "field") => &["field"],
        ("floating", _) => &["tooltip"],
        ("panel", _) => &["console"],
        ("menu", _) => &[],
        _ => EVERY,
    }
}
