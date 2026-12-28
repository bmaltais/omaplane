//! States, and the movement between them: a height (or place) goes to its target over the set's time.
use crate::sets::Set;
use std::collections::HashMap;

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum St {
    Rest,
    Pointed,
    Pressed,
    On,
    Disabled,
}
impl St {
    pub fn key(self) -> &'static str {
        match self {
            St::Rest => "rest",
            St::Pointed => "pointed",
            St::Pressed => "pressed",
            St::On => "on",
            St::Disabled => "disabled",
        }
    }
}

struct Tween {
    from: f32,
    to: f32,
    at: f32,
    dur: f32,
    state: St,
}

#[derive(Default)]
pub struct Anim {
    all: HashMap<String, Tween>,
    /// Seconds since the start.
    pub now: f32,
    pub reduced: bool,
}

/// The value at time fraction `x` of the curve through (0, 0) and (1, 1) with control points (x1, y1), (x2, y2).
fn bezier(x: f32, [x1, y1, x2, y2]: [f32; 4]) -> f32 {
    let at = |a: f32, b: f32, t: f32| 3.0 * a * t * (1.0 - t) * (1.0 - t) + 3.0 * b * t * t * (1.0 - t) + t * t * t;
    let (mut lo, mut hi) = (0.0, 1.0);
    for _ in 0..24 {
        let mid = (lo + hi) * 0.5;
        if at(x1, x2, mid) < x { lo = mid } else { hi = mid }
    }
    at(y1, y2, (lo + hi) * 0.5)
}

impl Anim {
    /// Where the thing `id` is now, on its way to `target`. A new state moves there in that state's time;
    /// a new target in the same state (the tuner, another set) is taken at once.
    pub fn value(&mut self, id: &str, target: f32, state: St, set: &Set) -> f32 {
        let now = self.now;
        let curve = ["x1", "y1", "x2", "y2"].map(|k| set.v("motion", k));
        let value = |t: &Tween| {
            if t.dur <= 0.0 || now >= t.at + t.dur { t.to } else { t.from + (t.to - t.from) * bezier((now - t.at) / t.dur, curve) }
        };
        let Some(t) = self.all.get_mut(id) else {
            self.all.insert(id.to_owned(), Tween { from: target, to: target, at: now, dur: 0.0, state });
            return target;
        };
        if t.state != state {
            let motion = match (t.state, state) {
                (_, St::Pressed) => "press",
                (St::Pressed, _) => "release",
                (St::Rest | St::Pointed, St::Rest | St::Pointed) => "pointed",
                _ => "change",
            };
            let from = value(t);
            let dur = if self.reduced || (from - target).abs() < 1e-3 { 0.0 } else { set.seconds(motion) };
            *t = Tween { from, to: target, at: now, dur, state };
        } else if t.to != target {
            *t = Tween { from: target, to: target, at: now, dur: 0.0, state };
        }
        value(t)
    }
    /// Where the number `id` is on its way to `target`: a new target is moved to in `seconds`, from where it
    /// is (from `from`, the first time).
    pub fn glide(&mut self, id: &str, from: f32, target: f32, seconds: f32, set: &Set) -> f32 {
        let now = self.now;
        let curve = ["x1", "y1", "x2", "y2"].map(|k| set.v("motion", k));
        let value = |t: &Tween| {
            if t.dur <= 0.0 || now >= t.at + t.dur { t.to } else { t.from + (t.to - t.from) * bezier((now - t.at) / t.dur, curve) }
        };
        let dur = |from: f32| if self.reduced || (from - target).abs() < 1e-3 { 0.0 } else { seconds };
        let t = self.all.entry(id.to_owned()).or_insert_with(|| Tween { from, to: target, at: now, dur: dur(from), state: St::Rest });
        if t.to != target {
            let from = value(t);
            *t = Tween { from, to: target, at: now, dur: dur(from), state: St::Rest };
        }
        value(t)
    }
    /// Drops what is remembered of the ids that begin so: what is shown next starts anew.
    pub fn forget(&mut self, prefix: &str) {
        self.all.retain(|id, _| !id.starts_with(prefix));
    }
    pub fn moving(&self) -> bool {
        self.all.values().any(|t| t.dur > 0.0 && self.now < t.at + t.dur)
    }
    /// Ends every movement: what is shown next starts where it is.
    pub fn clear(&mut self) {
        self.all.clear();
    }
}
