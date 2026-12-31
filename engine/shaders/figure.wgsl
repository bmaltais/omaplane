// The things that rest on the dock (src/gpu_figures.blood): a look's meshes (figure.blood) under the desk's sun,
// and the shadows they really throw. First each is drawn as the sun sees it, keeping how high over the dock it
// stands; then the dock takes what is hidden of the sun from that picture, and the meshes themselves ask it too.
// A point is the window's: x right, y down, z towards the viewer, in px, with the dock's face at z = 0.

// the head of common.wgsl's block, as the page's lights are
struct G {
    viewport: vec4f, eye: vec4f,
    sun: vec4f,      // to the sun; w: penumbra per unit of height
    sun_e: vec4f,    // w: the share of shadows that is not cast
    fill: vec4f, fill_e: vec4f,
    sky: vec4f,      // w: sky light on a face turned away
    mat: vec4f,
    amb: vec4f,      // x: sky gain
}
@group(0) @binding(0) var<uniform> g: G;
// how high what the sun sees stands, of `TOP` px
@group(1) @binding(0) var shadows: texture_depth_2d;
// at: a mesh: x, y of its middle, px a side, how far it is darkened; the dock: x0 y0 x1 y1. map: where the sun's
// picture starts in its plane, its px a texel, and: a mesh: nothing; the dock: how much of its shadow is cast
struct Push { at: vec4f, map: vec4f }
var<immediate> p: Push;

const TOP = 1024.0;
const SIZE = 1024.0;
const PI = 3.14159265;

struct VIn { @location(0) at: vec4f, @location(1) normal: vec4f, @location(2) colour: vec4f }
struct V { @builtin(position) clip: vec4f, @location(0) w: vec3f, @location(1) n: vec3f, @location(2) colour: vec4f }

fn world(at: vec4f) -> vec3f { return vec3f(p.at.xy, 0.0) + at.xyz * 2.0 * p.at.z; }
// where the ray from w towards the sun meets the dock's face
fn in_sun_plane(w: vec3f) -> vec2f { return w.xy - g.sun.xy / max(g.sun.z, 0.05) * w.z; }
fn window(w: vec2f) -> vec2f { return vec2f(w.x / g.viewport.x * 2.0 - 1.0, 1.0 - w.y / g.viewport.y * 2.0); }

@vertex fn vs_cast(v: VIn) -> V {
    let w = world(v.at);
    let t = (in_sun_plane(w) - p.map.xy) / (p.map.z * SIZE);
    return V(vec4f(t * 2.0 - 1.0, w.z / TOP, 1.0), w, v.normal.xyz, v.colour);
}
// a see-through part throws part of a shadow: that share of the texels
@fragment fn fs_cast(f: V) {
    let q = vec2u(f.clip.xy) % vec2u(2u);
    let order = array<f32, 4>(0.0, 2.0, 3.0, 1.0);
    if f.colour.a < (order[q.y * 2u + q.x] + 0.5) / 4.0 { discard; }
}

// 1 where something stands over height z at the texel
fn over(t: vec2i, z: f32) -> f32 {
    let at = clamp(t, vec2i(0), vec2i(i32(SIZE) - 1));
    return select(0.0, 1.0, textureLoad(shadows, at, 0) * TOP > z);
}
// the same between texels
fn smooth_over(t: vec2f, z: f32) -> f32 {
    let a = floor(t - 0.5);
    let f = t - 0.5 - a;
    let i = vec2i(a);
    return mix(mix(over(i, z), over(i + vec2i(1, 0), z), f.x), mix(over(i + vec2i(0, 1), z), over(i + vec2i(1, 1), z), f.x), f.y);
}
// the `i`th of `n` places spread evenly over a disc of radius 1
fn spread(i: u32, n: u32) -> vec2f {
    let r = sqrt((f32(i) + 0.5) / f32(n));
    let a = f32(i) * 2.39996323;
    return vec2f(cos(a), sin(a)) * r;
}
// How much of the sun is hidden from w: first how high what is between stands, then the share of a disc that
// wide as that height says, as the desk's soft shadows have it.
fn hidden(w: vec3f, bias: f32) -> f32 {
    let at = (in_sun_plane(w) - p.map.xy) / p.map.z;
    let z = w.z + bias;
    let search = 12.0 / p.map.z;
    var high = 0.0;
    var found = 0.0;
    for (var i = 0u; i < 40u; i++) {
        let t = clamp(vec2i(at + spread(i, 40u) * search), vec2i(0), vec2i(i32(SIZE) - 1));
        let h = textureLoad(shadows, t, 0) * TOP;
        if h > z { high += h; found += 1.0; }
    }
    if found == 0.0 { return 0.0; }
    let soft = (0.8 + g.sun.w * max(high / found - w.z, 0.0) * 0.6) / p.map.z;
    var sum = 0.0;
    for (var i = 0u; i < 64u; i++) { sum += smooth_over(at + spread(i, 64u) * soft, z); }
    return sum / 64.0;
}

fn lin(c: vec3f) -> vec3f { return select(pow((c + 0.055) / 1.055, vec3f(2.4)), c / 12.92, c <= vec3f(0.04045)); }
fn srgb(c: vec3f) -> vec3f { return select(1.055 * pow(c, vec3f(1.0 / 2.4)) - 0.055, c * 12.92, c <= vec3f(0.0031308)); }
// common.wgsl's `light`
fn light(n: vec3f, sun: f32) -> vec3f {
    let s = g.sun_e.rgb * max(dot(n, g.sun.xyz), 0.0) * sun;
    let fill = g.fill_e.rgb * max(dot(n, g.fill.xyz), 0.0);
    let amb = g.sky.rgb * PI * mix(g.sky.w, 1.0, 0.5 + 0.5 * n.z) * g.amb.x;
    return s + fill + amb;
}

@vertex fn vs_mesh(v: VIn) -> V {
    let w = world(v.at);
    return V(vec4f(window(w.xy), w.z / TOP, 1.0), w, v.normal.xyz, v.colour);
}
@fragment fn fs_mesh(f: V) -> @location(0) vec4f {
    var n = normalize(f.n);
    if n.z < 0.0 { n = -n; }
    let strength = 1.0 - g.sun_e.w;
    let shade = hidden(f.w + n * 1.0, 1.0) * strength;
    // as every face of the desk: a level one in the light shows its own colour
    let up = vec3f(0.0, 0.0, 1.0);
    var c = lin(f.colour.rgb) * light(n, 1.0 - shade) / light(up, 1.0);
    let half = normalize(g.sun.xyz + up);
    c += g.sun_e.rgb * pow(max(dot(n, half), 0.0), 40.0) * 0.12 * (1.0 - shade);
    c = srgb(clamp(c, vec3f(0.0), vec3f(1.0))) * (1.0 - p.at.w);
    return vec4f(c * f.colour.a, f.colour.a);
}

@vertex fn vs_floor(@builtin(vertex_index) i: u32) -> V {
    let xs = array<u32, 6>(0u, 2u, 2u, 0u, 2u, 0u);
    let ys = array<u32, 6>(1u, 1u, 3u, 1u, 3u, 3u);
    let corner = vec2f(select(p.at.x, p.at.z, xs[i] == 2u), select(p.at.y, p.at.w, ys[i] == 3u));
    return V(vec4f(window(corner), 0.0, 1.0), vec3f(corner, 0.0), vec3f(0.0, 0.0, 1.0), vec4f(0.0));
}
// the dock in their shadow: darker by the sun's share of the light on it
@fragment fn fs_floor(f: V) -> @location(0) vec4f {
    let up = vec3f(0.0, 0.0, 1.0);
    let lum = vec3f(0.2126, 0.7152, 0.0722);
    let share = dot(light(up, 0.0), lum) / max(dot(light(up, 1.0), lum), 1e-4);
    let dark = 1.0 - pow(share, 1.0 / 2.2);
    return vec4f(0.0, 0.0, 0.0, hidden(f.w, 0.5) * dark * (1.0 - g.sun_e.w) * p.map.w);
}
