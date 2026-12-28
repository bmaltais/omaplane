//! The filter field: parley's PlainEditor holds the text, caret, selection and preedit; here is what it
//! does not do: horizontal scroll, blinking, clipboard.
use crate::text::{FAMILIES, Text};
use parley::{FontFamily, PlainEditor, PlainEditorDriver, StyleProperty};
use std::time::{Duration, Instant};

pub const BLINK: Duration = Duration::from_millis(530);
/// The caret stops blinking, and stays on, this long after the last input.
const BLINK_FOR: Duration = Duration::from_secs(10);

pub struct Field {
    pub editor: PlainEditor<()>,
    pub scroll: f32,
    since: Instant,
    clipboard: Option<arboard::Clipboard>,
}

impl Field {
    pub fn new(size: f32, family: usize) -> Field {
        let mut f = Field { editor: PlainEditor::new(size), scroll: 0.0, since: Instant::now(), clipboard: None };
        f.style(size, family);
        f
    }
    pub fn style(&mut self, size: f32, family: usize) {
        self.editor.set_quantize(false);
        let styles = self.editor.edit_styles();
        styles.insert(StyleProperty::FontSize(size));
        styles.insert(StyleProperty::FontFamily(FontFamily::named(FAMILIES[family])));
    }
    pub fn text(&self) -> String {
        self.editor.text().to_string()
    }
    pub fn drive<R>(&mut self, t: &mut Text, f: impl FnOnce(&mut PlainEditorDriver<'_, ()>) -> R) -> R {
        self.since = Instant::now();
        f(&mut self.editor.driver(&mut t.font_cx, &mut t.layout_cx))
    }
    pub fn caret_on(&self) -> bool {
        let t = self.since.elapsed();
        t >= BLINK_FOR || (t.as_millis() / BLINK.as_millis()).is_multiple_of(2)
    }
    /// When the caret next changes, if it is still blinking.
    pub fn next_blink(&self) -> Option<Instant> {
        let t = self.since.elapsed();
        (t < BLINK_FOR).then(|| self.since + BLINK * (t.as_millis() / BLINK.as_millis()) as u32 + BLINK)
    }
    fn clipboard(&mut self) -> Option<&mut arboard::Clipboard> {
        if self.clipboard.is_none() {
            self.clipboard = arboard::Clipboard::new().map_err(|e| eprintln!("clipboard: {e}")).ok();
        }
        self.clipboard.as_mut()
    }
    pub fn copy(&mut self) {
        let Some(s) = self.editor.selected_text().map(str::to_owned) else { return };
        if let Some(c) = self.clipboard() {
            let _ = c.set_text(s).map_err(|e| eprintln!("copy: {e}"));
        }
    }
    pub fn paste(&mut self, t: &mut Text) {
        let Some(s) = self.clipboard().and_then(|c| c.get_text().map_err(|e| eprintln!("paste: {e}")).ok()) else { return };
        let s: String = s.chars().filter(|c| !c.is_control()).collect();
        if !s.is_empty() {
            self.drive(t, |d| d.insert_or_replace_selection(&s));
        }
    }
}
