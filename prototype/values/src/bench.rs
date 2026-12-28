//! The speed test against the Blood port (`../blood/tools/speed.sh`): the desk offscreen, one dial turned by
//! the real input handlers, every frame timed. Not part of the program's normal path.
use crate::app::App;
use crate::input::{self, Pointer};
use crate::render::{self, Renderer};
use std::io::Write;
use std::time::Instant;

/// The pointer's circle round the dial, px on the plane of its top.
const ROUND: f32 = 18.0;

/// Where on the window the pointer is at step `i`: round dial 1, a twentieth of a radian a step, to and fro.
fn pointer(app: &App, i: usize) -> (f32, f32) {
    let hot = app.hots.iter().find(|h| h.id == "desk.dial.1").expect("no dial");
    let phase = (i % 48) as f32;
    let a = 0.05 * if phase < 24.0 { phase } else { 48.0 - phase };
    let (cx, cy) = hot.rect.centre();
    let p = hot.surface.world([cx + ROUND * a.cos(), cy + ROUND * a.sin(), hot.z]);
    app.camera.project(p, app.win.0, app.win.1)
}

/// `case`: dial (the dial turns), or deskN (the dial turns, N desks). The Rust rebuilds the whole page for
/// either. Writes a line a frame: input, building, handing over, card, in ns.
pub fn run(app: &mut App, case: &str, (frames, warm): (usize, usize), out: &str, shot: Option<&str>) {
    app.no_text = true;
    app.tuner = false;
    if let Some(n) = case.strip_prefix("desks") {
        app.desks = n.parse().expect("desksN");
        app.camera.zoom = crate::desk::layout(app.desks, app.win).2;
    }
    let (w, h) = (app.win.0 as u32, app.win.1 as u32);
    let instance = render::instance(None);
    let (adapter, device, queue) = render::device(&instance, None);
    eprintln!("rust: {}, wgpu 30", adapter.get_info().name);
    let mut renderer = Renderer::sized(device, queue, wgpu::TextureFormat::Rgba8Unorm, app.desks > 1);
    let (device, queue) = (renderer.device.clone(), renderer.queue.clone());
    let target = device.create_texture(&wgpu::TextureDescriptor {
        label: None, size: wgpu::Extent3d { width: w, height: h, depth_or_array_layers: 1 }, mip_level_count: 1, sample_count: 1,
        dimension: wgpu::TextureDimension::D2, format: wgpu::TextureFormat::Rgba8Unorm, usage: wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::COPY_SRC, view_formats: &[],
    });
    let view = target.create_view(&Default::default());
    let set = device.create_query_set(&wgpu::QuerySetDescriptor { label: None, ty: wgpu::QueryType::Timestamp, count: 2 });
    let buffer = |usage| device.create_buffer(&wgpu::BufferDescriptor { label: None, size: 16, usage, mapped_at_creation: false });
    let resolve = buffer(wgpu::BufferUsages::QUERY_RESOLVE | wgpu::BufferUsages::COPY_SRC);
    let read = buffer(wgpu::BufferUsages::COPY_DST | wgpu::BufferUsages::MAP_READ);
    let period = queue.get_timestamp_period() as f64;

    // one frame, as the window draws it; the card's time for it, ns
    let draw = |app: &mut App, renderer: &mut Renderer| {
        app.step(1.0 / 60.0);
        let frame = Renderer::frame(app);
        let mut e = device.create_command_encoder(&Default::default());
        renderer.draw(app, &frame, &view, (w, h), &mut e, Some(&set));
        e.resolve_query_set(&set, 0..2, &resolve, 0);
        e.copy_buffer_to_buffer(&resolve, 0, &read, 0, 16);
        queue.submit([e.finish()]);
        (frame, Instant::now())
    };
    let card = || {
        read.slice(..).map_async(wgpu::MapMode::Read, |r| r.unwrap());
        device.poll(wgpu::PollType::wait_indefinitely()).unwrap();
        let ns = {
            let data = read.slice(..).get_mapped_range().unwrap();
            let at = |i: usize| u64::from_le_bytes(data[i * 8..i * 8 + 8].try_into().unwrap());
            (at(1).saturating_sub(at(0)) as f64 * period) as u64
        };
        read.unmap();
        ns
    };

    draw(app, &mut renderer);
    card();
    let mut p = Pointer::default();
    let at = pointer(app, 0);
    input::motion(app, &mut p, at);
    input::press(app, &mut p);
    let mut times = Vec::with_capacity(frames);
    for i in 0..warm + frames {
        let at = pointer(app, i);
        let t0 = Instant::now();
        input::motion(app, &mut p, at);
        let t1 = Instant::now();
        let (_, t3) = draw(app, &mut renderer);
        let gpu = card();
        if i >= warm {
            let t2 = renderer.built;
            times.push([(t1 - t0).as_nanos() as u64, (t2 - t1).as_nanos() as u64, (t3 - t2).as_nanos() as u64, gpu]);
        }
    }
    let mut f = std::io::BufWriter::new(std::fs::File::create(out).expect("cannot write the times"));
    for t in &times {
        writeln!(f, "{} {} {} {}", t[0], t[1], t[2], t[3]).expect("cannot write the times");
    }
    let Some(path) = shot else { return };
    // the same still state in both
    let at = pointer(app, 12);
    input::motion(app, &mut p, at);
    for _ in 0..3 {
        draw(app, &mut renderer);
        card();
    }
    let (frame, _) = draw(app, &mut renderer);
    let row = (w * 4).next_multiple_of(256);
    let pixels = device.create_buffer(&wgpu::BufferDescriptor { label: None, size: (row * h) as u64, usage: wgpu::BufferUsages::COPY_DST | wgpu::BufferUsages::MAP_READ, mapped_at_creation: false });
    let mut e = device.create_command_encoder(&Default::default());
    e.copy_texture_to_buffer(target.as_image_copy(), wgpu::TexelCopyBufferInfo { buffer: &pixels, layout: wgpu::TexelCopyBufferLayout { offset: 0, bytes_per_row: Some(row), rows_per_image: None } }, target.size());
    queue.submit([e.finish()]);
    pixels.slice(..).map_async(wgpu::MapMode::Read, |r| r.unwrap());
    device.poll(wgpu::PollType::wait_indefinitely()).unwrap();
    let data = pixels.slice(..).get_mapped_range().unwrap();
    let rgb: Vec<u8> = data.chunks(row as usize).flat_map(|l| l[..w as usize * 4].chunks(4).flat_map(|p| [p[0], p[1], p[2]])).collect();
    let mut png = png::Encoder::new(std::io::BufWriter::new(std::fs::File::create(path).expect("cannot write the picture")), w, h);
    png.set_color(png::ColorType::Rgb);
    png.set_depth(png::BitDepth::Eight);
    png.write_header().and_then(|mut p| p.write_image_data(&rgb)).expect("cannot write the picture");
    eprintln!("rust: {} quads, {} vertices, {} elements, value {}", frame.inks.len(), frame.mesh.verts.len(), frame.sheets.iter().map(|s| s.elems.len()).sum::<usize>(), app.desk.volume[1]);
}
