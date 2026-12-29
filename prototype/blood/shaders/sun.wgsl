// One shadow for all: every solid object is seen once from the sun into its own tile of one picture
// (`shade_map`: how much of a texel it covers, and that times its height over the canvas), and whatever is lit
// asks it by `sun_through`. A tile per object, so that no filter mixes one object with another or with what is
// under it: the leaks of a filtered depth picture come from that. The edge's softness is a mip level of the
// tile, read as a cubic spline: no samples at random, so no noise and nothing that crawls (after Soler and
// Sillion 1998: a soft shadow is the occluder's outline blurred as wide as its distance says).
// An object is what carries a group number (scene.blood) or a thing; sun.blood packs them.
const CASTERS = 72;
// at: where the tile starts in the sun's plane (px), px per texel, softness (1: a panel's). tile: its place in the
// picture in texels: x, y, width, height. k: its height over the canvas, its group, a thing: which, else -1
struct Cast { at: vec4f, tile: vec4f, k: vec4f }
// head: how many objects, the canvas's height, how far the sun's ray goes sideways per px of height.
// size: of the picture, in texels
struct Sun { head: vec4f, size: vec4f, casts: array<Cast, CASTERS> }
@group(0) @binding(14) var<uniform> sun: Sun;
@group(0) @binding(15) var shade_map: texture_2d<f32>;
@group(0) @binding(16) var shade_lin: sampler;

// an object's number: the low bits say which part, these its object
const GROUP = 17u;

// the sun's plane: where the ray from w towards the sun comes to the canvas's height, seen from above
fn in_sun_plane(w: vec3f) -> vec2f { return w.xy - sun.head.zw * (w.z - sun.head.y); }

fn tap(x: f32, y: f32, level: f32) -> vec2f { return textureSampleLevel(shade_map, shade_lin, vec2f(x, y), level).rg; }
// the 16 texels of `level` round uv (in texels of level 0), weighed as a cubic B-spline by four bilinear taps:
// smooth to its second derivative, so a soft edge shows no facets and no steps
fn spline(uv: vec2f, level: f32) -> vec2f {
    let size = sun.size.xy / exp2(level);
    let p = uv / exp2(level) - 0.5;
    let i = floor(p);
    let f = p - i;
    let f2 = f * f;
    let f3 = f2 * f;
    let w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
    let w1 = (3.0 * f3 - 6.0 * f2 + 4.0) / 6.0;
    let w3 = f3 / 6.0;
    let g0 = w0 + w1;
    let g1 = 1.0 - g0;
    let a = (i - 0.5 + w1 / g0) / size;
    let b = (i + 1.5 + w3 / g1) / size;
    return g0.y * (g0.x * tap(a.x, a.y, level) + g1.x * tap(b.x, a.y, level))
        + g1.y * (g0.x * tap(a.x, b.y, level) + g1.x * tap(b.x, b.y, level));
}
// an edge s px soft to each side: the level whose spline spreads as far (about 0.65 of its texel)
fn shade_at(c: Cast, t: vec2f, s: f32) -> vec2f {
    let level = clamp(log2(0.5 * s / (0.65 * c.at.z)), 1.0, 6.0);
    let low = floor(level);
    let uv = c.tile.xy + t;
    return mix(spline(uv, low), spline(uv, min(low + 1.0, 6.0)), level - low);
}
// how soft the edge of what is `dz` px nearer the sun is, px to each side: as `soft` has it for elements
fn edge_of(c: Cast, dz: f32) -> f32 { return 1.2 + max(dz, 0.0) * g.sun.w * c.at.w; }

// how much of the sun comes to w, a point of the world, past every object but the one asking (`mine`)
fn sun_through(w: vec3f, mine: u32) -> f32 {
    let u = in_sun_plane(w);
    let z = w.z - sun.head.y;
    let group = f32(mine >> GROUP);
    let count = u32(max(sun.head.x, 0.0));
    var through = 1.0;
    for (var i = 0u; i < count; i++) {
        let c = sun.casts[i];
        let t = (u - c.at.xy) / c.at.z;
        if c.k.y == group || z > c.k.x - 0.5 || any(t <= vec2f(0.0)) || any(t >= c.tile.zw) { continue; }
        // how high what is between stands: the mean over the widest edge first, then over its own
        var h = c.k.x;
        for (var step = 0; step < 2; step++) {
            let m = shade_at(c, t, edge_of(c, h - z));
            if m.x > 1e-4 { h = mix(h, m.y / m.x, saturate(20.0 * m.x)); }
        }
        let m = shade_at(c, t, edge_of(c, h - z));
        through *= 1.0 - saturate(m.x) * smoothstep(0.0, 2.0, h - z - 0.5);
    }
    return through;
}
