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
// A slice of a ring round the middle: b is -outer, inner (with the strength in its fraction), the middle angle
// and half the angle it takes.
fn slice(p: vec2f, b: vec4f) -> f32 {
    let r = length(p);
    let ring = max(floor(b.y) - r, r + b.x);
    if (b.w >= 3.14) { return ring; }
    let turned = atan2(p.y, p.x) - b.z;
    let off = abs(turned - 6.2831853 * floor(turned / 6.2831853 + 0.5));
    return max(ring, (off - b.w) * r);
}
fn away(p: vec2f, b: vec4f, grow: f32) -> f32 {
    if (b.x < 0.0) { return slice(p, b); }
    return sd(p, b.xy, b.z + grow);
}

// A box of one colour, seen through: b.y below 0, and then b is the box's half size (the height negated), its corner
// radius and how strong, white above 0 and black below (tray.blood: `flats`).
fn flat_box(f: V) -> vec4f {
    let d = sd(f.p, vec2f(f.b.x, -f.b.y), f.b.z);
    return vec4f(vec3f(step(0.0, f.b.w)), abs(f.b.w) * clamp(0.5 - d, 0.0, 1.0));
}

// The error function, to about a thousandth.
fn erf2(x: vec2f) -> vec2f {
    let a = abs(x);
    var d = 1.0 + a * (0.278393 + a * (0.230389 + a * (0.000972 + a * 0.078108)));
    d *= d;
    return sign(x) * (1.0 - 1.0 / (d * d));
}

// A pane's own shade (front.blood: `shadow_quad`): b.w is 4 and more, b.xy the box's half size, b.z the softness:
// the box blurred by a Gaussian of that.
fn cast_shade(f: V) -> vec4f {
    let k = 1.0 / (f.b.z * 1.4142136);
    let along = 0.5 * (erf2((f.p + f.b.xy) * k) - erf2((f.p - f.b.xy) * k));
    let a = (f.b.w - 4.0) * along.x * along.y;
    return vec4f(vec3f(0.0), max(a + dither(f.clip.xy) * step(0.002, a), 0.0));
}

@fragment fn fs_shadow(f: V) -> @location(0) vec4f {
    if (f.b.x >= 0.0 && f.b.y < 0.0) { return flat_box(f); }
    if (f.b.x >= 0.0 && f.b.w >= 4.0) { return cast_shade(f); }
    var strength = select(f.b.w, fract(f.b.y), f.b.x < 0.0);
    // over 1: the box is a window that is partly clear, 6 px right of the shadow's, and none is laid under it
    var round = 1.0;
    if (f.b.x >= 0.0 && f.b.w > 1.0) {
        strength -= 1.0;
        round = smoothstep(-0.5, 0.5, sd(f.p - vec2f(6.0, 0.0), f.b.xy, f.b.z));
    }
    let broad = 1.0 - smoothstep(-34.0, 46.0, away(f.p - vec2f(6.0, 18.0), f.b, 12.0));
    let close = 1.0 - smoothstep(-6.0, 12.0, away(f.p - vec2f(1.0, 4.0), f.b, 0.0));
    let a = round * (1.0 - (1.0 - strength * broad) * (1.0 - 0.6 * strength * close));
    return vec4f(vec3f(0.0), max(a + dither(f.clip.xy) * step(0.002, a), 0.0));
}

// An icon at any size: a texel a pixel where the quad is drawn at the picture's own size (and level, on whole
// pixels), else four samples spread over the pixel's footprint, so that nothing shimmers.
fn tap(p: vec2f) -> vec4f {
    let q = p - 0.5;
    let i = vec2i(floor(q));
    let t = q - floor(q);
    let top = mix(textureLoad(icons, i, 0), textureLoad(icons, i + vec2i(1, 0), 0), t.x);
    let low = mix(textureLoad(icons, i + vec2i(0, 1), 0), textureLoad(icons, i + vec2i(1, 1), 0), t.x);
    return mix(top, low, t.y);
}
// b's first number darkens it, its second leaves that much of it out.
@fragment fn fs_icon(f: V) -> @location(0) vec4f {
    let dx = dpdx(f.p);
    let dy = dpdy(f.p);
    if (abs(dx.x - 1.0) < 0.001 && abs(dy.y - 1.0) < 0.001 && abs(dx.y) + abs(dy.x) < 0.001) {
        let one = textureLoad(icons, vec2i(floor(f.p)), 0);
        return vec4f(one.rgb * (1.0 - f.b.x), one.a) * (1.0 - f.b.y);
    }
    var c = vec4f(0.0);
    for (var i = 0; i < 4; i++) {
        let off = (vec2f(f32(i & 1), f32(i >> 1u)) - 0.5) * 0.5;
        c += tap(f.p + dx * off.x + dy * off.y);
    }
    return vec4f(c.rgb * (1.0 - f.b.x), c.a) * 0.25 * (1.0 - f.b.y);
}

// The pointer lying on the surface (src/pointing.blood): a: clip x y over w, and the picture's own pixel;
// b: the clip w, the picture's size, and 1 for its shadow. The picture lies at the sheet's end, 256 rows of it.
@vertex fn vs_point(v: VIn) -> V { return V(vec4f(v.a.xy * v.b.x, 0.0, v.b.x), v.a.zw, v.b); }

fn texel(at: vec2i, size: vec2i) -> vec4f {
    if (any(at < vec2i(0)) || any(at >= size)) { return vec4f(0.0); }
    return textureLoad(icons, at + vec2i(0, i32(textureDimensions(icons).y) - 256), 0);
}
fn picked(p: vec2f, size: vec2i) -> vec4f {
    let q = p - 0.5;
    let i = vec2i(floor(q));
    let t = q - floor(q);
    let top = mix(texel(i, size), texel(i + vec2i(1, 0), size), t.x);
    let low = mix(texel(i + vec2i(0, 1), size), texel(i + vec2i(1, 1), size), t.x);
    return mix(top, low, t.y);
}
// four samples over the pixel: the picture is drawn at about half its size, and leaning
@fragment fn fs_point(f: V) -> @location(0) vec4f {
    let size = vec2i(f.b.yz);
    let dx = dpdx(f.p) * 0.25;
    let dy = dpdy(f.p) * 0.25;
    let wide = select(1.0, 3.0, f.b.w > 0.5);
    let c = 0.25 * (picked(f.p - (dx + dy) * wide, size) + picked(f.p + (dx + dy) * wide, size)
        + picked(f.p + (dx - dy) * wide, size) + picked(f.p - (dx - dy) * wide, size));
    if (f.b.w > 0.5) { return vec4f(0.0, 0.0, 0.0, c.a * 0.32); }
    return c;
}

// Apps' own pictures on the layer (gpu_front.blood, `FrontWindow`): a minimised window's small picture, and a
// window on its way there or back. a: clip x y and the picture's own texel; b: the place in the whole window, 0 to
// 1, and the window's size in corner radii. A texel left of the picture means a plain colour, packed in its second
// number (the title bar and its keys, which are no part of the app's picture).
@group(1) @binding(0) var window: texture_2d<f32>;
@group(1) @binding(1) var smooth_one: sampler;
struct W { @builtin(position) clip: vec4f, @location(0) at: vec2f, @location(1) b: vec4f, @location(2) @interpolate(flat) colour: f32, @location(3) @interpolate(flat) seen: f32 }
// The instance number is how much of it is seen, in 255ths.
@vertex fn vs_window(v: VIn, @builtin(instance_index) i: u32) -> W { return W(vec4f(v.a.xy, 0.0, 1.0), v.a.zw, v.b, v.a.w, f32(i) / 255.0); }

// The window keeps its round corners however small or bent it is.
fn inside(b: vec4f) -> f32 {
    let d = sd((b.xy - 0.5) * b.zw, 0.5 * b.zw, 1.0);
    return clamp(0.5 - d / max(fwidth(d), 0.0001), 0.0, 1.0);
}
@fragment fn fs_window(f: W) -> @location(0) vec4f {
    let cover = inside(f.b);
    let size = vec2f(textureDimensions(window));
    let uv = f.at / size;
    let dx = dpdx(uv);
    let dy = dpdy(uv);
    // drawn far smaller than it is, and a picture without smaller levels: several taps over the pixel
    let foot = max(length(dx * size), length(dy * size));
    let n = i32(clamp(ceil(foot / 2.0), 1.0, 4.0));
    var c = vec4f(0.0);
    for (var j = 0; j < n; j++) {
        for (var i = 0; i < n; i++) {
            let off = (vec2f(f32(i), f32(j)) + 0.5) / f32(n) - 0.5;
            c += textureSampleGrad(window, smooth_one, uv + dx * off.x + dy * off.y, dx / f32(n), dy / f32(n));
        }
    }
    return c / f32(n * n) * cover * f.seen;
}
@fragment fn fs_window_plain(f: W) -> @location(0) vec4f {
    let p = u32(f.colour);
    let rgb = vec3f(f32((p >> 16u) & 255u), f32((p >> 8u) & 255u), f32(p & 255u)) / 255.0;
    return vec4f(rgb, 1.0) * inside(f.b) * f.seen;
}
