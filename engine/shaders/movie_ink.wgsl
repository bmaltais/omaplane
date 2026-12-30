// The movie drawing's ink (behind ink.wgsl, whose fs_ink is `ink_colour` here): the window's as ever, and the
// painted shapes (fills, rings, arcs, lines) drawn into the map over the faces they lie on. Lettering is left
// out: it lights nothing that could be seen.
@fragment fn fs_ink(f: I) -> @location(0) vec4f { return ink_colour(f); }
@vertex fn vs_top_ink(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> I {
    let k = inks[i];
    var corner = array<vec2f, 6>(vec2f(0.0, 0.0), vec2f(1.0, 0.0), vec2f(0.0, 1.0), vec2f(0.0, 1.0), vec2f(1.0, 0.0), vec2f(1.0, 1.0));
    let c = corner[v];
    let p = mix(k.quad.xy - 1.0, k.quad.zw + 1.0, c);
    let me = surfs[(k.ids.w >> 8u) & 255u];
    let kind = k.ids.w & 255u;
    // a little over its face, so that it is not hidden by it
    var clip = map_clip(me.origin.xyz + rot(vec3f(turned(k.turn, p), k.misc.x), me.origin.w) + vec3f(0.0, 0.0, 0.5));
    if me.p.y > 0.5 || kind < 5u || kind > 9u { clip = vec4f(2.0, 2.0, 0.0, 1.0); }
    return I(clip, p, i);
}
@fragment fn fs_top_ink(f: I) -> @location(0) vec4f {
    mapping = true;
    let c = ink_colour(f);
    // the map's alpha is its height and is not written
    return vec4f(unsrgb(saturate(c.rgb)), c.a);
}
