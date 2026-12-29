// A model with what a plain one has not (behind model.wgsl): pictures on its surfaces.

@group(2) @binding(0) var pics: texture_2d_array<f32>;
// for each picture, which way its face points (x along u, y along v, z out) and how rough it is (0: as its vertex)
@group(2) @binding(1) var lies: texture_2d_array<f32>;
@group(2) @binding(2) var pic_samp: sampler;

struct Rv {
    @builtin(position) clip: vec4f, @location(0) world: vec3f, @location(1) own: vec3f, @location(2) normal: vec3f,
    @location(3) colour: vec3f, @location(4) stuff: vec2f, @location(5) shade: vec2f, @location(6) @interpolate(flat) id: u32,
    @location(7) uv: vec2f, @location(8) @interpolate(flat) pic: f32,
}
@vertex fn vs_rich(@location(0) pos: vec3f, @location(1) normal: vec3f, @location(2) colour: vec3f, @location(3) material: f32, @location(4) skin: vec3f, @builtin(instance_index) id: u32) -> Rv {
    let s = slot_of(id);
    let world = to_world(s, pos);
    let eighths = floor(material * 0.5);
    let stuff = vec2f(material - 2.0 * eighths, eighths * 0.125);
    var shade = vec2f(1.0);
    if slots[s].light.z > 0.0 {
        shade = vec2f(through_soft(s, pos, turned_in(s, normalize(vec3f(sun.head.zw, 1.0)))), through_soft(s, pos, key_way(s, pos)));
    }
    return Rv(surfs[0].m * vec4f(world, 1.0), world, pos, normal, colour, stuff, shade, id, skin.xy, skin.z);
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

@fragment fn fs_rich(f: Rv) -> @location(0) vec4f {
    let s = slot_of(f.id);
    let mine = (64u + body_of(f.id)) << GROUP;
    var own_n = seen_normal(s, f.own, f.normal);
    var albedo = f.colour;
    var rough = f.stuff.x;
    let dp1 = dpdx(f.own);
    let dp2 = dpdy(f.own);
    let du1 = dpdx(f.uv);
    let du2 = dpdy(f.uv);
    let pic = i32(f.pic + 0.5);
    if pic >= 1 && pic <= i32(slots[s].rich.pics.x) {
        albedo = textureSampleGrad(pics, pic_samp, f.uv, pic - 1, du1, du2).rgb;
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
    let c = desk_lit(Point(s, mine, f.world, f.own, own_n, albedo, rough, f.stuff.y, f.shade));
    return vec4f(srgb(saturate(c)) + dither(f.clip.xy), 1.0);
}
