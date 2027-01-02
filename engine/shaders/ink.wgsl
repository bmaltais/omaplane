// Everything that is not solid: glyphs and painted rectangles. Each is a quad lying on a face; its colour
// is lit and shadowed exactly as that face is, at the same point, and blended by coverage. Coverage is
// computed once per pixel at its centre, so the 4x MSAA does not soften it.
struct Ink {
    quad: vec4f,   // x0, y0, x1, y1 on the surface, px
    atlas: vec4f,  // surface position of the bitmap's first texel, then its place in the atlas
    size: vec4f,   // bitmap width, height (texels), texels per px, mixed mode's share of curves
    em: vec4f,     // pen x, baseline y, px per em (x, y)
    band: vec4f,
    ids: vec4u,    // band start, horizontal bands, vertical bands, kind + surface * 256 + glass cover * 65536
    turn: vec4f,   // cosine and sine of the angle it is turned by on its surface, and the point it turns about
    misc: vec4f,   // z, object, colour token, corner radius or line width
}
// kinds: 0 bitmap read texel for texel, 1 bitmap sampled, 2 curves, 3 both, 4 colour bitmap, 5 rect, 6 ring,
// 7 arc (em: from, to, radius), 8 line (em: ends), 9 triangle (em, band: corners), 10 the glass cover itself,
// 11 a rect lit as letters are (the measure), 12 a rect of the colour in em.xyz.
// Any other kind with a cover lies under it and is seen bent.
// The colour token's fraction is how much of the ink is left out, for what fades.
@group(0) @binding(2) var<storage, read> inks: array<Ink>;
@group(0) @binding(5) var mask: texture_2d<f32>;
@group(0) @binding(6) var colour: texture_2d<f32>;
@group(0) @binding(7) var lin: sampler;

fn triangle(p: vec2f, a: vec2f, b: vec2f, c: vec2f) -> f32 {
    let e0 = b - a; let e1 = c - b; let e2 = a - c;
    let v0 = p - a; let v1 = p - b; let v2 = p - c;
    let p0 = v0 - e0 * saturate(dot(v0, e0) / dot(e0, e0));
    let p1 = v1 - e1 * saturate(dot(v1, e1) / dot(e1, e1));
    let p2 = v2 - e2 * saturate(dot(v2, e2) / dot(e2, e2));
    let o = sign(e0.x * e2.y - e0.y * e2.x);
    let d = min(min(vec2f(dot(p0, p0), o * (v0.x * e0.y - v0.y * e0.x)), vec2f(dot(p1, p1), o * (v1.x * e1.y - v1.y * e1.x))), vec2f(dot(p2, p2), o * (v2.x * e2.y - v2.y * e2.x)));
    return -sqrt(d.x) * sign(d.y);
}
// The angle between two directions, measured as a tilt from straight up and a turn about it, the turn
// divided by `stretch`.
fn off(a: vec3f, b: vec3f, stretch: f32) -> f32 {
    let tilt = acos(clamp(a.z, -1.0, 1.0)) - acos(clamp(b.z, -1.0, 1.0));
    let turn = atan2(a.x * b.y - a.y * b.x, dot(a.xy, b.xy) + 1e-6) * length(b.xy) / stretch;
    return length(vec2f(tilt, turn));
}
// A glass cover: a flat clear middle and a rim that curves down to the edge. The one light is mirrored in the
// rim where its slope allows, sharp with a soft halo, and faintly again on the far side; the edge itself is a
// bright line with a dark one inside; the far side gathers light on what is under it; the glass tints, more
// where it curves. All of it but the flat tint keeps to the rim, so that no light ever lies on the figures.
// Returns a colour and how much of it covers what is under.
fn glass(i: u32, p: vec2f, z: f32, s: u32, obj: u32, px: f32) -> vec4f {
    let c = covers[i - 1u];
    let at = p - c.rect.xy;
    let d = sd(at, c.rect.zw, c.k.x);
    let inside = saturate(0.5 - d / px);
    if inside <= 0.0 { return vec4f(0.0); }
    let depth = max(-d, 0.0);
    let band = c.k.y;
    let t = 1.0 - saturate(depth / band);
    let way = outward(at, c.rect.zw, max(c.k.x, band));
    let me = surfs[s];
    let n = rot(normalize(vec3f(way * (2.0 * c.k.w / band * t), 1.0)), me.origin.w - me.p.x);
    let v = rot(g.eye.xyz, -me.p.x);
    let mirrored = 2.0 * dot(n, v) * n - v;
    let l = g.sun.xyz;
    let size = g.gloss.y;
    // how far what is mirrored here is from the light: across the rim as it is, along it shortened, so that
    // the highlight is a streak and not a dot
    let near_sun = off(mirrored, l, g.seat.z);
    let near_far = off(mirrored, vec3f(-l.xy, l.z), g.seat.z);
    let core = 1.0 - smoothstep(0.25 * size, 1.1 * size, near_sun);
    let halo = g.gloss.z * exp(-near_sun * near_sun / (4.0 * size * size));
    let second = g.gloss.w * (1.0 - smoothstep(0.4 * size, 1.5 * size, near_far));
    let lit_sun = 0.3 + 0.7 * occlude(s, vec3f(p, z), obj, false).sun;
    let keep = smoothstep(0.0, 0.3, t);
    var shine = g.gloss.x * (core + halo + second) * keep * lit_sun;
    // the underside of the cover mirrors the light once more, fainter and a little further in: a second, fine
    // arc beside the first, which is what tells a pane from a polished solid
    // the light's direction in the plane, seen from this sheet
    let flat_sun = rot(l, me.p.x - me.origin.w).xy;
    let side = dot(way, flat_sun / max(length(flat_sun), 1e-3));
    let line = 1.0 - smoothstep(0.7, 1.7, depth);
    shine += g.edge.x * line * (0.3 + 0.7 * max(side, 0.0) + 0.45 * max(-side, 0.0)) * lit_sun;
    let under = smoothstep(3.6, 4.4, depth) * (1.0 - smoothstep(5.0, 5.8, depth));
    shine += g.seat.y * under * pow(max(side, 0.0), 3.0) * lit_sun;
    // gathered light: inside the rim opposite the sun
    shine += g.edge.w * pow(max(-side, 0.0), 2.0) * 4.0 * t * (1.0 - t) * lit_sun;
    // over words the cover's light and dark line stay faint enough to read through
    let most = mix(1.0, select(0.25, 0.1, g.viewport.z > 0.5), words_at(s, bent(i, p)));
    let white = min(saturate(shine), most);
    let dark = min(g.seat.x * smoothstep(0.8, 1.8, depth) * (1.0 - smoothstep(1.8, 3.6, depth)), most);
    let tinted = saturate(g.edge.y * (1.0 + g.edge.z * t * t));
    let a = 1.0 - (1.0 - tinted) * (1.0 - dark) * (1.0 - white);
    if a <= 0.0 { return vec4f(0.0); }
    let rgb = (g.tint.rgb * tinted * (1.0 - dark) * (1.0 - white) + vec3f(white)) / a;
    return vec4f(rgb, a * inside);
}
// How far `p` is outside the box of corners `r`, its corners rounded by `radii` (top left on round).
fn cornered(p: vec2f, r: vec4f, radii: vec4f) -> f32 {
    let half = (r.zw - r.xy) * 0.5;
    let at = p - r.xy - half;
    let pair = select(radii.xw, radii.yz, at.x > 0.0);
    let round = min(select(pair.x, pair.y, at.y > 0.0), min(half.x, half.y));
    return sd(at, half, round);
}
fn bytes(v: u32) -> vec4f { return vec4f(f32(v >> 24u), f32((v >> 16u) & 255u), f32((v >> 8u) & 255u), f32(v & 255u)) / 255.0; }
// Kind 13, a box of an app's own interface: its shadow, its fill, its border inside its edge, all in its clip.
fn ui_box(k: Ink, p: vec2f, px: f32) -> vec4f {
    let d = cornered(p, k.em, k.band);
    let cov = saturate(0.5 - d / px);
    let fill = bytes(k.ids.x);
    var rgb = fill.rgb * fill.a * cov;
    var a = fill.a * cov;
    if k.size.y > 0.0 {
        let line = bytes(k.ids.y);
        let ring = line.a * max(cov - saturate(0.5 - (d + k.size.y) / px), 0.0);
        rgb = line.rgb * ring + rgb * (1.0 - ring);
        a = ring + a * (1.0 - ring);
    }
    if k.ids.z > 0u {
        let soft = max(k.size.z, px);
        let far = cornered(p - vec2f(0.0, k.size.w), k.em, k.band);
        let shade = f32(k.ids.z) / 255.0 * (1.0 - smoothstep(-soft, soft, far)) * (1.0 - cov);
        a = a + shade * (1.0 - a);
    }
    let within = saturate(0.5 - cornered(p, k.atlas, vec4f(k.size.x)) / px);
    return vec4f(rgb / max(a, 1e-4), a * within);
}
struct I { @builtin(position) clip: vec4f, @location(0) p: vec2f, @location(1) @interpolate(flat) i: u32 }
// Where a point of an ink's own, unturned surface lies on it.
fn turned(t: vec4f, p: vec2f) -> vec2f {
    let d = p - t.zw;
    if t.x == 1.0 && t.y == 0.0 { return p; }
    return t.zw + vec2f(t.x * d.x - t.y * d.y, t.y * d.x + t.x * d.y);
}
@vertex fn vs_ink(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> I {
    let k = inks[i];
    var corner = array<vec2f, 6>(vec2f(0.0, 0.0), vec2f(1.0, 0.0), vec2f(0.0, 1.0), vec2f(0.0, 1.0), vec2f(1.0, 0.0), vec2f(1.0, 1.0));
    let c = corner[v];
    // what lies under glass is seen pushed outwards, so its quad needs that much more room
    let cover = k.ids.w >> 16u;
    var grow = 0.0;
    if cover != 0u && (k.ids.w & 255u) != 10u { grow = covers[cover - 1u].k.z; }
    let pos = mix(k.quad.xy - grow, k.quad.zw + grow, c);
    let m = surfs[(k.ids.w >> 8u) & 255u].m;
    let z = k.misc.x;
    let m0 = vec4f(m[0].x, m[1].x, m[2].x, m[2].x * z + m[3].x);
    let m1 = vec4f(m[0].y, m[1].y, m[2].y, m[2].y * z + m[3].y);
    let m3 = vec4f(m[0].w, m[1].w, m[2].w, m[2].w * z + m[3].w);
    // turned ink: a px of margin instead, which its place on the surface does not need to be exact about
    var p = pos + (c * 2.0 - 1.0);
    if k.turn.x == 1.0 && k.turn.y == 0.0 { p = slug_dilate(pos, c * 2.0 - 1.0, m0, m1, m3, g.viewport.xy); }
    return I(lift(m * vec4f(turned(k.turn, p), z, 1.0), (k.ids.w >> 8u) & 255u), p, i);
}
@fragment fn fs_ink(f: I) -> @location(0) vec4f {
    let k = inks[f.i];
    let kind = k.ids.w & 255u;
    let sheet = (k.ids.w >> 8u) & 255u;
    let cover = k.ids.w >> 16u;
    var p = f.p;
    if kind != 10u { p = bent(cover, f.p); }
    // derivatives first: they must be taken in uniform control flow
    let dx = dpdx(p); let dy = dpdy(p);
    var fw = max(abs(dx) + abs(dy), vec2f(1e-4));
    // turned ink: a pixel's size along its own axes, not the box round a turned pixel
    if k.turn.y != 0.0 { fw = max(sqrt(dx * dx + dy * dy), vec2f(1e-4)); }
    if kind == 10u {
        let gl = glass(cover, p, k.misc.x, sheet, u32(k.misc.y), 0.5 * (fw.x + fw.y));
        if gl.a <= 0.0 { discard; }
        return vec4f(gl.rgb + dither(f.clip.xy), gl.a * (1.0 - fract(k.misc.z)));
    }
    if kind == 13u {
        let box = ui_box(k, p, 0.5 * (fw.x + fw.y));
        if box.a <= 0.0 { discard; }
        return vec4f(lit(box.rgb, vec3f(0.0, 0.0, 1.0), vec3f(turned(k.turn, p), k.misc.x), u32(k.misc.y), sheet, false) + dither(f.clip.xy), box.a);
    }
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
    // letters of a colour of their own (rgb and one, in the place of a shape's corner)
    if kind <= 3u && k.misc.w > 0.5 {
        let own = u32(k.misc.w) - 1u;
        rgb = vec3f(f32(own >> 16u), f32((own >> 8u) & 255u), f32(own & 255u)) / 255.0;
    }
    if kind >= 5u {
        let half = (k.quad.zw - k.quad.xy) * 0.5;
        let centre = k.quad.xy + half;
        var d = 0.0;
        if kind == 12u { rgb = k.em.xyz; }
        // a line, arc or triangle of an app's own interface has its own colour
        if kind >= 7u && kind <= 9u && k.ids.x >= 0x80000000u { rgb = bytes(k.ids.x << 8u).rgb; }
        if kind <= 6u || kind == 11u || kind == 12u {
            d = sd(p - centre, half, k.misc.w);
            if kind == 6u { let h = 0.5 * k.em.x; d = abs(d + h) - h; } // a ring inside the edge, em.x wide
        } else if kind == 7u {
            let mid = 0.5 * (k.em.x + k.em.y); let open = 0.5 * (k.em.y - k.em.x);
            let at = p - centre;
            let r = vec2f(cos(mid) * at.x + sin(mid) * at.y, abs(cos(mid) * at.y - sin(mid) * at.x));
            var near = abs(length(at) - k.em.z);
            if atan2(r.y, r.x) > open { near = length(r - k.em.z * vec2f(cos(open), sin(open))); }
            d = near - 0.5 * k.misc.w;
        } else if kind == 8u {
            let ab = k.em.zw - k.em.xy; let ap = p - k.em.xy;
            d = length(ap - ab * saturate(dot(ap, ab) / max(dot(ab, ab), 1e-4))) - k.misc.w;
        } else {
            d = triangle(p, k.em.xy, k.em.zw, k.band.xy);
        }
        c = saturate(0.5 - d / (0.5 * (fw.x + fw.y)));
    }
    let a = alpha * c * (1.0 - fract(k.misc.z));
    if a <= 0.0 { discard; }
    var out = lit(rgb, vec3f(0.0, 0.0, 1.0), vec3f(turned(k.turn, p), k.misc.x), u32(k.misc.y), sheet, false);
    // letters only ever gain contrast from the light: light ones are never darkened, dark ones never lifted
    if kind <= 4u || kind == 11u { out = select(min(out, rgb), max(out, rgb), luma(rgb) > 0.18); }
    return vec4f(out + dither(f.clip.xy), a);
}
