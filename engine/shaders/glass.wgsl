// See-through glass on the front layer (src/gpu_glass.blood), after macOS's Liquid Glass. Four small passes make
// what lies under a pane soft: `base` halved, halved again, and that blurred across and down. The pane then shows
// it lightly tinted and a little more saturated, bent inward at its thick curved edge, where the light falls in a
// thin bright line and faintly again on the far side. A pane is triangles the caller made: each corner knows how
// far in from the edge it lies and which way is out, so it takes any outline.
@group(0) @binding(0) var src: texture_2d<f32>;
@group(0) @binding(1) var lin: sampler;
@group(0) @binding(2) var soft: texture_2d<f32>;

// What the material is, all of it. Colours as the picture has them (sRGB).
/// The blur's sigma in texels of the quarter picture: a quarter of the sigma in pixels.
const SIGMA = 3.0;
const TINT_DAY = vec3f(0.945, 0.953, 0.970);
const TINT_NIGHT = vec3f(0.150, 0.168, 0.205);
/// The share of the tint: over what agrees with the words' ground, and over what does not (by day what is dark,
/// at night what is bright).
const SHARE_DAY = vec2f(0.42, 0.76);
const SHARE_NIGHT = vec2f(0.46, 0.79);
const SATURATE = 1.45;
/// How far in the edge looks, px, at the very rim.
const BEND = 30.0;
/// How much of the sharper picture the rim shows.
const CLEAR_RIM = 1.0;
/// The bright line's strength where the light falls and on the far side, and all round; the glow inside the rim.
const LINE_LIT = 0.95;
const LINE_FAR = 0.60;
const LINE_ALL = 0.16;
const GLOW = 0.22;
/// The light, on the screen (y down): from the upper left.
const LIGHT = vec2f(-0.55, -0.835);

@vertex fn vs_full(@builtin(vertex_index) v: u32) -> @builtin(position) vec4f {
    let at = vec2f(f32((v << 1u) & 2u), f32(v & 2u));
    return vec4f(at * 2.0 - 1.0, 0.0, 1.0);
}
// a texel of the halved picture is the mean of four: one linear fetch at their shared corner
@fragment fn fs_half(@builtin(position) p: vec4f) -> @location(0) vec4f {
    return textureSampleLevel(src, lin, p.xy * 2.0 / vec2f(textureDimensions(src)), 0.0);
}
// nine weights each side, in four linear fetches of two
fn blurred(p: vec2f, step: vec2f) -> vec4f {
    let dim = vec2f(textureDimensions(src));
    var sum = textureSampleLevel(src, lin, p / dim, 0.0);
    var total = 1.0;
    for (var i = 0; i < 4; i++) {
        let a = f32(2 * i + 1);
        let b = a + 1.0;
        let wa = exp(-a * a / (2.0 * SIGMA * SIGMA));
        let wb = exp(-b * b / (2.0 * SIGMA * SIGMA));
        let off = step * ((a * wa + b * wb) / (wa + wb));
        sum += (wa + wb) * (textureSampleLevel(src, lin, (p + off) / dim, 0.0) + textureSampleLevel(src, lin, (p - off) / dim, 0.0));
        total += 2.0 * (wa + wb);
    }
    return sum / total;
}
@fragment fn fs_across(@builtin(position) p: vec4f) -> @location(0) vec4f { return blurred(p.xy, vec2f(1.0, 0.0)); }
@fragment fn fs_down(@builtin(position) p: vec4f) -> @location(0) vec4f { return blurred(p.xy, vec2f(0.0, 1.0)); }

// a: clip x y, how far in from the edge (px) and the rim's width; b: the way out of the pane, and 1 at night.
struct VIn { @location(0) a: vec4f, @location(1) b: vec4f }
struct V { @builtin(position) clip: vec4f, @location(0) depth: f32, @location(1) out_way: vec2f, @location(2) @interpolate(flat) rim_night: vec2f }
@vertex fn vs_pane(v: VIn) -> V { return V(vec4f(v.a.xy, 0.0, 1.0), v.a.z, v.b.xy, vec2f(v.a.w, v.b.z)); }

// with no room on the card for the soft pictures: the tint alone
@fragment fn fs_plain(f: V) -> @location(0) vec4f {
    return vec4f(select(TINT_DAY, TINT_NIGHT, f.rim_night.y > 0.5), saturate(f.depth + 0.5));
}

@fragment fn fs_pane(f: V) -> @location(0) vec4f {
    let inside = saturate(f.depth + 0.5);
    if inside <= 0.0 { discard; }
    let rim = f.rim_night.x;
    let night = f.rim_night.y > 0.5;
    let n = f.out_way / max(length(f.out_way), 1e-3);
    // 0 in the flat middle, 1 at the very edge
    let t = 1.0 - saturate(f.depth / rim);
    // the edge is a quarter round: it looks further in, the more the steeper it gets
    let at = f.clip.xy - n * BEND * t * t;
    // a texel of `src` (the blurred quarter) is 4 px of the window, one of `soft` (the half) 2
    let deep = textureSampleLevel(src, lin, at / (4.0 * vec2f(textureDimensions(src))), 0.0).rgb;
    let near = textureSampleLevel(soft, lin, at / (2.0 * vec2f(textureDimensions(soft))), 0.0).rgb;
    var c = mix(deep, near, CLEAR_RIM * smoothstep(0.0, 0.7, t));
    let grey = dot(c, vec3f(0.2126, 0.7152, 0.0722));
    c = saturate(vec3f(grey) + (c - vec3f(grey)) * SATURATE);
    let bright = smoothstep(0.12, 0.92, grey);
    let share = select(mix(SHARE_DAY.y, SHARE_DAY.x, bright), mix(SHARE_NIGHT.x, SHARE_NIGHT.y, bright), night);
    // the rim lets more through, so that what bends is seen
    c = mix(c, select(TINT_DAY, TINT_NIGHT, night), share * (1.0 - 0.7 * t));
    let side = dot(n, LIGHT);
    let lit = pow(max(side, 0.0), 1.5);
    let far = pow(max(-side, 0.0), 1.5);
    let line = 1.0 - smoothstep(0.6, 2.0, abs(f.depth - 0.8));
    let glow = GLOW * t * t * (0.35 + lit + 0.6 * far);
    let shine = saturate(line * (LINE_ALL + LINE_LIT * lit + LINE_FAR * far) + glow) * select(1.0, 0.55, night);
    c = mix(c, vec3f(1.0), shine);
    // thickness: a faint shade just inside the bright line on the side away from the light
    c *= 1.0 - 0.10 * far * smoothstep(1.5, 3.0, f.depth) * (1.0 - smoothstep(3.0, rim, f.depth));
    let d = (fract(52.9829189 * fract(dot(f.clip.xy, vec2f(0.06711056, 0.00583715)))) - 0.5) / 255.0;
    return vec4f(c + d, inside);
}
