// The solid things: canvas, panels, wells, keys, knobs, dials.
struct VIn { @location(0) pos: vec3f, @location(1) normal: vec3f, @location(2) tag: vec2u }
struct V {
    @builtin(position) clip: vec4f,
    @location(0) p: vec3f, @location(1) n: vec3f,
    @location(2) @interpolate(flat) tag: vec2u, // object, colour token (+64: cut away where things sit) + sheet * 256
}
@vertex fn vs_surface(v: VIn) -> V { return V(surfs[v.tag.y >> 8u].m * vec4f(v.pos, 1.0), v.pos, v.normal, v.tag); }
@fragment fn fs_surface(f: V) -> @location(0) vec4f {
    let s = f.tag.y >> 8u;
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
    let c = lit(token(f.tag.y & 63u).rgb, normalize(f.n), f.p, f.tag.x, s);
    return vec4f(c + dither(f.clip.xy), alpha);
}
