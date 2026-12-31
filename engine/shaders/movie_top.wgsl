// The movie drawing's solid layer (behind surface.wgsl, whose fs_surface is `surface_colour` here): the window's
// pass as ever, and the mesh drawn into the map.
@vertex fn vs_top_mesh(v: VIn) -> V {
    let me = surfs[(v.tag.y >> 8u) & 255u];
    var out = V(map_clip(me.origin.xyz + rot(v.pos, me.origin.w)), v.pos, v.normal, v.tag, v.grain);
    // what lies over everything is not on the plane: off the picture
    if me.p.y > 0.5 { out.clip = vec4f(2.0, 2.0, 0.0, 1.0); }
    return out;
}
@fragment fn fs_surface(f: V) -> @location(0) vec4f { return surface_colour(f); }
@fragment fn fs_top_mesh(f: V) -> @location(0) vec4f {
    mapping = true;
    let c = surface_colour(f);
    if c.a < 0.5 { discard; }
    let me = surfs[(f.tag.y >> 8u) & 255u];
    return vec4f(unsrgb(saturate(c.rgb)), me.origin.z + rot(f.p, me.origin.w).z);
}
