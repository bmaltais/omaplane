// The solid things: canvas, panels, wells, keys, knobs, dials.

// Velvet. Its pile scatters light sideways: no highlight, darkest where it is seen head on, and a soft glow
// where the surface turns away from the viewer. The nap is noise fixed to the surface, a few px per grain,
// faded out before a grain gets smaller than the pixels can hold, so that it cannot crawl.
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
fn velvet(albedo: vec3f, n: vec3f, p: vec3f, self_obj: u32, s: u32, px: f32) -> vec3f {
    let o = occlude(s, p, self_obj, true);
    let me = surfs[s];
    let nr = rot(n, me.origin.w - me.p.x);
    let v = rot(g.eye.xyz, -me.p.x);
    let size = g.velvet.w;
    // the pile lies one way: grains a little longer than wide
    // two grids turned against one another, so that neither shows as one
    let q = vec2f(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8);
    let pile = value_noise(q / vec2f(size, size * 1.7)) + value_noise(vec2f(q.y, -q.x) / vec2f(size * 1.3, size * 0.9) + 17.3) - 1.0;
    let nap = pile * 1.6 * g.velvet.z * (1.0 - smoothstep(0.6, 1.1, px / size));
    let flat_light = light(vec3f(0.0, 0.0, 1.0), OPEN);
    var c = unsrgb(albedo) * light(nr, o) / flat_light * (1.0 + 2.0 * nap);
    let away = pow(saturate(1.0 - dot(nr, v)), g.velvet.y);
    // the glow takes the light's side a little, and dies in the corners where no light gets
    let side = 0.55 + 0.45 * saturate(dot(nr, g.sun.xyz)) * o.sun;
    let sheen = unsrgb(mix(albedo, vec3f(1.0), g.pile.x));
    c += sheen * g.velvet.x * away * side * mix(0.4, 1.0, o.ao) * (1.0 + 1.2 * nap);
    return readable(style(srgb(clamp(c, vec3f(0.0), vec3f(1.0))), o), albedo, o.words);
}
struct VIn { @location(0) pos: vec3f, @location(1) normal: vec3f, @location(2) tag: vec2u }
struct V {
    @builtin(position) clip: vec4f,
    @location(0) p: vec3f, @location(1) n: vec3f,
    @location(2) @interpolate(flat) tag: vec2u, // object, colour token (+64: cut away where things sit) + sheet * 256
    // + glass cover over it * 65536 + material * 2^24
}
@vertex fn vs_surface(v: VIn) -> V {
    let s = (v.tag.y >> 8u) & 255u;
    return V(lift(surfs[s].m * vec4f(v.pos, 1.0), s), v.pos, v.normal, v.tag);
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
    let albedo = token(f.tag.y & 63u).rgb;
    var c: vec3f;
    if (f.tag.y >> 24u) == 1u {
        c = velvet(albedo, normalize(f.n), p, f.tag.x, s, max(fw.x, fw.y));
    } else {
        c = lit(albedo, normalize(f.n), p, f.tag.x, s, true);
    }
    return vec4f(c + dither(f.clip.xy), alpha);
}
