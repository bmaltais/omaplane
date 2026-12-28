// What the front layer needs besides the two layers' own shaders (src/gpu_front.blood): the finished picture
// of the plane under it, the soft shadow it throws there, and its icons, which keep their own colours. All
// three read texel for texel and test no depth.
@group(0) @binding(0) var base: texture_2d<f32>;
@group(0) @binding(1) var icons: texture_2d<f32>;

struct Plane { @builtin(position) clip: vec4f, @location(0) @interpolate(flat) strength: f32 }
// One triangle over the whole window; the instance number is the strength in 255ths.
@vertex fn vs_under(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Plane {
    let at = vec2f(f32((v << 1u) & 2u), f32(v & 2u));
    return Plane(vec4f(at * 2.0 - 1.0, 0.0, 1.0), f32(i) / 255.0);
}
@fragment fn fs_under(f: Plane) -> @location(0) vec4f {
    return vec4f(textureLoad(base, vec2i(f.clip.xy), 0).rgb, f.strength);
}

// a: clip x y, and the point from the box's middle (shadow) or the texel (icon); b: the box's half size, its
// corner radius and the shadow's strength.
struct VIn { @location(0) a: vec4f, @location(1) b: vec4f }
struct V { @builtin(position) clip: vec4f, @location(0) p: vec2f, @location(1) @interpolate(flat) b: vec4f }
@vertex fn vs_quad(v: VIn) -> V { return V(vec4f(v.a.xy, 0.0, 1.0), v.a.zw, v.b); }

fn sd(p: vec2f, half: vec2f, r: f32) -> f32 {
    let q = abs(p) - half + r;
    return length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - r;
}
fn dither(px: vec2f) -> f32 { return (fract(52.9829189 * fract(dot(px, vec2f(0.06711056, 0.00583715)))) - 0.5) / 255.0; }

// The layer floats well above the plane and the sun stands to the upper left: a broad shadow a little down and
// right, and a narrower one close under the edge that tells the edge from what lies under it.
@fragment fn fs_shadow(f: V) -> @location(0) vec4f {
    let broad = 1.0 - smoothstep(-34.0, 46.0, sd(f.p - vec2f(6.0, 18.0), f.b.xy, f.b.z + 12.0));
    let close = 1.0 - smoothstep(-6.0, 12.0, sd(f.p - vec2f(1.0, 4.0), f.b.xy, f.b.z));
    let a = 1.0 - (1.0 - f.b.w * broad) * (1.0 - 0.6 * f.b.w * close);
    return vec4f(vec3f(0.0), max(a + dither(f.clip.xy) * step(0.002, a), 0.0));
}

@fragment fn fs_icon(f: V) -> @location(0) vec4f {
    return textureLoad(icons, vec2i(floor(f.p)), 0);
}
