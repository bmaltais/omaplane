//! Settings mode: a click picks a thing and raises its card instead of operating it. It is on while S is
//! held, or stays on after a tap of S or the menu's entry. Its state and its sign on the page are here.
use crate::app::{App, View};
use crate::menu::{self, Verb};
use crate::menuview;
use crate::page::*;
use crate::panel;
use crate::scene::Rect;
use crate::things;
use std::time::Instant;

/// A press of S that was not used while down is a tap when shorter than this; a longer one was a look.
const TAP: f32 = 0.5;

#[derive(Default)]
pub struct Mode {
    /// Stays on until Done, Esc or another tap.
    latched: bool,
    held: Option<Hold>,
}
struct Hold {
    since: Instant,
    /// A click, the wheel or another key while S was down: then it was held, however short.
    used: bool,
}

impl Mode {
    pub fn on(&self) -> bool {
        self.latched || self.held.is_some()
    }
    pub fn name(&self) -> &'static str {
        match (&self.held, self.latched) {
            (Some(_), _) => "held",
            (None, true) => "on",
            (None, false) => "off",
        }
    }
    /// S went down (not a repeat).
    pub fn key_down(&mut self) {
        self.held = Some(Hold { since: Instant::now(), used: false });
    }
    /// Something else happened while S may be down.
    pub fn used(&mut self) {
        if let Some(h) = self.held.as_mut() {
            h.used = true;
        }
    }
    /// S came up: a tap turns the latch, a hold leaves it as it was. True if S was down.
    pub fn key_up(&mut self) -> bool {
        let Some(h) = self.held.take() else { return false };
        if !h.used && h.since.elapsed().as_secs_f32() < TAP {
            self.latched ^= true;
        }
        true
    }
    /// The release of S will not be heard: the hold ends and is no tap. True if S was down.
    pub fn let_go_unheard(&mut self) -> bool {
        self.held.take().is_some()
    }
    /// Done, Esc: off, whichever way it was on.
    pub fn leave(&mut self) {
        *self = Mode::default();
    }
    /// The menu's entry: stays on, or off.
    pub fn toggle(&mut self) {
        if self.on() {
            self.leave();
        } else {
            self.latched = true;
        }
    }
    /// For pictures.
    pub fn force(&mut self, held: bool) {
        if held {
            self.key_down();
        } else {
            self.latched = true;
        }
    }
}

/// What a click in the mode picks: every thing with a look of its own, the parts' panel among them.
pub fn takes(id: &str) -> bool {
    menu::is_thing(id) || id == "panel.samples"
}

/// Raises the card of the thing, seen at `from`.
pub fn pick(app: &mut App, id: &str, from: (f32, f32)) {
    // it rises from this thing, also when another card was up
    app.anim.forget("card");
    things::open(app, Some(id), from);
}

/// The thing a click (or Enter) would take now, and whether the keys point at it.
fn pointed(app: &App) -> Option<(String, bool)> {
    let hover = app.hover.clone().filter(|h| takes(h));
    let by_key = hover.is_none();
    hover.or_else(|| Some(app.focus.clone()).filter(|f| takes(f))).map(|id| (id, by_key))
}

/// Four corners round a thing: it can be shaped. A form, so that it does not rest on colour or depth.
fn corners(kit: &mut Kit, on: On, r: Rect, colour: u32) {
    let arm = (r.w.min(r.h) * 0.25).clamp(7.0, 16.0);
    for (x, dx) in [(r.x, 1.0), (r.x + r.w, -1.0)] {
        for (y, dy) in [(r.y, 1.0), (r.y + r.h, -1.0)] {
            kit.line(on, (x, y), (x + arm * dx, y), 2.0, colour);
            kit.line(on, (x, y), (x, y + arm * dy), 2.0, colour);
        }
    }
}

fn mark_things(kit: &mut Kit) {
    let hots: Vec<Hot> = kit.frame.hots.iter().filter(|h| takes(&h.id)).cloned().collect();
    let cells: Vec<&Hot> = hots.iter().filter(|h| h.id.starts_with("thing.")).collect();
    let lined = kit.set.v("use", "velvet") > 0.5;
    for h in &hots {
        // a sample is marked once, by its cell
        if h.id.starts_with("live.") && cells.iter().any(|c| c.sheet == h.sheet && c.rect.has(h.rect.centre())) {
            continue;
        }
        // a dial's value arc lies outside what is pointed at
        let out = if h.round { 9.0 } else if h.id.starts_with("thing.") { -1.0 } else { 2.0 };
        let colour = if lined && h.id.starts_with("desk.dial.") { VELVET_INK } else { INK };
        // on the face round it, where the thing itself is sunk
        corners(kit, On { sheet: h.sheet, z: h.z.max(0.0) + 1.0, obj: 0 }, h.rect.grow(out), colour);
    }
}

/// Which thing a click would take: ringed, and named beside it.
fn mark_pointed(kit: &mut Kit, canvas: Face) {
    let Some((id, by_key)) = pointed(kit.app) else { return };
    let Some(hot) = kit.frame.hots.iter().find(|h| h.id == id).cloned() else { return };
    menuview::tie(kit, Some(&id));
    let at = kit.app.camera.project(hot.surface.world([hot.rect.centre().0, hot.rect.y + hot.rect.h, hot.z]), kit.app.win.0, kit.app.win.1);
    let how = if by_key { "Enter" } else { "Click" };
    let name = menu::title(Some(&id));
    // under a dial's number, not on it
    let down = if id.starts_with("desk.dial.") { 34.0 } else { 10.0 };
    // the panel's own tag stays inside it
    let y = if id == "panel.samples" { at.1 - 34.0 } else { at.1 + down };
    menuview::tag(kit, canvas, (at.0, y), &format!("{how} to shape: {name}"));
}

/// The sign over the whole scene: a frame round the window, and what is on, how to leave, and Done.
fn banner(kit: &mut Kit, canvas: Face) {
    let (ww, wh) = kit.app.win;
    let edge = Rect::new(2.0, 2.0, ww - 4.0, wh - 4.0);
    kit.ring(On { sheet: 0, z: 0.5, obj: 0 }, edge, 14.0, 5.0, ACCENT_TEXT);
    let text = if kit.app.ui.mode.name() == "held" {
        format!("Settings mode while {} is down: a click shapes, let go to leave", menu::key_of(Verb::Shape))
    } else {
        "Settings mode: a click shapes a thing, it does not operate it".to_owned()
    };
    let words = kit.width(&text, 14.0, 700).ceil();
    let done = 108.0;
    let w = words + done + 52.0;
    let r = Rect::new(((ww - w) * 0.5).round(), 7.0, w, 38.0);
    // painted flat on the canvas: a raised plate would throw its shadow over the header's lines under it
    kit.rect(canvas.on(), r, 14.0, RAISED);
    kit.hot((0, canvas.z - 0.05), "float.mode", r, false);
    kit.ring(canvas.on(), r, 14.0, 2.5, ACCENT_TEXT);
    kit.label(canvas.on(), &text, 14.0, 700, (r.x + 20.0 + words * 0.5, r.centre().1), INK);
    let button = Rect::new(r.x + r.w - done - 10.0, r.y + 5.0, done, 28.0);
    panel::button(kit, canvas, "mode.done", button, "Done   Esc", false, false);
}

/// The sign of the mode on the page. Nothing at all while it is off; nothing in it moves.
pub fn draw(kit: &mut Kit, canvas: Face) {
    if !kit.app.ui.mode.on() || kit.app.view != View::Settings {
        return;
    }
    mark_things(kit);
    if kit.app.ui.menu.is_none() {
        mark_pointed(kit, canvas);
    }
    banner(kit, canvas);
}
