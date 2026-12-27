//! THROWAWAY (omaplane issue 8). `look live` opens the window; `look stills|video|bench` render offscreen.
mod live;
mod offscreen;
mod render;
mod scene;
mod simple;

pub const DUMP: &str = concat!(env!("CARGO_MANIFEST_DIR"), "/out/dump");
pub const OUT: &str = concat!(env!("CARGO_MANIFEST_DIR"), "/out");
/// Seconds into the video for still pictures (scene.py `VIDEO`).
pub const VIDEO_AT: f32 = 5.0;

pub fn arg(name: &str) -> Option<String> {
    let a: Vec<String> = std::env::args().collect();
    a.iter().position(|x| x == name).and_then(|i| a.get(i + 1).cloned())
}

fn main() {
    let mode = std::env::args().nth(1).unwrap_or_else(|| "live".into());
    match mode.as_str() {
        "live" => live::run(),
        "stills" | "video" | "bench" | "check" | "quick" | "simple" | "steady" | "identity" => offscreen::run(mode),
        _ => eprintln!("usage: look live|stills|video|bench|check"),
    }
}
