// Blood's own copy of ../values' common.wgsl: the shadow between objects is sun.wgsl's (`sun_through`).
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
    glow: vec4f,     // the glow style: strength, width in px for a part 6 px high
    glow_rgb: vec4f,
    line: vec4f,     // the edge line round raised parts, with its strength
    palette: array<vec4f, 39>,
}
// rect: centre, half size. rz: corner radius, z0, z1, how far round it its face is cut away (< -1000: not).
// id: kind, object, own fade (1/16 px), level of the face it is cut in (1/16 px, signed)
struct Elem { rect: vec4f, rz: vec4f, id: vec4u }
struct Surf {
    m: mat4x4f,      // local to clip
    origin: vec4f,   // of the sheet in the world; w: its angle
    p: vec4f,        // angle by which the lights turn with it, 1: over everything, width and length of a leaning panel
    grid: vec4f,     // x0, y0, tile size, tiles across
    ids: vec4u,      // tiles down, first tile, object of its console, 1: a wedge under it
    desk: vec4f,     // of that wedge's desk: corner radius, height of the canvas, depth of its level panel, how high it floats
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
// A menu's surface lies over everything, whatever its height: its depths keep their order above all others.
fn lift(c: vec4f, s: u32) -> vec4f {
    if surfs[s].p.y < 0.5 { return c; }
    return vec4f(c.xy, 0.9 * c.w + 0.1 * c.z, c.w);
}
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
// the distance to element e's footprint, at `at` from its middle, in units: a rounded box, or (kind 7) part of
// a ring: rect.z the outer radius, rz.x the inner one, id.zw its middle angle and half angle
fn foot(e: Elem, at: vec2f) -> f32 {
    if e.id.x != 7u { return sd(at, e.rect.zw / UNIT, e.rz.x / UNIT); }
    let mid = f32(e.id.z) * 1e-4;
    let half = f32(e.id.w) * 1e-4;
    let len = length(at);
    let radial = max(e.rz.x / UNIT - len, len - e.rect.z / UNIT);
    if half > PI - 0.002 { return radial; }
    let c = cos(mid); let s = sin(mid);
    let q = vec2f(at.x * c + at.y * s, abs(at.y * c - at.x * s));
    let edge = vec2f(cos(half), sin(half));
    let off = length(q - edge * max(dot(q, edge), 0.0));
    return max(radial, select(-off, off, atan2(q.y, q.x) > half));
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

// glow: what is left dark of the style's glow (1 none, 0 all of it); line: the edge line's coverage;
// words: the colour token of the lettering that lies here, how much it counts (0: none does), and whether a
// wash (the pointer's tint, a glass cover's) may lie over it
struct Occ { sun: f32, ao: f32, glow: f32, line: f32, words: vec3f }
const OPEN = Occ(1.0, 1.0, 1.0, 0.0, vec3f(0.0));
const LUMA = vec3f(0.2126, 0.7152, 0.0722);
fn luma(c: vec3f) -> f32 { return dot(unsrgb(c), LUMA); }
// The luminance that a ground must have for it to be `y` once the pointer's tint lies over it (mixed in
// sRGB, as the tint is).
fn unwashed(y: f32) -> f32 {
    let t = token(4u);
    let v = (srgb(vec3f(y)).x - t.a * dot(t.rgb, LUMA)) / (1.0 - t.a);
    return unsrgb(vec3f(saturate(v))).x;
}
// How much lettering lies at q (px) of sheet s: 1 on it, 0 a few px away.
fn words_at(s: u32, q: vec2f) -> f32 {
    var w = 0.0;
    let span = tile(s, q);
    for (var k = span.x; k < span.x + span.y; k++) {
        let e = elems[near[k]];
        if e.id.x == 8u { w = max(w, 1.0 - smoothstep(0.0, 6.0, sd(q - e.rect.xy, e.rect.zw, e.rz.x))); }
    }
    return w;
}
// The ground under words may go towards their colour only as far as leaves them a contrast of 4.5, whatever
// shades, lights or glows there. A level face in plain light shows its token and is never changed, and words
// that have no 4.5 by design (a disabled control) get nothing.
fn readable(c: vec3f, albedo: vec3f, words: vec3f) -> vec3f {
    if words.y <= 0.0 { return c; }
    let ink = luma(token(u32(words.x)).rgb);
    let own = luma(albedo);
    let has = (max(ink, own) + 0.05) / (min(ink, own) + 0.05);
    if has < 4.5 { return c; }
    let need = min(has, 4.65);
    var lin = unsrgb(c);
    let y = dot(lin, LUMA);
    if ink > own {
        var top = (ink + 0.05) / need - 0.05;
        // under a wash the ground is held as much further back as the wash brings it on
        if words.z > 0.0 { top = max(unwashed(top), own); }
        if y > top { lin *= top / y; }
    } else {
        var bottom = need * (ink + 0.05) - 0.05;
        if words.z > 0.0 { bottom = min(unwashed(bottom), own); }
        if y < bottom { lin += (vec3f(1.0) - lin) * ((bottom - y) / max(1.0 - y, 1e-5)); }
    }
    return mix(c, srgb(lin), words.y);
}
// The bit of an object number that says it is a raised part: a recess's glow lies under it, not on it.
const RAISED_BIT = 65536u;
// The style's glow and edge line at one element of this sheet (not light: a look). A raised thing's shape,
// moved towards the light and blurred, glows round it; a recess's mouth moved that way leaves a glow inside
// it on the far side. Both reach further the higher or deeper the thing is, and are none at no height.
// `at`, `d`: from the element's middle and its outline, in units; `toward`: the light's way in the plane.
fn halo(e: Elem, at: vec2f, d: f32, z: f32, self_obj: u32, toward: vec2f) -> vec2f {
    let half = e.rect.zw / UNIT;
    let r = e.rz.x / UNIT;
    let z0 = e.rz.y; let z1 = e.rz.z;
    let px = 1.0 / UNIT;
    if e.id.x == 4u || e.id.x == 6u || e.id.x == 7u {
        // on what it stands on and lower, and a groove's depth above that
        let high = z1 - z0;
        let here = 1.0 - smoothstep(3.5, 4.5, z * UNIT - z0);
        let out = smoothstep(-0.5 * px, 0.5 * px, d);
        if high <= 0.5 || here * out <= 0.0 { return vec2f(0.0); }
        let reach = g.glow.y * clamp(high / 6.0, 0.4, 2.0) * px;
        let c = cov(foot(e, at - toward * 0.45 * reach), 0.55 * reach + 0.5 * px);
        let line = 1.0 - smoothstep(0.5 * px, 1.5 * px, d);
        return vec2f(c, line) * out * here * smoothstep(0.5, 2.0, high);
    }
    if e.id.x == 1u {
        let deep = z1 - z0;
        if deep <= 0.5 || (self_obj & RAISED_BIT) != 0u { return vec2f(0.0); }
        // the mouth is wider than the outline by the lip
        let grow = max(e.rz.w - 1.1, 0.0) * px;
        let mouth = sd(at, half + grow, r + grow);
        let inside = (1.0 - smoothstep(-0.5 * px, 0.5 * px, mouth)) * (1.0 - smoothstep(0.3, 1.0, z * UNIT - z1)) * smoothstep(z0 - 1.0, z0 - 0.5, z * UNIT);
        if inside <= 0.0 { return vec2f(0.0); }
        let reach = g.glow.y * clamp(deep / 4.0, 0.4, 2.0) * px;
        let c = 1.0 - cov(sd(at - toward * 0.45 * reach, half + grow, r + grow), 0.55 * reach + 0.5 * px);
        return vec2f(c * inside * smoothstep(0.5, 2.0, deep), 0.0);
    }
    return vec2f(0.0);
}
// The style over a lit colour, in sRGB as a flat design blends it. A glow gives way where the sun does not
// reach, by degrees, so that it meets a shadow without a seam.
fn style(c: vec3f, o: Occ) -> vec3f {
    var out = c;
    let a = g.glow.x * (1.0 - o.glow) * mix(0.35, 1.0, o.sun);
    if a > 0.0 { out = mix(out, g.glow_rgb.rgb, a); }
    let line = g.line.a * o.line;
    if line > 0.0 { out = mix(out, g.line.rgb, line); }
    return out;
}
fn fade(d: f32) -> f32 { return 1.0 - smoothstep(0.35 * g.mat.w, 0.65 * g.mat.w, d); }
// sideways shift of the sun ray per unit of height; `l` is the sun in the sheet's frame
fn slant(l: vec3f) -> vec2f { return l.xy / max(l.z, 0.05); }
// penumbra half width at height dz: it grows with the distance along the ray, which is longer for a low sun
fn soft(dz: f32, l: vec3f) -> f32 { return 0.02 + dz * g.sun.w * g.sun.z / max(l.z, 0.05); }

// ---- the leaning desk's shadow ----
// The desk is a solid that stands on the canvas: its outline, corners round, cut off above by the level panel's
// plane in front of the hinge and by the leaning panel's plane behind it. Those two parts are convex, so the
// soft shadow of the whole is the greater of theirs: A the level slab, as of every panel, and B the leaning
// part. For B the sun's cone is followed up from q: the least ratio, over the heights h, of the horizontal
// distance to B's cross section there to the penumbra's half width there. That is a convex function over a
// rising straight one, which has one low point, so a golden section search finds it and cannot jump: no
// bands, no mitres, no limit on the softness.
struct Desk {
    at: vec2f,       // from the hinge's left end (behind it: y < 0)
    z: f32,          // height over the level panel
    sl: vec2f,       // sideways shift of the sun ray per px of height
    size: vec2f,     // width; length of the leaning panel along its slope
    front: f32,      // depth of the level panel
    r: f32,          // corner radius
    cs: vec2f,       // of the lean: cos, sin
}
// penumbra half width in px at h px up the ray
fn spread(h: f32) -> f32 { return soft(h / UNIT, g.sun.xyz) * UNIT; }
// the outline from above, its far end at y = -far
fn footprint(d: Desk, p: vec2f, far: f32) -> f32 {
    let half = vec2f(d.size.x, far + d.front) * 0.5;
    return sd(p - vec2f(half.x, d.front - half.y), half, d.r);
}
// ratio for B at h up the ray. Its outline is the leaning panel's, so y is measured along the slope; the cut
// is where the panel's plane is as high as the ray.
fn leaning(d: Desk, h: f32) -> f32 {
    let p = d.at + d.sl * h;
    let a = footprint(d, vec2f(p.x, p.y / d.cs.x), d.size.y);
    let b = p.y + (d.z + h) * d.cs.x / d.cs.y;
    // the signed distance of two edges that meet square: round outside, so that the shadow has no mitre
    let far = length(max(vec2f(a, b), vec2f(0.0))) + min(max(a, b), 0.0);
    return far / spread(h);
}
// steps along the sweep of a solid's outline
const SWEEP = 6;
// how much of the sun the desk of sheet t hides from q, a point of the world
fn desk_shadow(p: vec3f, t: Surf) -> f32 {
    // of a floating desk, seen as from one that lies
    let q = vec3f(p.xy, p.z - t.desk.w);
    let cs = vec2f(cos(t.origin.w), sin(t.origin.w));
    let z0 = t.desk.y;
    let hinge = t.origin.y + t.p.w * cs.x;
    let d = Desk(vec2f(q.x - t.origin.x, q.y - hinge), q.z, slant(g.sun.xyz), t.p.zw, t.desk.z, t.desk.x, cs);
    let outline = footprint(d, d.at, d.size.y * cs.x);
    // what stands on the desk itself is lit as the panel under it is
    if q.z > z0 + 0.5 && outline < 0.5 { return 0.0; }
    // the ray's heights: from the canvas, or q, up to the level panel (A) and on to the far edge (B)
    let low = max(z0 - q.z, 0.0);
    let level = max(-q.z, 0.0);
    let high = d.size.y * cs.y - q.z;
    // nothing this far out can be reached by the cone of any point of the desk
    if high <= low || outline > (length(d.sl) / cs.x + g.sun.w) * high + 2.0 { return 0.0; }
    // A: at the nearest point of its sweep and at its top, with a soft edge at its foot, as every panel is
    var a = 0.0;
    if level > low {
        let h = clamp(-dot(d.at - vec2f(d.size.x * 0.5, d.front * 0.5), d.sl) / max(dot(d.sl, d.sl), 1e-4), low, level);
        var near = footprint(d, d.at + d.sl * h, d.size.y * cs.x) / spread(h);
        // steps between too: at a corner the nearest point of the sweep is not that of its middle
        for (var i = 0; i <= SWEEP; i++) {
            let k = mix(low, level, f32(i) / f32(SWEEP));
            near = min(near, footprint(d, d.at + d.sl * k, d.size.y * cs.x) / spread(k));
        }
        // under a floating one there is no foot: the shadow goes on below it
        a = cov(near, 1.0) * max(smoothstep(-0.5, 0.5, outline), smoothstep(0.5, 1.5, z0 - q.z));
    }
    // B: a golden section search, 16 steps: to a tenth of a px of height
    const GOLD = 0.618034;
    var lo = level; var hi = high;
    var u = hi - GOLD * (hi - lo); var v = lo + GOLD * (hi - lo);
    var at_u = leaning(d, u); var at_v = leaning(d, v);
    for (var i = 0; i < 16; i++) {
        if at_u < at_v {
            hi = v; v = u; at_v = at_u;
            u = hi - GOLD * (hi - lo); at_u = leaning(d, u);
        } else {
            lo = u; u = v; at_u = at_v;
            v = lo + GOLD * (hi - lo); at_v = leaning(d, v);
        }
    }
    // the ends too: the least ratio is often at the foot
    let best = min(min(at_u, at_v), min(leaning(d, level), leaning(d, high)));
    return max(a, cov(best, 1.0));
}

// p_px in sheet s; `styled`: with the glow and edge line
fn occlude(s: u32, p_px: vec3f, self_obj: u32, styled: bool) -> Occ {
    var o = OPEN;
    let glows = styled && ((g.glow.x > 0.0 && g.glow.y > 0.0) || g.line.a > 0.0);
    let me = surfs[s];
    let world = me.origin.xyz + rot(p_px, me.origin.w);
    let count = u32(g.eye.w);
    for (var t = 0u; t < count; t++) {
        // nothing below shades what lies over everything
        if me.p.y > 0.5 && t != s { continue; }
        let sf = surfs[t];
        let q_px = rot(world - sf.origin.xyz, -sf.origin.w);
        if sun.head.x < 0.0 && t != s && (sf.ids.w & 1u) != 0u && self_obj != sf.ids.z { o.sun *= 1.0 - desk_shadow(world, sf); }
        // what stands on a leaning desk cannot shade what is under its face: the desk's own solid does that
        if t != s && (sf.ids.w & 1u) != 0u && q_px.z < -1.0 { continue; }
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
            let d = foot(e, at);
            let dz = z1 - p.z;
            if kind == 8u {
                // lettering: the face it lies on, not what covers it, and a few px round it
                if styled && t == s && p.z * UNIT < e.rz.y + 6.0 {
                    let w = 1.0 - smoothstep(0.0, 6.0 / UNIT, d);
                    if w > o.words.y { o.words = vec3f(f32(e.id.z), w, f32(e.id.w)); }
                }
                continue;
            }
            if glows && t == s {
                let h = halo(e, at, d, p.z, self_obj, l.xy / max(length(l.xy), 1e-4));
                if g.glow.y > 0.0 { o.glow *= 1.0 - h.x; }
                o.line = max(o.line, h.y);
            }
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
                        var out = outward(at, half, r);
                        if kind == 7u { out = normalize(at) * sign(length(at) - 0.5 * (half.x + r)); }
                        let turned = smoothstep(-0.3, 0.3, dot(out, normalize(sl + vec2f(1e-5, 0.0))));
                        let by = max(f32(e.id.z) / 16.0, 0.5) / UNIT;
                        w *= (1.0 - turned) * smoothstep(-by, 0.5 / UNIT, d);
                    } else {
                        w *= smoothstep(-0.5 / UNIT, 0.5 / UNIT, d);
                    }
                }
                if w <= 0.0 { continue; }
                // across objects the shadow is sun_through's: an element's own falls on its object alone
                let own = select(0.0, w, sun.head.x < 0.0 || (e.id.y >> GROUP) == (self_obj >> GROUP));
                // the level panel of a leaning desk (kind 6) throws its shadow with the rest of the desk
                if kind == 7u {
                    // no nearest point to a ring as a whole: the sweep is taken in steps
                    let low = max(z0 - p.z, 0.0);
                    var c = 0.0;
                    // one step a few px of sweep, so that a high one throws no saw-toothed edge
                    let steps = clamp(i32(ceil(length(sl) * (dz - low) * UNIT / 3.0)), 3, 12);
                    for (var i = 0; i <= steps; i++) {
                        let h = mix(low, dz, f32(i) / f32(steps));
                        c = max(c, cov(foot(e, at + sl * h), soft(h, l)));
                    }
                    o.sun *= 1.0 - c * own;
                } else if kind != 6u || e.id.y == self_obj {
                    // swept footprint: the nearest point of the sweep, so that long shadows of small things stay whole
                    let h = clamp(-dot(at, sl) / max(dot(sl, sl), 1e-4), max(z0 - p.z, 0.0), dz);
                    var c = cov(sd(at + sl * h, half, r), soft(h, l));
                    c = max(c, cov(sd(at + sl * dz, half, r), soft(dz, l)));
                    // near a corner of a tall sweep the nearest point is between; most points are far from one
                    let foot_at = max(z0 - p.z, 0.0);
                    if c < 0.999 && length(sl) * (dz - foot_at) * UNIT > 4.0 {
                        for (var i = 1; i < SWEEP; i++) {
                            let k = mix(foot_at, dz, f32(i) / f32(SWEEP));
                            c = max(c, cov(sd(at + sl * k, half, r), soft(k, l)));
                        }
                    }
                    o.sun *= 1.0 - c * own;
                }
                let close = exp(-max(d, 0.0) / (dz * 0.7 * g.mat.w));
                o.ao *= 1.0 - w * g.mat.z * close * fade(d) * saturate(dz / 0.15) * saturate((p.z - z0 + 0.25) / 0.25);
            }
        }
    }
    // what lies over everything is shaded by nothing under it
    if me.p.y < 0.5 { o.sun *= sun_through(world, self_obj); }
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
fn lit(albedo: vec3f, n: vec3f, p: vec3f, self_obj: u32, s: u32, styled: bool) -> vec3f {
    let o = occlude(s, p, self_obj, styled);
    let me = surfs[s];
    // true light: the normal as it is in the world. Evened: as on a level sheet. Between: part way.
    let nr = rot(n, me.origin.w - me.p.x);
    let up = vec3f(0.0, 0.0, 1.0);
    var c = unsrgb(albedo) * light(nr, o) / light(up, OPEN);
    let v = rot(g.eye.xyz, -me.p.x);
    let a = max(g.mat.x * g.mat.x, 0.02);
    let glint = g.sun_e.rgb * (o.sun * ggx(nr, v, g.sun.xyz, a) - ggx(up, v, g.sun.xyz, a));
    c += max(glint, vec3f(0.0)) * g.mat.y;
    return readable(style(srgb(clamp(c, vec3f(0.0), vec3f(1.0))), o), albedo, o.words);
}
