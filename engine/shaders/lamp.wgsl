// Lamps: small coloured lights that things on the plane carry, and any part may. Only this program has them:
// tools/shaders.sh puts this behind common.wgsl with one call added where a face is lit, for a second
// set of shaders that draws only while a lamp is on. Without one the first set draws, and none of this runs.

// at: its place in the world, px; w: how far it reaches. colour: linear, the largest part 1; w: its strength.
struct Lamp { at: vec4f, colour: vec4f }
// What stands between a lamp and what is behind it is every object's solid (sun.wgsl: `Solid`, a box or a ball),
// and on the face asking the fine relief its elements tell of.
struct Room { n: vec4f, lamps: array<Lamp, 8> }
@group(0) @binding(12) var<uniform> room: Room;

// how wide a lamp is, px: the softness of its shadows
const LAMP_SIZE = 44.0;

// the rising part of a box as the ray from q to l sees it at t of the way, in penumbra widths
fn rising(s: Solid, rise: f32, q: vec3f, l: vec3f, t: f32) -> f32 {
    let p = mix(q, l, t);
    let lean = s.k.w * (s.rect.w - p.y);
    let over = max(p.z - (s.z.y + lean + rise * max(s.k.z - p.y, 0.0)), s.z.x + lean - p.z);
    let half = (s.rect.zw - s.rect.xy) * 0.5;
    return max(sd(p.xy - s.rect.xy - half, half, s.z.w), over) / (0.5 + LAMP_SIZE * t);
}
// The ball in a solid, as the ray from q to l passes it. Its own lamp shines out of it, and it is no shadow on
// its own body, which its face's way to the lamp shades.
fn behind_ball(s: Solid, q: vec3f, l: vec3f) -> f32 {
    let c = vec3f((s.rect.xy + s.rect.zw) * 0.5, 0.5 * (s.z.x + s.z.y));
    let r = 0.5 * (s.rect.z - s.rect.x);
    if distance(c, l) < 1.0 || distance(c, q) < 1.45 * r { return 0.0; }
    let d = l - q;
    let t = saturate(dot(c - q, d) / max(dot(d, d), 1e-3));
    return cov((length(q + d * t - c) - r) / (0.5 + LAMP_SIZE * t), 1.0);
}
// The box a model fills in its pose, as the ray from q to l passes it: where it comes nearest, in penumbra widths. A
// lamp in it is its own.
fn behind_posed(p: Posed, q: vec3f, l: vec3f) -> f32 {
    const GOLD = 0.618034;
    let a = into(p, q);
    let b = into(p, l);
    if off_box(b, p.half) < 0.0 { return 0.0; }
    // too far off for its ray and all its penumbra
    let d = b - a;
    let near = clamp(-dot(a, d) / max(dot(d, d), 1e-3), 0.0, 1.0);
    if length(a + d * near) > length(p.half) + LAMP_SIZE + 1.0 { return 0.0; }
    var lo = 0.0; var hi = 1.0;
    var u = 1.0 - GOLD; var v = GOLD;
    var at_u = off_box(a + d * u, p.half) / (0.5 + LAMP_SIZE * u);
    var at_v = off_box(a + d * v, p.half) / (0.5 + LAMP_SIZE * v);
    for (var i = 0; i < 12; i++) {
        if at_u < at_v {
            hi = v; v = u; at_v = at_u;
            u = hi - GOLD * (hi - lo); at_u = off_box(a + d * u, p.half) / (0.5 + LAMP_SIZE * u);
        } else {
            lo = u; u = v; at_u = at_v;
            v = lo + GOLD * (hi - lo); at_v = off_box(a + d * v, p.half) / (0.5 + LAMP_SIZE * v);
        }
    }
    return cov(min(min(at_u, at_v), off_box(a, p.half) / 0.5), 1.0);
}
// How much of the lamp at l the solid s hides from q. A box is flat up to its near top, and above that a second
// convex solid rises to its far one; the soft shadow of the two is the greater of theirs.
fn hidden(s: Solid, q: vec3f, l: vec3f) -> f32 {
    if s.k.y > 2.5 { return behind_posed(posed(s), q, l); }
    // the box round a model hides no lamp that is in it: its own are
    if s.k.y > 1.5 && all(l.xy >= s.rect.xy) && all(l.xy <= s.rect.zw) && l.z <= s.z.y { return 0.0; }
    if s.k.y > 0.5 && s.k.y < 1.5 { return behind_ball(s, q, l); }
    let half = (s.rect.zw - s.rect.xy) * 0.5;
    let at = q.xy - s.rect.xy - half;
    let corner = s.z.w;
    let flat_top = s.z.y;
    let tip = s.k.w;
    let rise = (s.z.z - s.z.y - tip * (s.rect.w - s.rect.y)) / max(s.k.z - s.rect.y, 1.0);
    let away = sd(at, half, corner);
    // what stands on it, and its own side, is not behind it; what lies under a floating one is
    let bottom = s.z.x + tip * (s.rect.w - clamp(q.y, s.rect.y, s.rect.w));
    if away < 0.75 && q.z > bottom - 0.5 { return 0.0; }
    // a lamp under it shines past it
    if l.z <= bottom && q.z < bottom { return 0.0; }
    let peak = max(max(s.z.y, s.z.z), s.z.y + tip * (s.rect.w - s.k.z));
    if q.z >= peak - 0.5 { return 0.0; }
    let d = l.xy - q.xy;
    // past this share of the way the ray is higher than all of it
    let far = clamp((peak - q.z) / max(l.z - q.z, 1.0), 0.0, 1.0);
    if away > length(d) * far + LAMP_SIZE * far + 1.0 { return 0.0; }
    var cover = 0.0;
    // a box that leans is all searched, as the rising part is
    if tip == 0.0 && q.z < flat_top - 0.5 {
        let flat_far = clamp((flat_top - q.z) / max(l.z - q.z, 1.0), 0.0, 1.0);
        // the share of the way at which the ray comes to its underside
        let enter = clamp((bottom - q.z) / max(l.z - q.z, 1.0), 0.0, flat_far);
        let t = clamp(-dot(at, d) / max(dot(d, d), 1e-3), enter, flat_far);
        let near = sd(at + d * t, half, corner) / (0.5 + LAMP_SIZE * t);
        let end = sd(at + d * flat_far, half, corner) / (0.5 + LAMP_SIZE * flat_far);
        let start = sd(at + d * enter, half, corner) / (0.5 + LAMP_SIZE * enter);
        cover = cov(min(min(near, end), start), 1.0);
    }
    if rise > 0.0 || tip != 0.0 {
        const GOLD = 0.618034;
        var lo = 0.0; var hi = far;
        var u = hi - GOLD * (hi - lo); var v = lo + GOLD * (hi - lo);
        var at_u = rising(s, rise, q, l, u); var at_v = rising(s, rise, q, l, v);
        for (var i = 0; i < 10; i++) {
            if at_u < at_v {
                hi = v; v = u; at_v = at_u;
                u = hi - GOLD * (hi - lo); at_u = rising(s, rise, q, l, u);
            } else {
                lo = u; u = v; at_u = at_v;
                v = lo + GOLD * (hi - lo); at_v = rising(s, rise, q, l, v);
            }
        }
        cover = max(cover, cov(min(min(at_u, at_v), rising(s, rise, q, l, 0.0)), 1.0));
    }
    return cover;
}
// tiles of a sheet the way to a lamp is followed for its relief, which is low: what it hides lies near it
const RELIEF_TILES = 3;
// The fine relief of the sheet a point is on (knobs, keys, a tray's wall) is no solid of the list: its elements
// are swept towards the lamp as the sun's shadow sweeps them. p_px: the point on sheet t.
fn relief_before(t: u32, p_px: vec3f, lamp: vec3f) -> f32 {
    let sf = surfs[t];
    let l = rot(lamp - sf.origin.xyz, -sf.origin.w) / UNIT;
    let p = p_px / UNIT;
    let to = l - p;
    // a lamp under the plane of a leaning or floating face lights none of it: the body under the face is between
    var under = 0.0;
    if (sf.ids.w & 3u) != 0u && p.z < 0.02 { under = 1.0 - smoothstep(-LAMP_SIZE / UNIT, 0.0, l.z); }
    if to.z <= 0.05 { return under; }
    let sl = to.xy / to.z;
    let grow = LAMP_SIZE / UNIT / to.z;
    let far = length(to.xy) * UNIT;
    let way = to.xy / max(length(to.xy), 1e-4);
    var c = under;
    for (var step = 0; step < RELIEF_TILES; step++) {
        let span = tile(t, p_px.xy + way * min(f32(step) * sf.grid.z, far));
        for (var k = span.x; k < span.x + span.y; k++) {
            let e = elems[near[k]];
            let kind = e.id.x;
            if kind != 1u && kind != 4u && kind != 7u { continue; }
            let z0 = e.rz.y / UNIT;
            // nothing above the lamp is between
            let z1 = min(e.rz.z / UNIT, l.z);
            let at = p.xy - e.rect.xy / UNIT;
            let d = foot(e, at);
            if kind == 1u {
                c = max(c, sunk(e, at, d, p.z, z0, z1, sl, grow));
            } else if z1 - p.z > 0.004 {
                var w = saturate((z1 - p.z) / 0.06);
                if p.z > z0 - 0.02 { w *= smoothstep(-0.5 / UNIT, 0.5 / UNIT, d); }
                if w > c { c = max(c, w * swept(e, at, p.z, z0, z1, sl, grow)); }
            }
        }
    }
    return c;
}
// How much of the lamp at l the objects leave to q.
fn past_solids(q: vec3f, l: vec3f) -> f32 {
    let count = i32(sun.size.z);
    var seen = 1.0;
    for (var i = 0; i < count; i++) { seen *= 1.0 - hidden(sun.solids[i], q, l); }
    return seen;
}
// what a point lies on: a sheet and the point on it, or none
struct Lies { sheet: i32, p: vec3f }
const NOWHERE = Lies(-1, vec3f(0.0));
// light: what the lamps give a face, to be taken by its colour; glint: what it mirrors; much: how much of
// them it has at all, 0 none
struct Shone { light: vec3f, glint: vec3f, much: f32 }
// q: a point of the world, n: its face's way there, and what it lies on. `own`: the middle of a thing whose own
// lamp does not count.
fn lamps_at(q: vec3f, n: vec3f, own: vec3f, on: Lies) -> Shone {
    var out = Shone(vec3f(0.0), vec3f(0.0), 0.0);
    let v = g.eye.xyz;
    let a = max(g.mat.x * g.mat.x, 0.03);
    let count = min(i32(room.n.x), 8);
    var open = 0.0;
    for (var i = 0; i < count; i++) {
        let l = room.lamps[i];
        let to = l.at.xyz - q;
        let d = length(to);
        if d >= l.at.w || distance(l.at.xyz, own) < 1.0 { continue; }
        let dir = to / max(d, 1e-3);
        // a little round the corner: the lamp has a size
        let facing = saturate((dot(n, dir) + 0.3) / 1.3);
        if facing <= 0.0 { continue; }
        // full beside it, and to nothing at its reach with no edge there
        let x = d / l.at.w;
        let left = 1.0 - x * x;
        var k = l.colour.w * left * left / (1.0 + 5.0 * x * x);
        open += k * facing;
        var seen = past_solids(q, l.at.xyz);
        // the same shape may be an element and a solid: the darker of the two, not one over the other
        if on.sheet >= 0 && seen > 0.0 { seen = min(seen, 1.0 - relief_before(u32(on.sheet), on.p, l.at.xyz)); }
        k *= seen;
        out.light += l.colour.rgb * k * facing;
        out.much += k * facing;
        out.glint += l.colour.rgb * k * ggx(n, v, dir, a);
    }
    seen_lamps = vec2f(out.much, select(1.0, out.much / open, open > 1e-4));
    return out;
}
// A face of linear colour `c` and albedo `a` with the lamps' light on it. At night light adds; by day, when a
// pale face has no room to get brighter, it takes the lamp's colour.
fn shine(c: vec3f, a: vec3f, s: Shone, open: f32) -> vec3f {
    if g.viewport.z > 0.5 { return c + ((a + 0.025) * s.light * 2.2 + s.glint * 0.15) * open; }
    let much = min(s.much * open, 1.0);
    return c * (1.0 - 0.42 * much) + (a * s.light * 0.5 + s.glint * 0.08) * open;
}
// What a brushed metal at q mirrors of the lamps, after `lamps_at` has looked there: what stands before them is
// taken as the share it found. Apart from that loop, which every lit pixel runs: the metal's own numbers in it
// cost a third of the whole picture.
fn mirrored(q: vec3f, n: vec3f, t: vec3f) -> vec3f {
    var out = vec3f(0.0);
    let count = min(i32(room.n.x), 8);
    for (var i = 0; i < count; i++) {
        let l = room.lamps[i];
        let to = l.at.xyz - q;
        let d = length(to);
        if d >= l.at.w { continue; }
        let x = d / l.at.w;
        let left = 1.0 - x * x;
        // the lamp has a size, which widens what it leaves on a surface both ways
        let wide = 0.5 * LAMP_SIZE / max(d, LAMP_SIZE);
        out += l.colour.rgb * (l.colour.w * left * left / (1.0 + 5.0 * x * x)) * ggx_brushed(n, t, g.eye.xyz, to / max(d, 1e-3), length(vec2f(brush.along, wide)), length(vec2f(brush.across, wide)));
    }
    return out * seen_lamps.y;
}
// What common.wgsl's `lit` and surface.wgsl's `made` call: the face at p of sheet s.
fn lamps_over(c: vec3f, albedo: vec3f, s: u32, p: vec3f, n: vec3f, o: Occ) -> vec3f {
    let me = surfs[s];
    let q = me.origin.xyz + rot(p, me.origin.w);
    // what lies over everything is in no lamp's shadow of what is under it
    let on = select(i32(s), -1, me.p.y > 0.5);
    let way = rot(n, me.origin.w);
    let shone = lamps_at(q, way, vec3f(1e9), Lies(on, p));
    if shone.much <= 0.0 { return c; }
    let open = mix(1.0, o.ao, 0.7);
    if brush.gain > 0.0 {
        // a metal has no colour of its own to light: it only mirrors the lamp, tinted by its own colour
        let night = g.viewport.z > 0.5;
        let dim = select(1.0 - 0.42 * min(shone.much * open, 1.0), 1.0, night);
        return c * dim + unsrgb(albedo) * mirrored(q, way, rot(brush.t, me.origin.w)) * PI * select(0.5, 2.2, night) * open * brush.gain;
    }
    return shine(c, unsrgb(albedo), shone, open);
}
