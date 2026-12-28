// The solid things: canvas, consoles, wells, keys, knobs, dials, light tubes.
struct VIn { @location(0) pos: vec3f, @location(1) normal: vec3f, @location(2) tag: vec2u }
struct V {
    @builtin(position) clip: vec4f,
    @location(0) p: vec3f, @location(1) n: vec3f,
    @location(2) @interpolate(flat) tag: vec2u, // object, material (+16: has holes where the wells are) + surface * 256
}
@vertex fn vs_surface(v: VIn) -> V { return V(surfs[v.tag.y >> 8u].m * vec4f(v.pos, 1.0), v.pos, v.normal, v.tag); }
const LIP = 1.5;
@fragment fn fs_surface(f: V) -> @location(0) vec4f {
    let m = f.tag.y & 15u;
    let s = f.tag.y >> 8u;
    var alpha = 1.0;
    let fw = max(fwidth(f.p.xy), vec2f(1e-4));
    if (f.tag.y & 16u) != 0u {
        let px = 0.7 * length(fw);
        let ids = surfs[s].ids;
        for (var i = ids.x; i < ids.x + ids.y; i++) {
            let e = elems[i];
            if e.id.x != 1u { continue; }
            let d = sd(f.p.xy - e.rect.xy, e.rect.zw + LIP, e.rz.x + LIP);
            alpha = min(alpha, saturate(d / px + 0.5));
        }
    }
    let n = normalize(f.n);
    // a lit tube shines by itself: its colour, whiter where it faces the viewer
    if m == 6u {
        return vec4f(mix(srgb(g.tube.rgb), vec3f(1.0), 0.75 * n.z * n.z), 1.0);
    }
    // material: 0 canvas, 1 panel, 2 well floor and wall, 3 knob, 4 well rim, 5 accent key
    var albedo = array<u32, 6>(9u, 10u, 11u, 12u, 7u, 6u);
    var a = token(albedo[m]).rgb;
    if m == 4u { a = mix(token(11u).rgb, a, 0.75); }
    let c = lit(a, n, f.p, f.tag.x, s);
    return vec4f(c + dither(f.clip.xy), alpha);
}
