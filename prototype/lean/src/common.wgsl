// Lighting and shadows of the look prototype's "everyday" level (look/src/simple.wgsl), in units of 60 px,
// for elements that lie on surfaces at different angles. A point is taken to the world, then into each
// surface's own frame, and that surface's elements are tested there with the sun as seen from it.
// The light is divided by that on a flat unshadowed level face, so such a face shows its token colour.
const PI = 3.14159265;
const F0 = 0.04;
const UNIT = 60.0;

struct G {
    viewport: vec4f, // w, h, night, coverage gamma
    eye: vec4f,      // direction to the viewer; w: number of surfaces
    sun: vec4f,      // to the light, over a level surface; w: penumbra per unit of height there
    sun_e: vec4f,
    area: vec4f,
    area_e: vec4f,
    sky: vec4f,
    tube: vec4f,     // colour of the light tubes, linear; w: how strongly they light
    tube_at: vec4f,  // u of its first end, v, h, and how much of the other light gives way to it
}
// rect: centre, half size. rz: corner radius, z0, z1, crease strength (px). id: kind, object
struct Elem { rect: vec4f, rz: vec4f, id: vec4u }
struct Surf {
    m: mat4x4f,      // local to clip
    origin: vec4f,   // of the surface in the world; w: its angle
    p: vec4f,        // angle by which the lights turn with it, highest element, width and length of its panel
    bounds: vec4f,   // of its elements
    ids: vec4u,      // first element, count, object of its console, 1: a wedge under it + 2: a light tube on it
}
@group(0) @binding(0) var<uniform> g: G;
@group(0) @binding(1) var<storage, read> elems: array<Elem>;
@group(0) @binding(8) var<storage, read> surfs: array<Surf>;

fn hex(v: u32) -> vec3f { return vec3f(f32((v >> 16u) & 255u), f32((v >> 8u) & 255u), f32(v & 255u)) / 255.0; }
// neumorphism-ui tokens. rgb in sRGB, a = opacity.
// 0 ink, 1 mute, 2 accent text, 3 -, 4 pointed at, 5 line, 6 accent fill, 7 outline,
// 8 -, 9 canvas, 10 raised, 11 sunken, 12 knob, 13 ink on the accent fill
fn token(i: u32) -> vec4f {
    var day = array<vec4f, 14>(
        vec4f(hex(0x1f242bu), 1.0), vec4f(hex(0x566070u), 1.0), vec4f(hex(0xa93a0au), 1.0), vec4f(0.0),
        vec4f(hex(0x1f242bu), 0.05), vec4f(hex(0xa9b4c4u), 0.8), vec4f(hex(0xff6a2bu), 1.0), vec4f(hex(0xa9b4c4u), 1.0),
        vec4f(0.0), vec4f(hex(0xe3e7edu), 1.0), vec4f(hex(0xeceff3u), 1.0), vec4f(hex(0xe3e7edu), 1.0),
        vec4f(hex(0xf2f4f8u), 1.0), vec4f(hex(0x14181eu), 1.0));
    var night = array<vec4f, 14>(
        vec4f(hex(0xeceff4u), 1.0), vec4f(hex(0x9aa3b2u), 1.0), vec4f(hex(0xff9a66u), 1.0), vec4f(0.0),
        vec4f(hex(0xeceff4u), 0.05), vec4f(hex(0x4a515eu), 0.9), vec4f(hex(0xff7a3du), 1.0), vec4f(hex(0x4a515eu), 1.0),
        vec4f(0.0), vec4f(hex(0x1f2329u), 1.0), vec4f(hex(0x282c34u), 1.0), vec4f(hex(0x1f2329u), 1.0),
        vec4f(hex(0x454c58u), 1.0), vec4f(hex(0x14181eu), 1.0));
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
// turns about the horizontal axis: a surface at angle `a` to the world
fn rot(v: vec3f, a: f32) -> vec3f {
    let c = cos(a); let s = sin(a);
    return vec3f(v.x, v.y * c + v.z * s, v.z * c - v.y * s);
}

struct Occ { sun: f32, ao: f32 }
fn fade(d: f32) -> f32 { return 1.0 - smoothstep(0.35, 0.65, d); }
// sideways shift of the sun ray per unit of height; `l` is the sun in the surface's frame
fn slant(l: vec3f) -> vec2f { return l.xy / max(l.z, 0.05); }
// penumbra half width at height dz: it grows with the distance along the ray, which is longer for a low sun
fn soft(dz: f32, l: vec3f) -> f32 { return 0.02 + dz * g.sun.w * g.sun.z / max(l.z, 0.05); }

// The wedge under a leaning panel, in the panel's frame: how much of the sun it hides from q. A convex body
// of five planes and a sixth that bevels the sharp edge at the hinge (without it the soft edge spikes there);
// the ray's least distance outside it is where two planes' distances cross.
fn wedge(q: vec3f, l: vec3f, t: Surf) -> f32 {
    let w = t.p.z; let len = t.p.w;
    if (q.x < -48.0 && l.x <= 0.0) || (q.x > w + 3.0 * len && l.x <= 0.0) { return 0.0; }
    let s = sin(t.origin.w); let c = cos(t.origin.w);
    var n = array<vec3f, 6>(vec3f(-1.0, 0.0, 0.0), vec3f(1.0, 0.0, 0.0), vec3f(0.0, 0.0, 1.0), vec3f(0.0, s, -c), vec3f(0.0, -c, -s), vec3f(0.0, c, s));
    var k = array<f32, 6>(0.0, w, 0.0, len * s, 0.0, len * c);
    var a: array<f32, 6>;
    var b: array<f32, 6>;
    var best = -1e9;
    for (var i = 0; i < 6; i++) {
        a[i] = dot(n[i], l);
        b[i] = dot(n[i], q) - k[i];
        best = max(best, b[i]);
    }
    var at = 0.0;
    for (var i = 0; i < 6; i++) {
        if a[i] >= 0.0 { continue; }
        for (var j = 0; j < 6; j++) {
            if a[j] <= 0.0 { continue; }
            let x = (b[j] - b[i]) / (a[i] - a[j]);
            if x <= 0.0 { continue; }
            var f = -1e9;
            for (var m = 0; m < 6; m++) { f = max(f, b[m] + a[m] * x); }
            if f < best { best = f; at = x; }
        }
    }
    // the penumbra is held to 24 px: the planes' distance is mitred at corners, and a wider one grows lobes there
    return cov(best, min(1.2 + at * g.sun.w * g.sun.z, 24.0));
}

// p_px in surface s
fn occlude(s: u32, p_px: vec3f, self_obj: u32) -> Occ {
    var o = Occ(1.0, 1.0);
    let me = surfs[s];
    let world = me.origin.xyz + rot(p_px, me.origin.w);
    let count = u32(g.eye.w);
    for (var t = 0u; t < count; t++) {
        let sf = surfs[t];
        let q_px = rot(world - sf.origin.xyz, -sf.origin.w);
        if (sf.ids.w & 1u) != 0u && self_obj != sf.ids.z { o.sun *= 1.0 - wedge(q_px, rot(g.sun.xyz, me.p.x - sf.origin.w), sf); }
        if sf.ids.y == 0u { continue; }
        // an element's shadow has the sun of the surface it stands on, wherever it falls, so that one
        // crossing the crease goes on unbroken
        let l = rot(g.sun.xyz, sf.p.x - sf.origin.w);
        // nothing of this surface reaches further than its highest element's shadow and contact
        let reach = max(sf.p.y - q_px.z, 0.0) * (length(slant(l)) + 0.6) + 48.0;
        if any(q_px.xy < sf.bounds.xy - reach) || any(q_px.xy > sf.bounds.zw + reach) { continue; }
        let p = q_px / UNIT;
        for (var i = sf.ids.x; i < sf.ids.x + sf.ids.y; i++) {
            let e = elems[i];
            let kind = e.id.x;
            if e.id.y == self_obj && kind != 5u { continue; }
            let half = e.rect.zw / UNIT;
            let r = e.rz.x / UNIT; let z0 = e.rz.y / UNIT; let z1 = e.rz.z / UNIT;
            let at = p.xy - e.rect.xy / UNIT;
            let d = sd(at, half, r);
            let dz = z1 - p.z;
            if kind == 0u {
                let outside = smoothstep(-0.06, 0.02, d);
                if outside > 0.0 && dz > 0.015 {
                    o.sun *= 1.0 - outside * cov(sd(at + slant(l) * dz, half, r), soft(dz, l));
                    o.ao *= 1.0 - outside * 0.34 * exp(-max(d, 0.0) / (dz * 1.3)) * fade(d) * saturate(dz / 0.2);
                }
            } else if kind == 1u {
                // a well darkens only what is in it
                if t != s { continue; }
                let inside = 1.0 - smoothstep(-0.01, 0.03, d);
                if inside > 0.0 && dz > 0.012 {
                    o.sun *= 1.0 - inside * (1.0 - cov(sd(at + slant(l) * dz, half, r), soft(dz, l)));
                    o.ao *= 1.0 - inside * 0.34 * exp(min(d, 0.0) / (dz * 1.4)) * saturate(dz / 0.12);
                }
            } else if kind == 5u {
                // the crease where the leaning panel meets the level one
                if t == s {
                    let along = 1.0 - smoothstep(-0.1, 0.05, abs(at.x) - half.x);
                    o.ao *= 1.0 - e.rz.w * along * exp(-abs(at.y) / 0.25);
                }
            } else if dz > 0.015 {
                // swept footprint: the nearest point of the sweep, so that long shadows of small things stay whole
                let sl = slant(l);
                let h = clamp(-dot(at, sl) / max(dot(sl, sl), 1e-4), max(z0 - p.z, 0.0), dz);
                var c = cov(sd(at + sl * h, half, r), soft(h, l));
                c = max(c, cov(sd(at + sl * dz, half, r), soft(dz, l)));
                o.sun *= 1.0 - c * saturate(dz / 0.06);
                let near = exp(-max(d, 0.0) / (dz * 0.7));
                o.ao *= 1.0 - 0.34 * near * fade(d) * saturate(dz / 0.15) * saturate((p.z - z0 + 0.25) / 0.25);
            }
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
// n in the frame of the light rig
fn light(n: vec3f, o: Occ) -> vec3f {
    let sun = g.sun_e.rgb * max(dot(n, g.sun.xyz), 0.0) * o.sun;
    let area = g.area_e.rgb * max(dot(n, g.area.xyz), 0.0) * mix(1.0, o.ao, 0.6);
    let amb = g.sky.rgb * PI * mix(0.62, 1.0, 0.5 + 0.5 * n.z) * mix(1.2, 1.08, g.viewport.z) * o.ao;
    return sun + area + amb;
}

// The light tubes: a line light, taken at its nearest point. Returns how much light reaches (x) and the
// highlight on a turned edge (y). It casts no shadows; contact darkening stands in for them.
fn tubes(s: u32, n: vec3f, p: vec3f, v: vec3f) -> vec2f {
    var out = vec2f(0.0);
    if g.tube.w <= 0.0 { return out; }
    let me = surfs[s];
    let world = me.origin.xyz + rot(p, me.origin.w);
    let count = u32(g.eye.w);
    for (var t = 0u; t < count; t++) {
        let sf = surfs[t];
        if (sf.ids.w & 2u) == 0u { continue; }
        let q = rot(world - sf.origin.xyz, -sf.origin.w);
        let near = vec3f(clamp(q.x, g.tube_at.x, sf.p.z - g.tube_at.x), g.tube_at.y, g.tube_at.z);
        let to = near - q;
        let dist = length(to);
        // a panel does not light what is behind it
        let front = saturate((q.z + 8.0) / 6.0);
        let reach = 1.0 / (1.0 + pow(dist / 120.0, 2.0));
        if reach * front < 0.004 { continue; }
        let nt = rot(n, me.origin.w - sf.origin.w);
        let l = to / max(dist, 1e-3);
        out.x += saturate((dot(nt, l) + 0.25) / 1.25) * reach * front;
        out.y += ggx(nt, rot(v, me.origin.w - sf.origin.w), l, 0.35) * reach * front;
    }
    return out;
}

// albedo in sRGB, result in sRGB; n and p in surface s
fn lit(albedo: vec3f, n: vec3f, p: vec3f, self_obj: u32, s: u32) -> vec3f {
    let o = occlude(s, p, self_obj);
    let me = surfs[s];
    // true light: the normal as it is in the world. Evened: as on a level surface. Between: part way.
    let nr = rot(n, me.origin.w - me.p.x);
    let up = vec3f(0.0, 0.0, 1.0);
    let base = unsrgb(albedo);
    var c = base * light(nr, o) / light(up, Occ(1.0, 1.0));
    let v = rot(g.eye.xyz, -me.p.x);
    let glint = g.sun_e.rgb * (o.sun * ggx(nr, v, g.sun.xyz, 0.3) - ggx(up, v, g.sun.xyz, 0.3));
    c += max(glint, vec3f(0.0)) * 0.6;
    let neon = tubes(s, n, p, rot(g.eye.xyz, -me.origin.w)) * mix(1.0, o.ao, 0.8);
    let f = min(neon.x, 1.0);
    c = c * (1.0 - g.tube_at.w * f) + g.tube.rgb * (base * f * g.tube.w + neon.y * 0.02 * min(g.tube.w, 1.0));
    return srgb(clamp(c, vec3f(0.0), vec3f(1.0)));
}
