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

struct Rv {
    @builtin(position) clip: vec4f, @location(0) world: vec3f, @location(1) own: vec3f, @location(2) normal: vec3f,
    @location(3) colour: vec3f, @location(4) stuff: vec3f, @location(5) shade: vec2f, @location(6) @interpolate(flat) id: u32,
    @location(7) uv: vec2f, @location(8) @interpolate(flat) pic: f32,
    // what a copy's colours are multiplied by
    @location(9) @interpolate(flat) tint: vec3f,
}
@vertex fn vs_rich(@location(0) pos: vec3f, @location(1) normal: vec3f, @location(2) colour: vec3f, @location(3) material: f32, @location(4) skin: vec3f, @builtin(instance_index) id: u32) -> Rv {
    return rich_vertex(pos, normal, colour, material, skin, id);
}
fn rich_vertex(pos: vec3f, normal: vec3f, colour: vec3f, material: f32, skin: vec3f, id: u32) -> Rv {
    let s = slot_of(id);
    let world = to_world(s, pos);
    var shade = vec2f(1.0);
    if slots[s].light.z > 0.0 {
        shade = vec2f(through_soft(s, pos, turned_in(s, normalize(vec3f(sun.head.zw, 1.0)))), through_soft(s, pos, key_way(s, pos)));
    }
    return Rv(surfs[0].m * vec4f(world, 1.0), world, pos, normal, colour, stuff_of(material), shade, id, skin.xy, skin.z, vec3f(1.0));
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
