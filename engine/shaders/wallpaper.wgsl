// What the ground shows in place of its one colour (src/gpu_wallpaper.blood; palette.blood: `wallpaper`): a
// wash of a few soft areas, computed here, or a picture. It lies on the window, not on the plane: every place
// of the ground takes the colour of where it is seen, and is lit and shadowed as the ground is. But a flat
// desktop leaned over (`g.lies`) has it on the ground, where it was seen from straight above.
@group(0) @binding(20) var wall_picture: texture_2d<f32>;

// this face is the wallpaper: no material of it shows (surface.wgsl: `made`)
var<private> pictured: bool = false;

// The ground's colour (sRGB) at place p of sheet s; `plain`: the colour it has without a wallpaper.
fn wallpaper_at(plain: vec3f, p: vec3f, s: u32) -> vec3f {
    // where it is seen, px of the window from the top left (the movie drawing's map asks from above)
    let at = surfs[s].m * vec4f(p, 1.0);
    var q = (vec2f(0.5, -0.5) * (at.xy / at.w) + 0.5) * g.viewport.xy;
    if g.lies.x > 0.5 && s == 0u { q = p.xy - g.lies.yz; }
    if g.wall.x > 1.5 {
        // covering the window, in the middle of it, never stretched
        let size = vec2f(textureDimensions(wall_picture));
        let fit = max(g.viewport.x / size.x, g.viewport.y / size.y);
        let c = textureSampleLevel(wall_picture, shade_lin, (q - 0.5 * g.viewport.xy) / (size * fit) + 0.5, 0.0);
        return mix(plain, c.rgb, c.a);
    }
    var c = plain;
    let long = max(g.viewport.x, g.viewport.y);
    for (var i = 0u; i < u32(g.wall.y); i++) {
        let area = g.washes[i * 2u];
        let off = (q - area.xy * g.viewport.xy) / (area.z * long);
        c = mix(c, g.washes[i * 2u + 1u].rgb, area.w * exp(-4.0 * dot(off, off)));
    }
    return c;
}

// The ground's colour at place p of sheet s under the shade of a bar of the window's top edge (palette.blood:
// `shade`): how much by the column it is seen in, and less the further down.
fn shaded(colour: vec3f, p: vec3f, s: u32) -> vec3f {
    let at = surfs[s].m * vec4f(p, 1.0);
    let q = (vec2f(0.5, -0.5) * (at.xy / at.w) + 0.5) * g.viewport.xy;
    if q.y >= g.shade.y { return colour; }
    let column = clamp(q.x / g.viewport.x * 32.0 - 0.5, 0.0, 31.0);
    let i = u32(column);
    let j = min(i + 1u, 31u);
    let much = mix(g.shades[i / 4u][i % 4u], g.shades[j / 4u][j % 4u], fract(column));
    return mix(colour, vec3f(g.shade.z), much * (1.0 - smoothstep(g.shade.x, g.shade.y, q.y)));
}

// What a pane shows of the ground at place p of sheet s: the wallpaper, a picture's far out of focus (as many
// taps on a spiral as hide its grain at the small share a pane lets through), a wash as it is.
fn frosted_at(plain: vec3f, p: vec3f, s: u32) -> vec3f {
    if g.wall.x < 1.5 { return wallpaper_at(plain, p, s); }
    let at = surfs[s].m * vec4f(p, 1.0);
    let q = (vec2f(0.5, -0.5) * (at.xy / at.w) + 0.5) * g.viewport.xy;
    let size = vec2f(textureDimensions(wall_picture));
    let fit = max(g.viewport.x / size.x, g.viewport.y / size.y);
    var c = vec3f(0.0);
    for (var i = 0u; i < 48u; i++) {
        let far = 120.0 * sqrt((f32(i) + 0.5) / 48.0);
        let turn = f32(i) * 2.39996;
        let tap = textureSampleLevel(wall_picture, shade_lin, (q + far * vec2f(cos(turn), sin(turn)) - 0.5 * g.viewport.xy) / (size * fit) + 0.5, 0.0);
        c += mix(plain, tap.rgb, tap.a);
    }
    return c / 48.0;
}
