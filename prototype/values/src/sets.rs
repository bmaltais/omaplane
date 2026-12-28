//! A value set: every number of the look, read from a TOML file in `sets/` (only `[section]`,
//! `name = number` and `material = name` lines). Nothing here or in the shaders holds a role's number.
//! A material is a section of its own that holds its numbers; a part's section names it.
use std::path::{Path, PathBuf};

/// The overall controls: the sliders that move the whole loaded set.
#[derive(Clone, Copy, PartialEq)]
pub enum Over {
    Depth,
    Roundness,
    Gloss,
    LightDirection,
    LightHeight,
    Softness,
    Corners,
    Speed,
}
impl Over {
    pub const ALL: [Over; 8] = [Over::Depth, Over::Roundness, Over::Gloss, Over::Softness, Over::Corners, Over::LightDirection, Over::LightHeight, Over::Speed];
    pub fn key(self) -> &'static str {
        match self {
            Over::Depth => "depth",
            Over::Roundness => "roundness",
            Over::Gloss => "gloss",
            Over::LightDirection => "light_direction",
            Over::LightHeight => "light_height",
            Over::Softness => "softness",
            Over::Corners => "corners",
            Over::Speed => "speed",
        }
    }
    pub fn range(self) -> (f32, f32, f32) {
        match self {
            Over::LightDirection => (0.0, 360.0, 3.0),
            Over::LightHeight => (20.0, 70.0, 1.0),
            _ => (0.0, 200.0, 5.0),
        }
    }
}

/// What a part's `material` may name. Plastic and velvet are what a surface is made of; glass is a cover
/// over one.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Material {
    Plastic,
    Glass,
    Velvet,
}
impl Material {
    pub const ALL: [Material; 3] = [Material::Plastic, Material::Glass, Material::Velvet];
    pub fn name(self) -> &'static str {
        match self {
            Material::Plastic => "plastic",
            Material::Glass => "glass",
            Material::Velvet => "velvet",
        }
    }
    pub fn named(name: &str) -> Option<Material> {
        Material::ALL.into_iter().find(|m| m.name() == name)
    }
}

#[derive(Clone, Default)]
pub struct Set {
    pub name: String,
    head: Vec<String>,
    sections: Vec<(String, Vec<(String, f32)>)>,
    /// (section, the material it names).
    materials: Vec<(String, Material)>,
}

impl Set {
    pub fn load(path: &Path) -> Result<Set, String> {
        let text = std::fs::read_to_string(path).map_err(|e| format!("{}: {e}", path.display()))?;
        let name = path.file_stem().unwrap_or_default().to_string_lossy().into_owned();
        let mut set = Set { name, ..Set::default() };
        for (n, line) in text.lines().enumerate() {
            let code = line.split('#').next().unwrap_or("").trim();
            if code.is_empty() {
                if set.sections.is_empty() && line.starts_with('#') {
                    set.head.push(line.to_owned());
                }
                continue;
            }
            let bad = || format!("{}:{}: not a section or a number: {line}", path.display(), n + 1);
            if let Some(s) = code.strip_prefix('[').and_then(|c| c.strip_suffix(']')) {
                set.sections.push((s.to_owned(), Vec::new()));
            } else {
                let (k, v) = code.split_once('=').ok_or_else(bad)?;
                let section = set.sections.last_mut().ok_or_else(bad)?;
                if k.trim() == "material" {
                    let m = Material::named(v.trim()).ok_or_else(|| format!("{}:{}: no such material: {line}", path.display(), n + 1))?;
                    set.materials.push((section.0.clone(), m));
                } else {
                    section.1.push((k.trim().to_owned(), v.trim().parse().map_err(|_| bad())?));
                }
            }
        }
        Ok(set)
    }

    pub fn save(&self, path: &Path) -> std::io::Result<()> {
        let mut out = String::from("# saved from the values prototype\n");
        for (s, keys) in &self.sections {
            out.push_str(&format!("\n[{s}]\n"));
            for (_, m) in self.materials.iter().filter(|m| m.0 == *s) {
                out.push_str(&format!("material = {}\n", m.name()));
            }
            for (k, v) in keys {
                out.push_str(&format!("{k} = {}\n", (v * 1000.0).round() / 1000.0));
            }
        }
        std::fs::write(path, out)
    }

    fn find(&self, section: &str, key: &str) -> Option<f32> {
        self.sections.iter().find(|s| s.0 == section)?.1.iter().find(|k| k.0 == key).map(|k| k.1)
    }
    /// A number as it stands in the file. A missing one is a mistake in the file.
    pub fn v(&self, section: &str, key: &str) -> f32 {
        self.find(section, key).unwrap_or_else(|| panic!("set {}: no [{section}] {key}", self.name))
    }
    /// The material a part's section names.
    pub fn material(&self, section: &str) -> Material {
        self.materials.iter().find(|m| m.0 == section).unwrap_or_else(|| panic!("set {}: no [{section}] material", self.name)).1
    }
    pub fn put(&mut self, section: &str, key: &str, v: f32) {
        if let Some(k) = self.sections.iter_mut().find(|s| s.0 == section).and_then(|s| s.1.iter_mut().find(|k| k.0 == key)) {
            k.1 = v;
        }
    }
    /// Names every number that `like` has and this set lacks, or the other way round.
    pub fn differs(&self, like: &Set) -> Vec<String> {
        let names = |s: &Set| {
            let numbers = s.sections.iter().flat_map(|(n, k)| k.iter().map(move |k| format!("[{n}] {}", k.0)));
            numbers.chain(s.materials.iter().map(|m| format!("[{}] material", m.0))).collect::<Vec<_>>()
        };
        let (a, b) = (names(self), names(like));
        a.iter().filter(|x| !b.contains(x)).chain(b.iter().filter(|x| !a.contains(x))).cloned().collect()
    }

    pub fn over(&self, o: Over) -> f32 {
        let (lo, hi, _) = o.range();
        self.v("overall", o.key()).clamp(lo, hi)
    }
    /// A share of an overall percentage.
    pub fn share(&self, o: Over) -> f32 {
        self.over(o) / 100.0
    }
    /// A height, travel or depth, scaled by Depth.
    pub fn h(&self, section: &str, key: &str) -> f32 {
        self.v(section, key) * self.share(Over::Depth)
    }
    /// An edge rounding, fillet, dome or lip, scaled by Roundness.
    pub fn round(&self, section: &str, key: &str) -> f32 {
        self.v(section, key) * self.share(Over::Roundness)
    }
    /// An outline's corner radius, scaled by Corners.
    pub fn corner(&self, section: &str, key: &str) -> f32 {
        self.v(section, key) * self.share(Over::Corners)
    }
    pub fn gloss(&self) -> f32 {
        self.v("plastic", "gloss") * self.share(Over::Gloss)
    }
    pub fn softness(&self) -> f32 {
        self.share(Over::Softness)
    }
    /// Seconds a movement of kind `motion` takes; 0 means at once.
    pub fn seconds(&self, motion: &str) -> f32 {
        let speed = self.share(Over::Speed);
        if speed <= 0.0 { 0.0 } else { self.v("motion", motion) / 1000.0 / speed }
    }
    /// The unit vector towards a light: degrees clockwise from the top of the screen, degrees above the
    /// horizon. y is down.
    pub fn towards(direction: f32, height: f32) -> [f32; 3] {
        let (sd, cd) = direction.to_radians().sin_cos();
        let (sh, ch) = height.clamp(1.0, 89.0).to_radians().sin_cos();
        [sd * ch, -cd * ch, sh]
    }
    pub fn sun(&self) -> [f32; 3] {
        Set::towards(self.over(Over::LightDirection), self.over(Over::LightHeight))
    }
}

pub const NAMES: [&str; 3] = ["moulded", "keycaps", "low"];

/// The folder of the shipped sets.
pub fn shipped() -> PathBuf {
    Path::new(env!("CARGO_MANIFEST_DIR")).join("sets")
}

/// The sets as their files have them: the three shipped and, if it was saved, `mine`.
pub fn load_all(mine: &Path) -> Result<Vec<Set>, String> {
    let mut all = NAMES.iter().map(|n| Set::load(&shipped().join(format!("{n}.toml")))).collect::<Result<Vec<_>, _>>()?;
    for s in &all[1..] {
        let d = s.differs(&all[0]);
        if !d.is_empty() {
            return Err(format!("set {} and {} do not have the same numbers: {d:?}", s.name, all[0].name));
        }
    }
    if mine.exists() {
        match Set::load(mine) {
            Ok(mut s) if s.differs(&all[0]).is_empty() => {
                s.name = "mine".into();
                all.push(s);
            }
            Ok(s) => eprintln!("{} left out: numbers missing or unknown: {:?}", mine.display(), s.differs(&all[0])),
            Err(e) => eprintln!("{e}"),
        }
    }
    Ok(all)
}
