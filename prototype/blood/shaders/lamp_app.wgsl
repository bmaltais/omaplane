// The apps' pictures while a lamp is on (behind app.wgsl): the lamps light a picture as far as its colour is not
// its own light, and only in proportion to what is there, so that dark words stay dark on it.
// what the lamps may add to a picture: at night it is shown at most 1.3 times as bright
const MOST_LIGHT = 0.3;
fn lamped(c: vec4f, f: V) -> vec4f {
    if g.pile.y > 0.5 {
        if g.pile.y < 2.5 { return c; }
        _ = lamps_at(vec3f(f.plane, f.level), vec3f(0.0, 0.0, 1.0), vec3f(1e9), NOWHERE);
        return vec4f(pass_colour(), 1.0);
    }
    let own = surface.glow;
    if c.a <= 0.0 || own >= 1.0 { return c; }
    var shone = lamps_at(vec3f(f.plane, f.level), vec3f(0.0, 0.0, 1.0), vec3f(1e9), NOWHERE);
    if shone.much <= 0.0 { return c; }
    // No more than this, however near a lamp stands (a thing on the window is right over it): a white ground that
    // clips while its grey words grow takes their contrast away.
    let most = max(shone.light.r, max(shone.light.g, shone.light.b)) * (1.0 - own);
    let held = min(1.0, MOST_LIGHT / max(most, 1e-4));
    shone.light *= held;
    shone.much *= held;
    let was = unsrgb(c.rgb / c.a);
    var lin: vec3f;
    if g.viewport.z > 0.5 {
        lin = was * (1.0 + shone.light * (1.0 - own));
    } else {
        lin = was * (1.0 - 0.42 * min(shone.much, 1.0) * (1.0 - own) + shone.light * 0.5 * (1.0 - own));
    }
    return vec4f(saturate(srgb(saturate(lin)) + dither(f.clip.xy)) * c.a, c.a);
}
@fragment fn fs_app_lamp(f: V) -> @location(0) vec4f { return lamped(unshaded(colour_at(f)), f) * surface.shown * f.kept; }
@fragment fn fs_app_lit_lamp(f: V) -> @location(0) vec4f {
    let c = colour_at(f);
    return lamped(receive(c, surface, occlude(0u, vec3f(f.plane, f.level), 0u, false)), f) * surface.shown * f.kept;
}
