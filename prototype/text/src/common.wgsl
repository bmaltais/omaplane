// Lighting and shadows of the look prototype's "everyday" level (look/src/simple.wgsl), in the same units
// (1 unit = 60 px here). Differences: no grid (under 16 elements), no slab, and the light is divided by
// the light on a flat unshadowed face, so that such a face shows its token colour exactly.
const PI = 3.14159265;
const F0 = 0.04;
const UNIT = 60.0;

struct G {
    view_proj: mat4x4f,
    viewport: vec4f, // w, h, night, coverage gamma
    eye: vec4f,      // direction to the viewer; w: number of elements
    sun: vec4f,      // to the light; w: penumbra per unit of height
    sun_e: vec4f,
    area: vec4f,
    area_e: vec4f,
    sky: vec4f,
}
// rect: centre, half size (px). rz: corner radius, z0, z1 (px). id: kind (0 card, 1 well, 4 solid), object
struct Elem { rect: vec4f, rz: vec4f, id: vec4u }
@group(0) @binding(0) var<uniform> g: G;
@group(0) @binding(1) var<uniform> elems: array<Elem, 16>;

fn hex(v: u32) -> vec3f { return vec3f(f32((v >> 16u) & 255u), f32((v >> 8u) & 255u), f32(v & 255u)) / 255.0; }
// neumorphism-ui tokens (as in simple.wgsl). rgb in sRGB, a = opacity.
// 0 ink, 1 mute, 2 accent text, 3 current row, 4 pointed-at row, 5 line, 6 accent fill, 7 outline,
// 8 text selection, 9 canvas, 10 raised, 11 sunken, 12 knob
fn token(i: u32) -> vec4f {
    var day = array<vec4f, 13>(
        vec4f(hex(0x1f242bu), 1.0), vec4f(hex(0x566070u), 1.0), vec4f(hex(0xa93a0au), 1.0), vec4f(hex(0xff6a2bu), 0.17),
        vec4f(hex(0x1f242bu), 0.05), vec4f(hex(0xa9b4c4u), 0.8), vec4f(hex(0xff6a2bu), 1.0), vec4f(hex(0xa9b4c4u), 1.0),
        vec4f(hex(0xff6a2bu), 0.35), vec4f(hex(0xe3e7edu), 1.0), vec4f(hex(0xeceff3u), 1.0), vec4f(hex(0xe3e7edu), 1.0),
        vec4f(hex(0xf2f4f8u), 1.0));
    var night = array<vec4f, 13>(
        vec4f(hex(0xeceff4u), 1.0), vec4f(hex(0x9aa3b2u), 1.0), vec4f(hex(0xff9a66u), 1.0), vec4f(hex(0xff7a3du), 0.22),
        vec4f(hex(0xeceff4u), 0.05), vec4f(hex(0x4a515eu), 0.9), vec4f(hex(0xff7a3du), 1.0), vec4f(hex(0x4a515eu), 1.0),
        vec4f(hex(0xff7a3du), 0.4), vec4f(hex(0x1f2329u), 1.0), vec4f(hex(0x282c34u), 1.0), vec4f(hex(0x1f2329u), 1.0),
        vec4f(hex(0x454c58u), 1.0));
    if g.viewport.z > 0.5 { return night[i]; }
    return day[i];
}
fn sd(p: vec2f, half: vec2f, r: f32) -> f32 {
    let q = abs(p) - half + r;
    return length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - r;
}
fn cov(d: f32, s: f32) -> f32 { return 1.0 - smoothstep(-s, s, d); }
fn srgb(c: vec3f) -> vec3f { return select(1.055 * pow(c, vec3f(1.0 / 2.4)) - 0.055, c * 12.92, c <= vec3f(0.0031308)); }
fn unsrgb(c: vec3f) -> vec3f { return select(pow((c + 0.055) / 1.055, vec3f(2.4)), c / 12.92, c <= vec3f(0.04045)); }
fn dither(px: vec2f) -> f32 { return (fract(52.9829189 * fract(dot(px, vec2f(0.06711056, 0.00583715)))) - 0.5) / 255.0; }

struct Occ { sun: f32, ao: f32 }
fn fade(d: f32) -> f32 { return 1.0 - smoothstep(0.35, 0.65, d); }
fn shift(dz: f32) -> vec2f { return g.sun.xy / g.sun.z * dz; }
fn soft(dz: f32) -> f32 { return 0.02 + dz * g.sun.w; }

// p in px
fn occlude(p_px: vec3f, self_obj: u32) -> Occ {
    var o = Occ(1.0, 1.0);
    let p = p_px / UNIT;
    let n = u32(g.eye.w);
    for (var i = 0u; i < n; i++) {
        let e = elems[i];
        if e.id.y == self_obj { continue; }
        let kind = e.id.x;
        let half = e.rect.zw / UNIT;
        let r = e.rz.x / UNIT; let z0 = e.rz.y / UNIT; let z1 = e.rz.z / UNIT;
        let at = p.xy - e.rect.xy / UNIT;
        let d = sd(at, half, r);
        let dz = z1 - p.z;
        if kind == 0u {
            let outside = smoothstep(-0.06, 0.02, d);
            if outside > 0.0 && dz > 0.015 {
                o.sun *= 1.0 - outside * cov(sd(at + shift(dz), half, r), soft(dz));
                o.ao *= 1.0 - outside * 0.34 * exp(-max(d, 0.0) / (dz * 1.3)) * fade(d) * saturate(dz / 0.2);
            }
        } else if kind == 1u {
            let inside = 1.0 - smoothstep(-0.01, 0.03, d);
            if inside > 0.0 && dz > 0.012 {
                o.sun *= 1.0 - inside * (1.0 - cov(sd(at + shift(dz), half, r), soft(dz)));
                o.ao *= 1.0 - inside * 0.34 * exp(min(d, 0.0) / (dz * 1.4)) * saturate(dz / 0.12);
            }
        } else if dz > 0.015 {
            var c = cov(sd(at + shift(dz), half, r), soft(dz));
            let dm = 0.5 * (max(z0, p.z) + z1) - p.z;
            c = max(c, cov(sd(at + shift(dm), half, r), soft(dm)));
            o.sun *= 1.0 - c * saturate(dz / 0.06);
            let near = exp(-max(d, 0.0) / (dz * 0.7));
            o.ao *= 1.0 - 0.34 * near * fade(d) * saturate(dz / 0.15) * saturate((p.z - z0 + 0.25) / 0.25);
        }
    }
    return o;
}
fn ggx(n: vec3f, v: vec3f, l: vec3f, a: f32) -> f32 {
    let h = normalize(v + l);
    let nl = max(dot(n, l), 0.0); let nv = max(dot(n, v), 1e-3); let nh = max(dot(n, h), 0.0); let lh = max(dot(l, h), 0.0);
    let a2 = a * a; let d = nh * nh * (a2 - 1.0) + 1.0;
    let vis = 0.5 / (nl * sqrt(nv * nv * (1.0 - a2) + a2) + nv * sqrt(nl * nl * (1.0 - a2) + a2) + 1e-5);
    return a2 / (PI * d * d) * vis * (F0 + (1.0 - F0) * pow(max(1.0 - lh, 0.0), 5.0)) * nl;
}
fn light(n: vec3f, o: Occ) -> vec3f {
    let sun = g.sun_e.rgb * max(dot(n, g.sun.xyz), 0.0) * o.sun;
    let area = g.area_e.rgb * max(dot(n, g.area.xyz), 0.0) * mix(1.0, o.ao, 0.6);
    let amb = g.sky.rgb * PI * mix(0.62, 1.0, 0.5 + 0.5 * n.z) * mix(1.2, 1.08, g.viewport.z) * o.ao;
    return sun + area + amb;
}
// albedo in sRGB, result in sRGB
fn lit(albedo: vec3f, n: vec3f, p: vec3f, self_obj: u32) -> vec3f {
    let o = occlude(p, self_obj);
    let up = vec3f(0.0, 0.0, 1.0);
    var c = unsrgb(albedo) * light(n, o) / light(up, Occ(1.0, 1.0));
    let v = g.eye.xyz;
    let glint = g.sun_e.rgb * (o.sun * ggx(n, v, g.sun.xyz, 0.3) - ggx(up, v, g.sun.xyz, 0.3));
    c += max(glint, vec3f(0.0)) * 0.6;
    return srgb(clamp(c, vec3f(0.0), vec3f(1.0)));
}
