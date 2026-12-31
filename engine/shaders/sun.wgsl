// One shadow for all: every solid object is seen once from the sun into its own tile of one picture
// (`shade_map`: how much of a texel it covers, and that times its height over the canvas), and whatever is lit
// asks it by `sun_through`. A tile per object, so that no filter mixes one object with another or with what is
// under it: the leaks of a filtered depth picture come from that. The edge's softness is a mip level of the
// tile, read as a cubic spline: no samples at random, so no noise and nothing that crawls (after Soler and
// Sillion 1998: a soft shadow is the occluder's outline blurred as wide as its distance says).
// An object is what carries a group number (scene.blood) or a thing; sun.blood packs them.
const CASTERS = 72;
// sun.blood's SKY_REACH
const SKY_REACH = 5.0;
// at: where the tile starts in the sun's plane (px), px per texel, softness (1: a panel's). tile: its place in the
// picture in texels: x, y, width, height. k: its height over the canvas, its group, a thing: which, else -1
struct Cast { at: vec4f, tile: vec4f, k: vec4f }
// What an object takes of the room (sun.blood: `Solid`). rect: x0 y0 x1 y1 on the plane. z: its underside,
// its top, the height the top rises to at y0, its corner radius. k: its group, 1: the ball inside it instead (2:
// the box round a model, lamp.wgsl), the
// y from which the top rises, and by how much underside and top rise a px towards y0 (they are given at y1).
// 3: a model's box in its pose (`Posed`): rect: its middle and half its x, z: half its y and z and its turn's x and
// y, k: its group, 3, and its turn's z and w.
struct Solid { rect: vec4f, z: vec4f, k: vec4f }
struct Posed { mid: vec3f, half: vec3f, turn: vec4f }
fn posed(s: Solid) -> Posed { return Posed(s.rect.xyz, vec3f(s.rect.w, s.z.xy), vec4f(s.z.zw, s.k.zw)); }
// v turned by the quaternion q; by its conjugate it is turned back
fn spin(q: vec4f, v: vec3f) -> vec3f { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }
fn into(p: Posed, w: vec3f) -> vec3f { return spin(vec4f(-p.turn.xyz, p.turn.w), w - p.mid); }
// how far the point at is from a box round nothing, under 0 in it
fn off_box(at: vec3f, half: vec3f) -> f32 {
    let d = abs(at) - half;
    return length(max(d, vec3f(0.0))) + min(max(d.x, max(d.y, d.z)), 0.0);
}
const SOLIDS = 96;
// head: how many objects, the canvas's height, how far the sun's ray goes sideways per px of height.
// size: of the picture, in texels; then how many solids
struct Sun { head: vec4f, size: vec4f, casts: array<Cast, CASTERS>, solids: array<Solid, SOLIDS> }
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
    // where a look casts less of its shadows (the things and models ask here too)
    return mix(through, 1.0, g.sun_e.w);
}

// ---- the sky that objects hide from what is beside and under them ----
// Each box's share of a level face's sky is its form factor: Lambert's sum over the edges of the faces seen,
// exact for a box above the face's horizon, so no sample and no noise. Its direction comes with it.

// what one edge adds to the vector form factor, the ends as directions (Heitz's fit of angle over sine)
fn edge_part(a: vec3f, b: vec3f) -> vec3f {
    let x = dot(a, b);
    let y = abs(x);
    var v = (0.8543985 + (0.4965155 + 0.0145206 * y) * y) / (3.417594 + (4.1616724 + y) * y);
    if x <= 0.0 { v = 0.5 * inverseSqrt(max(1.0 - x * x, 1e-7)) - v; }
    return cross(a, b) * v;
}
fn face_part(a: vec3f, b: vec3f, c: vec3f, d: vec3f) -> vec3f {
    return edge_part(a, b) + edge_part(b, c) + edge_part(c, d) + edge_part(d, a);
}
// The same of the four-sided face with the corners c, from the point they are told from; what is under its horizon
// is cut off. n: the way the face looks, which says which way round the corners go.
fn face_over(c: array<vec3f, 4>, n: vec3f) -> vec3f {
    const LEVEL = 1e-3;
    var at = c;
    var sum = vec3f(0.0);
    var first = vec3f(0.0); var last = vec3f(0.0);
    var some = false;
    for (var i = 0; i < 4; i++) {
        let a = at[i];
        let b = at[(i + 1) % 4];
        // the piece of this side that is over the horizon
        if a.z <= LEVEL && b.z <= LEVEL { continue; }
        var from_ = a; var to = b;
        if a.z < LEVEL { from_ = mix(a, b, (LEVEL - a.z) / (b.z - a.z)); }
        if b.z < LEVEL { to = mix(a, b, (LEVEL - a.z) / (b.z - a.z)); }
        from_ = normalize(from_); to = normalize(to);
        if some { sum += edge_part(last, from_); } else { first = from_; some = true; }
        sum += edge_part(from_, to);
        last = to;
    }
    if !some { return vec3f(0.0); }
    sum += edge_part(last, first);
    return select(sum, -sum, dot(sum, n) > 0.0);
}
// What a model's box hides, in the pose it has: the faces of it that look to w.
fn posed_hides(p: Posed, w: vec3f) -> vec3f {
    let x = spin(p.turn, vec3f(p.half.x, 0.0, 0.0));
    let y = spin(p.turn, vec3f(0.0, p.half.y, 0.0));
    let z = spin(p.turn, vec3f(0.0, 0.0, p.half.z));
    let high = p.mid.z + abs(x.z) + abs(y.z) + abs(z.z) - w.z;
    let at = into(p, w);
    let away = off_box(at, p.half);
    if high < 0.5 || away > SKY_REACH * high { return vec3f(0.0); }
    let to = p.mid - w;
    var sum = vec3f(0.0);
    for (var k = 0; k < 3; k++) {
        if abs(at[k]) <= p.half[k] { continue; }
        var n = x; var u = y; var v = z;
        if k == 1 { n = y; u = z; v = x; }
        if k == 2 { n = z; u = x; v = y; }
        if at[k] < 0.0 { n = -n; }
        let m = to + n;
        sum += face_over(array(m - u - v, m + u - v, m + u + v, m - u + v), n);
    }
    return sum * (1.0 - smoothstep(0.7 * SKY_REACH * high, SKY_REACH * high, away));
}
// The vector form factor of solid s from the point w: its z is the share of a level face's sky it hides.
fn hides_sky(s: Solid, w: vec3f) -> vec3f {
    if s.k.y > 2.5 { return posed_hides(posed(s), w); }
    let centre = (s.rect.xy + s.rect.zw) * 0.5;
    var half = (s.rect.zw - s.rect.xy) * 0.5;
    var at = w.xy - centre;
    // a round body is as from its front from every side: a box of the same ground, turned to face the point
    let is_round = s.z.w > 0.0 && s.z.w >= 0.95 * max(half.x, half.y) && s.k.w == 0.0 && (s.k.y < 0.5 || s.k.y > 1.5);
    var turn = vec2f(1.0, 0.0);
    if is_round {
        let d = length(at);
        if d > 1e-3 { turn = at / d; }
        at = vec2f(d, 0.0);
        half.y *= 0.785;
    }
    let high = max(s.z.y, s.z.z) - w.z;
    let away = length(max(abs(at) - half, vec2f(0.0)));
    // nothing above its horizon, or too far off to be seen
    if high < 0.5 || away > SKY_REACH * high { return vec3f(0.0); }
    let fade = 1.0 - smoothstep(0.7 * SKY_REACH * high, SKY_REACH * high, away);
    if s.k.y > 0.5 && s.k.y < 1.5 {
        let r = half.x;
        let to = vec3f(-at, 0.5 * (s.z.x + s.z.y) - w.z);
        let far = max(length(to), r);
        return to / far * ((r * r) / (far * far) * smoothstep(-r, r, to.z) * fade);
    }
    // rounded corners are pulled in where they are looked at across them
    if !is_round { half -= 0.29 * s.z.w * saturate((abs(at) - half + s.z.w) / max(s.z.w, 1e-3)).yx; }
    let x0 = -half.x - at.x;
    let x1 = half.x - at.x;
    let y0 = -half.y - at.y;
    let y1 = half.y - at.y;
    // heights over the point at the near end (y1) and the far one, what is under its horizon cut off; seen from
    // under it, never quite on it
    let tip = s.k.w;
    let under = s.z.x - w.z;
    let under0 = under + tip * (s.rect.w - s.rect.y);
    let low = max(under, select(0.0, 0.5, under > -0.5));
    let low0 = max(under0, select(0.0, 0.5, under0 > -0.5));
    let near = max(s.z.y - w.z, low);
    let far = max(s.z.z - w.z, low0);
    // where the top starts to rise more, how high it is there, and how much more for each px towards y0
    var knee = select(clamp(s.k.z - w.y, y0, y1), y1, is_round);
    let top_k = s.z.y + tip * (s.rect.w - s.k.z) - w.z;
    let low_k = max(under + tip * (s.rect.w - s.k.z), select(0.0, 0.5, under > -0.5));
    let rise = (s.z.z - s.z.y - tip * (s.rect.w - s.rect.y)) / max(s.k.z - s.rect.y, 1.0);
    var high_k = max(top_k, low_k);
    // a top that rises from under the horizon shows from where it crosses it
    if rise > 0.0 && top_k < low_k {
        knee = max(y0, s.k.z - w.y - (low_k - top_k) / rise);
        high_k = low_k;
    }
    let b00 = normalize(vec3f(x0, y0, low0));
    let b10 = normalize(vec3f(x1, y0, low0));
    let b01 = normalize(vec3f(x0, y1, low));
    let b11 = normalize(vec3f(x1, y1, low));
    let t00 = normalize(vec3f(x0, y0, far));
    let t10 = normalize(vec3f(x1, y0, far));
    let t01 = normalize(vec3f(x0, y1, near));
    let t11 = normalize(vec3f(x1, y1, near));
    let k0 = normalize(vec3f(x0, knee, high_k));
    let k1 = normalize(vec3f(x1, knee, high_k));
    var sum = vec3f(0.0);
    if under + tip * y1 > -0.5 { sum += face_part(b00, b01, b11, b10); }
    // the two sides, their top's knee among their corners
    if x0 > 0.0 { sum += edge_part(b00, t00) + edge_part(t00, k0) + edge_part(k0, t01) + edge_part(t01, b01) + edge_part(b01, b00); }
    if x1 < 0.0 { sum += edge_part(b10, b11) + edge_part(b11, t11) + edge_part(t11, k1) + edge_part(k1, t10) + edge_part(t10, b10); }
    if y0 > 0.0 { sum += face_part(b00, b10, t10, t00); }
    if y1 < 0.0 { sum += face_part(b01, t01, t11, b11); }
    // a rising top is also seen from above its plane
    let plane = s.z.y + tip * (s.rect.w - w.y);
    if rise + tip > 0.0 && w.z > plane + rise * (s.k.z - w.y) { sum += face_part(t00, t10, k1, k0); }
    if tip != 0.0 && w.z > plane { sum += face_part(k0, k1, t11, t01); }
    if is_round { sum = vec3f(sum.x * turn.x - sum.y * turn.y, sum.x * turn.y + sum.y * turn.x, sum.z); }
    return -sum * fade;
}
// How much of the sky that other objects leave to a level face at w; `mine`: the object asking. Two objects
// hide the sum of what each does, less where one lies behind the other, told by how near their directions are:
// not more than they really hide (NOTES).
fn sky_seen(w: vec3f, mine: u32) -> f32 {
    if g.amb.w <= 0.0 { return 1.0; }
    let group = f32(mine >> GROUP);
    let count = i32(sun.size.z);
    var hid = 0.0;
    var way = vec3f(0.0);
    for (var i = 0; i < count; i++) {
        let s = sun.solids[i];
        if s.k.x == group { continue; }
        let one = hides_sky(s, w);
        if one.z <= 1e-4 { continue; }
        let same = max(dot(way, one) / max(length(way) * length(one), 1e-8), 0.0);
        hid += one.z - min(hid, one.z) * same;
        way += one;
    }
    return 1.0 - g.amb.w * saturate(hid);
}
