// The outline round what is marked (gpu_outline.blood; behind common.wgsl and sun.wgsl). One object at a time,
// its body alone is drawn into a mask: red all of its silhouette, green what nothing nearer hides. Then one pass
// over the picture draws the band at a distance from that mask.

// how much nearer the mesh says it is, so that it does not hide itself
const NEARER = 3e-4;

// the mesh's triangles of the object whose group the instance number names; the rest off the picture
@vertex fn vs_mark(@location(0) pos: vec3f, @location(2) tag: vec2u, @builtin(instance_index) group: u32) -> @builtin(position) vec4f {
    if (tag.x >> GROUP) != group { return vec4f(2.0, 2.0, 0.0, 1.0); }
    let s = (tag.y >> 8u) & 255u;
    var c = lift(surfs[s].m * vec4f(pos, 1.0), s);
    c.z += NEARER * c.w;
    return c;
}
// the pipeline's write mask keeps the one channel it draws
@fragment fn fs_mark() -> @location(0) vec4f { return vec4f(1.0); }

// ---- the band ----
@group(1) @binding(0) var mask: texture_2d<f32>;

// the band starts this many px outside the silhouette and is this wide (outline.blood's OUTLINE_GRAB goes by it)
const OFF = 3.0;
const WIDE = 2.0;
// how far a pixel of the band can be from the silhouette, px
const REACH = 6;
// the mask's level whose texels are 8 px
const COARSE = 3;
// how much of the band shows where what it goes round is hidden (Blender's)
const HIDDEN = 0.35;

@vertex fn vs_band(@builtin(vertex_index) v: u32) -> @builtin(position) vec4f {
    return vec4f(f32((v << 1u) & 2u) * 2.0 - 1.0, f32(v & 2u) * 2.0 - 1.0, 0.0, 1.0);
}
@fragment fn fs_band(@builtin(position) at: vec4f) -> @location(0) vec4f {
    let p = vec2i(at.xy);
    // within it there is no band
    if textureLoad(mask, p, 0).r >= 1.0 { discard; }
    // and far from it none either: the coarse level says so in a few reads
    let size = vec2i(textureDimensions(mask, 0));
    let last = size - 1;
    let lo = clamp(p - REACH, vec2i(0), last) / 8;
    let hi = clamp(p + REACH, vec2i(0), last) / 8;
    var near = 0.0;
    for (var y = lo.y; y <= hi.y; y++) {
        for (var x = lo.x; x <= hi.x; x++) { near = max(near, textureLoad(mask, vec2i(x, y), COARSE).r); }
    }
    if near <= 0.0 { discard; }
    // the distance to the silhouette: a pixel covered by the share r has its edge r - 0.5 px out from its middle
    var far = 1e3;
    var seen = 0.0;
    var to = vec2f(0.0);
    for (var y = -REACH; y <= REACH; y++) {
        for (var x = -REACH; x <= REACH; x++) {
            let m = textureLoad(mask, clamp(p + vec2i(x, y), vec2i(0), last), 0).rg;
            if m.r <= 0.0 { continue; }
            let d = length(vec2f(f32(x), f32(y))) - (m.r - 0.5);
            if d < far {
                far = d;
                to = vec2f(f32(x), f32(y));
                seen = saturate(m.g / m.r);
            }
        }
    }
    let band = saturate(far - OFF + 0.5) * saturate(OFF + WIDE - far + 0.5);
    if band <= 0.0 { discard; }
    // none in a gap too narrow to hold it clear of both sides, where it would come out as dashes
    let away = -normalize(to);
    for (var s = 1.0; s <= OFF + WIDE; s += 1.0) {
        if textureLoad(mask, clamp(p + vec2i(round(away * s)), vec2i(0), last), 0).r > 0.5 { discard; }
    }
    // the ink of the focus ring
    return vec4f(token(2u).rgb, band * mix(HIDDEN, 1.0, seen));
}
