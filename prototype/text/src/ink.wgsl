// Everything that is not solid: glyphs and painted rectangles. Each is a quad lying on a face; its colour
// is lit and shadowed exactly as that face is, at the same point, and blended by coverage. Coverage is
// computed once per pixel at its centre, so the 4x MSAA does not soften it.
struct Ink {
    quad: vec4f,   // x0, y0, x1, y1 on the surface, px
    atlas: vec4f,  // surface position of the bitmap's first texel, then its place in the atlas
    size: vec4f,   // bitmap width, height (texels), texels per px, mixed mode's share of curves
    em: vec4f,     // pen x, baseline y, px per em (x, y)
    band: vec4f,
    ids: vec4u,    // band start, horizontal bands, vertical bands, kind
    clip: vec4f,
    misc: vec4f,   // z, object, colour token, corner radius
}
// kinds: 0 bitmap read texel for texel, 1 bitmap sampled, 2 curves, 3 both, 4 colour bitmap, 5 rect, 6 ring
@group(0) @binding(2) var<storage, read> inks: array<Ink>;
@group(0) @binding(5) var mask: texture_2d<f32>;
@group(0) @binding(6) var colour: texture_2d<f32>;
@group(0) @binding(7) var lin: sampler;

struct I { @builtin(position) clip: vec4f, @location(0) p: vec2f, @location(1) @interpolate(flat) i: u32 }
@vertex fn vs_ink(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> I {
    let k = inks[i];
    var corner = array<vec2f, 6>(vec2f(0.0, 0.0), vec2f(1.0, 0.0), vec2f(0.0, 1.0), vec2f(0.0, 1.0), vec2f(1.0, 0.0), vec2f(1.0, 1.0));
    let c = corner[v];
    let pos = mix(k.quad.xy, k.quad.zw, c);
    let m = g.view_proj;
    let z = k.misc.x;
    let m0 = vec4f(m[0].x, m[1].x, m[2].x, m[2].x * z + m[3].x);
    let m1 = vec4f(m[0].y, m[1].y, m[2].y, m[2].y * z + m[3].y);
    let m3 = vec4f(m[0].w, m[1].w, m[2].w, m[2].w * z + m[3].w);
    let p = slug_dilate(pos, c * 2.0 - 1.0, m0, m1, m3, g.viewport.xy);
    return I(m * vec4f(p, z, 1.0), p, i);
}
@fragment fn fs_ink(f: I) -> @location(0) vec4f {
    let k = inks[f.i];
    let p = f.p;
    // derivatives first: they must be taken in uniform control flow
    let dx = dpdx(p); let dy = dpdy(p);
    let fw = max(abs(dx) + abs(dy), vec2f(1e-4));
    let kind = k.ids.w;
    var c = 0.0;
    var rgb = token(u32(k.misc.z)).rgb;
    var alpha = token(u32(k.misc.z)).a;
    if kind == 0u || kind == 1u || kind == 3u || kind == 4u {
        let q = (p - k.atlas.xy) * k.size.z;
        if all(q >= vec2f(0.0)) && all(q < k.size.xy) {
            if kind == 4u {
                let dim = vec2f(textureDimensions(colour));
                let t = textureSampleGrad(colour, lin, (k.atlas.zw + q) / dim, dx * k.size.z / dim, dy * k.size.z / dim);
                c = t.a;
                rgb = t.rgb / max(t.a, 1e-4);
                alpha = 1.0;
            } else if kind == 0u {
                c = textureLoad(mask, vec2i(k.atlas.zw) + vec2i(floor(q)), 0).r;
            } else {
                // 0.7: a mip level and a half sharper than the plain choice
                let dim = vec2f(textureDimensions(mask));
                let s = 0.7 * k.size.z;
                c = textureSampleGrad(mask, lin, (k.atlas.zw + q) / dim, dx * s / dim, dy * s / dim).r;
            }
        }
    }
    if kind == 2u || kind == 3u {
        let em = vec2f(p.x - k.em.x, k.em.y - p.y) / k.em.zw;
        let per_em = k.em.zw / fw;
        var cur = 0.0;
        if per_em.y >= 10.0 {
            cur = slug(em, per_em, k.band, k.ids.x, k.ids.y, k.ids.z);
        } else {
            // tiny text: one ray each way per pixel loses thin parts, so take four samples of half a pixel
            let q = fw / k.em.zw * 0.25;
            for (var s = 0u; s < 4u; s++) {
                let at = em + q * vec2f(select(-1.0, 1.0, (s & 1u) != 0u), select(-1.0, 1.0, (s & 2u) != 0u));
                cur += 0.25 * slug(at, per_em * 2.0, k.band, k.ids.x, k.ids.y, k.ids.z);
            }
        }
        if kind == 2u { c = cur; } else { c = mix(c, cur, k.size.w); }
    }
    if kind <= 3u { c = pow(c, g.viewport.w); }
    if kind >= 5u {
        let half = (k.quad.zw - k.quad.xy) * 0.5;
        var d = sd(p - (k.quad.xy + half), half, k.misc.w);
        if kind == 6u { d = abs(d + 1.0) - 1.0; } // a ring 2 px wide, inside the edge
        c = saturate(0.5 - d / (0.5 * (fw.x + fw.y)));
    }
    let lo = saturate((p - k.clip.xy) / fw + 0.5);
    let hi = saturate((k.clip.zw - p) / fw + 0.5);
    let a = alpha * c * lo.x * lo.y * hi.x * hi.y;
    if a <= 0.0 { discard; }
    return vec4f(lit(rgb, vec3f(0.0, 0.0, 1.0), vec3f(p, k.misc.x), u32(k.misc.y)) + dither(f.clip.xy), a);
}
