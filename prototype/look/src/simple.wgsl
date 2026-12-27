// Levels without rays or maps: everyday (3D, shadows computed from element shapes), soft flat, pure flat.
const PI = 3.14159265;
const F0 = 0.04;

struct Globals {
    view_proj: mat4x4f,
    eye: vec4f,      // w: the slab's body object
    sun: vec4f,      // to the light; w: penumbra per unit of height
    sun_e: vec4f,    // w: night
    area: vec4f,     // to the area light
    area_e: vec4f,   // w: style (0 everyday, 1 soft flat, 2 pure flat)
    sky: vec4f,      // w: screen object index
    slab_c: vec4f,   // top face of the tilted slab: centre, w: corner radius
    slab_u: vec4f,   // axis, w: half width
    slab_v: vec4f,   // axis, w: half height
    spill: vec4f,    // the screen's average colour, w: video brightness
}
struct Obj { r0: vec4f, r1: vec4f, r2: vec4f, color: vec4f, info: vec4u }
struct Mat { col: vec4f, p: vec4f }
// kind: 0 card, 1 well, 2 groove, 3 fill, 4 solid, 5 ring (glow only), 6 slab, 7 slot (the hole a key sits in)
// state: 1 switch on (groove), 2 its thumb, 3 orange knob
struct Elem { rect: vec4f, rz: vec4f, id: vec4u, col: vec4f } // centre+half size; radius, z0, z1, pressed; kind, object, state; glow colour, on

@group(0) @binding(0) var<uniform> g: Globals;
@group(0) @binding(1) var<storage, read> objs: array<Obj>;
@group(0) @binding(2) var<storage, read> mats: array<Mat>;
@group(0) @binding(3) var video: texture_2d<f32>;
@group(0) @binding(4) var lin: sampler;
@group(0) @binding(5) var<storage, read> elems: array<Elem>;
@group(0) @binding(6) var<storage, read> grid: array<u32>; // 34 x 21 cells of (first, count), then the indices
@group(1) @binding(0) var tex: texture_2d<f32>; // present

const GRID = vec2i(34, 21);
fn cell(p: vec2f) -> vec2u {
    let c = vec2i(floor(p - vec2f(-17.0, -10.5)));
    if any(c < vec2i(0)) || any(c >= GRID) { return vec2u(0u); }
    let i = (c.y * GRID.x + c.x) * 2;
    return vec2u(grid[i], grid[i + 1]);
}
fn sd(p: vec2f, half: vec2f, r: f32) -> f32 {
    let q = abs(p) - half + r;
    return length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - r;
}
// how much of a disc-like light is covered at signed distance d with penumbra half width s
fn cov(d: f32, s: f32) -> f32 { return 1.0 - smoothstep(-s, s, d); }

fn world(o: Obj, p: vec3f) -> vec3f { let q = vec4f(p, 1.0); return vec3f(dot(o.r0, q), dot(o.r1, q), dot(o.r2, q)); }
fn world_n(o: Obj, n: vec3f) -> vec3f {
    return vec3f(dot(cross(o.r1.xyz, o.r2.xyz), n), dot(cross(o.r2.xyz, o.r0.xyz), n), dot(cross(o.r0.xyz, o.r1.xyz), n));
}
struct VIn { @location(0) pos: vec3f, @location(1) normal: vec3f, @location(2) color: vec4f }
struct V {
    @builtin(position) clip: vec4f,
    @location(0) p: vec3f, @location(1) n: vec3f, @location(2) vc: vec4f, @location(3) local: vec3f,
    @location(4) @interpolate(flat) obj: u32,
}
@vertex fn vs_main(v: VIn, @builtin(instance_index) i: u32) -> V {
    let o = objs[i];
    var out: V;
    out.p = world(o, v.pos); out.n = world_n(o, v.normal); out.vc = v.color; out.local = v.pos; out.obj = i;
    out.clip = g.view_proj * vec4f(out.p, 1.0);
    return out;
}

fn pbr_neutral(c_in: vec3f) -> vec3f {
    let start = 0.8 - 0.04; let desat = 0.15;
    var c = c_in;
    let x = min(c.r, min(c.g, c.b));
    let offset = select(0.04, x - 6.25 * x * x, x < 0.08);
    c -= offset;
    let peak = max(c.r, max(c.g, c.b));
    if peak < start { return c; }
    let d = 1.0 - start;
    let new_peak = 1.0 - d * d / (peak + d - start);
    c *= new_peak / peak;
    let k = 1.0 - 1.0 / (desat * (peak - new_peak) + 1.0);
    return mix(c, vec3f(new_peak), k);
}
fn srgb(c: vec3f) -> vec3f { return select(1.055 * pow(c, vec3f(1.0 / 2.4)) - 0.055, c * 12.92, c <= vec3f(0.0031308)); }
fn unsrgb(c: vec3f) -> vec3f { return select(pow((c + 0.055) / 1.055, vec3f(2.4)), c / 12.92, c <= vec3f(0.04045)); }
fn dither(px: vec2f) -> f32 { return (fract(52.9829189 * fract(dot(px, vec2f(0.06711056, 0.00583715)))) - 0.5) / 255.0; }
fn output(c: vec3f, px: vec2f) -> vec4f { return vec4f(srgb(clamp(pbr_neutral(max(c, vec3f(0.0))), vec3f(0.0), vec3f(1.0))) + dither(px), 1.0); }

// ------------------------------------------------------------------ everyday: shadows from shapes
// nothing reaches further than the grid cells listed for it
fn fade(d: f32) -> f32 { return 1.0 - smoothstep(0.35, 0.65, d); }
struct Occ { sun: f32, ao: f32, glow: vec3f }
// The sun ray from p meets the plane at height dz above it, shifted by this much.
fn shift(dz: f32) -> vec2f { return g.sun.xy / g.sun.z * dz; }
fn soft(dz: f32) -> f32 { return 0.02 + dz * g.sun.w; }

fn occlude(p: vec3f, n: vec3f, self_obj: u32) -> Occ {
    var o = Occ(1.0, 1.0, vec3f(0.0));
    let night = g.sun_e.w;
    let range = cell(p.xy);
    for (var i = range.x; i < range.x + range.y; i++) {
        let e = elems[grid[i]];
        if e.id.y == self_obj { continue; }
        let kind = e.id.x;
        let r = e.rz.x; let z0 = e.rz.y; let z1 = e.rz.z;
        let at = p.xy - e.rect.xy;
        let d = sd(at, e.rect.zw, r);
        if night > 0.5 && (e.col.a > 0.0) && p.z < z1 + 0.02 {
            // painted glow around what shines
            let dg = select(max(d, 0.0), abs(d), kind == 5u);
            o.glow += e.col.rgb * e.col.a * exp(-dg / 0.13);
        }
        if kind == 5u { continue; }
        if kind == 0u {
            // a raised part of the sheet shades what lies around it, not the wells inside it
            let outside = smoothstep(-0.06, 0.02, d);
            let dz = z1 - p.z;
            if outside > 0.0 && dz > 0.015 {
                o.sun *= 1.0 - outside * cov(sd(at + shift(dz), e.rect.zw, r), soft(dz));
                o.ao *= 1.0 - outside * 0.34 * exp(-max(d, 0.0) / (dz * 1.3)) * fade(d) * saturate(dz / 0.2);
            }
        } else if kind <= 2u || kind == 7u {
            // a well: lit only where the ray leaves through the opening
            let inside = 1.0 - smoothstep(-0.01, 0.03, d);
            let dz = z1 - p.z;
            if inside > 0.0 && dz > 0.012 {
                o.sun *= 1.0 - inside * (1.0 - cov(sd(at + shift(dz), e.rect.zw, r), soft(dz)));
                o.ao *= 1.0 - inside * select(0.34, 0.08, kind == 7u) * exp(min(d, 0.0) / (dz * 1.4)) * saturate(dz / 0.12);
            }
        } else {
            let dz = z1 - p.z;
            if dz > 0.015 {
                var c = cov(sd(at + shift(dz), e.rect.zw, r), soft(dz));
                let dm = 0.5 * (max(z0, p.z) + z1) - p.z; // half way up, so that thin parts leave no gap at the foot
                c = max(c, cov(sd(at + shift(dm), e.rect.zw, r), soft(dm)));
                o.sun *= 1.0 - c * saturate(dz / 0.06);
                // overlap of the footprint and nearness: the contact line
                let near = exp(-max(d, 0.0) / (dz * 0.7));
                o.ao *= 1.0 - 0.34 * near * fade(d) * saturate(dz / 0.15) * saturate((p.z - z0 + 0.25) / 0.25);
            }
        }
    }
    // the tilted slab
    if u32(g.sky.w) != self_obj && u32(g.eye.w) != self_obj {
        let un = g.slab_u.xyz; let vn = g.slab_v.xyz; let nn = normalize(cross(un, vn));
        let rel = g.slab_c.xyz - p;
        let t = dot(rel, nn) / dot(g.sun.xyz, nn);
        if t > 0.0 {
            let q = g.sun.xyz * t - rel;
            o.sun *= 1.0 - cov(sd(vec2f(dot(q, un), dot(q, vn)), vec2f(g.slab_u.w, g.slab_v.w), g.slab_c.w), 0.04 + t * 0.12);
        }
        let tv = dot(rel, nn) / nn.z;
        if tv > 0.0 {
            let q = vec3f(0.0, 0.0, tv) - rel;
            let d = sd(vec2f(dot(q, un), dot(q, vn)), vec2f(g.slab_u.w, g.slab_v.w), g.slab_c.w);
            o.ao *= 1.0 - 0.55 * exp(-max(d, 0.0) / (0.15 + tv * 0.6)) / (1.0 + tv * 0.7);
        }
    }
    return o;
}
fn ggx(n: vec3f, v: vec3f, l: vec3f, a: f32) -> f32 {
    let h = normalize(v + l);
    let nl = max(dot(n, l), 0.0); let nv = max(dot(n, v), 1e-3); let nh = max(dot(n, h), 0.0); let lh = max(dot(l, h), 0.0);
    let a2 = a * a; let d = nh * nh * (a2 - 1.0) + 1.0;
    let vis = 0.5 / (nl * sqrt(nv * nv * (1.0 - a2) + a2) + nv * sqrt(nl * nl * (1.0 - a2) + a2) + 1e-5);
    return a2 / (PI * d * d) * vis * (F0 + (1.0 - F0) * pow(max(1.0 - lh, 0.0), 5.0)) * nl;
}
fn env_brdf(nv: f32, rough: f32) -> f32 {
    let r = rough * vec4f(-1.0, -0.0275, -0.572, 0.022) + vec4f(1.0, 0.0425, 1.04, -0.04);
    let a = min(r.x * r.x, exp2(-9.28 * nv)) * r.x + r.y;
    let ab = vec2f(-1.04, 1.04) * a + r.zw;
    return F0 * ab.x + ab.y;
}

@fragment fn fs_everyday(f: V) -> @location(0) vec4f {
    let o = objs[f.obj]; let m = mats[o.info.x]; let flags = o.info.y;
    if (flags & 4u) != 0u { return output(unsrgb(textureSampleLevel(video, lin, f.local.xy / vec2f(3.9, 2.19375) + 0.5, 0.0).rgb) * g.spill.w, f.clip.xy); }
    var albedo = m.col.rgb; var e_k = 1.0;
    if (flags & 1u) != 0u { albedo = mix(albedo, f.vc.rgb, f.vc.a); }
    if (flags & 2u) != 0u { albedo = mix(albedo, o.color.rgb, o.color.a); e_k = o.color.a; }
    var emit = albedo * m.p.y * e_k;
    if o.info.w == 1u { albedo = vec3f(0.62, 0.1, 0.0); emit = albedo * 1.4 * g.sun_e.w; } // label of a pressed key: accent, lit at night
    let p = f.p; let n = normalize(f.n);
    let v = normalize(g.eye.xyz - p);
    let oc = occlude(p, n, f.obj);
    // bevels turned from the sun must not leak light through their own shape
    let nl = max(dot(n, g.sun.xyz), 0.0);
    let sun = g.sun_e.rgb * nl * oc.sun;
    let area = g.area_e.rgb * max(dot(n, g.area.xyz), 0.0) * mix(1.0, oc.ao, 0.6);
    // sky from above, and what the white sheet throws back onto sides
    let up = 0.5 + 0.5 * n.z;
    let amb = g.sky.rgb * PI * (mix(0.62, 1.0, up)) * mix(1.2, 1.08, g.sun_e.w) * oc.ao;
    let nv = max(dot(n, v), 1e-3);
    // where the normal turns fast within a pixel (thin steep walls) widen the highlight, or it crawls when panned
    let bend = min(dot(dpdx(n), dpdx(n)) + dot(dpdy(n), dpdy(n)), 0.3);
    let rough = sqrt(m.col.a * m.col.a + bend); let coat = m.p.x;
    let glint = sqrt(0.18 * 0.18 + bend); // the lacquer's roughness, likewise
    var c = albedo / PI * (sun + area + amb) * (1.0 - env_brdf(nv, rough));
    let refl = reflect(-v, n);
    let env = mix(g.sky.rgb * 0.45, g.sky.rgb * 1.05, smoothstep(-0.1, 0.5, refl.z)) * oc.ao;
    let a = max(rough * rough, 0.002);
    var spec = g.sun_e.rgb * oc.sun * ggx(n, v, g.sun.xyz, min(a + 0.07, 1.0)) + env * env_brdf(nv, rough);
    spec += g.area_e.rgb * ggx(n, v, g.area.xyz, min(a + 0.25, 1.0)) * oc.ao;
    c += spec;
    if coat > 0.0 {
        let cs = g.sun_e.rgb * oc.sun * ggx(n, v, g.sun.xyz, glint * glint + 0.07) + env * env_brdf(nv, glint) + g.area_e.rgb * ggx(n, v, g.area.xyz, glint * glint + 0.25) * oc.ao;
        c = c * (1.0 - coat * env_brdf(nv, glint)) + coat * cs;
    }
    c += emit + oc.glow * albedo * 0.9;
    // night: the screen's colour painted onto what lies in front of its picture
    if g.sun_e.w > 0.5 && u32(g.sky.w) != f.obj && u32(g.eye.w) != f.obj {
        let nn = normalize(cross(g.slab_u.xyz, g.slab_v.xyz));
        let rel = p - g.slab_c.xyz;
        let h = dot(rel, nn);
        if h > 0.0 {
            let q = rel - nn * h;
            let d = max(sd(vec2f(dot(q, g.slab_u.xyz), dot(q, g.slab_v.xyz)), vec2f(g.slab_u.w, g.slab_v.w), g.slab_c.w), 0.0);
            c += g.spill.rgb * albedo * 0.5 * exp(-(d + h) / 0.7) * max(dot(n, -nn) + 0.6, 0.0);
        }
    }
    return output(c, f.clip.xy);
}

// ------------------------------------------------------------------ flat levels: paint, in sRGB as CSS does
struct Theme { canvas: vec3f, raised: vec3f, sunken: vec3f, face_hi: vec3f, face_lo: vec3f, hi: vec3f, lo: vec3f, border: vec3f, ink: vec3f, mute: vec3f, fill: vec3f, accent: vec3f, line: vec3f, hi_a: f32, lo_a: f32 }
fn hex(v: u32) -> vec3f { return vec3f(f32((v >> 16u) & 255u), f32((v >> 8u) & 255u), f32(v & 255u)) / 255.0; }
// neumorphism-ui tokens.json 1.2.0; `line` is the pure flat outline (between its soft outline and high contrast)
fn theme() -> Theme {
    if g.sun_e.w > 0.5 {
        return Theme(hex(0x1f2329u), hex(0x282c34u), hex(0x1f2329u), hex(0x25282du), hex(0x1a1e24u), hex(0x393c3fu), hex(0x0d1116u), hex(0x4a515eu), hex(0xeceff4u), hex(0x9aa3b2u), hex(0xff7a3du), hex(0xff9a66u), hex(0x5d6675u), 0.8, 0.85);
    }
    return Theme(hex(0xe3e7edu), hex(0xeceff3u), hex(0xe3e7edu), hex(0xeceff4u), hex(0xdbdfe5u), hex(0xfcfeffu), hex(0xc9cdd2u), hex(0xa9b4c4u), hex(0x1f242bu), hex(0x566070u), hex(0xff6a2bu), hex(0xa93a0au), hex(0x8e99abu), 0.85, 0.65);
}
struct P { @builtin(position) clip: vec4f, @location(0) p: vec2f }
@vertex fn vs_plane(@builtin(vertex_index) i: u32) -> P {
    var c = array<vec2f, 6>(vec2f(-1.0, -1.0), vec2f(1.0, -1.0), vec2f(-1.0, 1.0), vec2f(-1.0, 1.0), vec2f(1.0, -1.0), vec2f(1.0, 1.0));
    let p = c[i] * 60.0;
    return P(g.view_proj * vec4f(p, 0.0, 1.0), p);
}
// The same shadow as the everyday level: the shape seen along the light from `h` below, penumbra from h.
// `reach` scales the throw: CSS shadows are short and wide compared with a 16 degree sun.
fn thrown(at: vec2f, e: Elem, h: f32, reach: f32, blur: f32) -> f32 { return cov(sd(at + shift(h) * reach, e.rect.zw, e.rz.x), 0.02 + h * blur); }
fn line(d: f32, px: f32, w: f32) -> f32 { return 1.0 - smoothstep(w * 0.5 - px * 0.5, w * 0.5 + px * 0.5, abs(d)); }

@fragment fn fs_plane(f: P) -> @location(0) vec4f {
    let t = theme();
    let style = g.area_e.w;
    let px = max(length(fwidth(f.p)) * 0.7, 1e-4);
    var c = t.canvas;
    // the three stripes moulded into the sheet
    for (var k = 0; k < 3; k++) {
        let y = 0.42 - f32(k) * 0.2; let rad = 1.4 - f32(k) * 0.2; let xc = 13.6;
        var d = abs(f.p.y - y);
        if f.p.x >= xc { d = select(abs(f.p.x - xc - rad), abs(length(f.p - vec2f(xc, y - rad)) - rad), f.p.y > y - rad); }
        var sc = array<vec3f, 3>(hex(0xff5210u), hex(0xff9a45u), hex(0xb8420fu));
        c = mix(c, sc[k], 1.0 - smoothstep(0.075 - px, 0.075 + px, d));
    }
    let range = cell(f.p);
    for (var i = range.x; i < range.x + range.y; i++) {
        let e = elems[grid[i]];
        let kind = e.id.x;
        if kind == 5u { continue; }
        let at = f.p - e.rect.xy;
        let d = sd(at, e.rect.zw, e.rz.x);
        let inside = 1.0 - smoothstep(-px * 0.5, px * 0.5, d);
        let on = e.id.z == 1u;
        let pressed = e.rz.w;
        if kind == 3u {
            c = mix(c, t.fill, inside);
        } else if kind == 1u || kind == 2u || kind == 7u {
            if (inside <= 0.0 && d > px * 2.0) || (kind == 7u && style > 1.5) { continue; }
            var fill = t.sunken;
            if on { fill = t.fill; }
            if style < 1.5 {
                let h = clamp(e.rz.z - e.rz.y, 0.04, 0.16);
                let dark = 1.0 - thrown(at, e, h, 0.75, 0.75);
                let light = 1.0 - thrown(at, e, h, -0.75, 0.75);
                fill = mix(fill, select(t.lo, fill * 0.7, on), dark * min(t.lo_a * 1.3, 1.0));
                fill = mix(fill, select(t.hi, mix(fill, vec3f(1.0), 0.35), on), light * t.hi_a);
                c = mix(c, fill, inside);
                // the soft outline, on wells that are controls (fields have their own ring mark)
                if kind != 7u && min(e.rect.z, e.rect.w) > 0.1 { c = mix(c, t.border, line(d, px, max(0.012, px)) * 0.8); }
            } else if min(e.rect.z, e.rect.w) < 0.05 {
                c = mix(c, t.line, inside * 0.6); // a divider is one line
            } else {
                c = mix(c, fill, inside);
                if on { c = mix(c, t.accent, line(d, px, px * 1.4)); }
                else { c = mix(c, t.line, line(d, px, px * 1.4)); }
            }
        } else {
            // raised: cards (0), knobs and keys (4), the screen slab (6)
            let card = kind == 0u;
            var h = select(clamp(e.rz.z - 0.24, 0.08, 0.3), 0.24, card);
            if kind == 6u { h = 0.42; }
            h *= 1.0 - pressed;
            if style < 1.5 {
                let outside = 1.0 - inside;
                if outside > 0.0 {
                    let wide = thrown(at, e, h, 0.8, 0.9);
                    let tight = thrown(at, e, h, 0.28, 0.3);
                    let lw = thrown(at, e, h, -0.6, 0.9);
                    let lt = thrown(at, e, h, -0.22, 0.3);
                    let fade = saturate(h / 0.08);
                    c = mix(c, t.hi, max(lw * 0.8, lt) * t.hi_a * outside * fade * select(1.0, 0.3, kind == 4u));
                    c = mix(c, t.lo, max(wide * 0.85, tight) * min(t.lo_a * 1.25, 1.0) * outside * fade);
                }
            }
            var fill = t.raised;
            if kind == 4u {
                // convex face at 145 degrees
                let s = clamp(dot(at / e.rect.zw, vec2f(0.57, -0.82)) * 0.6 + 0.5, 0.0, 1.0);
                fill = select(t.raised, mix(t.face_hi, t.face_lo, s), style < 1.5);
                if e.id.z == 3u { fill = t.fill; }
            }
            if pressed > 0.02 {
                // sunk, and marked in accent: two cues, as the standard asks
                if style < 1.5 {
                    var sunk = t.sunken;
                    sunk = mix(sunk, t.lo, (1.0 - thrown(at, e, 0.12, 0.75, 0.75)) * t.lo_a);
                    sunk = mix(sunk, t.hi, (1.0 - thrown(at, e, 0.12, -0.75, 0.75)) * t.hi_a);
                    fill = mix(fill, sunk, pressed);
                } else {
                    fill = mix(fill, mix(t.raised, t.fill, 0.22), pressed);
                }
            }
            c = mix(c, fill, inside);
            if style > 1.5 {
                var lc = t.line;
                if e.id.z == 3u || pressed > 0.02 { lc = t.accent; }
                c = mix(c, lc, line(d, px, px * (1.4 + 1.4 * step(0.02, pressed))));
            }
        }
    }
    return vec4f(c + dither(f.clip.xy), 1.0);
}

// Lettering, ticks, rings and pictures: their own triangles, laid flat on the sheet, in painter's order.
struct M { @builtin(position) clip: vec4f, @location(0) local: vec2f, @location(1) @interpolate(flat) obj: u32 }
@vertex fn vs_mark(v: VIn, @builtin(instance_index) i: u32) -> M {
    let o = objs[i];
    var w = world(o, v.pos);
    if (o.info.y & 4u) != 0u { w = vec3f(g.slab_c.xy + v.pos.xy, 0.0); }
    return M(g.view_proj * vec4f(w.xy, 0.0, 1.0), v.pos.xy, i);
}
@fragment fn fs_mark(f: M) -> @location(0) vec4f {
    let o = objs[f.obj];
    let t = theme();
    if (o.info.y & 4u) != 0u { return vec4f(textureSampleLevel(video, lin, f.local / vec2f(3.9, 2.19375) + 0.5, 0.0).rgb, 1.0); }
    // info.w: what the mark is (set by the renderer): 0 ink, 1 accent text, 2 mute, 3 accent fill, 4 field outline
    var colours = array<vec3f, 5>(t.ink, t.accent, t.mute, t.fill, t.border);
    var c = colours[o.info.z >> 8u];
    if o.info.w == 1u { c = t.accent; }
    return vec4f(c, 1.0);
}

// ------------------------------------------------------------------ scissored clear and presentation
struct F { @builtin(position) clip: vec4f, @location(0) uv: vec2f }
@vertex fn vs_full(@builtin(vertex_index) i: u32) -> F {
    let p = vec2f(f32((i << 1u) & 2u), f32(i & 2u));
    return F(vec4f(p * 2.0 - 1.0, 0.0, 1.0), vec2f(p.x, 1.0 - p.y));
}
@fragment fn fs_clear() -> @location(0) vec4f {
    if g.area_e.w > 0.5 { return vec4f(theme().canvas, 1.0); }
    return output(vec3f(0.86, 0.88, 0.92), vec2f(0.0));
}
@fragment fn fs_present(f: F) -> @location(0) vec4f { return vec4f(unsrgb(textureSampleLevel(tex, lin, f.uv, 0.0).rgb), 1.0); }
