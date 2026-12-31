// The apps' pictures drawn into the movie drawing's map (behind app.wgsl, whose vs_app_lit is `lit_corner` here),
// where their slabs' tops are, so that
// a bright picture tints what stands beside it. The window's own draw of them is untouched.
// a picture is its own light: a little more than a face of its colour
const PICTURE = 1.4;
@vertex fn vs_top_app(v: VIn) -> V {
    let o = lit_corner(v);
    return V(map_clip(o.world), o.at, o.exact, o.world, o.level, o.kept, o.cut);
}
@fragment fn fs_top_app(f: V) -> @location(0) vec4f {
    let c = textureSample(picture, smooth_one, f.at / vec2f(textureDimensions(picture, 0)));
    if c.a < 0.5 { discard; }
    return vec4f(unsrgb(c.rgb / c.a) * PICTURE, f.world.z + 0.5);
}
