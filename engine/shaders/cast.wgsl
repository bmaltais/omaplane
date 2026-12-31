// The mesh seen from the sun (behind common.wgsl and sun.wgsl): one draw of all of it, each triangle into the
// tile of the object its number names. Overlaps keep the greatest of each: covered, and the highest point.
struct Cv { @builtin(position) clip: vec4f, @location(0) h: f32 }

@vertex fn vs_cast(@location(0) pos: vec3f, @location(2) tag: vec2u) -> Cv {
    let group = tag.x >> GROUP;
    // the canvas and what lies over everything throw none: off the picture
    let s = surfs[(tag.y >> 8u) & 255u];
    if group == 0u || s.p.y > 0.5 { return Cv(vec4f(2.0, 2.0, 0.0, 1.0), 0.0); }
    let c = sun.casts[group - 1u];
    // one with no tile throws none (sun.blood: it has a shadow of its own)
    if c.tile.z <= 0.0 { return Cv(vec4f(2.0, 2.0, 0.0, 1.0), 0.0); }
    let w = s.origin.xyz + rot(pos, s.origin.w);
    let t = c.tile.xy + (in_sun_plane(w) - c.at.xy) / c.at.z;
    return Cv(vec4f(t / sun.size.xy * 2.0 - 1.0, 0.0, 1.0), w.z - sun.head.y);
}
@fragment fn fs_cast(f: Cv) -> @location(0) vec4f {
    let h = max(f.h, 0.0);
    return vec4f(1.0, h, 0.0, 0.0);
}
