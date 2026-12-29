// Things: solid apps that stand on the plane (behind common.wgsl and lamp.wgsl). Each is drawn by marching a
// distance function inside its own bounds, over the kept picture of the plane: its shadow first, on whatever of
// the ground, slabs and desk is seen there, then its body and the glow round it. The body writes its own depth,
// so the desk and slabs stand before it or behind it as they do before one another.

// r0 r1 r2: the rows that take a world way into the thing's own. at: its middle, half its size. shape: from,
// to, how far (0 to 1), pointed at. colour: linear, the largest part 1; w: how bright it glows. k: the radius of
// its ring, 0 for none.
struct Body { r0: vec4f, r1: vec4f, r2: vec4f, at: vec4f, shape: vec4f, colour: vec4f, k: vec4f }
// eye: where the viewer is; w: the ground's height. slab: the rim of a slab round its window, its bar's height,
// how much of a window's colour is its own light, and 1 when shadows fall on slabs and desk, not only the ground
struct Bodies { eye: vec4f, slab: vec4f, b: array<Body, 8> }
@group(0) @binding(13) var<uniform> things: Bodies;

// the glow round a body ends this many half sizes from its middle, and the body itself lies within BOUND
const HALO = 2.3;
const BOUND = 1.32;

fn own_way(b: Body, v: vec3f) -> vec3f { return vec3f(dot(b.r0.xyz, v), dot(b.r1.xyz, v), dot(b.r2.xyz, v)); }
fn world_way(b: Body, v: vec3f) -> vec3f { return b.r0.xyz * v.x + b.r1.xyz * v.y + b.r2.xyz * v.z; }

// 0 a cube with round edges, 1 a ball, 2 a ring; p in the thing's own frame, s its half size
fn form(p: vec3f, kind: f32, s: f32) -> f32 {
    if kind < 0.5 {
        let round = 0.22 * s;
        let q = abs(p) - (0.74 * s - round);
        return length(max(q, vec3f(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0) - round;
    }
    if kind < 1.5 { return length(p) - 0.94 * s; }
    let q = vec2f(length(p.xy) - 0.72 * s, p.z);
    return length(q) - 0.34 * s;
}
fn shape_at(b: Body, p: vec3f) -> f32 {
    let s = b.at.w;
    let m = b.shape.z;
    if m >= 1.0 { return form(p, b.shape.y, s); }
    var d = mix(form(p, b.shape.x, s), form(p, b.shape.y, s), smoothstep(0.0, 1.0, m));
    // while it changes its skin ripples a little, from nothing to nothing
    let w = sin(PI * m);
    let k = p * (5.5 / s) + m * 6.0;
    d += w * w * 0.055 * s * sin(k.x) * sin(k.y) * sin(k.z);
    return d;
}

struct Ray { miss: f32, at: f32 }
// where the ray from q passes nearest to the middle c
fn passing(q: vec3f, c: vec3f, way: vec3f) -> Ray {
    let oc = q - c;
    let t = max(-dot(oc, way), 0.0);
    return Ray(length(oc + way * t), t);
}
struct T { @builtin(position) clip: vec4f, @location(0) world: vec3f, @location(1) @interpolate(flat) i: u32 }

// a square across the way to the viewer that holds the glow
@vertex fn vs_thing(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> T {
    let b = things.b[i];
    var corner = array<vec2f, 6>(vec2f(-1.0, -1.0), vec2f(1.0, -1.0), vec2f(-1.0, 1.0), vec2f(-1.0, 1.0), vec2f(1.0, -1.0), vec2f(1.0, 1.0));
    let c = corner[v];
    let to = normalize(things.eye.xyz - b.at.xyz);
    let right = normalize(cross(vec3f(0.0, 1.0, 0.0), to));
    let up = cross(to, right);
    let world = b.at.xyz + (right * c.x + up * c.y) * b.at.w * HALO * 1.08;
    return T(surfs[0].m * vec4f(world, 1.0), world, i);
}
// the colour of a body at p (own frame), seen along `way`; miss: how near the ray passes its middle
fn body_colour(b: Body, p: vec3f, way: vec3f, miss: f32, eps: f32, mine: u32) -> vec3f {
    let s = b.at.w;
    let k = vec2f(1.0, -1.0);
    let local = normalize(k.xyy * shape_at(b, p + k.xyy * eps) + k.yyx * shape_at(b, p + k.yyx * eps)
        + k.yxy * shape_at(b, p + k.yxy * eps) + k.xxx * shape_at(b, p + k.xxx * eps));
    let n = world_way(b, local);
    let v = -way;
    let ndv = saturate(dot(n, v));
    let c = b.colour.rgb;
    let albedo = mix(c, vec3f(0.5), 0.25) * 0.3;
    // the desktop's own light on it
    var open = OPEN;
    open.sun = sun_through(b.at.xyz + world_way(b, p), mine);
    var out = albedo * light(n, open) / light(vec3f(0.0, 0.0, 1.0), OPEN);
    // its own glow is not the same on every face, so that its form shows as it turns
    let side = 0.66 + 0.5 * saturate(0.5 + 0.5 * dot(n, normalize(g.sun.xyz + vec3f(0.0, 0.0, 0.3))));
    // and its own glow: from within, brighter round the rim and along the cube's edges
    var cube = 0.0;
    let m = smoothstep(0.0, 1.0, b.shape.z);
    if b.shape.x < 0.5 { cube += 1.0 - m; }
    if b.shape.y < 0.5 { cube += m; }
    let a = abs(local);
    let edge = smoothstep(0.015, 0.3, 1.0 - max(a.x, max(a.y, a.z))) * cube;
    let rim = (1.0 - ndv) * (1.0 - ndv);
    let core = exp(-miss * miss / (0.3 * s * s));
    let bright = b.colour.w;
    let glow = bright * (0.3 * side * side + 0.6 * edge + 0.55 * rim + 0.2 * core + 0.08 * b.shape.w) * select(0.86, 1.0, g.viewport.z > 0.5);
    out += c * glow;
    // what is very bright goes towards white
    out += vec3f(max(glow - 0.75, 0.0) * 0.45);
    let shone = lamps_at(b.at.xyz + world_way(b, p), n, b.at.xyz);
    out += albedo * shone.light * 1.5;
    out += g.sun_e.rgb * open.sun * ggx(n, v, g.sun.xyz, 0.07) * 0.3 + shone.glint * 0.2;
    return saturate(out);
}
struct Shot { @location(0) colour: vec4f, @builtin(frag_depth) depth: f32 }
@fragment fn fs_thing(f: T) -> Shot {
    let b = things.b[f.i];
    let c = b.at.xyz;
    let s = b.at.w;
    let to = f.world - things.eye.xyz;
    let way = normalize(to);
    let ray = passing(things.eye.xyz, c, way);
    // the world's size of a pixel out there
    let px = max(length(fwidth(f.world)) * 0.7 * ray.at / length(to), 1e-3);
    var cover = 0.0;
    var at = ray.at;
    var body = vec3f(0.0);
    let bound = BOUND * s;
    if ray.miss < bound {
        let half = sqrt(bound * bound - ray.miss * ray.miss);
        var t = ray.at - half;
        let end = ray.at + half;
        let o = own_way(b, things.eye.xyz - c);
        let d = own_way(b, way);
        var best = 1e9;
        var best_t = t;
        for (var i = 0; i < 72; i++) {
            let dist = shape_at(b, o + d * t);
            if dist < best { best = dist; best_t = t; }
            // half a pixel in it covers the pixel; stopping at the skin would leave it half seen through
            if dist < -0.5 * px || t > end { break; }
            t += max(dist * 0.75, 0.25 * px);
        }
        cover = saturate(0.5 - best / px);
        if cover > 0.0 {
            at = best_t;
            body = body_colour(b, o + d * best_t, way, ray.miss, max(0.5 * px, 0.3), (64u + f.i) << GROUP);
        }
    }
    // the glow round it, none at the square's edge
    let r = ray.miss / s;
    let window = 1.0 - smoothstep(0.6, HALO, r);
    let night = g.viewport.z > 0.5;
    let most = select(0.24, 0.6, night);
    let halo = saturate(most * min(b.colour.w, 1.4) * window * window * exp(-max(r - 0.7, 0.0) * 1.5));
    let lit_halo = srgb(mix(b.colour.rgb, vec3f(1.0), select(0.0, 0.12, night)));
    let alpha = cover + halo * (1.0 - cover);
    if alpha <= 0.002 { discard; }
    let rgb = (srgb(body) * cover + lit_halo * halo * (1.0 - cover)) / alpha;
    let clip = surfs[0].m * vec4f(things.eye.xyz + way * at, 1.0);
    return Shot(vec4f(rgb + dither(f.clip.xy), alpha), clip.z / clip.w);
}

// ---- its shadow, on the ground, the slabs' tops and the desk ----
@vertex fn vs_shadow(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> T {
    let b = things.b[i];
    var corner = array<vec2f, 6>(vec2f(0.0, 0.0), vec2f(1.0, 0.0), vec2f(0.0, 1.0), vec2f(0.0, 1.0), vec2f(1.0, 0.0), vec2f(1.0, 1.0));
    let ground = things.eye.w;
    let low = max(g.sun.z, 0.3);
    let thrown = b.at.xy - g.sun.xy / low * (b.at.z - ground);
    // as far as a slant sun stretches the shadow of its bounds
    let most = (BOUND + 0.3) * b.at.w / low;
    var lo = min(b.at.xy - b.at.w * 2.4, thrown - most);
    var hi = max(b.at.xy + b.at.w * 2.4, thrown + most);
    // the square lies on the ground: what of the shadow lies higher is seen farther from under the eye
    let eye = things.eye.xyz;
    let out = (eye.z - ground) / max(eye.z - b.at.z, 0.25 * eye.z);
    lo = min(lo, eye.xy + (lo - eye.xy) * out);
    hi = max(hi, eye.xy + (hi - eye.xy) * out);
    let world = vec3f(mix(lo, hi, corner[v]), ground + 0.05);
    return T(surfs[0].m * vec4f(world, 1.0), world, i);
}
// The desk's parts stand at most this high over its panels.
const PARTS = 20.0;

// The topmost surface the eye sees on its way to `ground`: that, or the top of a slab or of the desk (the lamps'
// solids). at: just over it. window: it is on an app's picture. desk: it is on the console.
// on: which of the lamps' solids it is, -1 the ground.
struct Spot { at: vec3f, window: bool, desk: bool, on: i32 }
// The one of the lamps' solids a thing at p stands on: the highest top under its middle, -1 the ground.
fn under_it(p: vec3f) -> i32 {
    var on = -1;
    var high = -1e9;
    let count = min(i32(room.n.y), 16) * i32(things.slab.w);
    for (var i = 0; i < count; i++) {
        let c = room.casters[i];
        let top = c.k.y + c.k.z * max(c.k.w - p.y, 0.0);
        if top > high && top <= p.z && sd(p.xy - c.rect.xy, c.rect.zw, c.k.x) < 0.0 { on = i; high = top; }
    }
    return on;
}
fn seen_on(ground: vec3f) -> Spot {
    let eye = things.eye.xyz;
    let way = normalize(ground - eye);
    var best = length(ground - eye);
    var window = false;
    var desk = false;
    var on = -1;
    let count = min(i32(room.n.y), 16) * i32(things.slab.w);
    for (var i = 0; i < count; i++) {
        let c = room.casters[i];
        let rise = c.k.z;
        // its level top, and the part that rises towards -y past k.w (a desk's leaning panel)
        var t = (c.k.y + 0.05 - eye.z) / way.z;
        var p = eye + way * t;
        if rise > 0.0 && p.y < c.k.w {
            t = (c.k.y + 0.05 + rise * (c.k.w - eye.y) - eye.z) / (way.z + rise * way.y);
            p = eye + way * t;
            if p.y >= c.k.w { continue; }
        }
        if t <= 0.0 || t >= best || sd(p.xy - c.rect.xy, c.rect.zw, c.k.x) >= 0.0 { continue; }
        best = t;
        on = i;
        desk = rise > 0.0;
        let q = p.xy - c.rect.xy;
        let rim = things.slab.x;
        // a slab's window lies inside its rim and under its bar
        window = rise <= 0.0 && abs(q.x) < c.rect.z - rim && q.y > things.slab.y - c.rect.w && q.y < c.rect.w - rim;
    }
    return Spot(eye + way * best, window, desk, on);
}
@fragment fn fs_shadow(f: T) -> Shot {
    let b = things.b[f.i];
    let spot = seen_on(f.world);
    let q = spot.at;
    // the world's size of a pixel there, taken on the ground, which has no edges to jump at
    let pixel = length(fwidth(f.world.xy)) * 0.7 * distance(q, things.eye.xyz) / distance(f.world, things.eye.xyz);
    let c = b.at.xyz;
    let s = b.at.w;
    let way = normalize(g.sun.xyz);
    let ray = passing(q, c, way);
    var cover = 0.0;
    let bound = BOUND * s + 0.3 * s;
    let old = sun.head.x < 0.0;
    if old && ray.miss < bound {
        let half = sqrt(bound * bound - ray.miss * ray.miss);
        var t = max(ray.at - half, 0.0);
        let end = ray.at + half;
        let o = own_way(b, q - c);
        let d = own_way(b, way);
        // sharper than a panel's shadow: a thing hangs high, and with that softness every shape throws the same oval
        let pen = min(g.sun.w, 0.05);
        var best = 1.0;
        for (var i = 0; i < 32; i++) {
            let dist = shape_at(b, o + d * t);
            best = min(best, dist / (t * pen + 1.0));
            if best < -1.0 || t > end { break; }
            t += max(dist * 0.7, 1.5 + 0.1 * t * pen);
        }
        cover = 1.0 - smoothstep(-1.0, 1.0, best);
        // none at the bound's edge
        cover *= smoothstep(0.0, 0.2 * s, bound - ray.miss);
    }
    let over = q.xy - c.xy;
    let close = select(0.0, 0.16, old) * exp(-dot(over, over) / (0.9 * s * s));
    let up = vec3f(0.0, 0.0, 1.0);
    let open = dot(light(up, OPEN), LUMA);
    let left = dot(light(up, Occ(1.0 - cover, 1.0 - close, 1.0, 0.0, vec3f(0.0))), LUMA) / open;
    // where the lamps light the ground there is less for a shadow to take
    let shone = lamps_at(q, up, vec3f(1e9));
    let filled = dot(shone.light, LUMA) * select(0.6, 5.0, g.viewport.z > 0.5);
    var kept = saturate((left + filled) / (1.0 + filled));
    // on an app's picture as much as "Shadows on apps" says, as the desk's own shadow
    if spot.window { kept = mix(kept, 1.0, things.slab.z); }
    var a = 1.0 - pow(kept, 1.0 / 2.2);
    var rgb = vec3f(0.0);
    if b.k.x > 0.0 && spot.on == under_it(c) {
        let ring = saturate(0.5 - (abs(length(over) - b.k.x) - 1.0) / max(pixel, 1e-3));
        let t = token(2u);
        rgb = t.rgb * ring / max(ring + a * (1.0 - ring), 1e-4);
        a = ring + a * (1.0 - ring);
    }
    if a <= 0.002 { discard; }
    // on the console it goes on across the dials and keys that stand on it: its depth is taken nearer the eye
    let closer = select(q, q + (things.eye.xyz - q) * (PARTS / (things.eye.z - q.z)), spot.desk);
    let clip = surfs[0].m * vec4f(closer, 1.0);
    return Shot(vec4f(rgb, a + dither(f.clip.xy)), clip.z / clip.w);
}

// ---- from the sun, into its own tile of the sun's picture (sun.wgsl) ----
struct Cc { @builtin(position) clip: vec4f, @location(0) u: vec2f, @location(1) @interpolate(flat) i: u32 }
// a square over the tile; the instance: which object
@vertex fn vs_cast_thing(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Cc {
    let c = sun.casts[i];
    var corner = array<vec2f, 6>(vec2f(0.0, 0.0), vec2f(1.0, 0.0), vec2f(0.0, 1.0), vec2f(0.0, 1.0), vec2f(1.0, 0.0), vec2f(1.0, 1.0));
    let t = corner[v] * c.tile.zw;
    return Cc(vec4f((c.tile.xy + t) / sun.size.xy * 2.0 - 1.0, 0.0, 1.0), c.at.xy + t * c.at.z, i);
}
// down the sun's ray through this texel from over the thing: where it first meets it
@fragment fn fs_cast_thing(f: Cc) -> @location(0) vec4f {
    let c = sun.casts[f.i];
    let b = things.b[u32(c.k.z)];
    let bound = BOUND * b.at.w;
    let top = b.at.z + bound;
    let way = -normalize(vec3f(sun.head.zw, 1.0));
    let start = vec3f(f.u + sun.head.zw * (top - sun.head.y), top);
    let ray = passing(start, b.at.xyz, way);
    if ray.miss >= bound { discard; }
    let half = sqrt(bound * bound - ray.miss * ray.miss);
    var t = max(ray.at - half, 0.0);
    let end = ray.at + half;
    let o = own_way(b, start - b.at.xyz);
    let d = own_way(b, way);
    for (var i = 0; i < 48; i++) {
        let dist = shape_at(b, o + d * t);
        if dist < 0.5 { return vec4f(1.0, start.z + way.z * t - sun.head.y, 0.0, 0.0); }
        t += max(dist * 0.75, 0.5);
        if t > end { break; }
    }
    discard;
}
