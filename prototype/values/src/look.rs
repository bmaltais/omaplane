//! Presets. A preset is a name, the built-in look it is based on and only the numbers that differ from it, so
//! that a file still loads when the built-in gains numbers. The built-ins are the set files of `sets/`.
use crate::sets::Set;
use crate::settings;
use std::path::PathBuf;

/// Name and set file of each built-in, in the order of the board's keys 1 to 4.
pub const BUILT_IN: [(&str, &str); 4] = [("Moulded", "moulded"), ("Keycaps", "keycaps"), ("Low", "low"), ("Recessed", "recessed")];
/// The built-in the shelf leaves out.
pub const OFF_SHELF: &str = "Keycaps";
pub const NAME_MAX: usize = 28;

#[derive(Clone, PartialEq)]
pub struct Preset {
    pub name: String,
    /// The set file it is based on.
    pub base: &'static str,
    /// (section, key, value) where it differs from its base.
    pub diff: Vec<(String, String, f32)>,
    /// Its file in the presets folder; empty for a built-in.
    pub file: String,
}

impl Preset {
    pub fn built_in(&self) -> bool {
        self.file.is_empty()
    }
}

/// The built-in sets and the user's files.
pub struct Store {
    pub dir: PathBuf,
    bases: Vec<(&'static str, Set)>,
    /// The user's presets as their files have them.
    synced: Vec<Preset>,
}

impl Store {
    /// The store and the user's presets, with what had to be said about their files.
    pub fn open(dir: PathBuf) -> Result<(Store, Vec<Preset>, Vec<String>), String> {
        let sets = crate::sets::shipped();
        let bases = BUILT_IN.iter().map(|b| Set::load(&sets.join(format!("{}.toml", b.1))).map(|s| (b.1, s))).collect::<Result<Vec<_>, _>>()?;
        for (name, s) in &bases[1..] {
            let d = s.differs(&bases[0].1);
            if !d.is_empty() {
                return Err(format!("set {name} and moulded do not have the same numbers: {d:?}"));
            }
        }
        let mut store = Store { dir, bases, synced: Vec::new() };
        let mut said = Vec::new();
        let mut files: Vec<PathBuf> = std::fs::read_dir(&store.dir).map(|d| d.flatten().map(|e| e.path()).filter(|p| p.extension().is_some_and(|x| x == "toml")).collect()).unwrap_or_default();
        files.sort();
        let mut user: Vec<Preset> = Vec::new();
        for path in files {
            let file = path.file_name().unwrap_or_default().to_string_lossy().into_owned();
            match std::fs::read_to_string(&path).map_err(|e| e.to_string()).and_then(|text| store.parse(&file, &text, &mut said)) {
                Ok(mut p) => {
                    p.name = free_name(&p.name, &user, None);
                    user.push(p);
                }
                Err(e) => said.push(format!("{file} left out: {e}")),
            }
        }
        store.synced.clone_from(&user);
        Ok((store, user, said))
    }

    fn parse(&self, file: &str, text: &str, said: &mut Vec<String>) -> Result<Preset, String> {
        let (mut name, mut base, mut section) = (String::new(), None, String::new());
        let mut numbers = Vec::new();
        for line in text.lines() {
            let line = line.trim();
            if line.is_empty() || line.starts_with('#') {
                continue;
            }
            if let Some(s) = line.strip_prefix('[').and_then(|l| l.strip_suffix(']')) {
                s.clone_into(&mut section);
                continue;
            }
            let Some((k, v)) = line.split_once('=') else {
                said.push(format!("{file}: skipped the line '{line}'"));
                continue;
            };
            let (k, v) = (k.trim(), v.trim());
            match (section.as_str(), k) {
                ("", "name") => v.clone_into(&mut name),
                ("", "base") => base = self.bases.iter().find(|b| b.0 == v).map(|b| b.0),
                // presets from before held how menus are shown; that is the person's habit now, not a look's
                ("menu", _) => {}
                _ => numbers.push((section.clone(), k.to_owned(), v.to_owned())),
            }
        }
        let base = base.ok_or("no built-in look is named as its base")?;
        let set = self.base(base);
        let mut diff = Vec::new();
        for (s, k, v) in numbers {
            match v.parse::<f32>() {
                Ok(v) if v.is_finite() && set.has(&s, &k) => {
                    let v = settings::find(&format!("{s}.{k}")).map_or(v, |i| v.clamp(settings::ALL[i].range.0, settings::ALL[i].range.1));
                    diff.push((s, k, v));
                }
                _ => said.push(format!("{file}: skipped unknown [{s}] {k} = {v}")),
            }
        }
        if name.is_empty() {
            name = file.trim_end_matches(".toml").to_owned();
        }
        Ok(Preset { name: name.chars().take(NAME_MAX).collect(), base, diff, file: file.to_owned() })
    }

    pub fn base(&self, name: &str) -> &Set {
        &self.bases.iter().find(|b| b.0 == name).unwrap_or(&self.bases[0]).1
    }

    /// Every number of a preset.
    pub fn numbers(&self, p: &Preset) -> Set {
        let mut set = self.base(p.base).clone();
        for (s, k, v) in &p.diff {
            set.put(s, k, *v);
        }
        set.name.clone_from(&p.name);
        set
    }

    /// A preset holding `set`, which is based on `base`.
    pub fn preset(&self, name: String, base: &'static str, set: &Set, file: String) -> Preset {
        let from = self.base(base);
        let diff = set.numbers().filter(|(s, k, v)| (from.v(s, k) - v).abs() > 1e-4).map(|(s, k, v)| (s.to_owned(), k.to_owned(), v)).collect();
        Preset { name, base, diff, file }
    }

    /// A file name for a new preset that nothing has.
    pub fn free_file(&self, name: &str, user: &[Preset]) -> String {
        let stem: String = name.to_lowercase().chars().map(|c| if c.is_alphanumeric() { c } else { '-' }).collect();
        let stem = if stem.trim_matches('-').is_empty() { "preset" } else { stem.trim_matches('-') };
        (1..)
            .map(|n| if n == 1 { format!("{stem}.toml") } else { format!("{stem}-{n}.toml") })
            .find(|f| !self.dir.join(f).exists() && user.iter().all(|p| p.file != *f) && self.synced.iter().all(|p| p.file != *f))
            .unwrap_or_default()
    }

    /// Makes the folder match `user`: writes what changed and removes the files of what was deleted. Only
    /// files that were loaded or written here are touched.
    pub fn sync(&mut self, user: &[Preset]) -> Result<(), String> {
        if user == self.synced.as_slice() {
            return Ok(());
        }
        std::fs::create_dir_all(&self.dir).map_err(|e| format!("{}: {e}", self.dir.display()))?;
        for p in user.iter().filter(|p| !self.synced.contains(p)) {
            let mut out = format!("# omaplane preset: a built-in look and the numbers that differ from it\nname = {}\nbase = {}\n", p.name, p.base);
            let mut section = "";
            for (s, k, v) in &p.diff {
                if s != section {
                    out.push_str(&format!("\n[{s}]\n"));
                    section = s;
                }
                out.push_str(&format!("{k} = {}\n", (v * 1000.0).round() / 1000.0));
            }
            std::fs::write(self.dir.join(&p.file), out).map_err(|e| format!("{}: {e}", p.file))?;
        }
        for old in self.synced.iter().filter(|o| user.iter().all(|p| p.file != o.file)) {
            std::fs::remove_file(self.dir.join(&old.file)).map_err(|e| format!("{}: {e}", old.file))?;
        }
        self.synced = user.to_vec();
        Ok(())
    }
}

/// `name`, or with a number if a built-in or another of the user's presets (but `not`) has it.
pub fn free_name(name: &str, user: &[Preset], not: Option<&str>) -> String {
    let name: String = name.chars().take(NAME_MAX).collect();
    let taken = |n: &str| BUILT_IN.iter().any(|b| b.0.eq_ignore_ascii_case(n)) || user.iter().any(|p| Some(p.file.as_str()) != not && p.name.eq_ignore_ascii_case(n));
    if !taken(&name) {
        return name;
    }
    (2..).map(|n| format!("{name} {n}")).find(|n| !taken(n)).unwrap_or(name)
}
