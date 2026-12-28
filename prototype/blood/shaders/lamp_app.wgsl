// The apps' pictures while a lamp is on (behind app.wgsl): the lamps light a picture as far as its colour is not
// its own light, and only in proportion to what is there, so that dark words stay dark on it.
fn lamped(c: vec4f, f: V) -> vec4f {
    let own = surface.glow;
    if c.a <= 0.0 || own >= 1.0 { return c; }
    let shone = lamps_at(vec3f(f.plane, f.level), vec3f(0.0, 0.0, 1.0), vec3f(1e9));
    if shone.much <= 0.0 { return c; }
    // At night no more than this: a white ground that clips while its grey words grow takes their contrast away
    // (4.5 to 1 is kept at the nearest a thing can stand).
    let was = unsrgb(c.rgb / c.a);
    var lin: vec3f;
    if g.viewport.z > 0.5 {
        lin = was * (1.0 + shone.light * (1.0 - own));
    } else {
        lin = was * (1.0 - 0.42 * min(shone.much, 1.0) * (1.0 - own) + shone.light * 0.5 * (1.0 - own));
    }
    return vec4f(saturate(srgb(saturate(lin)) + dither(f.clip.xy)) * c.a, c.a);
}
@fragment fn fs_app_lamp(f: V) -> @location(0) vec4f { return lamped(colour_at(f), f); }
@fragment fn fs_app_lit_lamp(f: V) -> @location(0) vec4f {
    let c = colour_at(f);
    return lamped(receive(c, surface, occlude(0u, vec3f(f.plane, f.level), 0u, false)), f);
}
