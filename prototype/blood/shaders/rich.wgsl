// A model with what a plain one has not (behind model.wgsl): pictures on its surfaces.

@group(2) @binding(0) var pics: texture_2d_array<f32>;
// for each picture, which way its face points (x along u, y along v, z out) and how rough it is (0: as its vertex)
@group(2) @binding(1) var lies: texture_2d_array<f32>;
@group(2) @binding(2) var pic_samp: sampler;
// what the model's sun sees of it (copies.wgsl)
@group(2) @binding(3) var shade_pic: texture_depth_2d;
@group(2) @binding(4) var shade_samp: sampler_comparison;

// texels across what the sun sees (gpu_copies.blood)
const SHADE_SIDE = 2048.0;
// half the angle a model's own sun is seen under: the real one's is a quarter of this, a lamp's in a studio more
const SUN_SIZE = 0.018;
// the next place on a spiral by the golden angle
fn spiral(at: vec2f) -> vec2f { return vec2f(-0.737 * at.x - 0.676 * at.y, 0.676 * at.x - 0.737 * at.y); }
// how much of the sun comes to p (own), on a face whose way is n: its place in the sun's view looked up there and
// round about, so that edges are soft and even. how: 0 an edge of one width, 1 an edge the wider the further off
// what throws it is, 2 a plain one for weak cards.
fn in_shade(s: u32, p: vec3f, n: vec3f, how: i32) -> f32 {
    let r = slots[s].rich;
    // a texel in the own frame's half sizes
    let texel = 2.0 / (SHADE_SIDE * max(length(r.cast_x.xyz), 1e-4));
    // the point is moved off its face, so that the face does not shade itself
    let q = p + n * 1.6 * texel + r.sunway.xyz * 1.2 * texel;
    // with no room for the sun's picture, the ground alone shades
    if textureDimensions(shade_pic).x < 2u { return over_ground(s, p + n * 1.5 * cell_size(s), r.sunway.xyz, 100.0); }
    let uv = vec2f(dot(r.cast_x.xyz, q) + r.cast_x.w, dot(r.cast_y.xyz, q) + r.cast_y.w) * 0.5 + 0.5;
    if any(uv <= vec2f(0.0)) || any(uv >= vec2f(1.0)) { return 1.0; }
    let d = dot(r.cast_z.xyz, q) + r.cast_z.w;
    var reach = 2.4 / SHADE_SIDE;
    var taps = 9;
    var at = vec2f(1.0, 0.0);
    if how == 1 {
        // how much nearer the sun than the point is what stands before it round about: the picture's depth and
        // its width are of one ball, so their difference times the sun's size is the edge's half width in it
        var sum = 0.0;
        var found = 0.0;
        for (var k = 0; k < 8; k++) {
            let o = at * (10.0 * sqrt((f32(k) + 0.5) / 8.0) / SHADE_SIDE);
            let z = textureLoad(shade_pic, vec2i((uv + o) * SHADE_SIDE), 0);
            if z > d + 0.0006 {
                sum += z - d;
                found += 1.0;
            }
            at = spiral(at);
        }
        reach = clamp(select(0.0, sum / found, found > 0.0) * SUN_SIZE * SHADE_SIDE, 1.2, 14.0) / SHADE_SIDE;
        taps = 12;
    } else if how == 2 {
        taps = 4;
        reach = 1.2 / SHADE_SIDE;
    }
    var open = 0.0;
    at = vec2f(1.0, 0.0);
    for (var k = 0; k < taps; k++) {
        open += textureSampleCompareLevel(shade_pic, shade_samp, uv + at * (reach * sqrt((f32(k) + 0.5) / f32(taps))), d);
        at = spiral(at);
    }
    return open / f32(taps);
}

// ---- what hides the sky: the model's hills and the copies that stand round (brought.blood: `sky_picture`) ----
const AROUND_SIDE = 128;
// the three numbers of the cell at c: the ground's share of the sky, the copies' height and how close they stand
fn around_cell(s: u32, c: vec2i) -> vec3f {
    let q = vec2u(clamp(c, vec2i(0), vec2i(AROUND_SIDE - 1)));
    let at = (q.y * u32(AROUND_SIDE) + q.x) * 3u;
    return vec3f(slots[s].around[at], slots[s].around[at + 1u], slots[s].around[at + 2u]);
}
// how much of the sky's light reaches p (own), from 0 to 1
fn sky_share(s: u32, p: vec3f) -> f32 {
    let lo = slots[s].lo.xy;
    let c = (p.xy - lo) / max(slots[s].hi.xy - lo, vec2f(0.001)) * f32(AROUND_SIDE) - 0.5;
    let i = vec2i(floor(c));
    let f = c - floor(c);
    let a = around_cell(s, i);
    let b = around_cell(s, i + vec2i(1, 0));
    let d = around_cell(s, i + vec2i(0, 1));
    let e = around_cell(s, i + vec2i(1, 1));
    let here = mix(mix(a.xz, b.xz, f.x), mix(d.xz, e.xz, f.x), f.y);
    // cells with no copy near have no height for them
    let top = max(max(a.y, b.y), max(d.y, e.y));
    let under = ground(s, p.xy);
    // what stands well over the ground sees past its hills; what is well under it is a side of the model
    var open = mix(here.x, 1.0, saturate((p.z - under) / 0.12));
    let inside = smoothstep(0.0, 0.075, top - p.z);
    open *= 1.0 - 0.82 * here.y * inside * (1.0 - saturate((under - p.z - 0.03) / 0.02));
    return open;
}

// its colour in the light of its surroundings and by every lamp
fn around_lit(p: Point, face: vec3f, through: f32) -> vec3f {
    let s = p.s;
    let r = slots[s].rich;
    let n = p.own_n;
    let way = r.sun.xyz;
    let facing = dot(n, way);
    let v = normalize(slots[s].eye.xyz - p.own);
    let a = max(p.rough * p.rough, 0.04);
    var open = 0.0;
    // nothing is asked of the sun's picture where its light could not be seen
    if max(r.sunlight.r, r.sunlight.g) > 0.0 && (facing > -0.05 || through > 0.0) { open = in_shade(s, p.own, face, select(1, 2, r.sky.w > 0.5)) * p.shade.x; }
    let sees = sky_share(s, p.own);
    // a face takes of the sky and of the ground's answer by how it is turned
    var c = p.albedo * mix(r.ground.rgb, r.sky.rgb, 0.5 + 0.5 * n.z) * sees;
    // a thin thing is lit from behind as well, and its own far side hardly shades it
    let behind = through * saturate(-facing) * mix(open, 1.0, 0.25 * sees);
    c += p.albedo * r.sunlight.rgb * (saturate(facing) * open + behind);
    // what it mirrors: the sun, and the sky at a flat angle
    let flat_on = pow(1.0 - saturate(dot(n, v)), 5.0);
    let smooth_ = (1.0 - p.rough) * (1.0 - p.rough);
    c += r.sunlight.rgb * (open * ggx(n, v, way, a) * (1.0 - p.rough) * 0.3);
    c += r.sky.rgb * sees * (0.02 + 0.98 * flat_on) * smooth_;
    let lit = lamps_on(p, turned_out(s, n), turned_out(s, v), a, p.own + n * 1.5 * cell_size(s));
    c += (p.albedo + 0.015) * lit.shone + lit.glint * (1.0 - p.rough) * 0.3;
    c += p.albedo * p.glow * r.sun.w;
    return toned(aired(s, p.own, c));
}

// ---- what the moment makes of each vertex (thing.kind: `Model.coat`, `Coat`) ----
// two other colours it goes over to and the number of each one's share (in the fourth byte, the colour's square
// roots in the others); where it goes by another share; what settles on it
struct CoatOf { b: u32, c: u32, mx: f32, my: f32, mz: f32, by: f32, reach: f32, offset: f32, level: f32, hold: f32 }
@group(1) @binding(1) var<storage, read> coats: array<CoatOf>;

fn share(s: u32, k: u32) -> f32 { return slots[s].rich.shares[(k >> 2u) & 1u][k & 3u]; }
fn moved(s: u32, k: CoatOf, p: vec3f) -> vec3f { return p + vec3f(k.mx, k.my, k.mz) * share(s, u32(k.by)); }
fn gone_to(s: u32, c: vec3f, word: u32) -> vec3f {
    let to = unpack4x8unorm(word).rgb;
    return mix(c, to * to, share(s, word >> 24u));
}
fn turned_colour(s: u32, k: CoatOf, c: vec3f) -> vec3f { return gone_to(s, gone_to(s, c, k.b), k.c); }
// how much of what settles lies on a vertex of a model
fn lies_on(s: u32, k: CoatOf) -> f32 {
    let amount = slots[s].rich.settles.w;
    let here = select(0.0, smoothstep(0.0, 0.25, amount * k.reach + k.offset), amount > 0.0);
    return max(here, smoothstep(-0.4, 0.6, k.level - slots[s].rich.lying.x)) * k.hold;
}
// wet and what lies (`white` of it) on a colour and roughness of what is open to the air; `stuff` as stuff_of
fn settled(s: u32, c: vec3f, stuff: vec3f, open: f32, white: f32) -> array<vec3f, 2> {
    if open <= 0.0 { return array<vec3f, 2>(c, stuff); }
    let wet = slots[s].rich.lying.z;
    let colour = mix(c * (1.0 - 0.34 * wet), slots[s].rich.settles.rgb, white);
    let shine = wet * (1.0 - 0.7 * white);
    let rough = stuff.x + (0.3 - stuff.x) * shine + (0.7 - stuff.x) * white;
    return array<vec3f, 2>(colour, vec3f(rough, stuff.yz));
}

struct Rv {
    @builtin(position) clip: vec4f, @location(0) world: vec3f, @location(1) own: vec3f, @location(2) normal: vec3f,
    @location(3) colour: vec3f, @location(4) stuff: vec3f, @location(5) shade: vec2f, @location(6) @interpolate(flat) id: u32,
    @location(7) uv: vec2f, @location(8) @interpolate(flat) pic: f32,
    // what a copy's colours are multiplied by
    @location(9) @interpolate(flat) tint: vec3f,
    // how far its first other colour has gone: water past half of it is a face
    @location(10) @interpolate(flat) gone: f32,
}
@vertex fn vs_rich(@location(0) at: vec3f, @location(1) face: vec3f, @location(2) colour: vec3f, @location(3) material: f32, @location(4) skin: vec3f, @builtin(vertex_index) v: u32, @builtin(instance_index) id: u32) -> Rv {
    let s = slot_of(id);
    let k = coats[v];
    var pos = at;
    var normal = face;
    if (id & FITTED) != 0u { pos = swung(s, at); normal = swung_way(s, face); }
    let now = settled(s, turned_colour(s, k, colour), stuff_of(material), k.hold, lies_on(s, k));
    var out = rich_vertex(moved(s, k, pos), normal, now[0], now[1], skin, id);
    out.gone = share(s, k.b >> 24u);
    return out;
}
fn rich_vertex(pos: vec3f, normal: vec3f, colour: vec3f, stuff: vec3f, skin: vec3f, id: u32) -> Rv {
    let s = slot_of(id);
    let world = to_world(s, pos);
    var shade = vec2f(1.0);
    if slots[s].light.z > 0.0 {
        // among surroundings the clouds throw their shade from that sun
        var lit_from = turned_in(s, normalize(vec3f(sun.head.zw, 1.0)));
        if slots[s].light.w > 0.5 { lit_from = slots[s].rich.sun.xyz; }
        shade = vec2f(through_soft(s, pos, lit_from), through_soft(s, pos, key_way(s, pos)));
    }
    return Rv(surfs[0].m * vec4f(world, 1.0), world, pos, normal, colour, stuff, shade, id, skin.xy, skin.z, vec3f(1.0), 0.0);
}

// the way of a picture's surface `m` on a face of normal `n`, by how the place in the picture runs across it
// (dp: of the own frame across the screen's two ways, du: of the picture)
fn lain(n: vec3f, m: vec3f, dp1: vec3f, dp2: vec3f, du1: vec2f, du2: vec2f) -> vec3f {
    let a = cross(dp2, n);
    let b = cross(n, dp1);
    let t = a * du1.x + b * du2.x;
    let v = a * du1.y + b * du2.y;
    let far = max(dot(t, t), dot(v, v));
    if far <= 0.0 { return n; }
    // the frame is mirrored when the screen's two ways turn the other way round the normal
    let k = sign(dot(dp1, a)) * inverseSqrt(far);
    return normalize(t * (k * m.x) + v * (k * m.y) + n * m.z);
}

@fragment fn fs_rich(f: Rv) -> @location(0) vec4f { return rich_colour(f, seen_normal(slot_of(f.id), f.own, f.normal)); }
// a point of a rich model, its face's way (own) given
fn rich_colour(f: Rv, face: vec3f) -> vec4f {
    let s = slot_of(f.id);
    let mine = (64u + body_of(f.id)) << GROUP;
    var own_n = face;
    var albedo = f.colour;
    var rough = f.stuff.x;
    let dp1 = dpdx(f.own);
    let dp2 = dpdy(f.own);
    let du1 = dpdx(f.uv);
    let du2 = dpdy(f.uv);
    let pic = i32(f.pic + 0.5);
    if pic >= 1 && pic <= i32(slots[s].rich.pics.x) {
        // a grain multiplies the vertex colour, which a copy has tinted; any other picture takes its place
        let grain = (u32(slots[s].rich.pics.z) & (1u << u32(pic - 1))) != 0u;
        albedo = textureSampleGrad(pics, pic_samp, f.uv, pic - 1, du1, du2).rgb * select(f.tint, f.colour, grain);
        if slots[s].rich.pics.y > 0.5 {
            let t = textureSampleGrad(lies, pic_samp, f.uv, pic - 1, du1, du2);
            let m = t.xyz * 2.0 - 1.0;
            let long = max(length(m), 0.001);
            own_n = lain(own_n, m / long, dp1, dp2, du1, du2);
            if t.a > 0.004 {
                // ways that differ within a pixel make it as rough as they are spread, so that nothing sparkles
                let spread = (1.0 - min(long, 1.0)) / long;
                rough = sqrt(saturate(t.a * t.a + spread));
            }
        }
    }
    let which = slots[s].rich.sunway.w;
    var sunlit = vec2f(-1.0, 1.0);
    let round = slots[s].light.w > 0.5;
    if which >= 0.0 && !round { sunlit = vec2f(which, in_shade(s, f.own, face, 0)); }
    let point = Point(s, mine, f.world, f.own, own_n, albedo, rough, f.stuff.y, f.shade, sunlit);
    var c = vec3f(0.0);
    if round { c = around_lit(point, face, f.stuff.z); } else { c = desk_lit(point); }
    return vec4f(srgb(saturate(c)) + dither(f.clip.xy), 1.0);
}

// ---- water, over the model's ground (thing.kind.Model) ----
// the ways and lengths (half sizes) of its waves, and how fast each runs
const WAVES = array<vec4f, 4>(vec4f(0.83, 0.56, 0.085, 0.05), vec4f(-0.41, 0.91, 0.057, 0.04), vec4f(0.99, -0.12, 0.036, 0.032), vec4f(-0.75, -0.66, 0.023, 0.026));
// which way the water's face points at p, at time t, waves `high` (0 to 1) large; `px`: how wide a px is there
fn wavy(p: vec2f, t: f32, high: f32, px: f32) -> vec3f {
    var slope = vec2f(0.0);
    var waves = WAVES;
    // bent a little by each other, so that they are no grid
    let q = p + 0.008 * vec2f(sin(p.y * 61.0 + t * 0.4), sin(p.x * 53.0 - t * 0.3));
    for (var i = 0; i < 4; i++) {
        let w = waves[i];
        // one shorter than a few px would only glitter
        let seen = saturate(w.z / max(px, 1e-5) * 0.25 - 0.5);
        let k = 6.2831853 / w.z;
        slope += w.xy * cos(dot(w.xy, q) * k - t * w.w * k) * 0.05 * seen;
    }
    return normalize(vec3f(-slope * high, 1.0));
}
@fragment fn fs_water(f: Rv) -> @location(0) vec4f {
    let s = slot_of(f.id);
    // as any face without surroundings, or gone over to something else: frozen
    if slots[s].light.w <= 0.5 || f.gone > 0.5 { return rich_colour(f, seen_normal(s, f.own, f.normal)); }
    let px = length(fwidth(f.own.xy));
    let deep = f.own.z - ground(s, f.own.xy);
    if deep <= 0.0 { discard; }
    let r = slots[s].rich;
    let p = f.own;
    let v = normalize(slots[s].eye.xyz - p);
    // rain roughens it
    let n = wavy(p.xy, slots[s].light.y, f.stuff.x + 0.3 * r.lying.z, px);
    let sees = sky_share(s, p);
    var open = 0.0;
    if r.sun.z > 0.0 { open = in_shade(s, p, vec3f(0.0, 0.0, 1.0), select(1, 2, r.sky.w > 0.5)) * f.shade.x; }
    // what it mirrors: the sky, paler low over the horizon, and the sun as a glint
    let back = reflect(-v, n);
    let pale = r.sky.rgb * 1.3 + r.ground.rgb * 0.25 + r.sunlight.rgb * 0.04;
    let sky = mix(pale, r.sky.rgb, saturate(back.z * 1.6)) * mix(0.35, 1.0, sees);
    let flat_on = 0.02 + 0.98 * pow(1.0 - saturate(dot(n, v)), 5.0);
    var mirrored = sky * flat_on;
    mirrored += r.sunlight.rgb * open * min(ggx(n, v, r.sun.xyz, 0.01), 40.0) * 0.03;
    // what is under it shows less the longer the way through the water, and the water its own colour, lit
    let hidden_ = 1.0 - exp(-deep / (max(v.z, 0.25) * r.ground.w));
    let body = f.colour * (r.sunlight.rgb * max(r.sun.z, 0.0) * mix(0.3, 1.0, open) + r.sky.rgb * sees);
    let through = 1.0 - (1.0 - flat_on) * hidden_ - flat_on;
    let cover = 1.0 - through;
    var c = (mirrored + body * (1.0 - flat_on) * hidden_) / max(cover, 0.02);
    // a soft edge where it runs out on the shore
    let shore = smoothstep(0.0, 0.008, deep);
    c = toned(aired(s, p, c));
    return vec4f(srgb(saturate(c)) + dither(f.clip.xy), saturate(cover) * shore);
}
