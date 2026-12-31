// The pictures of a material (src/skin.blood reads them, src/gpu_skin.blood holds them; palette.blood: `skin`).
// A material with pictures repeats them at its own size, whatever face they lie on, from a corner of the thing
// that wears them (mesh.blood: `grain`), so that they go where it goes; the ground's are the plane's. Colour is
// taken as a share of the picture's mean, so that the material's colour stays the one the look has for it (by
// day and by night, and what lettering on it is chosen by).
@group(0) @binding(21) var skin_colour: texture_2d_array<f32>; // linear; a: occlusion
@group(0) @binding(22) var skin_lies: texture_2d_array<f32>;   // the way it faces (x, y up), roughness, metal
@group(0) @binding(23) var skin_sampler: sampler;              // repeats, anisotropic

struct Worn {
    on: bool,
    colour: vec3f, // the picture over its mean, linear
    slope: vec2f,  // how the face tips, in the sheet's frame
    rough: f32,    // < 0: not pictured
    metal: f32,
}
var<private> worn: Worn = Worn(false, vec3f(1.0), vec2f(0.0), -1.0, -1.0);

// What material `m` shows at `p` of its sheet; `dx`, `dy`: how p changes a pixel on.
fn wear(m: u32, p: vec2f, dx: vec2f, dy: vec2f) {
    let lies = g.skins[m * 2u];
    if lies.x < 0.5 { return; }
    let how = g.skins[m * 2u + 1u];
    let layer = i32(lies.x + 0.5) - 1;
    let c = cos(lies.w);
    let s = sin(lies.w);
    let turn = mat2x2f(c, s, -s, c);
    let size = lies.yz;
    let q = (turn * p) * size;
    let qx = (turn * dx) * size;
    let qy = (turn * dy) * size;
    let colour = textureSampleGrad(skin_colour, skin_sampler, q, layer, qx, qy);
    // the smallest size is one texel: the whole picture's mean
    let mean = textureSampleLevel(skin_colour, skin_sampler, vec2f(0.5), layer, 16.0);
    let share = colour.rgb / max(mean.rgb, vec3f(0.002)) * (colour.a / max(mean.a, 0.01));
    let there = textureSampleGrad(skin_lies, skin_sampler, q, layer, qx, qy);
    let xy = there.xy * 2.0 - 1.0;
    let z = sqrt(max(1.0 - dot(xy, xy), 0.04));
    // the picture's x is along it and its y up it; down the plane is y, and the turn is taken back
    let slope = transpose(turn) * vec2f(xy.x, -xy.y) / z;
    worn = Worn(true, mix(share, vec3f(1.0), how.y), slope * how.x, -1.0, -1.0);
    if how.z > 0.5 { worn.rough = clamp(there.z, 0.05, 1.0); }
    if how.w > 0.5 { worn.metal = there.w; }
}
