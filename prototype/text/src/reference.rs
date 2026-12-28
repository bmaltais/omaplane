//! "Normal desktop text": the same first rows, font, size, colours and places as an HTML page, for a
//! screenshot from headless Chromium (see `tools/evidence.sh`).
use crate::app::App;
use crate::page::{columns, geometry, memory};
use crate::text::FAMILIES;

pub fn write(app: &mut App, path: &str) {
    app.set_rows(crate::data::fake(0));
    let g = geometry(app.win, app.row_h());
    let [pid, cpu, mem, gpu] = columns(g.list);
    let (bg, ink, mute) = if app.night { ("#282c34", "#eceff4", "#9aa3b2") } else { ("#eceff3", "#1f242b", "#566070") };
    let (size, row_h, w) = (app.size, app.row_h(), app.win.0);
    let mut h = format!(
        "<!doctype html><meta charset=utf-8><style>body{{margin:0;background:{bg};width:{w}px;height:{}px;overflow:hidden;font:{size}px/{row_h}px '{}';color:{ink}}}\
         span{{position:absolute;white-space:pre}}.m{{color:{mute}}}.n{{font-variant-numeric:tabular-nums}}</style>",
        app.win.1, FAMILIES[app.text.family]
    );
    for (i, r) in app.list.rows.iter().take(10).enumerate() {
        let top = g.list.y + i as f32 * row_h;
        let name_x = g.list.x + 14.0;
        h += &format!("<span style='left:{name_x}px;top:{top}px;max-width:{}px;overflow:hidden;text-overflow:ellipsis'>{}</span>", pid - 70.0 - name_x, r.name.replace('<', "&lt;"));
        let numbers = [(pid, r.pid.to_string(), true), (cpu, format!("{:.1}", r.cpu), r.cpu == 0.0), (mem, memory(r.mem), false), (gpu, memory(r.gpu * 1024), r.gpu == 0)];
        for (right, text, muted) in numbers {
            h += &format!("<span class='n{}' style='right:{}px;top:{top}px'>{text}</span>", if muted { " m" } else { "" }, w - right);
        }
    }
    std::fs::write(path, h).expect("cannot write the reference page");
}
