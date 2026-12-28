//! Keys, pointer, wheel and input method, in the page's own coordinates.
use crate::app::{App, Focus, SIZES};
use crate::camera::LEAN;
use crate::page::{Geometry, geometry};
use std::time::Instant;
use winit::event::{ElementState, Ime, KeyEvent, MouseScrollDelta};
use winit::keyboard::{Key, ModifiersState, NamedKey};

#[derive(Default)]
pub struct Pointer {
    pub at: (f32, f32),
    pub mods: ModifiersState,
    drag: Option<Drag>,
    last_click: Option<(Instant, (f32, f32))>,
}
#[derive(Clone, Copy)]
enum Drag {
    Text,
    /// Pointer height inside the knob.
    Knob(f32),
}

fn zoom_by(app: &mut App, k: f32) {
    let (tilt, zoom) = app.camera.target();
    app.camera.go(tilt, zoom * k, 0.2);
}
fn tilt_by(app: &mut App, d: f32) {
    let (tilt, zoom) = app.camera.target();
    app.camera.go(tilt + d, zoom, 0.2);
}
fn rest(app: &mut App) {
    app.camera.go(0.0, 1.0, 0.4);
}
fn size(app: &mut App, i: usize) {
    app.set_size(SIZES[i]);
}

/// True if the page must be drawn again.
pub fn key(app: &mut App, p: &Pointer, ev: &KeyEvent) -> bool {
    if ev.state != ElementState::Pressed {
        return false;
    }
    let ctrl = p.mods.control_key();
    let shift = p.mods.shift_key();
    let named = match &ev.logical_key {
        Key::Named(n) => Some(*n),
        _ => None,
    };
    let ch = match &ev.logical_key {
        Key::Character(c) => c.to_lowercase(),
        _ => String::new(),
    };
    // anywhere
    match named {
        Some(NamedKey::F1) => app.mode = 0,
        Some(NamedKey::F2) => app.mode = 1,
        Some(NamedKey::F3) => app.mode = 2,
        Some(NamedKey::F4) => app.set_family(1 - app.text.family),
        Some(NamedKey::F5) => size(app, 0),
        Some(NamedKey::F6) => size(app, 1),
        Some(NamedKey::F7) => size(app, 2),
        Some(NamedKey::F8) => size(app, 3),
        Some(NamedKey::F9) => app.night = !app.night,
        Some(NamedKey::F10) => app.lean(),
        Some(NamedKey::Tab) => app.focus = if app.focus == Focus::List { Focus::Field } else { Focus::List },
        Some(NamedKey::ArrowUp) if ctrl => tilt_by(app, 5.0),
        Some(NamedKey::ArrowDown) if ctrl => tilt_by(app, -5.0),
        Some(NamedKey::PageUp) => app.list.move_selection(-((app.list.view_h / app.list.row_h) as isize - 1)),
        Some(NamedKey::PageDown) => app.list.move_selection((app.list.view_h / app.list.row_h) as isize - 1),
        Some(NamedKey::ArrowUp) => app.list.move_selection(-1),
        Some(NamedKey::ArrowDown) => app.list.move_selection(1),
        _ if ctrl && (ch == "=" || ch == "+") => zoom_by(app, 1.1),
        _ if ctrl && ch == "-" => zoom_by(app, 1.0 / 1.1),
        _ if ctrl && ch == "0" => rest(app),
        _ if ctrl && ch == "f" => app.focus = Focus::Field,
        _ => return if app.focus == Focus::Field { in_field(app, ev, named, &ch, ctrl, shift) } else { in_list(app, named, &ch) },
    }
    true
}

fn in_list(app: &mut App, named: Option<NamedKey>, ch: &str) -> bool {
    match named {
        Some(NamedKey::Home) => app.list.move_selection(isize::MIN / 2),
        Some(NamedKey::End) => app.list.move_selection(isize::MAX / 2),
        Some(NamedKey::Space) => app.lean(),
        Some(NamedKey::Escape) => {
            app.field.drive(&mut app.text, |d| {
                d.select_all();
                d.delete_selection();
            });
            app.list.filter("");
        }
        _ => match ch {
            "1" | "2" | "3" => app.mode = ch.parse::<usize>().unwrap() - 1,
            "4" | "5" | "6" | "7" => size(app, ch.parse::<usize>().unwrap() - 4),
            "n" => app.night = !app.night,
            "f" => app.set_family(1 - app.text.family),
            "x" => app.snap = !app.snap,
            "p" => app.paused = !app.paused,
            "i" => tilt_by(app, 5.0),
            "k" => tilt_by(app, -5.0),
            "o" => zoom_by(app, 1.1),
            "l" => zoom_by(app, 1.0 / 1.1),
            "0" => rest(app),
            "/" => app.focus = Focus::Field,
            "g" => app.camera.go(LEAN.0, 1.0, 0.6),
            _ => return false,
        },
    }
    true
}

fn in_field(app: &mut App, ev: &KeyEvent, named: Option<NamedKey>, ch: &str, ctrl: bool, shift: bool) -> bool {
    use NamedKey as N;
    if named == Some(N::Escape) {
        app.focus = Focus::List;
        return true;
    }
    let composing = app.field.editor.is_composing();
    if composing {
        return false;
    }
    if ctrl && ch == "c" {
        app.field.copy();
        return false;
    }
    if ctrl && ch == "x" {
        app.field.copy();
        app.field.drive(&mut app.text, |d| d.delete_selection());
    } else if ctrl && ch == "v" {
        app.field.paste(&mut app.text);
    } else {
        let handled = app.field.drive(&mut app.text, |d| {
            match (named, ctrl, shift) {
                (Some(N::ArrowLeft), false, false) => d.move_left(),
                (Some(N::ArrowLeft), false, true) => d.select_left(),
                (Some(N::ArrowLeft), true, false) => d.move_word_left(),
                (Some(N::ArrowLeft), true, true) => d.select_word_left(),
                (Some(N::ArrowRight), false, false) => d.move_right(),
                (Some(N::ArrowRight), false, true) => d.select_right(),
                (Some(N::ArrowRight), true, false) => d.move_word_right(),
                (Some(N::ArrowRight), true, true) => d.select_word_right(),
                (Some(N::Home), _, false) => d.move_to_line_start(),
                (Some(N::Home), _, true) => d.select_to_line_start(),
                (Some(N::End), _, false) => d.move_to_line_end(),
                (Some(N::End), _, true) => d.select_to_line_end(),
                (Some(N::Backspace), false, _) => d.backdelete(),
                (Some(N::Backspace), true, _) => d.backdelete_word(),
                (Some(N::Delete), false, _) => d.delete(),
                (Some(N::Delete), true, _) => d.delete_word(),
                (None, true, _) if ch == "a" => d.select_all(),
                (_, true, _) => return false,
                _ => {
                    // what the keyboard layout and compose (dead keys) made of the key
                    let Some(text) = ev.text.as_ref().filter(|t| !t.chars().any(char::is_control)) else { return false };
                    d.insert_or_replace_selection(text);
                }
            }
            true
        });
        if !handled {
            return false;
        }
    }
    app.list.filter(&app.field.text());
    true
}

pub fn ime(app: &mut App, e: Ime) -> bool {
    if app.focus != Focus::Field {
        return false;
    }
    match e {
        Ime::Preedit(text, cursor) => app.field.drive(&mut app.text, |d| if text.is_empty() { d.clear_compose() } else { d.set_compose(&text, cursor) }),
        Ime::Commit(text) => app.field.drive(&mut app.text, |d| d.insert_or_replace_selection(&text)),
        _ => return false,
    }
    // the preedit is not yet typed, so it does not filter
    if !app.field.editor.is_composing() {
        app.list.filter(&app.field.text());
    }
    true
}

fn geo(app: &App) -> Geometry {
    geometry(app.win, app.row_h())
}
/// The pointer on the panel's face.
fn on_page(app: &App, p: &Pointer) -> (f32, f32) {
    app.camera.unproject(p.at, app.win.0, app.win.1)
}
/// The pointer in the field's text.
fn in_text(app: &App, at: (f32, f32)) -> (f32, f32) {
    let g = geo(app);
    (at.0 - g.field.x - 10.0 + app.field.scroll, app.size * 0.6)
}

pub fn press(app: &mut App, p: &mut Pointer, down: bool) -> bool {
    if !down {
        p.drag = None;
        return false;
    }
    let at = on_page(app, p);
    let g = geo(app);
    let now = Instant::now();
    let double = p.last_click.is_some_and(|(t, was)| now - t < std::time::Duration::from_millis(400) && (was.0 - at.0).abs() < 4.0 && (was.1 - at.1).abs() < 4.0);
    p.last_click = Some((now, at));
    if g.field.has(at) {
        app.focus = Focus::Field;
        let (x, y) = in_text(app, at);
        let shift = p.mods.shift_key();
        app.field.drive(&mut app.text, |d| {
            if double {
                d.select_word_at_point(x, y);
            } else if shift {
                d.shift_click_extension(x, y);
            } else {
                d.move_to_point(x, y);
            }
        });
        p.drag = Some(Drag::Text);
    } else if g.list.has(at) {
        app.focus = Focus::List;
        if let Some(i) = app.list.row_at(at.1 - g.list.y) {
            app.list.selected = Some(app.list.rows[app.list.shown[i]].pid);
        }
    } else if g.groove.has(at) {
        let (top, len) = app.list.thumb(g.groove.h);
        let y = at.1 - g.groove.y;
        if y >= top && y < top + len {
            p.drag = Some(Drag::Knob(y - top));
        } else {
            app.list.scroll_by(app.list.view_h * if y < top { -1.0 } else { 1.0 }, true);
        }
    } else {
        return false;
    }
    true
}

pub fn motion(app: &mut App, p: &mut Pointer, at: (f32, f32)) -> bool {
    p.at = at;
    let at = on_page(app, p);
    let g = geo(app);
    match p.drag {
        Some(Drag::Text) => {
            let (x, y) = in_text(app, at);
            app.field.drive(&mut app.text, |d| d.extend_selection_to_point(x, y));
            true
        }
        Some(Drag::Knob(grab)) => {
            let (_, len) = app.list.thumb(g.groove.h);
            let k = ((at.1 - g.groove.y - grab) / (g.groove.h - len).max(1.0)).clamp(0.0, 1.0);
            app.list.scroll_by(k * app.list.max_scroll() - app.list.scroll, false);
            true
        }
        None => {
            let hover = g.list.has(at).then(|| app.list.row_at(at.1 - g.list.y)).flatten();
            std::mem::replace(&mut app.list.hover, hover) != hover
        }
    }
}

/// True if a text cursor belongs under the pointer.
pub fn over_text(app: &App, p: &Pointer) -> bool {
    geo(app).field.has(on_page(app, p))
}

pub fn wheel(app: &mut App, d: MouseScrollDelta) -> bool {
    match d {
        MouseScrollDelta::LineDelta(_, y) => app.list.scroll_by(-y * 3.0 * app.row_h(), true),
        MouseScrollDelta::PixelDelta(d) => app.list.scroll_by(-d.y as f32, false),
    }
    true
}
