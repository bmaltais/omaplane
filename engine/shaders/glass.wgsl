// See-through glass on the front layer (src/gpu_glass.blood). Small passes make
// what lies under a pane soft: `base` halved, halved again, and that blurred across and down by the weakest blur
// on screen, and once more for the strongest. The pane mixes the two to its own blur, shows
// it lightly tinted and a little more saturated, bent inward at its thick curved edge, where the light falls in a
// thin bright line and faintly again on the far side. A pane is triangles the caller made: each corner knows how
// far in from the edge it lies and which way is out, so it takes any outline.
@group(0) @binding(0) var src: texture_2d<f32>;
@group(0) @binding(1) var lin: sampler;
@group(0) @binding(2) var soft: texture_2d<f32>;
// `src` blurred once more (only read where the share of it is above 0)
@group(0) @binding(3) var softer: texture_2d<f32>;

// What the material is comes from its file (../../looks/materials/glass-pane.toml), in the order of the kit's
// glass.blood; its last numbers are that file's alone. Colours as the picture has them (sRGB).
struct Pane {
    // the blur's sigma, px of the window; for a pane's own draw the share of `softer` that gives it
    blur: f32,
    day_r: f32, day_g: f32, day_b: f32,
    night_r: f32, night_g: f32, night_b: f32,
    // the share of the tint: over what agrees with the words' ground, and over what does not (by day what is
    // dark, at night what is bright)
    day_share: f32, day_share_against: f32,
    night_share: f32, night_share_against: f32,
    saturation: f32,
    // how far in the edge looks, px, at the very rim; how much of the sharper picture the rim shows, and how
    // much of the tint it lets go
    bend: f32, clear_rim: f32, rim_through: f32,
    // the bright line's strength where the light falls, on the far side and all round; the glow inside the rim,
    // the shade inside the line away from the light, and how much of line and glow is left at night
    line_lit: f32, line_far: f32, line_all: f32, glow: f32, shade: f32, night_shine: f32,
    // above 0 the bend dies away from the edge as exp(-depth / reach), px, and ends at the rim's width
    bend_reach: f32,
    // how wide the bright line is, px
    line_wide: f32,
    // the same near the edge; it grows to `blur` this far in (`edge_reach`, px)
    blur_edge: f32, edge_reach: f32,
    // 1: a colour made stronger goes past black and white until the tint lies over it (else it is cut there first);
    // 1: at night the bright line and glow add their light, not mix toward white
    colour_past: f32, night_add: f32,
    // over the rim's width: with `bend_reach` the bend ends this deep instead, px; without it the bend is that of a
    // dome this deep, steep at the edge and flat where it ends
    bend_end: f32,
    // above 0 (one of the first two) the bright line is instead the pane's own colour there, its strength
    // `line_sat` times, then `line_gain` of it and `line_lift` more (by day or at night, as the material says);
    // `line_notch`: how much of it is gone where the edge faces up to the right or down to the left
    line_gain: f32, line_lift: f32, line_sat: f32, line_notch: f32,
}
/// The nearest part of `edge_reach` in which the blur stays that of the edge.
const EDGE_FLAT = 0.35;
var<immediate> m: Pane;
/// The light, on the screen (y down): from the upper left.
const LIGHT = vec2f(-0.55, -0.835);

fn tint_day() -> vec3f { return vec3f(m.day_r, m.day_g, m.day_b); }
fn tint_night() -> vec3f { return vec3f(m.night_r, m.night_g, m.night_b); }

@vertex fn vs_full(@builtin(vertex_index) v: u32) -> @builtin(position) vec4f {
    let at = vec2f(f32((v << 1u) & 2u), f32(v & 2u));
    return vec4f(at * 2.0 - 1.0, 0.0, 1.0);
}
// a texel of the halved picture is the mean of four: one linear fetch at their shared corner
@fragment fn fs_half(@builtin(position) p: vec4f) -> @location(0) vec4f {
    return textureSampleLevel(src, lin, p.xy * 2.0 / vec2f(textureDimensions(src)), 0.0);
}
// weights in linear fetches of two, out to some two and a half sigmas: nine each side for the shipped blur
fn blurred(p: vec2f, step: vec2f) -> vec4f {
    // in texels of the quarter picture
    let sigma = max(m.blur, 1.0) / 4.0;
    let pairs = i32(clamp(ceil(m.blur / 3.0), 1.0, 16.0));
    let dim = vec2f(textureDimensions(src));
    var sum = textureSampleLevel(src, lin, p / dim, 0.0);
    var total = 1.0;
    for (var i = 0; i < pairs; i++) {
        let a = f32(2 * i + 1);
        let b = a + 1.0;
        let wa = exp(-a * a / (2.0 * sigma * sigma));
        let wb = exp(-b * b / (2.0 * sigma * sigma));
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
struct V { @builtin(position) clip: vec4f, @location(0) depth: f32, @location(1) out_way: vec2f, @location(2) @interpolate(flat) rim_night: vec2f, @location(3) @interpolate(flat) milk: f32 }
@vertex fn vs_pane(v: VIn) -> V { return V(vec4f(v.a.xy, 0.0, 1.0), v.a.z, v.b.xy, vec2f(v.a.w, v.b.z), v.b.w); }

// with no room on the card for the soft pictures: the tint alone
@fragment fn fs_plain(f: V) -> @location(0) vec4f {
    return vec4f(select(tint_day(), tint_night(), f.rim_night.y > 0.5), saturate(f.depth + 0.5));
}

@fragment fn fs_pane(f: V) -> @location(0) vec4f {
    let inside = saturate(f.depth + 0.5);
    if inside <= 0.0 { discard; }
    let rim = f.rim_night.x;
    let night = f.rim_night.y > 0.5;
    let n = f.out_way / max(length(f.out_way), 1e-3);
    // 0 in the flat middle, 1 at the very edge
    let t = 1.0 - saturate(f.depth / rim);
    // how much of the bend is here: of a quarter round, the more the steeper it gets, or of a lens whose pull
    // dies away inward
    var curve = t * t;
    // (a tight corner makes the rim narrower than the bend's tail)
    let end = max(rim, m.bend_end);
    if m.bend_reach > 0.0 { curve = exp(-max(f.depth, 0.0) / m.bend_reach) * (1.0 - smoothstep(0.7 * end, end, f.depth)); }
    else if m.bend_end > 0.0 {
        let up = 1.0 - saturate(f.depth / m.bend_end);
        curve = 1.0 - sqrt(1.0 - up * up);
    }
    let at = f.clip.xy - n * m.bend * curve;
    // a texel of `src` (the blurred quarter) is 4 px of the window, one of `soft` (the half) 2
    let quarter = at / (4.0 * vec2f(textureDimensions(src)));
    var deep = textureSampleLevel(src, lin, quarter, 0.0).rgb;
    let part = mix(m.blur_edge, m.blur, smoothstep(EDGE_FLAT * m.edge_reach, m.edge_reach, f.depth));
    if part > 0.0 { deep = mix(deep, textureSampleLevel(softer, lin, quarter, 0.0).rgb, part); }
    let near = textureSampleLevel(soft, lin, at / (2.0 * vec2f(textureDimensions(soft))), 0.0).rgb;
    var c = mix(deep, near, m.clear_rim * smoothstep(0.0, 0.7, t));
    let grey = dot(c, vec3f(0.2126, 0.7152, 0.0722));
    c = vec3f(grey) + (c - vec3f(grey)) * m.saturation;
    if m.colour_past < 0.5 { c = saturate(c); }
    let bright = smoothstep(0.12, 0.92, grey);
    let share = select(mix(m.day_share_against, m.day_share, bright), mix(m.night_share, m.night_share_against, bright), night);
    // the rim lets more through, so that what bends is seen
    c = saturate(mix(c, select(tint_day(), tint_night(), night), share * (1.0 - m.rim_through * t)));
    // a plate that words are read on (a name over the dock): mostly white, at night near black
    c = mix(c, select(vec3f(0.98), vec3f(0.11), night), f.milk);
    let side = dot(n, LIGHT);
    let lit = pow(max(side, 0.0), 1.5);
    let far = pow(max(-side, 0.0), 1.5);
    let wide = select(1.0, 0.5 * m.line_wide, m.line_wide > 0.0);
    let line = 1.0 - smoothstep(0.6 * wide, 2.0 * wide, abs(f.depth - 0.8 * wide));
    let glow = m.glow * t * t * (0.35 + lit + 0.6 * far);
    let own = m.line_gain > 0.0 || m.line_lift > 0.0;
    let white_line = line * (m.line_all + m.line_lit * lit + m.line_far * far);
    let shine = saturate(select(white_line, 0.0, own) + glow) * select(1.0, m.night_shine, night);
    c = mix(mix(c, vec3f(1.0), shine), saturate(c + vec3f(shine)), select(0.0, m.night_add, night));
    // a line that takes the colour of what lies behind, as the pane shows it here
    if own && line > 0.0 {
        let mid = dot(c, vec3f(0.2126, 0.7152, 0.0722));
        let edge = saturate((vec3f(mid) + (c - vec3f(mid)) * m.line_sat) * m.line_gain + m.line_lift);
        // 0 on the straight sides, 1 where the edge faces up to the right or down to the left
        let off = saturate(-2.0 * n.x * n.y);
        c = mix(c, edge, line * (1.0 - m.line_notch * (1.0 - pow(max(1.0 - off, 1e-4), 0.75))));
    }
    // thickness: a faint shade just inside the bright line on the side away from the light
    c *= 1.0 - m.shade * far * smoothstep(1.5, 3.0, f.depth) * (1.0 - smoothstep(3.0, rim, f.depth));
    let d = (fract(52.9829189 * fract(dot(f.clip.xy, vec2f(0.06711056, 0.00583715)))) - 0.5) / 255.0;
    return vec4f(c + d, inside);
}
