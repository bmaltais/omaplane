// Lamps: small coloured lights that things on the plane carry, and any part may. Only this program has them:
// tools/shaders.sh puts this behind ../values' common.wgsl with one call added where a face is lit, for a second
// set of shaders that draws only while a lamp is on. Without one the first set draws, and none of this runs.

// at: its place in the world, px; w: how far it reaches. colour: linear, the largest part 1; w: its strength.
struct Lamp { at: vec4f, colour: vec4f }
// A large solid that stands between a lamp and what is behind it. rect: centre, half size. k: corner radius,
// the height of its top, how much that rises a px towards -y past k.w (a desk's leaning panel). under.x: the
// height of its underside (the canvas's for one that lies).
struct Caster { rect: vec4f, k: vec4f, under: vec4f }
struct Room { n: vec4f, lamps: array<Lamp, 4>, casters: array<Caster, 16> }
@group(0) @binding(12) var<uniform> room: Room;

// how wide a lamp is, px: the softness of its shadows
const LAMP_SIZE = 44.0;

// the rising part of a solid as the ray from q to l sees it at t of the way, in penumbra widths
fn rising(c: Caster, q: vec3f, l: vec3f, t: f32) -> f32 {
    let p = mix(q, l, t);
    let over = max(p.z - (c.k.y + c.k.z * (c.k.w - p.y)), c.under.x - p.z);
    return max(sd(p.xy - c.rect.xy, c.rect.zw, c.k.x), over) / (0.5 + LAMP_SIZE * t);
}
// How much of the lamp at l the solid c hides from q. It is flat up to its top, and above that a second
// convex solid rises; the soft shadow of the two is the greater of theirs.
fn hidden(c: Caster, q: vec3f, l: vec3f) -> f32 {
    let half = c.rect.zw;
    let at = q.xy - c.rect.xy;
    let away = sd(at, half, c.k.x);
    // what stands on it, and its own side, is not behind it; what lies under a floating one is
    let bottom = c.under.x;
    if away < 0.75 && q.z > bottom - 0.5 { return 0.0; }
    // a lamp under it shines past it
    if l.z <= bottom && q.z < bottom { return 0.0; }
    let peak = c.k.y + c.k.z * max(c.k.w - (c.rect.y - half.y), 0.0);
    if q.z >= peak - 0.5 { return 0.0; }
    let d = l.xy - q.xy;
    // past this share of the way the ray is higher than all of it
    let far = clamp((peak - q.z) / max(l.z - q.z, 1.0), 0.0, 1.0);
    if away > length(d) * far + LAMP_SIZE * far + 1.0 { return 0.0; }
    var cover = 0.0;
    if q.z < c.k.y - 0.5 {
        let flat_far = clamp((c.k.y - q.z) / max(l.z - q.z, 1.0), 0.0, 1.0);
        // the share of the way at which the ray comes to its underside
        let enter = clamp((bottom - q.z) / max(l.z - q.z, 1.0), 0.0, flat_far);
        let t = clamp(-dot(at, d) / max(dot(d, d), 1e-3), enter, flat_far);
        let near = sd(at + d * t, half, c.k.x) / (0.5 + LAMP_SIZE * t);
        let end = sd(at + d * flat_far, half, c.k.x) / (0.5 + LAMP_SIZE * flat_far);
        let start = sd(at + d * enter, half, c.k.x) / (0.5 + LAMP_SIZE * enter);
        cover = cov(min(min(near, end), start), 1.0);
    }
    if c.k.z > 0.0 {
        const GOLD = 0.618034;
        var lo = 0.0; var hi = far;
        var u = hi - GOLD * (hi - lo); var v = lo + GOLD * (hi - lo);
        var at_u = rising(c, q, l, u); var at_v = rising(c, q, l, v);
        for (var i = 0; i < 10; i++) {
            if at_u < at_v {
                hi = v; v = u; at_v = at_u;
                u = hi - GOLD * (hi - lo); at_u = rising(c, q, l, u);
            } else {
                lo = u; u = v; at_u = at_v;
                v = lo + GOLD * (hi - lo); at_v = rising(c, q, l, v);
            }
        }
        cover = max(cover, cov(min(min(at_u, at_v), rising(c, q, l, 0.0)), 1.0));
    }
    return cover;
}
// light: what the lamps give a face, to be taken by its colour; glint: what it mirrors; much: how much of
// them it has at all, 0 none
struct Shone { light: vec3f, glint: vec3f, much: f32 }
// q: a point of the world, n: its face's way there. `own`: the middle of a thing whose own lamp does not count.
fn lamps_at(q: vec3f, n: vec3f, own: vec3f) -> Shone {
    var out = Shone(vec3f(0.0), vec3f(0.0), 0.0);
    let v = g.eye.xyz;
    let a = max(g.mat.x * g.mat.x, 0.03);
    let count = min(i32(room.n.x), 4);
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
        let casters = min(i32(room.n.y), 16);
        var seen = 1.0;
        for (var c = 0; c < casters; c++) { seen *= 1.0 - hidden(room.casters[c], q, l.at.xyz); }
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
// What common.wgsl's `lit` and surface.wgsl's `velvet` call: the face at p of sheet s.
fn lamps_over(c: vec3f, albedo: vec3f, s: u32, p: vec3f, n: vec3f, o: Occ) -> vec3f {
    let me = surfs[s];
    let q = me.origin.xyz + rot(p, me.origin.w);
    let shone = lamps_at(q, rot(n, me.origin.w), vec3f(1e9));
    if shone.much <= 0.0 { return c; }
    return shine(c, unsrgb(albedo), shone, mix(1.0, o.ao, 0.7));
}
