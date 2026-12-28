// A WGSL port of the Slug reference shaders, https://github.com/EricLengyel/Slug
// (SlugVertexShader.hlsl: SlugDilate; SlugPixelShader.hlsl: the rest). Curves and bands are read from
// storage buffers instead of textures, and there is no even-odd or weight variant.
//
// MIT License
// Copyright (c) 2017 Eric Lengyel
//
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
// associated documentation files (the "Software"), to deal in the Software without restriction, including
// without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the
// following conditions: The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software. THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF
// ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
// FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE
// LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE,
// ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

@group(0) @binding(3) var<storage, read> curves: array<vec4f>; // per curve: (p1, p2), (p3, unused)
@group(0) @binding(4) var<storage, read> bands: array<u32>;    // headers (count, offset), then curve numbers

// Moves a quad corner out by half a pixel on screen, under perspective.
fn slug_dilate(pos: vec2f, normal: vec2f, m0: vec4f, m1: vec4f, m3: vec4f, dim: vec2f) -> vec2f {
    let n = normalize(normal);
    let s = dot(m3.xy, pos) + m3.w;
    let t = dot(m3.xy, n);
    let u = (s * dot(m0.xy, n) - t * (dot(m0.xy, pos) + m0.w)) * dim.x;
    let v = (s * dot(m1.xy, n) - t * (dot(m1.xy, pos) + m1.w)) * dim.y;
    let s2 = s * s;
    let st = s * t;
    let uv = u * u + v * v;
    return pos + normal * (s2 * (st + sqrt(uv)) / (uv - st * st));
}
fn root_code(y1: f32, y2: f32, y3: f32) -> u32 {
    let i1 = bitcast<u32>(y1) >> 31u;
    let i2 = bitcast<u32>(y2) >> 30u;
    let i3 = bitcast<u32>(y3) >> 29u;
    var shift = (i2 & 2u) | (i1 & ~2u);
    shift = (i3 & 4u) | (shift & ~4u);
    return (0x2E74u >> shift) & 0x0101u;
}
fn solve_horiz(p12: vec4f, p3: vec2f) -> vec2f {
    let a = p12.xy - p12.zw * 2.0 + p3;
    let b = p12.xy - p12.zw;
    let d = sqrt(max(b.y * b.y - a.y * p12.y, 0.0));
    var t1 = (b.y - d) / a.y;
    var t2 = (b.y + d) / a.y;
    if abs(a.y) < 1.0 / 65536.0 { t1 = p12.y * 0.5 / b.y; t2 = t1; }
    return vec2f((a.x * t1 - b.x * 2.0) * t1 + p12.x, (a.x * t2 - b.x * 2.0) * t2 + p12.x);
}
fn solve_vert(p12: vec4f, p3: vec2f) -> vec2f {
    let a = p12.xy - p12.zw * 2.0 + p3;
    let b = p12.xy - p12.zw;
    let d = sqrt(max(b.x * b.x - a.x * p12.x, 0.0));
    var t1 = (b.x - d) / a.x;
    var t2 = (b.x + d) / a.x;
    if abs(a.x) < 1.0 / 65536.0 { t1 = p12.x * 0.5 / b.x; t2 = t1; }
    return vec2f((a.y * t1 - b.y * 2.0) * t1 + p12.y, (a.y * t2 - b.y * 2.0) * t2 + p12.y);
}
// `em`: sample point in em units (y up); `per_em`: pixels per em; band: scale and offset.
fn slug(em: vec2f, per_em: vec2f, band: vec4f, start: u32, nh: u32, nv: u32) -> f32 {
    let bi = clamp(vec2i(em * band.xy + band.zw), vec2i(0), vec2i(i32(nv) - 1, i32(nh) - 1));
    var xcov = 0.0;
    var xwgt = 0.0;
    let h = start + u32(bi.y) * 2u;
    let hn = bands[h];
    let hat = start + bands[h + 1u];
    for (var i = 0u; i < hn; i++) {
        let c = bands[hat + i] * 2u;
        let p12 = curves[c] - vec4f(em, em);
        let p3 = curves[c + 1u].xy - em;
        if max(max(p12.x, p12.z), p3.x) * per_em.x < -0.5 { break; }
        let code = root_code(p12.y, p12.w, p3.y);
        if code != 0u {
            let r = solve_horiz(p12, p3) * per_em.x;
            if (code & 1u) != 0u { xcov += saturate(r.x + 0.5); xwgt = max(xwgt, saturate(1.0 - abs(r.x) * 2.0)); }
            if code > 1u { xcov -= saturate(r.y + 0.5); xwgt = max(xwgt, saturate(1.0 - abs(r.y) * 2.0)); }
        }
    }
    var ycov = 0.0;
    var ywgt = 0.0;
    let w = start + (nh + u32(bi.x)) * 2u;
    let vn = bands[w];
    let vat = start + bands[w + 1u];
    for (var i = 0u; i < vn; i++) {
        let c = bands[vat + i] * 2u;
        let p12 = curves[c] - vec4f(em, em);
        let p3 = curves[c + 1u].xy - em;
        if max(max(p12.y, p12.w), p3.y) * per_em.y < -0.5 { break; }
        let code = root_code(p12.x, p12.z, p3.x);
        if code != 0u {
            let r = solve_vert(p12, p3) * per_em.y;
            if (code & 1u) != 0u { ycov -= saturate(r.x + 0.5); ywgt = max(ywgt, saturate(1.0 - abs(r.x) * 2.0)); }
            if code > 1u { ycov += saturate(r.y + 0.5); ywgt = max(ywgt, saturate(1.0 - abs(r.y) * 2.0)); }
        }
    }
    let c = max(abs(xcov * xwgt + ycov * ywgt) / max(xwgt + ywgt, 1.0 / 65536.0), min(abs(xcov), abs(ycov)));
    return saturate(c);
}
