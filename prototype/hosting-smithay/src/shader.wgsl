struct View { vp: mat4x4<f32> }
@group(0) @binding(0) var<uniform> view: View;
@group(1) @binding(0) var tex: texture_2d<f32>;
@group(1) @binding(1) var samp: sampler;

struct V { @builtin(position) pos: vec4<f32>, @location(0) uv: vec2<f32>, @location(1) color: vec4<f32>, @location(2) flags: f32 }

@vertex fn vs(@location(0) p: vec3<f32>, @location(1) uv: vec2<f32>, @location(2) color: vec4<f32>, @location(3) flags: f32) -> V {
    return V(view.vp * vec4<f32>(p, 1.0), uv, color, flags);
}

// flags: 0 = premultiplied alpha, 1 = ignore alpha (X formats)
@fragment fn fs(v: V) -> @location(0) vec4<f32> {
    var c = textureSample(tex, samp, v.uv);
    if (v.flags > 0.5) { c.a = 1.0; }
    c = c * v.color;
    if (c.a < 0.004) { discard; }
    return c;
}
