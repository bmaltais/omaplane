// What a thing's app brings of its own (behind common.wgsl, sun.wgsl, lamp.wgsl and slug.wgsl): its
// model, lit by the desk's daylight and by every lamp, shaded by its own ground; balls where its lamps are; its
// words; its soft bodies; its falling drops. All in the thing's own frame, in half sizes (thing.kind).

const HEIGHTS = 192;
struct Ball { at: vec4f, colour: vec4f }        // at.w: its radius; colour.w: the lamp's strength
struct Puff { at: vec4f, radii: vec4f, colour: vec4f, make: vec4f, pin: vec4f } // at.w: density; radii.w: which billows; make: thing.kind.Soft's base, billows, streaks, clears
struct Fall { lo: vec4f, hi: vec4f, way: vec4f, colour: vec4f } // w: how many, the streak's length, the width
struct Glyph { at: vec4f, right: vec4f, up: vec4f, box: vec4f, band: vec4f, colour: vec4f } // at.w: bands; right.w: where they start
// what a model may have beside a plain one (rich.wgsl; brought_send.blood packs it). pics: how many pictures the
// card holds, whether with their surfaces, and a bit for each that multiplies the vertex colour. cast_x cast_y cast_z: the rows that take an own place into what
// the model's sun sees. sunway: the way to that sun (own), and which light it is: -1 none, 0 the desk's daylight,
// 1 and 2 the model's own lamps (copies.wgsl). The rest only for a model with surroundings (thing.kind):
// sun: the way to its sun (own), w: how strongly what glows glows. sunlight: that sun's colour times its
// strength, w: the haze. sky, ground: their light. shares, settles, lying: what the moment has made of the
// surfaces (thing.kind.Coat): the shares; what settles (colour, how much); the line, what lies on copies, wet.
struct Rich { pics: vec4f, cast_x: vec4f, cast_y: vec4f, cast_z: vec4f, sunway: vec4f, sun: vec4f, sunlight: vec4f, sky: vec4f, ground: vec4f, shares: array<vec4f, 2>, settles: vec4f, lying: vec4f, spare: array<vec4f, 3> }
// brought_send.blood packs it, and the head and the rich words go apart (`Seen`, gpu_models.blood). r0 r1 r2: the rows that take a world way into the thing's own. mid: its middle,
// half its size. light: the desk's daylight on it, its clock, how many soft bodies. key: the brighter of that
// daylight and its strongest lamp, a place (w 1) or a way of the world (w 0); key_colour.w: how many balls.
// lo, hi: its model's bounds; hi.w: how many letters. light.w: 1 when it has surroundings. eye: the viewer. cloud: the ball round its soft bodies.
// ink: the desk's colour for text, for the letters that take it (their colour.w is 1). alone: the lamps that light
// this model only (at.w their reach, colour.w their strength, 0: none).
// what of a block holds what a camera sees, each target's own
struct Seen {
    r0: vec4f, r1: vec4f, r2: vec4f, mid: vec4f,
    light: vec4f, key: vec4f, key_colour: vec4f, lo: vec4f, hi: vec4f, eye: vec4f, cloud: vec4f,
    ink: vec4f,
    alone: array<Ball, 2>,
    rich: Rich,
}
@group(0) @binding(19) var<storage, read> seen: array<Seen, 8>;
struct Slot {
    // where the head would be: it is in `Seen`, as the rich words are
    head: array<vec4f, 16>,
    balls: array<Ball, 8>,
    soft: array<Puff, 48>,
    falls: array<Fall, 4>,
    glyphs: array<Glyph, 512>,
    height: array<f32, 36864>,
    was_rich: array<vec4f, 16>,
    // what hides the sky from the model (brought.blood: `sky_picture`)
    around: array<f32, 49152>,
    // how the fittings are turned (a quaternion) and what about (thing.kind.Swing)
    swing: vec4f,
    about: vec4f,
    // of each ball the share that is not lit, below 0 when the light is on its left
    unlit: array<vec4f, 2>,
}
// never loaded as a whole: a block is 400 kB
@group(1) @binding(0) var<storage, read> slots: array<Slot, 8>;

// an instance number: which body, whether it is its fittings that are drawn, the block it reads, and which of its
// letters, balls or drops
const FITTED = 0x800000u;
fn body_of(id: u32) -> u32 { return id >> 24u; }
fn slot_of(id: u32) -> u32 { return (id >> 16u) & 7u; }
fn part_of(id: u32) -> u32 { return id & 65535u; }

// a way, and a place, of the fittings as they are turned
fn swung_way(s: u32, v: vec3f) -> vec3f {
    let q = slots[s].swing;
    return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}
fn swung(s: u32, p: vec3f) -> vec3f { return slots[s].about.xyz + swung_way(s, p - slots[s].about.xyz); }
fn turned_out(s: u32, v: vec3f) -> vec3f { return seen[s].r0.xyz * v.x + seen[s].r1.xyz * v.y + seen[s].r2.xyz * v.z; }
fn turned_in(s: u32, v: vec3f) -> vec3f { return vec3f(dot(seen[s].r0.xyz, v), dot(seen[s].r1.xyz, v), dot(seen[s].r2.xyz, v)); }
fn to_world(s: u32, p: vec3f) -> vec3f { return seen[s].mid.xyz + turned_out(s, (p - vec3f(0.0, 0.0, 1.0)) * seen[s].mid.w); }
fn to_own(s: u32, w: vec3f) -> vec3f { return turned_in(s, w - seen[s].mid.xyz) / seen[s].mid.w + vec3f(0.0, 0.0, 1.0); }
// the way from p (own) to what models a soft body or a drop, own
fn key_way(s: u32, p: vec3f) -> vec3f {
    let k = seen[s].key;
    if k.w > 0.5 { return normalize(k.xyz - p); }
    return turned_in(s, normalize(k.xyz));
}
fn corner_of(v: u32) -> vec2f {
    var corner = array<vec2f, 6>(vec2f(0.0, 0.0), vec2f(1.0, 0.0), vec2f(0.0, 1.0), vec2f(0.0, 1.0), vec2f(1.0, 0.0), vec2f(1.0, 1.0));
    return corner[v];
}
// a square across the way to the viewer round `at` of the world, `r` to each side
fn facing_square(s: u32, at: vec3f, r: f32, v: u32) -> vec3f {
    let to = normalize(to_world(s, seen[s].eye.xyz) - at);
    let right = normalize(cross(vec3f(0.0, 1.0, 0.0), to));
    let up = cross(to, right);
    let c = corner_of(v) * 2.0 - 1.0;
    return at + (right * c.x + up * c.y) * r;
}
const NOTHING = vec4f(2.0, 2.0, 0.0, 1.0);

// ---- the height picture, and what the ground of the model hides ----
fn cell_height(s: u32, c: vec2i) -> f32 {
    let q = vec2u(clamp(c, vec2i(0), vec2i(HEIGHTS - 1)));
    return slots[s].height[q.y * u32(HEIGHTS) + q.x];
}
fn ground(s: u32, p: vec2f) -> f32 {
    let lo = seen[s].lo.xy;
    let c = (p - lo) / max(seen[s].hi.xy - lo, vec2f(0.001)) * f32(HEIGHTS) - 0.5;
    let i = vec2i(floor(c));
    let f = c - floor(c);
    let a = cell_height(s, i);
    let b = cell_height(s, i + vec2i(1, 0));
    let d = cell_height(s, i + vec2i(0, 1));
    let e = cell_height(s, i + vec2i(1, 1));
    // beside a cell with nothing there is no slope to follow
    if min(min(a, b), min(d, e)) < -999.0 { return cell_height(s, vec2i(floor(c + 0.5))); }
    return mix(mix(a, b, f.x), mix(d, e, f.x), f.y);
}
fn cell_size(s: u32) -> f32 {
    let span = seen[s].hi.xy - seen[s].lo.xy;
    return max(span.x, span.y) / f32(HEIGHTS);
}
// how much of the light from `way` (own, of length 1) and no farther than `reach` the ground leaves to p
fn over_ground(s: u32, p: vec3f, way: vec3f, reach: f32) -> f32 {
    let lo = seen[s].lo.xyz;
    let hi = seen[s].hi.xyz;
    let cell = cell_size(s);
    var t = 0.5 * cell;
    var step = 1.2 * cell;
    var open = 1.0;
    // 48 growing steps reach past four half sizes
    for (var k = 0; k < 48; k++) {
        if t > reach { break; }
        let q = p + way * t;
        if q.z > hi.z || any(q.xy < lo.xy) || any(q.xy > hi.xy) { break; }
        // the lamp has a size: the edge is the softer the longer the way
        open = min(open, saturate((q.z - ground(s, q.xy)) / (0.01 + 0.05 * t) + 0.7));
        if open <= 0.0 { break; }
        t += step;
        step *= 1.07;
    }
    return open;
}
// how much comes through the soft bodies to p from `way`
fn through_soft(s: u32, p: vec3f, way: vec3f) -> f32 {
    var tau = 0.0;
    for (var i = 0u; i < u32(seen[s].light.z); i++) {
        let at = slots[s].soft[i].at;
        let radii = max(slots[s].soft[i].radii.xyz, vec3f(0.001));
        let o = (p - at.xyz) / radii;
        let d = way / radii;
        let a = dot(d, d);
        let t = -dot(o, d) / a;
        let near = o + d * t;
        // the share of it that lies on the way
        // a billowy body is dense for its crisp edge, which its shade on the ground need not be
        tau += at.w * (1.0 - 0.5 * slots[s].soft[i].make.y) * exp(-3.0 * dot(near, near)) * smoothstep(-1.0, 1.0, t * sqrt(a));
    }
    return exp(-tau);
}

// ---- a model with surroundings: one curve for all that is lit by them, and the air ----
// as it is up to most of the way to white, then ever closer to white
fn toned(c: vec3f) -> vec3f {
    let t = 0.55;
    return select(c, t + (1.0 - t) * (1.0 - exp(-(c - t) / (1.0 - t))), c > vec3f(t));
}
// the colour c of what is at p (own), as seen through the model's air: the more of it the further the point is
// behind the model's near edge
fn aired(s: u32, p: vec3f, c: vec3f) -> vec3f {
    let haze = seen[s].rich.sunlight.w;
    if haze <= 0.0 { return c; }
    let eye = seen[s].eye.xyz;
    let far = max(length(eye - p) - length(eye - vec3f(0.0, 0.0, 1.0)) + 1.0, 0.0);
    return mix(c, seen[s].rich.sky.rgb, 1.0 - exp(-haze * far));
}

// ---- the model ----
struct Mv {
    @builtin(position) clip: vec4f, @location(0) world: vec3f, @location(1) own: vec3f, @location(2) normal: vec3f,
    @location(3) colour: vec3f, @location(4) stuff: vec3f, @location(5) shade: vec2f, @location(6) @interpolate(flat) id: u32,
}
// `material`: how rough, plus twice the eighths of its glow, plus 128 times the eighths of the light it lets
// through (thing.kind: `material`, `lets_through`). Out: rough, glow, through.
fn stuff_of(material: f32) -> vec3f {
    let eighths = floor(material * 0.5);
    let thin = floor(eighths / 64.0);
    return vec3f(material - 2.0 * eighths, (eighths - 64.0 * thin) * 0.125, thin * 0.125);
}
@vertex fn vs_model(@location(0) at: vec3f, @location(1) face: vec3f, @location(2) colour: vec3f, @location(3) material: f32, @builtin(instance_index) id: u32) -> Mv {
    let s = slot_of(id);
    var pos = at;
    var normal = face;
    if (id & FITTED) != 0u { pos = swung(s, at); normal = swung_way(s, face); }
    let world = to_world(s, pos);
    // what the soft bodies leave of the daylight and of the key light: smooth enough to be asked at the corners
    var shade = vec2f(1.0);
    if seen[s].light.z > 0.0 {
        shade = vec2f(through_soft(s, pos, turned_in(s, normalize(vec3f(sun.head.zw, 1.0)))), through_soft(s, pos, key_way(s, pos)));
    }
    return Mv(surfs[0].m * vec4f(world, 1.0), world, pos, normal, colour, stuff_of(material), shade, id);
}
// how much of the lamp at l the other objects leave to q
fn past_others(q: vec3f, l: vec3f, mine: u32) -> f32 {
    let group = f32(mine >> GROUP);
    var seen = 1.0;
    for (var i = 0; i < i32(sun.size.z); i++) {
        if sun.solids[i].k.x == group { continue; }
        seen *= 1.0 - hidden(sun.solids[i], q, l);
    }
    return seen;
}
// a point of a model as it is lit: where it is, the way its face points (own, towards the side that is seen),
// its colour, how rough and glowing, what its soft bodies leave of the lights, and whose it is. sunlit: which
// light its sun's picture is of (`Rich.sunway`; -1: none) and how much of it comes here
struct Point { s: u32, mine: u32, world: vec3f, own: vec3f, own_n: vec3f, albedo: vec3f, rough: f32, glow: f32, shade: vec2f, sunlit: vec2f }
// seen from both sides: the normal is taken to the face that is seen
fn seen_normal(s: u32, own: vec3f, normal: vec3f) -> vec3f {
    var face = cross(dpdx(own), dpdy(own));
    if dot(face, seen[s].eye.xyz - own) < 0.0 { face = -face; }
    var own_n = normalize(normal);
    if dot(own_n, face) < 0.0 { own_n = -own_n; }
    return own_n;
}
// what the lamps give a point: their light on it (`shone`), how much of them reaches it, and what it mirrors.
// n: the way of its face (world), v: to the viewer, a: its roughness squared, off: where its ground's shadow is
// asked from (own)
struct Lit { shone: vec3f, much: f32, glint: vec3f }
fn lamps_on(p: Point, n: vec3f, v: vec3f, a: f32, off: vec3f) -> Lit {
    let s = p.s;
    let q = p.world;
    let half = seen[s].mid.w;
    var out = Lit(vec3f(0.0), 0.0, vec3f(0.0));
    let desks = min(i32(room.n.x), 8);
    for (var i = 0; i < desks + 2; i++) {
        var at = vec4f(0.0);
        var colour = vec4f(0.0);
        if i < desks {
            at = room.lamps[i].at;
            colour = room.lamps[i].colour;
        } else {
            let own = seen[s].alone[i - desks];
            at = vec4f(to_world(s, own.at.xyz), own.at.w * half);
            colour = own.colour;
        }
        let to = at.xyz - q;
        let d = length(to);
        if colour.w <= 0.0 || d >= at.w { continue; }
        let dir = to / max(d, 1e-3);
        let facing = saturate((dot(n, dir) + 0.15) / 1.15);
        if facing <= 0.0 { continue; }
        // as lamps_at has it
        let x = d / at.w;
        let left = 1.0 - x * x;
        var k = colour.w * left * left / (1.0 + 5.0 * x * x);
        if p.sunlit.x > 0.0 && i == desks + i32(p.sunlit.x) - 1 {
            k *= p.sunlit.y * p.shade.y;
        } else {
            k *= over_ground(s, off, turned_in(s, dir), d / half - 0.05) * p.shade.y;
        }
        // a lamp of the model's own is not behind anything of the desk's
        if i < desks { k *= past_others(q, at.xyz, p.mine); }
        out.shone += colour.rgb * k * facing;
        out.much += k * facing;
        out.glint += colour.rgb * k * ggx(n, v, dir, a);
    }
    return out;
}
// its colour in the desk's daylight and by every lamp
fn desk_lit(p: Point) -> vec3f {
    let s = p.s;
    let mine = p.mine;
    let n = turned_out(s, p.own_n);
    let q = p.world;
    let off = p.own + p.own_n * 1.5 * cell_size(s);
    let albedo = p.albedo;
    let day = seen[s].light.x;
    let v = normalize(to_world(s, seen[s].eye.xyz) - q);
    let rough = p.rough;
    let a = max(rough * rough, 0.04);
    // the desk's daylight, past the model's own ground, its soft bodies and the other objects
    var open = OPEN;
    if day > 0.0 {
        var own_shade = p.sunlit.y;
        if p.sunlit.x != 0.0 { own_shade = over_ground(s, off, turned_in(s, normalize(vec3f(sun.head.zw, 1.0))), 100.0); }
        open.sun = sun_through(q, mine) * own_shade * p.shade.x;
        open.sky = sky_seen(q, mine);
    }
    var c = albedo * light(n, open) / light(vec3f(0.0, 0.0, 1.0), OPEN) * day;
    let lit = lamps_on(p, n, v, a, off);
    let glint = g.sun_e.rgb * (open.sun * day * ggx(n, v, g.sun.xyz, a)) + lit.glint;
    // the darker the daylight on it, the more a lamp adds
    let adds = mix(1.9, 0.7, saturate(day));
    c = c * (1.0 - 0.25 * min(lit.much, 1.0) * saturate(day)) + (albedo + 0.015) * lit.shone * adds + glint * (1.0 - rough) * 0.3;
    // what glows shows its own colour, and what glows hard goes towards white
    let glow = p.glow;
    return mix(c, albedo * max(glow, 1.0), saturate(glow)) + vec3f(max(glow - 1.0, 0.0) * 0.12);
}
@fragment fn fs_model(f: Mv) -> @location(0) vec4f {
    let s = slot_of(f.id);
    let mine = (64u + body_of(f.id)) << GROUP;
    let own_n = seen_normal(s, f.own, f.normal);
    let c = desk_lit(Point(s, mine, f.world, f.own, own_n, f.colour, f.stuff.x, f.stuff.y, f.shade, vec2f(-1.0, 1.0)));
    return vec4f(srgb(saturate(c)) + dither(f.clip.xy), 1.0);
}
// into its own tile of the sun's picture, as the mesh is (cast.wgsl)
struct Cm { @builtin(position) clip: vec4f, @location(0) h: f32 }
@vertex fn vs_cast_model(@location(0) pos: vec3f, @builtin(instance_index) id: u32) -> Cm {
    let c = sun.casts[part_of(id)];
    let s = slot_of(id);
    var own = pos;
    if (id & FITTED) != 0u { own = swung(s, pos); }
    let w = to_world(s, own);
    let t = c.tile.xy + (in_sun_plane(w) - c.at.xy) / c.at.z;
    return Cm(vec4f(t / sun.size.xy * 2.0 - 1.0, 0.0, 1.0), w.z - sun.head.y);
}
@fragment fn fs_cast_model(f: Cm) -> @location(0) vec4f { return vec4f(1.0, max(f.h, 0.0), 0.0, 0.0); }

// ---- a ball where a lamp is, with its glow ----
struct Shot { @location(0) colour: vec4f, @builtin(frag_depth) depth: f32 }
struct B { @builtin(position) clip: vec4f, @location(0) world: vec3f, @location(1) @interpolate(flat) id: u32 }
const AROUND = 3.5;
@vertex fn vs_ball(@builtin(vertex_index) v: u32, @builtin(instance_index) id: u32) -> B {
    let s = slot_of(id);
    let ball = slots[s].balls[part_of(id)];
    let r = ball.at.w * seen[s].mid.w;
    if r <= 0.0 { return B(NOTHING, vec3f(0.0), id); }
    let world = facing_square(s, to_world(s, ball.at.xyz), r * AROUND, v);
    return B(surfs[0].m * vec4f(world, 1.0), world, id);
}
// the ball itself hides what is behind it, so it is drawn first and writes its depth
@fragment fn fs_ball(f: B) -> Shot {
    let shot = ball_of(f);
    if shot.cover < 0.5 { discard; }
    return Shot(vec4f(shot.colour, 1.0), shot.depth);
}
// its edge and its glow go over everything, last
@fragment fn fs_halo(f: B) -> Shot {
    let shot = ball_of(f);
    let s = slot_of(f.id);
    let ball = slots[s].balls[part_of(f.id)];
    // a glowing ball (the sun) has no phase: with soft bodies over any of it, one even pale soft disc goes over
    // all of it, so that what of them cuts across it is not read as a dark part
    if slots[s].unlit[part_of(f.id) >> 2u][part_of(f.id) & 3u] == 0.0 && shot.far < 1.25 {
        let veiled = smoothstep(0.15, 0.6, veiled_ball(s, ball.at.xyz, ball.at.w));
        if veiled > 0.0 {
            let pale = mix(vec3f(0.6, 0.62, 0.66), vec3f(1.0, 0.96, 0.86), saturate(ball.colour.w));
            let disc = 0.86 * veiled * (1.0 - smoothstep(0.7, 1.25, shot.far));
            // its glow goes on round the disc, so that there is no dark ring between them
            let glow = shot.alpha * (1.0 - shot.cover);
            let alpha = max(glow, disc + shot.alpha * shot.cover * (1.0 - veiled));
            if alpha <= 0.003 { discard; }
            // reversed depth: a hair nearer than its own, which the ball wrote
            return Shot(vec4f(mix(shot.colour, pale, saturate(disc / alpha)), alpha), shot.depth + 1e-5);
        }
    }
    if shot.cover < 0.5 {
        if shot.alpha <= 0.003 { discard; }
        return Shot(vec4f(shot.colour, shot.alpha), shot.depth);
    }
    // behind soft bodies it stays to be found, as a pale disc: it may be a handle
    let hidden = 1.0 - through_soft(s, ball.at.xyz, normalize(seen[s].eye.xyz - ball.at.xyz));
    let pale = 0.5 * smoothstep(0.25, 0.8, hidden) * shot.cover;
    if pale <= 0.003 { discard; }
    return Shot(vec4f(mix(shot.colour, vec3f(1.0), 0.55), pale), shot.depth + 1e-5);
}
// how much of a ball of radius r at `at` (own) soft bodies hide where they hide it most: its middle and four
// points of its rim as the eye sees it
fn veiled_ball(s: u32, at: vec3f, r: f32) -> f32 {
    let dir = normalize(seen[s].eye.xyz - at);
    let right = normalize(cross(dir, vec3f(0.0, 0.0, 1.0)) + vec3f(1e-6, 0.0, 0.0));
    let up = cross(right, dir);
    let rim = array<vec3f, 5>(vec3f(0.0), right, -right, up, -up);
    var most = 0.0;
    for (var k = 0; k < 5; k++) { most = max(most, 1.0 - through_soft(s, at + rim[k] * r * 0.8, dir)); }
    return most;
}
struct Orb { colour: vec3f, alpha: f32, cover: f32, depth: f32, far: f32 }
fn ball_of(f: B) -> Orb {
    let s = slot_of(f.id);
    let ball = slots[s].balls[part_of(f.id)];
    let r = ball.at.w * seen[s].mid.w;
    let at = to_world(s, ball.at.xyz);
    let eye = to_world(s, seen[s].eye.xyz);
    let way = normalize(f.world - eye);
    let t = max(dot(at - eye, way), 0.0);
    let miss = length(eye + way * t - at);
    let px = max(length(fwidth(f.world)) * 0.7, 1e-3);
    let cover = saturate(0.5 - (miss - r) / px);
    let strong = saturate(ball.colour.w);
    let colour = ball.colour.rgb * strong;
    let far = miss / r;
    let halo = 0.5 * strong * exp(-max(far - 1.0, 0.0) * 2.0) * (1.0 - smoothstep(0.6 * AROUND, AROUND, far)) * mix(1.0, 0.55, saturate(seen[s].light.x));
    // a ball lit from one side: its light comes from that side of the screen, however the view is turned
    let unlit = slots[s].unlit[part_of(f.id) >> 2u][part_of(f.id) & 3u];
    let right = normalize(dpdx(f.world));
    let turn = 1.0 - 2.0 * abs(unlit);
    let toward = select(1.0, -1.0, unlit < 0.0) * sqrt(1.0 - turn * turn) * dot(eye + way * t - at, right) / r + turn * sqrt(saturate(1.0 - far * far));
    let edge = px / r;
    let face = select(smoothstep(-edge, edge, toward), 1.0, unlit == 0.0);
    // one that glows goes white in the middle; one that is lit keeps its colour, a little darker towards its limb, so
    // that it is found on a light desk, and its dark part is a faint slate
    let glowing = mix(colour, vec3f(1.0), 0.7 * saturate(1.0 - far * far));
    let core = select(colour * (0.75 + 0.25 * sqrt(saturate(1.0 - far * far))), glowing, unlit == 0.0);
    let slate = dot(colour, vec3f(0.3333)) * vec3f(0.27, 0.3, 0.37);
    let skin = mix(srgb(slate), srgb(core), face);
    let glow = halo * (1.0 - abs(unlit));
    let shown = cover + glow * (1.0 - cover);
    let rgb = (skin * cover + srgb(ball.colour.rgb) * glow * (1.0 - cover)) / max(shown, 1e-4);
    let clip = surfs[0].m * vec4f(eye + way * (t - sqrt(max(r * r - miss * miss, 0.0))), 1.0);
    return Orb(rgb + dither(f.clip.xy), shown, cover, clip.z / clip.w, far);
}

// ---- words: the desk's glyph outlines on a plane of the thing's ----
struct W { @builtin(position) clip: vec4f, @location(0) em: vec2f, @location(1) @interpolate(flat) id: u32 }
@vertex fn vs_word(@builtin(vertex_index) v: u32, @builtin(instance_index) id: u32) -> W {
    let s = slot_of(id);
    let k = slots[s].glyphs[part_of(id)];
    // room for the edge's half pixel
    let em = mix(k.box.xy - 0.08, k.box.zw + 0.08, corner_of(v));
    var own = k.at.xyz + k.right.xyz * em.x + k.up.xyz * em.y;
    // up.w: the word is of the fittings
    if k.up.w > 0.5 { own = swung(s, own); }
    let at = to_world(s, own);
    // a hair towards the viewer, so that words lying on the ground are on it and not in it
    let eye = to_world(s, seen[s].eye.xyz);
    let world = at + normalize(eye - at) * 0.012 * seen[s].mid.w;
    return W(surfs[0].m * vec4f(world, 1.0), em, id);
}
@fragment fn fs_word(f: W) -> @location(0) vec4f {
    let s = slot_of(f.id);
    let k = slots[s].glyphs[part_of(f.id)];
    let per_em = 1.0 / max(fwidth(f.em), vec2f(1e-5));
    let bands = u32(k.at.w);
    let cover = pow(slug(f.em, per_em, k.band, u32(k.right.w), bands, bands), g.viewport.w);
    if cover <= 0.0 { discard; }
    let colour = select(k.colour.rgb, seen[s].ink.rgb, k.colour.w > 0.5);
    return vec4f(srgb(colour) + dither(f.clip.xy), cover);
}

// ---- soft bodies: the ray through all of them at once, so that they merge ----
// 0 to 1 by the whole part of p, in integers: a float hash gave one corner of the noise two values from the two
// cells beside it, which showed as squares in the soft bodies
fn hash13(p: vec3f) -> f32 {
    let q = vec3u(vec3i(p));
    var n = q.x * 1597334677u ^ q.y * 3812015801u ^ q.z * 2798796415u;
    n = (n ^ (n >> 16u)) * 2246822519u;
    n = (n ^ (n >> 13u)) * 3266489917u;
    return f32((n ^ (n >> 16u)) >> 8u) / 16777216.0;
}
fn noise(p: vec3f) -> f32 {
    let i = floor(p);
    var f = p - i;
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(mix(hash13(i), hash13(i + vec3f(1.0, 0.0, 0.0)), f.x), mix(hash13(i + vec3f(0.0, 1.0, 0.0)), hash13(i + vec3f(1.0, 1.0, 0.0)), f.x), f.y),
        mix(mix(hash13(i + vec3f(0.0, 0.0, 1.0)), hash13(i + vec3f(1.0, 0.0, 1.0)), f.x), mix(hash13(i + vec3f(0.0, 1.0, 1.0)), hash13(i + vec3f(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}
// 0 to 1: three of them to a cell, for where its billow sits
fn hash33(p: vec3f) -> vec3f {
    let q = vec3u(vec3i(p));
    var n = q.x * 1597334677u ^ q.y * 3812015801u ^ q.z * 2798796415u;
    n = (n ^ (n >> 16u)) * 2246822519u;
    n = (n ^ (n >> 13u)) * 3266489917u;
    n = n ^ (n >> 16u);
    return vec3f(f32(n & 1023u), f32((n >> 10u) & 1023u), f32((n >> 20u) & 1023u)) / 1023.0;
}
// round billows side by side: 1 at the heart of one, towards 0 in the creases between them (the eight cells round p)
fn bumps(p: vec3f) -> f32 {
    let i = floor(p - 0.5);
    var near = 4.0;
    for (var k = 0u; k < 8u; k++) {
        let c = i + vec3f(f32(k & 1u), f32((k >> 1u) & 1u), f32(k >> 2u));
        let d = c + 0.05 + 0.9 * hash33(c) - p;
        near = min(near, dot(d, d));
    }
    return saturate(1.0 - sqrt(near));
}

// as many as a thing may have, so that none is ever left out: one that came and went would change a shape at once
const HIT = 48;
// the bodies the ray meets and the stretch of it each takes; `close_by`: those round the step it is at
var<private> hit: array<u32, HIT>;
var<private> spans: array<vec2f, HIT>;
var<private> hits: i32;
var<private> close_by: array<u32, HIT>;
var<private> closes: i32;
// what the soft bodies are at a point: `inside` is above 0 within them (1 at a middle), their colour and make
// there, how high in them it is (-1 to 1), what their billows are counted from, and their optical depth through
struct Body { inside: f32, colour: vec3f, make: vec4f, high: f32, origin: vec3f, seeded: vec3f, thick: f32 }
fn body_at(s: u32, p: vec3f) -> Body {
    var sum = 0.0;
    var colour = vec3f(0.0);
    var make = vec4f(0.0);
    var high = 0.0;
    var origin = vec3f(0.0);
    var seeded = vec3f(0.0);
    var thick = 0.0;
    for (var k = 0; k < closes; k++) {
        let b = close_by[k];
        let at = slots[s].soft[b].at;
        let radii = max(slots[s].soft[b].radii.xyz, vec3f(0.001));
        let m = slots[s].soft[b].make;
        let q = (p - at.xyz) / radii;
        // cut flat below
        let c = 1.0 - max(length(q), -q.z / max(m.x, 0.05));
        // one that is only just coming is small, so that none joins the others with a step
        let w = saturate(at.w * 4.0) * exp(7.0 * max(c, -2.0));
        sum += w;
        colour += w * slots[s].soft[b].colour.rgb;
        make += w * m;
        high += w * q.z;
        origin += w * slots[s].soft[b].pin.xyz;
        seeded += w * vec3f(0.037, 0.061, 0.029) * slots[s].soft[b].radii.w;
        thick += w * at.w / radii.z;
    }
    let by = 1.0 / max(sum, 1e-9);
    return Body(log(max(sum, 1e-9)) / 7.0, colour * by, make * by, high * by, origin * by, seeded * by, thick * by);
}
// how much it takes of the light a half size of way, at p; `fine`: with the smallest billows too
fn thickness(s: u32, p: vec3f, b: Body, fine: bool) -> f32 {
    let billows = b.make.y;
    // nothing reaches further out than its billows do
    if b.inside < -0.55 { return 0.0; }
    let drawn = vec3f(1.0, 1.0, 1.0 - 0.9 * b.make.z);
    var k = (p - b.origin) * drawn;
    let edge = mix(0.75, 0.09, billows);
    // deep inside or well outside, no noise changes it: not asked
    if b.inside > edge + 0.6 {
        return ground_fade(s, p, b.thick);
    }
    var rough = 0.0;
    if billows > 0.01 {
        var n = 0.62 * bumps(k * 14.0);
        // outside whatever the smaller ones add: they are not asked
        if b.inside + billows * (n + 0.56 - 0.42) * 1.6 + 0.3 * (1.0 - billows) <= 0.0 { return 0.0; }
        n += 0.38 * bumps(k * 33.0);
        if fine { n = 0.82 * n + 0.18 * bumps(k * 70.0); }
        rough = billows * (n - 0.42) * 1.6;
        // a flat base stays flat
        if b.make.x < 0.99 { rough *= mix(0.2, 1.0, smoothstep(-b.make.x, 0.1, b.high)); }
    }
    // the seed moves the soft swell alone: counted from, it would smear the billows where bodies join
    if billows < 0.8 {
        let j = k + b.seeded * drawn;
        rough += (0.8 - billows) * (0.67 * noise(j * 7.0) + 0.33 * noise(j * 16.0) - 0.5) * 1.1;
    }
    return ground_fade(s, p, smoothstep(0.0, edge, b.inside + rough) * b.thick);
}
// the ground is in the way, and fades what lies on it
fn ground_fade(s: u32, p: vec3f, d: f32) -> f32 {
    if d > 0.0 && p.z < seen[s].hi.z && all(p.xy > seen[s].lo.xy) && all(p.xy < seen[s].hi.xy) {
        return d * smoothstep(0.0, 0.025, p.z - ground(s, p.xy));
    }
    return d;
}

struct C { @builtin(position) clip: vec4f, @location(0) world: vec3f, @location(1) @interpolate(flat) id: u32 }
@vertex fn vs_soft(@builtin(vertex_index) v: u32, @builtin(instance_index) id: u32) -> C {
    let s = slot_of(id);
    let cloud = seen[s].cloud;
    // the billows reach a little past the bodies
    let world = facing_square(s, to_world(s, cloud.xyz), cloud.w * seen[s].mid.w * 1.3, v);
    return C(surfs[0].m * vec4f(world, 1.0), world, id);
}
// a march from the eye through the bodies the ray meets, lit from the sun (or the key light) past what is between
@fragment fn fs_soft(f: C) -> Shot {
    let s = slot_of(f.id);
    let eye = seen[s].eye.xyz;
    let way = normalize(to_own(s, f.world) - eye);
    hits = 0;
    var t = 1e9;
    var end = -1e9;
    for (var i = 0u; i < u32(seen[s].light.z); i++) {
        if slots[s].soft[i].at.w <= 0.0 { continue; }
        let radii = max(slots[s].soft[i].radii.xyz, vec3f(0.001));
        let o = (eye - slots[s].soft[i].at.xyz) / radii;
        let d = way / radii;
        let a = dot(d, d);
        let mid = -dot(o, d) / a;
        let near_at = o + d * mid;
        let half = 1.9 - dot(near_at, near_at);
        if half <= 0.0 || hits >= HIT { continue; }
        hit[hits] = i;
        spans[hits] = vec2f(mid - sqrt(half / a), mid + sqrt(half / a));
        t = min(t, spans[hits].x);
        end = max(end, spans[hits].y);
        hits++;
    }
    if hits == 0 { discard; }
    let around = seen[s].light.w > 0.5;
    let r = seen[s].rich;
    var sunward: vec3f;
    var sun_colour: vec3f;
    var sky: vec3f;
    var earth = vec3f(0.0);
    if around {
        sunward = r.sun.xyz;
        sun_colour = r.sunlight.rgb * 0.62;
        sky = r.sky.rgb * 1.3;
        earth = r.ground.rgb * 0.5;
    } else {
        sunward = key_way(s, seen[s].cloud.xyz);
        sun_colour = seen[s].key_colour.rgb * 0.75;
        sky = vec3f(0.05 + 0.42 * seen[s].light.x);
    }
    // its shade is taken from a sun a little higher than it is: the tops are what is lit
    let high_sun = normalize(sunward + vec3f(0.0, 0.0, 0.6));
    // looked into against the light, thin edges shine
    let against = pow(max(dot(way, sunward), 0.0), 6.0);
    let down = smoothstep(0.15, 0.95, -way.z);
    let step = 0.014;
    // each pixel begins a different part of a step in, so that the steps are not seen as rings
    t = max(t, 0.0) + 0.7 * step * fract(52.9829189 * fract(dot(f.clip.xy, vec2f(0.06711056, 0.00583715))));
    var left = 1.0;
    var colour = vec3f(0.0);
    var deep = 0.0;
    for (var k = 0; k < 160; k++) {
        if t > end || left < 0.09 { break; }
        closes = 0;
        var next = end + 1.0;
        for (var i = 0; i < hits; i++) {
            if t < spans[i].x { next = min(next, spans[i].x); }
            else if t <= spans[i].y { close_by[closes] = hit[i]; closes++; }
        }
        // between bodies: straight on to the next
        if closes == 0 {
            t = next + 0.7 * step * fract(52.9829189 * fract(dot(f.clip.xy, vec2f(0.06711056, 0.00583715))));
            continue;
        }
        let p = eye + way * t;
        if p.z < seen[s].hi.z && all(p.xy > seen[s].lo.xy) && all(p.xy < seen[s].hi.xy) && p.z < ground(s, p.xy) { break; }
        let b = body_at(s, p);
        // the deeper in, the less it shows, and a thin mist has no detail to step over: longer steps
        let stride = step * (1.0 + 2.2 * (1.0 - left)) * clamp(9.0 / (b.thick + 1.0), 1.0, 2.5);
        if b.inside < -0.55 {
            t += 2.5 * stride;
            continue;
        }
        // no one step hides too much, or where it happens to fall is seen as grain
        let d = min(thickness(s, p, b, true), 32.0) * (1.0 - b.make.w * down);
        if d > 0.05 {
            // the billow's own shade, from the bodies as they are here (asking again where the light comes from
            // costs as much as the march itself); what is further off shades by how high in them it is
            let tau = thickness(s, p + high_sun * 0.016, b, false) * 0.065;
            // light that has been scattered more than once goes further
            let lit = max(exp(-tau * 1.3), 0.3 * exp(-tau * 0.3));
            // the flat underside is in the shade of all above it
            let up = smoothstep(-b.make.x, 0.75, b.high);
            // broad light and dark through it, so that a wide one is no flat grey
            let broad = 0.74 + 0.52 * noise((p - b.origin) * vec3f(5.0, 5.0, 9.0));
            // what is in the sun's way is in the sky's as well, in part: the creases are dark
            let shone = b.colour * broad * (sky * (0.35 + 0.75 * up) * (0.6 + 0.55 * lit) + earth * (1.0 - up) + sun_colour * lit * (0.4 + 0.85 * up) * (1.0 + 2.0 * against * lit));
            let a = 1.0 - exp(-d * stride);
            colour += left * a * shone;
            deep += left * a * t;
            left *= 1.0 - a;
        }
        t += stride;
    }
    // what little was left unmarched is taken to be more of the same
    if left < 0.09 {
        colour /= 1.0 - left;
        deep /= 1.0 - left;
        left = 0.0;
    }
    let alpha = 1.0 - left;
    if alpha <= 0.004 { discard; }
    let p = eye + way * (deep / alpha);
    var c = colour / alpha;
    if around { c = toned(aired(s, p, c)); }
    let clip = surfs[0].m * vec4f(to_world(s, p), 1.0);
    return Shot(vec4f(srgb(saturate(c)) + dither(f.clip.xy), alpha), clip.z / clip.w);
}

// ---- falling drops and flakes: each from its number and the clock ----
struct D { @builtin(position) clip: vec4f, @location(0) u: vec2f, @location(1) @interpolate(flat) id: u32, @location(2) seen: f32, @location(3) @interpolate(flat) thin: f32 }
@vertex fn vs_drop(@builtin(vertex_index) v: u32, @builtin(instance_index) id: u32) -> D {
    let s = slot_of(id);
    let fall = slots[s].falls[part_of(id) >> 12u];
    let n = f32(part_of(id) & 4095u);
    let r = vec3f(hash13(vec3f(n, 1.7, 9.2)), hash13(vec3f(n, 8.3, 2.8)), hash13(vec3f(n, 4.1, 6.6)));
    let size = max(fall.hi.xyz - fall.lo.xyz, vec3f(0.001));
    // not all at one speed
    let speed = 0.85 + 0.3 * hash13(vec3f(n, 5.5, 0.4));
    let p = fall.lo.xyz + fract(r + fall.way.xyz * (seen[s].light.y * speed) / size) * size;
    let long = fall.hi.w;
    let a = to_world(s, p);
    // at least a px wide
    let true_wide = fall.way.w * seen[s].mid.w;
    let wide = max(true_wide, 0.9);
    // among surroundings a drop is as faint as it is thinner than what is drawn of it
    let thin = select(1.0, saturate(true_wide / wide), seen[s].light.w > 0.5);
    let c = corner_of(v);
    let u = vec2f(c.x * 2.0 - 1.0, c.y);
    var world = vec3f(0.0);
    if long > 0.0 {
        let back = normalize(fall.way.xyz + vec3f(0.0, 0.0, -1e-4)) * long;
        let b = to_world(s, p - back);
        let side = normalize(cross(a - b, to_world(s, seen[s].eye.xyz) - a)) * 0.5 * wide;
        world = mix(b, a, u.y) + side * u.x;
    } else {
        world = facing_square(s, a, 0.5 * wide, v);
    }
    // soft bodies are drawn before: what is behind one is dimmed by it
    let seen = through_soft(s, p, normalize(seen[s].eye.xyz - p));
    return D(surfs[0].m * vec4f(world, 1.0), u, id, seen, thin);
}
@fragment fn fs_drop(f: D) -> @location(0) vec4f {
    let s = slot_of(f.id);
    let fall = slots[s].falls[part_of(f.id) >> 12u];
    var alpha = 0.0;
    if fall.hi.w > 0.0 {
        // thin at its tail
        alpha = 0.7 * (1.0 - f.u.x * f.u.x) * (0.25 + 0.75 * f.u.y);
    } else {
        alpha = 0.95 * (1.0 - smoothstep(0.4, 1.0, length(vec2f(f.u.x, f.u.y * 2.0 - 1.0))));
    }
    alpha *= f.seen;
    var c = fall.colour.rgb * (vec3f(0.12 + 0.65 * seen[s].light.x) + seen[s].key_colour.rgb * 0.3);
    if seen[s].light.w > 0.5 {
        // water and ice show what light there is round them; a streak of rain is mostly seen through
        let r = seen[s].rich;
        c = toned(fall.colour.rgb * (r.sky.rgb * 1.3 + r.ground.rgb * 0.5 + r.sunlight.rgb * 0.3));
        alpha *= f.thin * select(1.0, 0.7, fall.hi.w > 0.0);
    }
    if alpha <= 0.004 { discard; }
    return vec4f(srgb(saturate(c)) + dither(f.clip.xy), alpha);
}
