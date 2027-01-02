// Blood's own copy of the Rust version's surface.wgsl: one recipe for every material (materials.blood, `g.mats`).
// The solid things: canvas, panels, wells, keys, knobs, dials.

// A grain is noise fixed to the surface, a few px long and wide, faded out before it gets smaller than the
// pixels can hold, so that it cannot crawl.
fn grain(c: vec2i) -> f32 {
    var h = bitcast<u32>(c.x) * 374761393u + bitcast<u32>(c.y) * 668265263u;
    h = (h ^ (h >> 13u)) * 1274126177u;
    return f32((h ^ (h >> 16u)) & 65535u) / 65535.0;
}
fn value_noise(q: vec2f) -> f32 {
    let i = vec2i(floor(q)); let f = fract(q);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(grain(i), grain(i + vec2i(1, 0)), u.x), mix(grain(i + vec2i(0, 1)), grain(i + vec2i(1, 1)), u.x), u.y);
}
// The angle the pointer of dial `obj` stands at (0: not a dial).
fn turned(obj: u32) -> f32 {
    for (var i = 0u; i < 8u; i++) {
        let t = g.turns[i];
        if u32(t.x) == obj { return t.y; }
        if u32(t.z) == obj { return t.w; }
    }
    return 0.0;
}
// The middle of the body of object `obj` near p of sheet s, and whether there is one.
fn middle(s: u32, p: vec2f, obj: u32) -> vec3f {
    let span = tile(s, p);
    for (var k = span.x; k < span.x + span.y; k++) {
        let e = elems[near[k]];
        if e.id.x == 4u && e.id.y == obj { return vec3f(e.rect.xy, 1.0); }
    }
    return vec3f(0.0);
}
// Noise along ring `i` of the grain at `turn` (a share of a round), its grains `long` radians apart: it closes.
fn ring(i: i32, turn: f32, long: f32) -> f32 {
    let n = max(i32(round(2.0 * PI * (f32(i) + 0.5) / long)), 1);
    let x = turn * f32(n);
    let k = i32(floor(x));
    let f = fract(x);
    return mix(grain(vec2i(k % n, i)), grain(vec2i((k + 1) % n, i)), f * f * (3.0 - 2.0 * f));
}
const KNEE = 0.55;
// A brushed metal at p: what it mirrors of the room and of the sun and fill, wider across its grain than along
// it. Its grain runs round the middle of its body (`pile.w`) and turns with it, or straight along x. Linear.
fn brushed(m: u32, colour: vec3f, n: vec3f, p: vec3f, self_obj: u32, s: u32, px: f32, o: Occ) -> vec3f {
    let surface = g.mats[m * 4u + 1u];
    let soft = g.mats[m * 4u + 2u];
    let pile = g.mats[m * 4u + 3u];
    let me = surfs[s];
    var t = vec3f(1.0, 0.0, 0.0);
    var aniso = surface.w;
    let size = pile.x;
    var across = p.y / size;
    var along = p.x / (size * pile.y);
    var rough = 0.0;
    var mid = vec3f(0.0);
    if pile.w > 0.5 { mid = middle(s, p.xy, self_obj); }
    if mid.z > 0.0 {
        let d = p.xy - mid.xy;
        let r = max(length(d), 1e-3);
        t = vec3f(-d.y, d.x, 0.0) / r;
        // the rings meet in the middle: no way of the grain there
        aniso *= smoothstep(0.0, 3.0, r);
        let turn = fract((atan2(d.y, d.x) - turned(self_obj)) / (2.0 * PI));
        across = r / size;
        let i = i32(floor(across));
        let f = fract(across);
        rough = mix(ring(i, turn, pile.y * size / max(r, size)), ring(i + 1, turn, pile.y * size / max(r, size)), f);
    } else {
        rough = value_noise(vec2f(along, across));
    }
    let nap = (rough - 0.5) * soft.w * (1.0 - smoothstep(0.6, 1.1, px / size));
    t = normalize(t - n * dot(t, n));
    // as Blender takes roughness and anisotropy
    let a = max(surface.x * surface.x, 0.02);
    let aspect = sqrt(1.0 - 0.9 * aniso);
    brush = Brush(t, a * aspect, a / aspect, surface.y);
    // in the frame of the light rig
    let turn = me.origin.w - me.p.x;
    let nr = rot(n, turn);
    let tr = rot(t, turn);
    let v = rot(g.eye.xyz, -me.p.x);
    let flat_light = light(vec3f(0.0, 0.0, 1.0), OPEN);
    // the room, as a share of the flat light: the sky above, the raised face's colour round about
    let sky = g.sky.rgb * PI * g.amb.x / flat_light;
    let up = smoothstep(-0.8, 0.5, reflect(-v, nr).z);
    let room = mix(unsrgb(token(10u).rgb), sky, up) * o.sky * mix(0.5, 1.0, o.ao);
    // the room is brighter where the sun stands and opposite: a surface wider across its grain shows that as
    // two pale and two dark fans
    let b = rot(cross(n, t), turn).xy;
    let toward = dot(b, g.sun.xy) / max(length(b) * length(g.sun.xy), 1e-4);
    var c = fresnel(colour, dot(nr, v)) * room * mix(1.0, mix(0.55, 1.25, toward * toward), aniso);
    let sun = fresnel(colour, dot(g.sun.xyz, normalize(v + g.sun.xyz))) * g.sun_e.rgb * ggx_brushed(nr, tr, v, g.sun.xyz, brush.along, brush.across) * o.sun;
    let fill = fresnel(colour, dot(g.fill.xyz, normalize(v + g.fill.xyz))) * g.fill_e.rgb * ggx_brushed(nr, tr, v, g.fill.xyz, brush.along, brush.across);
    c = (c + (sun + fill) * PI / flat_light * surface.y) * (1.0 + 2.0 * nap);
    // a highlight gets near white and never to a flat patch of it
    let over = max(c - KNEE, vec3f(0.0));
    return min(c, vec3f(KNEE)) + (1.0 - KNEE) * over / (over + 1.0 - KNEE);
}
// The ink of a mark on a metal needs 3 to 1 against it whatever shines there: its luminance is held, softly,
// over that by day and under it at night.
fn held(c: vec3f) -> vec3f {
    let ink = luma(token(0u).rgb);
    let y = max(dot(c, LUMA), 1e-4);
    var to = 0.0;
    if g.viewport.z > 0.5 {
        let top = (ink + 0.05) / 3.0 - 0.05;
        to = y / pow(1.0 + pow(y / top, 4.0), 0.25);
    } else {
        let low = 3.0 * (ink + 0.05) - 0.05;
        to = pow(pow(y, 4.0) + pow(low, 4.0), 0.25);
    }
    return c * (to / y);
}
// The face of material `m` at p of sheet s, its colour `albedo`. Every part of the recipe a material does not
// state is nothing: plastic is its light and its highlight, velvet has no highlight but a grain and a glow.
fn made(m: u32, albedo: vec3f, n: vec3f, p: vec3f, self_obj: u32, s: u32, px: f32) -> vec3f {
    var surface = g.mats[m * 4u + 1u]; // roughness, highlight gain, metal, aniso
    var soft = g.mats[m * 4u + 2u];    // glow, falloff, white, grain
    // a wallpaper is a picture, not a material: no grain, highlight, metal or glow of one
    if pictured {
        surface = vec4f(1.0, 0.0, 0.0, 0.0);
        soft = vec4f(0.0);
    }
    // what a material's pictures say goes over its numbers (skin.wgsl)
    if worn.on {
        if worn.rough >= 0.0 { surface.x = worn.rough; }
        if worn.metal >= 0.0 { surface.z = worn.metal; }
    }
    let pile = g.mats[m * 4u + 3u];    // px per grain, its length, a second grain across, round
    let o = occlude(s, p, self_obj, true);
    face_rough = surface.x;
    let me = surfs[s];
    // true light: the normal as it is in the world. Evened: as on a level sheet. Between: part way.
    let nr = rot(n, me.origin.w - me.p.x);
    let v = rot(g.eye.xyz, -me.p.x);
    let metal = surface.z > 0.5;
    var nap = 0.0;
    if soft.w > 0.0 && !metal {
        let size = pile.x;
        // two grids turned against one another, so that neither shows as one
        let q = vec2f(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8);
        var rough = value_noise(q / vec2f(size, size * pile.y));
        if pile.z > 0.0 { rough += pile.z * value_noise(vec2f(q.y, -q.x) / vec2f(size * 1.3, size * 0.9) + 17.3); }
        nap = (rough - 0.5 * (1.0 + pile.z)) * 1.6 * soft.w * (1.0 - smoothstep(0.6, 1.1, px / size));
    }
    let up = vec3f(0.0, 0.0, 1.0);
    var c = vec3f(0.0);
    if metal {
        c = brushed(m, unsrgb(albedo), n, p, self_obj, s, px, o);
    } else {
        c = unsrgb(albedo) * light(nr, o) / light(up, OPEN) * (1.0 + 2.0 * nap);
    }
    if surface.y > 0.0 && !metal {
        let a = max(surface.x * surface.x, 0.02);
        let glint = g.sun_e.rgb * (o.sun * ggx(nr, v, g.sun.xyz, a) - ggx(up, v, g.sun.xyz, a));
        c += max(glint, vec3f(0.0)) * surface.y;
    }
    if soft.x > 0.0 && !metal {
        let away = pow(saturate(1.0 - dot(nr, v)), soft.y);
        // the glow takes the light's side a little, and dies in the corners where no light gets
        let side = 0.55 + 0.45 * saturate(dot(nr, g.sun.xyz)) * o.sun;
        let sheen = unsrgb(mix(albedo, vec3f(1.0), soft.z));
        c += sheen * soft.x * away * side * mix(0.4, 1.0, o.ao) * (1.0 + 1.2 * nap);
    }
    // the lamps are added here
    var ground = albedo;
    // over a wallpaper, words are held against the ground's own colour, which their ink is made for
    if pictured { ground = token(9u).rgb; }
    // and words on a pictured material against its colour on the whole, so that a dark vein under a dark word is
    // held back
    if worn.on { ground = g.mats[m * 4u].rgb; }
    if metal {
        c = held(c);
        // a metal is not of its colour: words on it are held against the far end from their ink
        ground = vec3f(select(1.0, 0.0, g.viewport.z > 0.5));
    }
    return readable(style(srgb(clamp(c, vec3f(0.0), vec3f(1.0))), o) * o.drop, ground, o.words);
}
struct VIn { @location(0) pos: vec3f, @location(1) normal: vec3f, @location(2) tag: vec2u, @location(3) grain: vec2f }
struct V {
    @builtin(position) clip: vec4f,
    @location(0) p: vec3f, @location(1) n: vec3f,
    @location(2) @interpolate(flat) tag: vec2u, // object, colour token (+64: cut away where things sit) + sheet * 256
    // + glass cover over it * 65536 + material number * 2^24
    @location(3) @interpolate(flat) grain: vec2f, // where the pictures of its material start
}
@vertex fn vs_surface(v: VIn) -> V {
    let s = (v.tag.y >> 8u) & 255u;
    return V(lift(surfs[s].m * vec4f(v.pos, 1.0), s), v.pos, v.normal, v.tag, v.grain);
}
@fragment fn fs_surface(f: V) -> @location(0) vec4f {
    let s = (f.tag.y >> 8u) & 255u;
    var alpha = 1.0;
    let fw = max(fwidth(f.p.xy), vec2f(1e-4));
    if (f.tag.y & 64u) != 0u {
        let px = 0.7 * length(fw);
        let span = tile(s, f.p.xy);
        for (var k = span.x; k < span.x + span.y; k++) {
            let e = elems[near[k]];
            if e.id.x == 5u || e.rz.w < -1000.0 || abs(f32(bitcast<i32>(e.id.w)) / 16.0 - f.p.z) > 0.2 { continue; }
            let grow = e.rz.w;
            let d = sd(f.p.xy - e.rect.xy, e.rect.zw + grow, e.rz.x + grow);
            alpha = min(alpha, saturate(d / px + 0.5));
        }
    }
    // under glass the eye sees a slightly other point of the recess
    let p = vec3f(bent((f.tag.y >> 16u) & 255u, f.p.xy), f.p.z);
    // a material with a colour of its own keeps it, whatever the face would have had
    let m = f.tag.y >> 24u;
    let own = g.mats[m * 4u];
    var albedo = select(token(f.tag.y & 63u).rgb, own.rgb, own.w > 0.5);
    // the ground (object 0, the canvas's colour) with a wallpaper
    pictured = g.wall.x > 0.5 && f.tag.x == 0u && (f.tag.y & 63u) == 9u;
    if pictured { albedo = wallpaper_at(albedo, p, s); }
    // the ground under a bar of the top edge, a wallpaper or not: darkened or veiled, under all that lies on it
    if g.shade.y > 0.0 && f.tag.x == 0u && (f.tag.y & 63u) == 9u { albedo = shaded(albedo, p, s); }
    // a pane lets a share of it through; words on it are held against what comes of that
    if (f.tag.y & 128u) != 0u && g.wall.x > 0.5 && g.wall.z > 0.0 { albedo = mix(albedo, frosted_at(albedo, p, s), g.wall.z); }
    var n = normalize(f.n);
    if !pictured {
        // gradients of the face itself: what glass bends is not what the picture is filtered by
        wear(m, p.xy - f.grain, dpdx(f.p.xy), dpdy(f.p.xy));
    }
    if worn.on {
        albedo = srgb(clamp(unsrgb(albedo) * worn.colour, vec3f(0.0), vec3f(1.0)));
        n = normalize(n + vec3f(worn.slope, 0.0));
    }
    var c = made(m, albedo, n, p, f.tag.x, s, max(fw.x, fw.y));
    // inside a thing the ground ends as in a photographer's studio: far off it is the canvas's own colour, which
    // is also what is behind it, so that no edge and no horizon shows
    if f.tag.x == 0u && g.backdrop.w > 0.0 {
        let far = select(token(f.tag.y & 63u).rgb, albedo, pictured);
        c = mix(c, far, smoothstep(g.backdrop.z, g.backdrop.w, distance(p.xy, g.backdrop.xy)));
    }
    if pictured { c = grained(c, f.clip.xy); }
    return vec4f(c + dither(f.clip.xy), alpha);
}
