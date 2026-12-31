// An app's picture on its slab. The app's surface is a material: its colour is the picture (b g r a with alpha
// multiplied in, as it comes) and AppSurface says the rest. It takes the slab top's cast and contact shadow and
// nothing else of the light: no gloss, no slope, no change of colour outside a shadow. At rest a pixel of the
// app is one of the screen, read as it is; leaning or zoomed it is filtered over the screen pixel's footprint,
// so that nothing shimmers. Follows common.wgsl (tools/shaders.sh), whose `occlude` gives the
// shadow; fs_app, for where no shadow can reach, uses none of it.
struct AppSurface {
    glow: f32, // how much of the colour is its own light: 1 a lit screen, on which no shadow shows; 0 a printed sheet
    shown: f32, // how much of the picture is there: 1 all
    rim: f32, // the night's light along the window's sides and lower edge, 0 none
}
var<immediate> surface: AppSurface;

struct VIn {
    @location(0) clip: vec4f, // the corner as the camera sees it
    @location(1) at: vec2f,   // in texels
    // x: 1 read texel for texel, 0 not, less by 0.4 of what is left out of it (a fading icon); y, where a shadow is
    // asked for: the sheet of the slab under it, plus 128 times that slab's group when it leans (it then asks as
    // that object, so that its own higher part is no shadow on its lower one)
    @location(2) how: vec2f,
    // gpu_apps.blood's `cut`: from the middle of the window's lower edge, half its width, the lower corners
    @location(3) cut: vec4f,
}
struct V {
    @builtin(position) clip: vec4f,
    @location(0) at: vec2f,
    @location(1) @interpolate(flat) exact: f32,
    @location(2) world: vec3f, // where it is (vs_app_lit only)
    @location(3) @interpolate(flat) level: f32, // how.y
    @location(4) @interpolate(flat) kept: f32, // how much of this quad is there, 1 all
    @location(5) cut: vec4f,
}
@group(1) @binding(0) var picture: texture_2d<f32>;
@group(1) @binding(1) var smooth_one: sampler;

fn kept(x: f32) -> f32 { return 1.0 - (round(x) - x) * 2.5; }
// scene.blood's TOP: the height of a slab's top on its sheet
const TOP = -0.06;
@vertex fn vs_app(v: VIn) -> V { return V(v.clip, v.at, round(v.how.x), vec3f(0.0), 0.0, kept(v.how.x), v.cut); }
// the same, and where the corner is: on its slab's sheet, level or leaning, whose matrix is solved for x and y
@vertex fn vs_app_lit(v: VIn) -> V {
    let sheet = u32(v.how.y) % 128u;
    let m = surfs[sheet].m;
    let r = v.clip.xy - m[3].xy - m[2].xy * TOP;
    let det = m[0].x * m[1].y - m[1].x * m[0].y;
    let plane = vec2f(m[1].y * r.x - m[1].x * r.y, m[0].x * r.y - m[0].y * r.x) / det;
    let world = surfs[sheet].origin.xyz + rot(vec3f(plane, TOP), surfs[sheet].origin.w);
    return V(v.clip, v.at, round(v.how.x), world, v.how.y, kept(v.how.x), v.cut);
}
// How much of a pixel lies inside the window's rounded lower corners, so that a square picture ends as the slab
// under it does; 1 everywhere else, and with no corner (whose quad a pixel's middle may lie just off).
fn inside(f: V) -> f32 {
    let q = vec2f(abs(f.cut.x) - (f.cut.z - f.cut.w), f.cut.y + f.cut.w);
    let d = length(q) - f.cut.w;
    let px = max(fwidth(d), 1e-4);
    // a pixel further out than the window's own curve: where the two met, the window's colour under the picture
    // would show as a light line round a dark app's corner
    return select(1.0, saturate(1.5 - d / px), f.cut.w > 0.0 && q.x > 0.0 && q.y > 0.0);
}
// The window's light edge at night, a px inside its sides and lower edge, over its picture `c`: the bar's goes on
// (desk/src/bar.blood). Only a window's picture has a cut to tell where its edge is.
fn edged(c: vec4f, f: V) -> vec4f {
    if surface.rim <= 0.0 || f.cut.z <= 0.0 { return c; }
    let in_from = vec2f(f.cut.z - abs(f.cut.x), -f.cut.y);
    let q = f.cut.w - in_from;
    var d = min(in_from.x, in_from.y);
    if f.cut.w > 0.0 && q.x > 0.0 && q.y > 0.0 { d = f.cut.w - length(q); }
    return vec4f(mix(c.rgb, token(0u).rgb * c.a, surface.rim * saturate(1.5 - d)), c.a);
}
fn colour_at(f: V) -> vec4f {
    let uv = f.at / vec2f(textureDimensions(picture, 0));
    let dx = dpdx(uv);
    let dy = dpdy(uv);
    let within = inside(f);
    if f.exact > 0.5 { return edged(textureLoad(picture, vec2i(floor(f.at)), 0), f) * within; }
    // four samples spread over the footprint, each standing for a quarter of it
    var c = vec4f(0.0);
    for (var i = 0; i < 4; i++) {
        let off = (vec2f(f32(i & 1), f32(i >> 1u)) - 0.5) * 0.5;
        c += textureSampleGrad(picture, smooth_one, uv + dx * off.x + dy * off.y, dx * 0.5, dy * 0.5);
    }
    return edged(c * 0.25, f) * within;
}
// The surface's colour `c` (premultiplied) where the slab's top has the occlusion `o`: the light left of a level
// face's, as far as the colour is not the surface's own light.
fn receive(c: vec4f, s: AppSurface, o: Occ) -> vec4f {
    // the check's passes: the slab under it says which object it is
    if g.pile.y > 0.5 {
        if g.pile.y < 1.5 { discard; }
        return vec4f(vec3f(o.sun), 1.0);
    }
    // nothing in the way: the app's own bytes, not rounded through linear light
    if (o.sun >= 1.0 && o.ao * o.sky >= 1.0 && o.drop >= 1.0) || c.a <= 0.0 { return c; }
    let up = vec3f(0.0, 0.0, 1.0);
    let left = mix(light(up, o) / light(up, OPEN), vec3f(1.0), s.glow);
    return vec4f(srgb(unsrgb(c.rgb / c.a) * left) * mix(o.drop, 1.0, s.glow) * c.a, c.a);
}
// (in the check's passes a picture that asks for no shadow counts as lit)
fn unshaded(c: vec4f) -> vec4f {
    if g.pile.y < 0.5 { return c; }
    if g.pile.y < 1.5 { discard; }
    return vec4f(1.0);
}
@fragment fn fs_app(f: V) -> @location(0) vec4f { return unshaded(colour_at(f)) * surface.shown * f.kept; }
@fragment fn fs_app_lit(f: V) -> @location(0) vec4f {
    let c = colour_at(f);
    // as a point over the ground's sheet, where the slab's top is: no object of its own, or a leaning slab's, no
    // glow or edge line (asked on the slab's own sheet, the well of its face would take it for sunk in)
    return receive(c, surface, occlude(0u, f.world, (u32(f.level) / 128u) << GROUP, false)) * surface.shown * f.kept;
}
