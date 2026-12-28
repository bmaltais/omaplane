// The Rust's side of tools/settings.sh: built from the reference's own settings.rs, look.rs, sets.rs,
// colour.rs and the Habit of its app.rs (habit.rs, cut out by the script), so that what Blood is held
// against is what the Rust does, not a copy of it. It only prints and saves.
//   oracle VALUES list [ID=V...] | find WORDS | save DIR NAME BASE [ID=V...] | load DIR NAME
#![allow(dead_code)]
mod colour;
mod look;
mod sets;
mod settings;
include!("habit.rs");

use settings::{ALL, GROUPS, Kind, Setting};

fn changes(args: &[String]) -> Vec<(usize, f32)> {
    args.iter()
        .map(|a| {
            let (id, v) = a.split_once('=').expect("ID=VALUE");
            let i = settings::find(id).expect("no such setting");
            (i, ALL[i].snap(v.parse().expect("a number")))
        })
        .collect()
}

fn habit_of(s: &Setting, h: &Habit) -> f32 {
    match (s.section, s.key) {
        ("menu", "form") => h.form,
        ("menu", "disk") => h.disk,
        ("menu", "tint") => h.tint,
        ("menu", "upright") => h.upright,
        ("menu", "lift") => h.lift,
        ("menu", "overlap") => h.overlap,
        // the accent, night and reduced motion start at nothing
        _ => 0.0,
    }
}

fn list(values: &str, args: &[String]) {
    for g in GROUPS {
        println!("group\t{}\t{}\t{}\t{}\t{}", g.id, g.name, g.parent.unwrap_or(""), g.face[0], g.face.get(1).unwrap_or(&""));
    }
    let bases: Vec<sets::Set> = look::BUILT_IN.iter().map(|b| sets::Set::load(format!("{values}/sets/{}.toml", b.1).as_ref()).expect("a set")).collect();
    let changed = changes(args);
    for (i, s) in ALL.iter().enumerate() {
        let (lo, hi, step) = s.range;
        let unit = match s.kind {
            Kind::Percent => "%",
            Kind::Degrees => "\u{b0}",
            _ => "",
        };
        print!("{}\t{}\t{}\t{}\t{}\t", s.id(), s.name, s.short, s.words, settings::path_name(s.group));
        print!("{lo}\t{hi}\t{step}\t{unit}\t{}\t", settings::marks(s).join(","));
        for b in &bases {
            let v = if s.outside_presets() { habit_of(s, &Habit::default()) } else { b.v(s.section, s.key) };
            print!("{v}\t");
        }
        let kept = if s.outside_presets() { habit_of(s, &Habit::default()) } else { bases[0].v(s.section, s.key) };
        let now = changed.iter().rev().find(|c| c.0 == i).map_or(kept, |c| c.1);
        let differs = !s.outside_presets() && (now - kept).abs() > 1e-4;
        println!("{now}\t{}\t{}", s.shown(now), u8::from(differs));
    }
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let values = args[0].as_str();
    match args[1].as_str() {
        "list" => list(values, &args[2..]),
        "find" => settings::search(&args[2]).iter().for_each(|&i| println!("{}", ALL[i].id())),
        // as app.rs's save_as does it, after some changes to the built-in BASE
        "save" => {
            let (mut store, mut user, said) = look::Store::open((&args[2]).into()).expect("the store");
            said.iter().for_each(|l| eprintln!("{l}"));
            let base = look::BUILT_IN.iter().find(|b| b.1 == args[4]).expect("a built-in").1;
            let mut work = store.base(base).clone();
            for (i, v) in changes(&args[5..]) {
                work.put(ALL[i].section, ALL[i].key, v);
            }
            let name = look::free_name(args[3].trim(), &user, None);
            let file = store.free_file(&name, &user);
            println!("{file}");
            let p = store.preset(name, base, &work, file);
            user.push(p);
            store.sync(&user).expect("written");
        }
        "load" => {
            let (store, user, said) = look::Store::open((&args[2]).into()).expect("the store");
            said.iter().for_each(|l| eprintln!("{l}"));
            let p = user.iter().find(|p| p.name == args[3]).expect("no preset of that name");
            for (s, k, v) in store.numbers(p).numbers() {
                println!("{s}.{k}={v}");
            }
        }
        other => panic!("unknown: {other}"),
    }
}
