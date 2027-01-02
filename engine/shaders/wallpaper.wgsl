// What the ground shows in place of its one colour (src/gpu_wallpaper.blood; palette.blood: `wallpaper`): a
// wash of a few soft areas, computed here, or a picture. It lies on the window, not on the plane: every place
// of the ground takes the colour of where it is seen, and is lit and shadowed as the ground is; where the view
// sees no ground (past the horizon, or farther than is drawn) it is behind all, so that it always covers what
// is in view. But a flat desktop leaned over (`g.lies`) has it on the ground, where it was seen from straight
// above.
@group(0) @binding(20) var wall_picture: texture_2d<f32>;

// this face is the wallpaper: no material of it shows (surface.wgsl: `made`)
var<private> pictured: bool = false;

// The ground's colour (sRGB) at place p of sheet s; `plain`: the colour it has without a wallpaper.
fn wallpaper_at(plain: vec3f, p: vec3f, s: u32) -> vec3f {
    // where it is seen, px of the window from the top left (the movie drawing's map asks from above)
    let at = surfs[s].m * vec4f(p, 1.0);
    var q = (vec2f(0.5, -0.5) * (at.xy / at.w) + 0.5) * g.viewport.xy;
    if g.lies.x > 0.5 && s == 0u { return lying_at(plain, p.xy - g.lies.yz); }
    return wallpaper_of(plain, q);
}

// How far the picture reaches across and down the window, px, as `g.wall.w` lays it: 0 covering it, 1 all of it
// inside it, 2 over all of it, 3 point for point. In its middle.
fn wall_span() -> vec2f {
    let size = vec2f(textureDimensions(wall_picture));
    let way = u32(g.wall.w);
    if way == 2u { return g.viewport.xy; }
    if way == 3u { return size; }
    let across = g.viewport.x / size.x;
    let down = g.viewport.y / size.y;
    return size * select(max(across, down), min(across, down), way == 1u);
}

// The picture's colour over `plain` at uv; past its edges (all of it inside the window, or point for point) the
// plain ground.
fn wall_tap(plain: vec3f, uv: vec2f) -> vec3f {
    let c = textureSampleLevel(wall_picture, shade_lin, uv, 0.0);
    let within = all(uv >= vec2f(0.0)) && all(uv <= vec2f(1.0));
    return mix(plain, c.rgb, c.a * select(0.0, 1.0, within));
}

// The wallpaper's colour at q px of the window, as it lies on the window.
fn wallpaper_of(plain: vec3f, q: vec2f) -> vec3f {
    if g.wall.x > 1.5 { return wall_tap(plain, (q - 0.5 * g.viewport.xy) / wall_span() + 0.5); }
    var c = plain;
    let long = max(g.viewport.x, g.viewport.y);
    for (var i = 0u; i < u32(g.wall.y); i++) {
        let area = g.washes[i * 2u];
        let off = (q - area.xy * g.viewport.xy) / (area.z * long);
        c = mix(c, g.washes[i * 2u + 1u].rgb, area.w * exp(-4.0 * dot(off, off)));
    }
    return c;
}

// A picture lying on the ground ends where it covered the window: past that it is seen mirrored, and softer the
// farther (by at most `g.lies.w` px, the look's `[peek] soft`), so that no edge is smeared out and none is seen.
fn lying_at(plain: vec3f, q: vec2f) -> vec3f {
    if g.wall.x < 1.5 { return wallpaper_of(plain, q); }
    let span = wall_span();
    let uv = (q - 0.5 * g.viewport.xy) / span + 0.5;
    let far = length(max(abs(uv - 0.5) - 0.5, vec2f(0.0)) * span);
    let soft = min(0.5 * far, g.lies.w);
    let taps = select(1u, 48u, soft > 0.5);
    var c = vec3f(0.0);
    for (var i = 0u; i < taps; i++) {
        let turn = f32(i) * 2.39996;
        let t = uv + soft * sqrt((f32(i) + 0.5) / f32(taps)) * vec2f(cos(turn), sin(turn)) / span;
        // (only a picture that covers the window is mirrored past it)
        c += wall_tap(plain, select(t, 1.0 - abs(fract(t * 0.5) * 2.0 - 1.0), g.wall.w < 0.5));
    }
    return c / f32(taps);
}

// Three numbers by chance for a place, -1 to 1, mostly little; the same ones for the same place.
fn chance3(at: vec2i) -> vec3f {
    var h = vec3u(bitcast<u32>(at.x), bitcast<u32>(at.y), 7919u) * 1664525u + 1013904223u;
    h.x += h.y * h.z; h.y += h.z * h.x; h.z += h.x * h.y;
    h ^= h >> vec3u(16u);
    h.x += h.y * h.z; h.y += h.z * h.x; h.z += h.x * h.y;
    return (vec3f(h & vec3u(65535u)) - vec3f(h >> vec3u(16u))) / 65535.0;
}

// The grain of a film over a picture (`g.wall.y`), by the pixels of the screen and not of the picture, which may be
// small and stretched: single pixels and clumps of about two, nearly grey, most in the middle tones and little in the
// dark and the light. It stands still.
fn grained(c: vec3f, px: vec2f) -> vec3f {
    if g.wall.x < 1.5 || g.wall.y <= 0.0 { return c; }
    let one = chance3(vec2i(px));
    // (turned, so that the clumps make no weave of rows and columns)
    let q = vec2f(0.83 * px.x + 0.56 * px.y, 0.83 * px.y - 0.56 * px.x) / 1.7 + 8192.0;
    let i = vec2i(floor(q));
    let t = smoothstep(vec2f(0.0), vec2f(1.0), fract(q));
    let clump = mix(mix(chance3(i).x, chance3(i + vec2i(1, 0)).x, t.x), mix(chance3(i + vec2i(0, 1)).x, chance3(i + vec2i(1, 1)).x, t.x), t.y);
    let l = saturate(luma(c));
    let much = mix(0.4, 1.0, sqrt(4.0 * l * (1.0 - l)));
    return c + g.wall.y * 0.2 * much * (0.65 * mix(vec3f(one.x), one, 0.35) + 0.75 * clump);
}

// One triangle over the whole picture at the far end of the depths, drawn before the solids: the wallpaper where
// nothing else is. None with no wallpaper.
struct Behind { @builtin(position) clip: vec4f, @location(0) q: vec2f }
@vertex fn vs_behind(@builtin(vertex_index) i: u32) -> Behind {
    let p = vec2f(f32((i << 1u) & 2u), f32(i & 2u)) * 2.0 - 1.0;
    let q = (vec2f(0.5, -0.5) * p + 0.5) * g.viewport.xy;
    return Behind(select(vec4f(0.0), vec4f(p, 0.0, 1.0), g.wall.x > 0.5), q);
}
@fragment fn fs_behind(f: Behind) -> @location(0) vec4f {
    var c = wallpaper_of(token(9u).rgb, f.q);
    if g.shade.y > 0.0 { c = shaded_at(c, f.q); }
    return vec4f(grained(c, f.clip.xy) + dither(f.clip.xy), 1.0);
}

// The ground's colour at place p of sheet s under the shade of a bar of the window's top edge (palette.blood:
// `shade`): how much by the column it is seen in, and less the further down.
fn shaded(colour: vec3f, p: vec3f, s: u32) -> vec3f {
    let at = surfs[s].m * vec4f(p, 1.0);
    return shaded_at(colour, (vec2f(0.5, -0.5) * (at.xy / at.w) + 0.5) * g.viewport.xy);
}

// The same at q px of the window.
fn shaded_at(colour: vec3f, q: vec2f) -> vec3f {
    if q.y >= g.shade.y { return colour; }
    let column = clamp(q.x / g.viewport.x * 32.0 - 0.5, 0.0, 31.0);
    let i = u32(column);
    let j = min(i + 1u, 31u);
    let much = mix(g.shades[i / 4u][i % 4u], g.shades[j / 4u][j % 4u], fract(column));
    return mix(colour, vec3f(g.shade.z), much * (1.0 - smoothstep(g.shade.x, g.shade.y, q.y)));
}

// What a pane shows of the ground at place p of sheet s: the wallpaper, a picture's far out of focus (as many
// taps on a spiral as hide its grain at the small share a pane lets through), a wash as it is.
fn frosted_at(plain: vec3f, p: vec3f, s: u32) -> vec3f {
    if g.wall.x < 1.5 { return wallpaper_at(plain, p, s); }
    let at = surfs[s].m * vec4f(p, 1.0);
    let q = (vec2f(0.5, -0.5) * (at.xy / at.w) + 0.5) * g.viewport.xy;
    let span = wall_span();
    var c = vec3f(0.0);
    for (var i = 0u; i < 48u; i++) {
        let far = 120.0 * sqrt((f32(i) + 0.5) / 48.0);
        let turn = f32(i) * 2.39996;
        c += wall_tap(plain, (q + far * vec2f(cos(turn), sin(turn)) - 0.5 * g.viewport.xy) / span + 0.5);
    }
    return c / 48.0;
}
