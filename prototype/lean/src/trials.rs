//! The two timed trials that compare the dial with the slider, and their record in
//! ~/.cache/omaplane-lean/trials.jsonl (one line per finished trial).
use crate::app::{App, Controls, Target};
use crate::scene::{NAMES, STRIPS};
use std::io::Write;
use std::time::{Instant, SystemTime, UNIX_EPOCH};

const ROUNDS: usize = 12;

#[derive(Clone, Copy, PartialEq)]
pub enum Kind {
    Set,
    Read,
}

struct Round {
    dial: bool,
    /// Set: the strip to set. Read: the loudest one.
    strip: usize,
    /// Set: the value asked for, and how far from it the strip starts. Read: the loudest volume, and unused.
    target: i32,
    far: i32,
    /// Set: what the volumes are at the start. Read: the four volumes.
    values: [i32; STRIPS],
    ms: u128,
    /// Set: the value left. Read: the strip clicked.
    answer: i32,
}

struct Saved {
    volume: [i32; STRIPS],
    mute: [bool; STRIPS],
    controls: Controls,
    count: usize,
}

pub struct Trial {
    pub kind: Kind,
    rounds: Vec<Round>,
    at: usize,
    /// None until the round has been on the screen.
    started: Option<Instant>,
    saved: Saved,
}

struct Dice(u64);
impl Dice {
    fn below(&mut self, n: u64) -> u64 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        self.0 % n
    }
}

impl Trial {
    pub fn prompt(&self) -> String {
        let r = &self.rounds[self.at];
        let n = format!("{} of {ROUNDS}", self.at + 1);
        match self.kind {
            Kind::Set => format!("{n}:  set {} to {}  with the {}, then Space or Done", NAMES[r.strip], r.target, if r.dial { "DIAL" } else { "SLIDER" }),
            Kind::Read => format!("{n}:  click the loudest"),
        }
    }
    pub fn state(&self) -> String {
        let r = &self.rounds[self.at];
        let kind = if self.kind == Kind::Set { "set" } else { "read" };
        format!("{kind} round {} {} strip {} target {}", self.at + 1, if r.dial { "dial" } else { "slider" }, r.strip, r.target)
    }
    /// May this control be used now?
    pub fn allows(&self, t: Target) -> bool {
        let dial = self.rounds[self.at].dial;
        match (self.kind, t) {
            (Kind::Set, Target::Dial(_)) => dial,
            (Kind::Set, Target::Slider(_)) => !dial,
            (Kind::Set, Target::Done) => true,
            _ => false,
        }
    }
}

impl App {
    pub fn start_trial(&mut self, kind: Kind) {
        self.leave_trial();
        let seed = SystemTime::now().duration_since(UNIX_EPOCH).map_or(1, |d| d.as_nanos() as u64);
        let mut dice = Dice(seed | 1);
        // half dials, half sliders, shuffled
        let mut dials: Vec<bool> = (0..ROUNDS).map(|i| i % 2 == 0).collect();
        for i in (1..ROUNDS).rev() {
            dials.swap(i, dice.below(i as u64 + 1) as usize);
        }
        // Set: how far the strips start from their targets. Both controls get the same distances.
        let distances: Vec<i32> = (0..ROUNDS / 2)
            .map(|_| loop {
                let d = (dice.below(101) as i32 - dice.below(101) as i32).abs();
                if d >= 20 {
                    break d;
                }
            })
            .collect();
        let mut used = [0; 2];
        let rounds = dials
            .into_iter()
            .map(|dial| match kind {
                Kind::Set => {
                    let strip = dice.below(STRIPS as u64) as usize;
                    let far = distances[used[dial as usize]];
                    used[dial as usize] += 1;
                    let (target, from) = loop {
                        let target = dice.below(101) as i32;
                        let from = if dice.below(2) == 0 { target - far } else { target + far };
                        if (0..=100).contains(&from) {
                            break (target, from);
                        }
                    };
                    let mut values = [0; STRIPS].map(|_: i32| dice.below(101) as i32);
                    values[strip] = from;
                    Round { dial, strip, target, far, values, ms: 0, answer: 0 }
                }
                Kind::Read => {
                    let mut values = [0; STRIPS];
                    loop {
                        values = values.map(|_: i32| 5 + dice.below(91) as i32);
                        if (0..STRIPS).all(|a| (a + 1..STRIPS).all(|b| (values[a] - values[b]).abs() >= 6)) {
                            break;
                        }
                    }
                    let strip = (0..STRIPS).max_by_key(|&i| values[i]).unwrap_or(0);
                    Round { dial, strip, target: values[strip], far: 0, values, ms: 0, answer: -1 }
                }
            })
            .collect();
        let saved = Saved { volume: self.volume, mute: self.mute, controls: self.controls, count: self.count };
        // one console, kept where it is
        self.count = 1;
        self.results.clear();
        self.pressed = None;
        self.mute = [false; STRIPS];
        self.trial = Some(Trial { kind, rounds, at: 0, started: None, saved });
        self.begin_round();
    }

    fn begin_round(&mut self) {
        let Some(t) = &mut self.trial else { return };
        let r = &t.rounds[t.at];
        self.volume = r.values;
        self.controls = match (t.kind, r.dial) {
            (Kind::Set, _) => Controls::Both,
            (Kind::Read, true) => Controls::Dial,
            (Kind::Read, false) => Controls::Slider,
        };
        self.focus = Target::Panel;
        t.started = None;
    }

    /// The page is on the screen: the round's clock starts, if it has not.
    pub fn shown(&mut self) {
        if let Some(t) = &mut self.trial {
            t.started.get_or_insert_with(Instant::now);
        }
    }

    pub fn leave_trial(&mut self) {
        if let Some(t) = self.trial.take() {
            (self.volume, self.mute, self.controls, self.count) = (t.saved.volume, t.saved.mute, t.saved.controls, t.saved.count);
        }
    }

    /// Ends the round: Set on Space or Done, Read on a click on `strip`.
    pub fn answer(&mut self, strip: Option<usize>) {
        let Some(t) = &mut self.trial else { return };
        // nothing answers a round that has not been seen
        let Some(started) = t.started else { return };
        let r = &mut t.rounds[t.at];
        r.answer = match (t.kind, strip) {
            (Kind::Set, None) => self.volume[r.strip],
            (Kind::Read, Some(s)) => s as i32,
            _ => return,
        };
        r.ms = started.elapsed().as_millis();
        if t.at + 1 < ROUNDS {
            t.at += 1;
            self.begin_round();
        } else {
            self.finish_trial();
        }
    }

    fn finish_trial(&mut self) {
        let Some(t) = &self.trial else { return };
        let median = |mut v: Vec<f64>| {
            v.sort_by(f64::total_cmp);
            (v[(v.len() - 1) / 2] + v[v.len() / 2]) * 0.5
        };
        let set = t.kind == Kind::Set;
        let name = if set { "set" } else { "read" };
        let mut results = vec![format!("{name} trial done: {} deg, {} light, {} ({ROUNDS} rounds, saved)", self.angle, self.light.name(), self.place_name())];
        let mut medians = Vec::new();
        for (dial, control) in [(true, "dial"), (false, "slider")] {
            let of: Vec<&Round> = t.rounds.iter().filter(|r| r.dial == dial).collect();
            let ms = median(of.iter().map(|r| r.ms as f64).collect());
            let (text, value) = if set {
                let e = median(of.iter().map(|r| (r.answer - r.target).abs() as f64).collect());
                (format!("median error {e}"), format!("\"median_error\":{e}"))
            } else {
                let right = of.iter().filter(|r| r.answer == r.strip as i32).count();
                (format!("{right} of {} right", of.len()), format!("\"right\":{right}"))
            };
            results.push(format!("{control}: median {:.2} s, {text}", ms / 1000.0));
            medians.push(format!("\"{control}\":{{\"median_ms\":{ms},{value}}}"));
        }
        let rounds: Vec<String> = t
            .rounds
            .iter()
            .map(|r| {
                let control = if r.dial { "dial" } else { "slider" };
                if set {
                    format!("{{\"control\":\"{control}\",\"strip\":\"{}\",\"target\":{},\"distance\":{},\"set\":{},\"ms\":{}}}", NAMES[r.strip], r.target, r.far, r.answer, r.ms)
                } else {
                    format!("{{\"control\":\"{control}\",\"volumes\":{:?},\"loudest\":{},\"clicked\":{},\"ms\":{}}}", r.values, r.strip, r.answer, r.ms)
                }
            })
            .collect();
        let when = SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs());
        let line = format!(
            "{{\"trial\":\"{name}\",\"time\":{when},\"angle\":{},\"light\":\"{}\",\"neon\":\"{}\",\"night\":{},\"position\":\"{}\",\"eye\":{},\"camera_tilt\":{},\"dial_drag\":\"{}\",{},\"rounds\":[{}]}}",
            self.angle,
            self.light.name(),
            self.neon.name(),
            self.night,
            self.place_name(),
            self.camera.eye,
            self.camera.tilt,
            if self.updown { "up-down" } else { "follow" },
            medians.join(","),
            rounds.join(",")
        );
        if let Err(e) = record(&line) {
            results[0] = format!("{name} trial done, NOT saved: {e}");
        }
        for r in &results {
            println!("{r}");
        }
        self.leave_trial();
        self.results = results;
    }
}

fn record(line: &str) -> std::io::Result<()> {
    let home = std::env::var_os("HOME").ok_or_else(|| std::io::Error::other("no HOME"))?;
    let dir = std::path::PathBuf::from(home).join(".cache/omaplane-lean");
    std::fs::create_dir_all(&dir)?;
    let mut f = std::fs::OpenOptions::new().create(true).append(true).open(dir.join("trials.jsonl"))?;
    writeln!(f, "{line}")
}
