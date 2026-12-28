// Lighting and shadows, in units of 60 px. A point is taken to the world, then into each sheet's own frame,
// and that sheet's elements near it (a grid of tiles) are tested with the sun as seen from it. The light is
// divided by that on a flat unshadowed level face, so such a face shows its token colour at any setting.
const PI = 3.14159265;
const UNIT = 60.0;

struct G {
    viewport: vec4f, // w, h, night, coverage gamma
    eye: vec4f,      // direction to the viewer; w: number of sheets
    sun: vec4f,      // to the sun, over a level face; w: penumbra per unit of height there
    sun_e: vec4f,
    fill: vec4f,     // to the fill light, which casts no shadow
    fill_e: vec4f,
    sky: vec4f,      // w: sky light on a face turned away
    mat: vec4f,      // roughness, highlight gain, contact strength, contact reach
    amb: vec4f,      // sky gain, contact share on the fill light, F0
    gloss: vec4f,    // glass: highlight, its angular radius, halo, share on the far side
    edge: vec4f,     // glass: rim, tint, how much more at the rim, caustic
    seat: vec4f,     // glass: the dark line inside the rim, the second mirroring, the highlight's stretch
    tint: vec4f,     // glass: its colour
    velvet: vec4f,   // glow, falloff, nap, px per grain
    pile: vec4f,     // velvet: how far its glow is towards white
    palette: array<vec4f, 32>,
}
// rect: centre, half size. rz: corner radius, z0, z1, how far round it its face is cut away (< -1000: not).
// id: kind, object, own fade (1/16 px), level of the face it is cut in (1/16 px, signed)
struct Elem { rect: vec4f, rz: vec4f, id: vec4u }
struct Surf {
    m: mat4x4f,      // local to clip
    origin: vec4f,   // of the sheet in the world; w: its angle
    p: vec4f,        // angle by which the lights turn with it, 0, width and length of a leaning panel
    grid: vec4f,     // x0, y0, tile size, tiles across
    ids: vec4u,      // tiles down, first tile, object of its console, 1: a wedge under it
}
@group(0) @binding(0) var<uniform> g: G;
@group(0) @binding(1) var<storage, read> elems: array<Elem>;
@group(0) @binding(8) var<storage, read> surfs: array<Surf>;
@group(0) @binding(9) var<storage, read> cells: array<vec2u>;
@group(0) @binding(10) var<storage, read> near: array<u32>;
// a glass cover. rect: centre, half size. k: corner radius, width of the curved rim, bend at the rim, dome
struct Cover { rect: vec4f, k: vec4f }
@group(0) @binding(11) var<storage, read> covers: array<Cover>;

fn token(i: u32) -> vec4f { return g.palette[i]; }
fn sd(p: vec2f, half: vec2f, r: f32) -> f32 {
    let q = abs(p) - half + r;
    return length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - r;
}
// the direction out of a rounded box at p
fn outward(p: vec2f, half: vec2f, r: f32) -> vec2f {
    let q = abs(p) - half + r;
    var n = max(q, vec2f(0.0));
    if max(q.x, q.y) <= 0.0 { n = vec2f(f32(q.x > q.y), f32(q.x <= q.y)); }
    return normalize(n) * sign(p + vec2f(1e-6));
}
fn cov(d: f32, s: f32) -> f32 { return 1.0 - smoothstep(-s, s, d); }
fn srgb(c: vec3f) -> vec3f { return select(1.055 * pow(c, vec3f(1.0 / 2.4)) - 0.055, c * 12.92, c <= vec3f(0.0031308)); }
fn unsrgb(c: vec3f) -> vec3f { return select(pow((c + 0.055) / 1.055, vec3f(2.4)), c / 12.92, c <= vec3f(0.04045)); }
fn dither(px: vec2f) -> f32 { return (fract(52.9829189 * fract(dot(px, vec2f(0.06711056, 0.00583715)))) - 0.5) / 255.0; }
// turns about the horizontal axis: a sheet at angle `a` to the world
fn rot(v: vec3f, a: f32) -> vec3f {
    let c = cos(a); let s = sin(a);
    return vec3f(v.x, v.y * c + v.z * s, v.z * c - v.y * s);
}
// the elements near (x, y) of sheet t: start and count in `near`
fn tile(t: u32, q: vec2f) -> vec2u {
    let sf = surfs[t];
    let c = floor((q - sf.grid.xy) / sf.grid.z);
    if any(c < vec2f(0.0)) || c.x >= sf.grid.w || c.y >= f32(sf.ids.x) { return vec2u(0u); }
    return cells[sf.ids.y + u32(c.y) * u32(sf.grid.w) + u32(c.x)];
}

// Where the eye really looks when it looks at q through cover number i (0: none): a convex rim magnifies, so
// further in. Zero outside the cover and in its flat middle.
fn bent(i: u32, q: vec2f) -> vec2f {
    if i == 0u { return q; }
    let c = covers[i - 1u];
    let at = q - c.rect.xy;
    let s = -sd(at, c.rect.zw, c.k.x);
    if s <= 0.0 || s >= c.k.y { return q; }
    let t = 1.0 - s / c.k.y;
    // the direction out turns evenly round corners at least as wide as the rim, so nothing creases
    return q - outward(at, c.rect.zw, max(c.k.x, c.k.y)) * c.k.z * t * t;
}

struct Occ { sun: f32, ao: f32 }
fn fade(d: f32) -> f32 { return 1.0 - smoothstep(0.35 * g.mat.w, 0.65 * g.mat.w, d); }
// sideways shift of the sun ray per unit of height; `l` is the sun in the sheet's frame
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

// p_px in sheet s
fn occlude(s: u32, p_px: vec3f, self_obj: u32) -> Occ {
    var o = Occ(1.0, 1.0);
    let me = surfs[s];
    let world = me.origin.xyz + rot(p_px, me.origin.w);
    let count = u32(g.eye.w);
    for (var t = 0u; t < count; t++) {
        let sf = surfs[t];
        let q_px = rot(world - sf.origin.xyz, -sf.origin.w);
        if t != s && (sf.ids.w & 1u) != 0u && self_obj != sf.ids.z { o.sun *= 1.0 - wedge(q_px, rot(g.sun.xyz, me.p.x - sf.origin.w), sf); }
        let span = tile(t, q_px.xy);
        if span.y == 0u { continue; }
        // an element's shadow has the sun of the sheet it stands on, wherever it falls, so that one
        // crossing the crease goes on unbroken
        let l = rot(g.sun.xyz, sf.p.x - sf.origin.w);
        let sl = slant(l);
        let p = q_px / UNIT;
        for (var k = span.x; k < span.x + span.y; k++) {
            let e = elems[near[k]];
            let kind = e.id.x;
            let half = e.rect.zw / UNIT;
            let r = e.rz.x / UNIT; let z0 = e.rz.y / UNIT; let z1 = e.rz.z / UNIT;
            let at = p.xy - e.rect.xy / UNIT;
            let d = sd(at, half, r);
            let dz = z1 - p.z;
            if kind == 1u {
                // a well darkens only what is in it
                if t != s || e.id.y == self_obj { continue; }
                let inside = 1.0 - smoothstep(-0.01, 0.03, d);
                if inside > 0.0 && dz > 0.004 && p.z > z0 - 0.02 {
                    let w = inside * saturate(dz / 0.03);
                    o.sun *= 1.0 - w * (1.0 - cov(sd(at + sl * dz, half, r), soft(dz, l)));
                    o.ao *= 1.0 - w * g.mat.z * exp(min(d, 0.0) / (dz * 1.4 * g.mat.w)) * saturate(dz / 0.12);
                }
            } else if kind == 5u {
                // the crease where the leaning panel meets the level one
                if t == s {
                    let along = 1.0 - smoothstep(-0.1, 0.05, abs(at.x) - half.x);
                    o.ao *= 1.0 - e.rz.w * along * exp(-abs(at.y) / 0.25);
                }
            } else if dz > 0.004 {
                // A solid from z0 to z1. Within its height only what is outside it is darkened, and its own
                // turned edge takes the shadow by degrees, so that a fillet meets the face without a line.
                var w = saturate(dz / 0.06);
                if p.z > z0 - 0.02 {
                    if e.id.y == self_obj {
                        // its own side turned from the sun is shaded by degrees, its side turned to it not at all
                        let turned = smoothstep(-0.3, 0.3, dot(outward(at, half, r), normalize(sl + vec2f(1e-5, 0.0))));
                        let by = max(f32(e.id.z) / 16.0, 0.5) / UNIT;
                        w *= (1.0 - turned) * smoothstep(-by, 0.5 / UNIT, d);
                    } else {
                        w *= smoothstep(-0.5 / UNIT, 0.5 / UNIT, d);
                    }
                }
                if w <= 0.0 { continue; }
                // swept footprint: the nearest point of the sweep, so that long shadows of small things stay whole
                let h = clamp(-dot(at, sl) / max(dot(sl, sl), 1e-4), max(z0 - p.z, 0.0), dz);
                var c = cov(sd(at + sl * h, half, r), soft(h, l));
                c = max(c, cov(sd(at + sl * dz, half, r), soft(dz, l)));
                o.sun *= 1.0 - c * w;
                let close = exp(-max(d, 0.0) / (dz * 0.7 * g.mat.w));
                o.ao *= 1.0 - w * g.mat.z * close * fade(d) * saturate(dz / 0.15) * saturate((p.z - z0 + 0.25) / 0.25);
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
    return a2 / (PI * d * d) * vis * (g.amb.z + (1.0 - g.amb.z) * pow(max(1.0 - lh, 0.0), 5.0)) * nl;
}
// n in the frame of the light rig
fn light(n: vec3f, o: Occ) -> vec3f {
    let sun = g.sun_e.rgb * max(dot(n, g.sun.xyz), 0.0) * o.sun;
    let fill = g.fill_e.rgb * max(dot(n, g.fill.xyz), 0.0) * mix(1.0, o.ao, g.amb.y);
    let amb = g.sky.rgb * PI * mix(g.sky.w, 1.0, 0.5 + 0.5 * n.z) * g.amb.x * o.ao;
    return sun + fill + amb;
}

// albedo in sRGB, result in sRGB; n and p in sheet s
fn lit(albedo: vec3f, n: vec3f, p: vec3f, self_obj: u32, s: u32) -> vec3f {
    let o = occlude(s, p, self_obj);
    let me = surfs[s];
    // true light: the normal as it is in the world. Evened: as on a level sheet. Between: part way.
    let nr = rot(n, me.origin.w - me.p.x);
    let up = vec3f(0.0, 0.0, 1.0);
    var c = unsrgb(albedo) * light(nr, o) / light(up, Occ(1.0, 1.0));
    let v = rot(g.eye.xyz, -me.p.x);
    let a = max(g.mat.x * g.mat.x, 0.02);
    let glint = g.sun_e.rgb * (o.sun * ggx(nr, v, g.sun.xyz, a) - ggx(up, v, g.sun.xyz, a));
    c += max(glint, vec3f(0.0)) * g.mat.y;
    return srgb(clamp(c, vec3f(0.0), vec3f(1.0)));
}
