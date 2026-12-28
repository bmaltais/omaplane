//! The virtual list: rows of one height, so the first visible row is a division. Selection follows the
//! process, not the position.

#[derive(Clone)]
pub struct Row {
    pub pid: u32,
    pub name: String,
    pub cpu: f32,
    /// KiB
    pub mem: u64,
    /// MiB
    pub gpu: u64,
}

#[derive(Default)]
pub struct List {
    pub rows: Vec<Row>,
    /// Indices into `rows` that pass the filter.
    pub shown: Vec<usize>,
    query: String,
    pub selected: Option<u32>,
    pub hover: Option<usize>,
    pub scroll: f32,
    pub target: f32,
    pub row_h: f32,
    pub view_h: f32,
}

impl List {
    pub fn set_rows(&mut self, rows: Vec<Row>) {
        self.rows = rows;
        self.apply();
    }
    pub fn filter(&mut self, query: &str) {
        let q = query.to_lowercase();
        if q != self.query {
            self.query = q;
            (self.scroll, self.target) = (0.0, 0.0);
            self.apply();
        }
    }
    fn apply(&mut self) {
        let q = &self.query;
        self.shown = (0..self.rows.len())
            .filter(|&i| q.is_empty() || self.rows[i].name.to_lowercase().contains(q) || self.rows[i].pid.to_string().contains(q))
            .collect();
        self.clamp();
    }
    pub fn resize(&mut self, row_h: f32, view_h: f32) {
        if self.row_h > 0.0 && row_h != self.row_h {
            let k = row_h / self.row_h;
            (self.scroll, self.target) = (self.scroll * k, self.target * k);
        }
        (self.row_h, self.view_h) = (row_h, view_h);
        self.clamp();
    }
    pub fn max_scroll(&self) -> f32 {
        (self.shown.len() as f32 * self.row_h - self.view_h).max(0.0)
    }
    fn clamp(&mut self) {
        self.target = self.target.clamp(0.0, self.max_scroll());
        self.scroll = self.scroll.clamp(0.0, self.max_scroll());
    }
    pub fn scroll_by(&mut self, px: f32, smooth: bool) {
        self.target = (self.target + px).clamp(0.0, self.max_scroll());
        if !smooth {
            self.scroll = self.target;
        }
    }
    pub fn moving(&self) -> bool {
        self.scroll != self.target
    }
    pub fn step(&mut self, dt: f32) {
        self.scroll += (self.target - self.scroll) * (1.0 - (-dt / 0.05).exp());
        if (self.target - self.scroll).abs() < 0.5 {
            self.scroll = self.target;
        }
    }
    pub fn index_of_selected(&self) -> Option<usize> {
        self.shown.iter().position(|&i| Some(self.rows[i].pid) == self.selected)
    }
    pub fn move_selection(&mut self, by: isize) {
        if self.shown.is_empty() {
            return;
        }
        let last = self.shown.len() as isize - 1;
        let at = match self.index_of_selected() {
            Some(i) => (i as isize).saturating_add(by).clamp(0, last),
            None => ((self.scroll / self.row_h) as isize).clamp(0, last),
        } as usize;
        self.selected = Some(self.rows[self.shown[at]].pid);
        let top = at as f32 * self.row_h;
        if top < self.target {
            self.target = top;
        } else if top + self.row_h > self.target + self.view_h {
            self.target = top + self.row_h - self.view_h;
        }
        self.clamp();
    }
    /// The row at this height inside the list's viewport.
    pub fn row_at(&self, y: f32) -> Option<usize> {
        let i = ((y + self.scroll.round()) / self.row_h) as usize;
        (y >= 0.0 && y < self.view_h && i < self.shown.len()).then_some(i)
    }
    /// The scrollbar knob inside a groove of height `h`: top, length.
    pub fn thumb(&self, h: f32) -> (f32, f32) {
        let total = self.shown.len() as f32 * self.row_h;
        let len = (h * self.view_h / total.max(1.0)).clamp(30.0, h);
        let max = self.max_scroll();
        let top = if max > 0.0 { (h - len) * self.scroll / max } else { 0.0 };
        (top, len)
    }
}
