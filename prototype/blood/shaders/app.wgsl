// An app's picture on its slab: its own colours (b g r a with alpha multiplied in, as they come), neither lit
// nor shaded, laid over what is there. At rest a pixel of the app is one of the screen, read as it is; leaning
// or zoomed it is filtered over the screen pixel's footprint, so that nothing shimmers.
struct VIn {
    @location(0) clip: vec4f, // the corner as the camera sees it
    @location(1) at: vec2f,   // in texels
    @location(2) how: vec2f,  // x: 1 read texel for texel
}
struct V {
    @builtin(position) clip: vec4f,
    @location(0) at: vec2f,
    @location(1) @interpolate(flat) exact: f32,
}
@group(0) @binding(0) var picture: texture_2d<f32>;
@group(0) @binding(1) var smooth_one: sampler;

@vertex fn vs_app(v: VIn) -> V { return V(v.clip, v.at, v.how.x); }
@fragment fn fs_app(f: V) -> @location(0) vec4f {
    let uv = f.at / vec2f(textureDimensions(picture, 0));
    let dx = dpdx(uv);
    let dy = dpdy(uv);
    if f.exact > 0.5 { return textureLoad(picture, vec2i(floor(f.at)), 0); }
    // four samples spread over the footprint, each standing for a quarter of it
    var c = vec4f(0.0);
    for (var i = 0; i < 4; i++) {
        let off = (vec2f(f32(i & 1), f32(i >> 1u)) - 0.5) * 0.5;
        c += textureSampleGrad(picture, smooth_one, uv + dx * off.x + dy * off.y, dx * 0.5, dy * 0.5);
    }
    return c * 0.25;
}
