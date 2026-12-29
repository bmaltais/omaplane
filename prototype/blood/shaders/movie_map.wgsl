// The movie drawing's map: the part of the plane in view seen from straight above, its colour (linear) and in
// alpha its height in the world, px (gpu_movie.blood). area: where it lies on the plane (x, y, width, height);
// k: px of the plane a texel, the bounce's gain, how much of a lit face's light it takes first, the mirror's share.
struct Movie { area: vec4f, k: vec4f }
@group(0) @binding(18) var<uniform> movie: Movie;

// where a place of the world is drawn on the map; the higher is nearer (depth is reversed)
fn map_clip(w: vec3f) -> vec4f {
    let uv = (w.xy - movie.area.xy) / movie.area.zw;
    return vec4f(uv * 2.0 - 1.0, clamp((w.z + 1024.0) / 4096.0, 0.0, 1.0), 1.0);
}
