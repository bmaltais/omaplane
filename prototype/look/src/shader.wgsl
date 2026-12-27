// One file for every pass. Levels: 0 = A "plain", 1 = B "full", 2 = C "settle" (one jittered sample).
const PI = 3.14159265;
const F0 = 0.04;
const SKY_CAM = vec3f(0.86, 0.88, 0.92);

struct Tile { p0: vec4f, p1: vec4f, p2: vec4f, p3: vec4f, col: vec4f }
struct Globals {
    view_proj: mat4x4f, inv_view_proj: mat4x4f, sun_vp: mat4x4f, area_vp: mat4x4f, sky_vp: mat4x4f, top_vp: mat4x4f,
    eye: vec4f,          // xyz
    sun_dir: vec4f,      // to the light; w: tan of the half angle
    sun_e: vec4f,        // irradiance facing the sun; w: depth range of the sun map in world units
    area_c: vec4f, area_u: vec4f, area_v: vec4f, // centre and half edges
    area_l: vec4f,       // radiance
    sky_l: vec4f,        // radiance
    sky_dir: vec4f,      // C: direction of this sample's sky map; w: bounce boost
    area_pt: vec4f,      // C: this sample's point on the area light
    hmap: vec4f,         // x0, y0, width, height of the top-down map
    size: vec4f,         // w, h, 1/w, 1/h
    misc: vec4u,         // level, sample, video light on, split video
    screen: vec4f,       // half width, half height of the video picture; video brightness; area map depth range
    scr_o: vec4f, scr_u: vec4f, scr_v: vec4f, scr_n: vec4f, // the picture in world space: corner, edges, normal
    dof: vec4f,          // focus distance, coc radius scale in px, mix weight of the preview, unused
    tiles: array<Tile, 8>,
}
struct Obj { r0: vec4f, r1: vec4f, r2: vec4f, color: vec4f, info: vec4u }
struct Mat { col: vec4f, p: vec4f } // rgb + roughness; coat, glow (already times night)

@group(0) @binding(0) var<uniform> g: Globals;
@group(0) @binding(1) var<storage, read> objs: array<Obj>;
@group(0) @binding(2) var<storage, read> mats: array<Mat>;
@group(0) @binding(3) var video: texture_2d<f32>;
@group(0) @binding(4) var lin: sampler;

@group(1) @binding(0) var sun_map: texture_depth_2d;
@group(1) @binding(1) var area_map: texture_depth_2d;
@group(1) @binding(2) var sky_map: texture_depth_2d;
@group(1) @binding(3) var cmp: sampler_comparison;

@group(2) @binding(0) var height_tex: texture_2d<f32>;
@group(2) @binding(1) var lit_tex: texture_2d<f32>;

@group(3) @binding(0) var t0: texture_2d<f32>; // vis   | hdr   | accum
@group(3) @binding(1) var t1: texture_2d<f32>; // indirect | preview
@group(3) @binding(2) var gdepth: texture_depth_2d;
@group(3) @binding(3) var gnormal: texture_2d<f32>;
@group(3) @binding(4) var galbedo: texture_2d<f32>;
@group(3) @binding(5) var out0: texture_storage_2d<rgba16float, write>;
@group(3) @binding(6) var out1: texture_storage_2d<rgba16float, write>;

// ------------------------------------------------------------------ geometry
struct VIn { @location(0) pos: vec3f, @location(1) normal: vec3f, @location(2) color: vec4f }
struct V {
    @builtin(position) clip: vec4f,
    @location(0) p: vec3f, @location(1) n: vec3f, @location(2) vc: vec4f, @location(3) local: vec3f,
    @location(4) @interpolate(flat) obj: u32,
}
fn world(o: Obj, p: vec3f) -> vec3f { let q = vec4f(p, 1.0); return vec3f(dot(o.r0, q), dot(o.r1, q), dot(o.r2, q)); }
fn world_n(o: Obj, n: vec3f) -> vec3f {
    // cofactor matrix: right for the stretched fader fills too
    return vec3f(dot(cross(o.r1.xyz, o.r2.xyz), n), dot(cross(o.r2.xyz, o.r0.xyz), n), dot(cross(o.r0.xyz, o.r1.xyz), n));
}
fn geo(v: VIn, i: u32) -> V {
    let o = objs[i];
    var out: V;
    out.p = world(o, v.pos);
    out.n = world_n(o, v.normal);
    out.vc = v.color; out.local = v.pos; out.obj = i;
    return out;
}
@vertex fn vs_main(v: VIn, @builtin(instance_index) i: u32) -> V { var o = geo(v, i); o.clip = g.view_proj * vec4f(o.p, 1.0); return o; }
@vertex fn vs_top(v: VIn, @builtin(instance_index) i: u32) -> V { var o = geo(v, i); o.clip = g.top_vp * vec4f(o.p, 1.0); return o; }
@vertex fn vs_sun(v: VIn, @builtin(instance_index) i: u32) -> @builtin(position) vec4f { return g.sun_vp * vec4f(world(objs[i], v.pos), 1.0); }
@vertex fn vs_area(v: VIn, @builtin(instance_index) i: u32) -> @builtin(position) vec4f { return g.area_vp * vec4f(world(objs[i], v.pos), 1.0); }
@vertex fn vs_sky(v: VIn, @builtin(instance_index) i: u32) -> @builtin(position) vec4f { return g.sky_vp * vec4f(world(objs[i], v.pos), 1.0); }

struct Surf { p: vec3f, n: vec3f, albedo: vec3f, rough: f32, coat: f32, emit: vec3f, screen: bool, uv: vec2f }
fn surface(v: V) -> Surf {
    let o = objs[v.obj]; let m = mats[o.info.x]; let flags = o.info.y;
    var s: Surf;
    s.p = v.p;
    s.n = normalize(v.n);
    var c = m.col.rgb;
    var e = 1.0;
    if (flags & 1u) != 0u { c = mix(c, v.vc.rgb, v.vc.a); }
    if (flags & 2u) != 0u { c = mix(c, o.color.rgb, o.color.a); e = o.color.a; }
    s.albedo = c; s.rough = m.col.a; s.coat = m.p.x; s.emit = c * m.p.y * e;
    s.screen = (flags & 4u) != 0u;
    s.uv = v.local.xy / (2.0 * g.screen.xy) + 0.5;
    if s.screen { s.albedo = vec3f(0.0); s.coat = 0.0; s.emit = textureSampleLevel(video, lin, s.uv, 0.0).rgb * g.screen.z; }
    return s;
}

// ------------------------------------------------------------------ lights
// Irradiance on (p,n) from a rectangle of radiance 1, clipped to the hemisphere (Lambert's polygon formula).
fn poly_irr(p: vec3f, n: vec3f, c0: vec3f, c1: vec3f, c2: vec3f, c3: vec3f) -> f32 {
    var c = array<vec3f, 4>(c0 - p, c1 - p, c2 - p, c3 - p);
    var v: array<vec3f, 8>;
    var k = 0;
    for (var i = 0; i < 4; i++) {
        let a = c[i]; let b = c[(i + 1) % 4];
        let da = dot(a, n); let db = dot(b, n);
        if da >= 0.0 { v[k] = a; k++; }
        if (da >= 0.0) != (db >= 0.0) { v[k] = a + (b - a) * (da / (da - db)); k++; }
    }
    if k < 3 { return 0.0; }
    var s = vec3f(0.0);
    for (var i = 0; i < k; i++) {
        let a = normalize(v[i]); let b = normalize(v[(i + 1) % k]);
        let x = cross(a, b); let l = length(x);
        if l > 1e-6 { s += x * (atan2(l, dot(a, b)) / l); }
    }
    return 0.5 * abs(dot(s, n));
}
fn area_irr(p: vec3f, n: vec3f) -> vec3f {
    let c = g.area_c.xyz; let u = g.area_u.xyz; let v = g.area_v.xyz;
    return g.area_l.rgb * poly_irr(p, n, c - u - v, c + u - v, c + u + v, c - u + v);
}
fn video_irr(p: vec3f, n: vec3f) -> vec3f {
    if g.misc.z == 0u || dot(p - g.scr_o.xyz, g.scr_n.xyz) <= 0.0 { return vec3f(0.0); }
    var e = vec3f(0.0);
    for (var i = 0; i < 8; i++) {
        let t = g.tiles[i];
        e += t.col.rgb * poly_irr(p, n, t.p0.xyz, t.p1.xyz, t.p2.xyz, t.p3.xyz);
    }
    return e;
}
// The video picture seen in a glossy surface: where the mirror ray meets the screen, softened by roughness.
fn video_spec(p: vec3f, r: vec3f, rough: f32) -> vec3f {
    if g.misc.z == 0u { return vec3f(0.0); }
    let d = dot(r, g.scr_n.xyz);
    if d >= -1e-3 { return vec3f(0.0); }
    let t = dot(g.scr_o.xyz - p, g.scr_n.xyz) / d;
    if t <= 0.0 { return vec3f(0.0); }
    let q = p + r * t - g.scr_o.xyz;
    let uv = vec2f(dot(q, g.scr_u.xyz) / dot(g.scr_u.xyz, g.scr_u.xyz), dot(q, g.scr_v.xyz) / dot(g.scr_v.xyz, g.scr_v.xyz));
    let soft = max(rough * rough * t / length(g.scr_v.xyz), 0.02);
    let w = smoothstep(vec2f(-soft), vec2f(soft), uv) * (1.0 - smoothstep(vec2f(1.0 - soft), vec2f(1.0 + soft), uv));
    return textureSampleLevel(video, lin, clamp(uv, vec2f(0.0), vec2f(1.0)), 0.0).rgb * g.screen.z * g.scr_n.w * w.x * w.y;
}

fn ggx(n: vec3f, v: vec3f, l: vec3f, a: f32) -> f32 { // D*V*F*NdotL
    let h = normalize(v + l);
    let nl = max(dot(n, l), 0.0); let nv = max(dot(n, v), 1e-3); let nh = max(dot(n, h), 0.0); let lh = max(dot(l, h), 0.0);
    let a2 = a * a; let d = nh * nh * (a2 - 1.0) + 1.0;
    let vis = 0.5 / (nl * sqrt(nv * nv * (1.0 - a2) + a2) + nv * sqrt(nl * nl * (1.0 - a2) + a2) + 1e-5);
    let f = F0 + (1.0 - F0) * pow(max(1.0 - lh, 0.0), 5.0);
    return a2 / (PI * d * d) * vis * f * nl;
}
fn env_brdf(nv: f32, rough: f32) -> f32 { // Karis' analytic fit, F0 = 0.04
    let c0 = vec4f(-1.0, -0.0275, -0.572, 0.022); let c1 = vec4f(1.0, 0.0425, 1.04, -0.04);
    let r = rough * c0 + c1;
    let a = min(r.x * r.x, exp2(-9.28 * nv)) * r.x + r.y;
    let ab = vec2f(-1.04, 1.04) * a + r.zw;
    return F0 * ab.x + ab.y;
}
// One glossy lobe: sun, large area light (representative point), surroundings, video.
fn lobe(s: Surf, v: vec3f, rough: f32, sun_l: vec3f, widen: f32, sun_vis: f32, area_vis: f32, env: vec3f, vid_vis: f32) -> vec3f {
    let a = max(rough * rough, 0.002);
    var c = g.sun_e.rgb * sun_vis * ggx(s.n, v, sun_l, min(a + widen, 1.0));
    let r = reflect(-v, s.n);
    let lc = g.area_c.xyz - s.p;
    let ctr = dot(lc, r) * r - lc;
    let u = g.area_u.xyz; let w = g.area_v.xyz;
    let q = lc + u * clamp(dot(ctr, u) / dot(u, u), -1.0, 1.0) + w * clamp(dot(ctr, w) / dot(w, w), -1.0, 1.0);
    let d = length(q); let l = q / d;
    let radius = length(u) * 1.128;
    let a2 = min(a + radius / (2.0 * d), 1.0);
    let irr = area_irr(s.p, s.n);
    let nl = max(dot(s.n, l), 1e-3);
    c += irr * area_vis * ggx(s.n, v, l, a2) / nl * (a * a) / (a2 * a2);
    let nv = max(dot(s.n, v), 1e-3);
    c += env * env_brdf(nv, rough) * 1.15; // 1.15: matched to the reference (the analytic fit runs low)
    c += video_spec(s.p, r, rough) * env_brdf(nv, rough) * vid_vis;
    return c;
}
// e_ind: irradiance from sky and bounces. env: radiance seen in the mirror direction.
fn brdf(s: Surf, sun_l: vec3f, widen: f32, sun_vis: f32, area_vis: f32, e_ind: vec3f, env: vec3f, vid_vis: f32) -> vec3f {
    let v = normalize(g.eye.xyz - s.p);
    var e = g.sun_e.rgb * max(dot(s.n, sun_l), 0.0) * sun_vis + area_irr(s.p, s.n) * area_vis + e_ind;
    if g.misc.w == 0u { e += video_irr(s.p, s.n) * vid_vis; }
    // what the glossy layer reflects is lost to the diffuse one (matters at grazing angles)
    let nv = max(dot(s.n, v), 1e-3);
    var c = s.albedo / PI * e * (1.0 - env_brdf(nv, s.rough)) + lobe(s, v, s.rough, sun_l, widen, sun_vis, area_vis, env, vid_vis);
    if s.coat > 0.0 {
        c = c * (1.0 - s.coat * env_brdf(nv, 0.18)) + s.coat * lobe(s, v, 0.18, sun_l, widen, sun_vis, area_vis, env, vid_vis);
    }
    return c + s.emit;
}

// ------------------------------------------------------------------ shadow maps
fn shadow_tap(map: texture_depth_2d, vp: mat4x4f, q: vec3f, bias: f32) -> f32 {
    let c = vp * vec4f(q, 1.0);
    let ndc = c.xyz / c.w;
    let uv = ndc.xy * vec2f(0.5, -0.5) + 0.5;
    if any(uv < vec2f(0.0)) || any(uv > vec2f(1.0)) { return 1.0; }
    return textureSampleCompareLevel(map, cmp, uv, ndc.z - bias);
}
fn vogel(i: i32, n: i32, rot: f32) -> vec2f {
    let r = sqrt((f32(i) + 0.5) / f32(n));
    let t = f32(i) * 2.39996323 + rot;
    return r * vec2f(cos(t), sin(t));
}
fn ign(px: vec2f, k: u32) -> f32 {
    let q = px + f32(k % 64u) * 5.588238;
    return fract(52.9829189 * fract(dot(q, vec2f(0.06711056, 0.00583715))));
}
// offset in the light's cross-section, slid along the light onto the receiver's plane
fn on_plane(o: vec3f, n: vec3f, l: vec3f) -> vec3f { return o - l * dot(o, n) / max(dot(l, n), 0.25); }
fn basis(z: vec3f) -> mat3x3f {
    let up = select(vec3f(0.0, 0.0, 1.0), vec3f(1.0, 0.0, 0.0), abs(z.z) > 0.999);
    let x = normalize(cross(up, z));
    return mat3x3f(x, cross(z, x), z);
}
fn pcf(map: texture_depth_2d, vp: mat4x4f, p: vec3f, n: vec3f, l: vec3f, radius: f32, taps: i32, rot: f32, bias: f32) -> f32 {
    let b = basis(l);
    var s = 0.0;
    for (var i = 0; i < taps; i++) {
        let d = vogel(i, taps, rot) * radius;
        s += shadow_tap(map, vp, p + on_plane(b[0] * d.x + b[1] * d.y, n, l), bias);
    }
    return s / f32(taps);
}
// Percentage-closer soft shadows: find the blockers, then filter as wide as the penumbra there.
fn pcss(map: texture_depth_2d, vp: mat4x4f, p: vec3f, n: vec3f, l: vec3f, tan_a: f32, dist_to_far: f32, persp: bool, search: f32, rot: f32) -> f32 {
    let q = p + n * 0.006;
    let b = basis(l);
    let dim = vec2f(textureDimensions(map));
    var sum = 0.0; var cnt = 0.0;
    for (var i = 0; i < 16; i++) {
        let d = vogel(i, 16, rot + 1.7) * search;
        let c = vp * vec4f(q + on_plane(b[0] * d.x + b[1] * d.y, n, l), 1.0);
        let ndc = c.xyz / c.w;
        let uv = ndc.xy * vec2f(0.5, -0.5) + 0.5;
        let z = textureLoad(map, vec2i(clamp(uv, vec2f(0.0), vec2f(0.9999)) * dim), 0);
        // gap between receiver and blocker, in world units
        var gap = (ndc.z - z) * dist_to_far;
        if persp {
            let near = 20.0; let far = 60.0;
            gap = near * far / (far - ndc.z * (far - near)) - near * far / (far - z * (far - near));
        }
        if gap > 0.005 { sum += gap; cnt += 1.0; }
    }
    if cnt == 0.0 { return 1.0; }
    let radius = clamp(sum / cnt * tan_a, 0.003, search * 1.3);
    return pcf(map, vp, q, n, l, radius, 24, rot, select(0.003 / dist_to_far, 2e-5, persp));
}

// ------------------------------------------------------------------ top-down height map
fn hm_uv(q: vec2f) -> vec2f { return vec2f((q.x - g.hmap.x) / g.hmap.z, 1.0 - (q.y - g.hmap.y) / g.hmap.w); }
fn height_at(uv: vec2f) -> f32 { return textureSampleLevel(height_tex, lin, uv, 0.0).r; }
fn lit_at(uv: vec2f) -> vec3f { return textureSampleLevel(lit_tex, lin, uv, 0.0).rgb; }

struct Gi { e: vec3f, sky: f32 }
fn covered(p: vec3f, n: vec3f) -> f32 { // five taps, so that the edge of the footprint is soft
    if n.z <= 0.6 { return 0.0; }
    var c = 0.0;
    var o = array<vec2f, 5>(vec2f(0.0), vec2f(0.05, 0.02), vec2f(-0.05, -0.02), vec2f(-0.02, 0.05), vec2f(0.02, -0.05));
    for (var i = 0; i < 5; i++) { c += smoothstep(0.03, 0.09, height_at(hm_uv(p.xy + o[i])) - p.z); }
    return c / 5.0;
}
const UNDER = 0.55; // share of the open sky that reaches a floor under an overhang, from its sides
fn hz_int(a: f32, b: f32, e: f32) -> f32 { let c = cos(e); return a * (0.5 * e + 0.25 * sin(2.0 * e)) - 0.5 * b * c * c; }
// Horizon march over the height map: sky visibility plus one bounce from whatever stands above the horizon.
fn height_gi(p: vec3f, n: vec3f, noise: f32, noise2: f32) -> Gi {
    const K = 8; const S = 10;
    let o = p + n * (0.008 + 0.025 * (1.0 - abs(n.z)));
    var bounce = vec3f(0.0); var sky = 0.0; var open = 0.0;
    for (var k = 0; k < K; k++) {
        let phi = (f32(k) + noise) * (2.0 * PI / f32(K));
        let d = vec2f(cos(phi), sin(phi));
        let a = dot(n.xy, d); let b = n.z;
        var lo = atan2(-a, max(b, 1e-3));
        if b < 0.0 { lo = select(0.5 * PI, -0.5 * PI, a > 0.0); }
        lo = clamp(lo, -0.5 * PI, 0.5 * PI);
        var cur = lo;
        open += hz_int(a, b, 0.5 * PI) - hz_int(a, b, lo);
        var r = 0.014 * pow(1.75, noise2);
        for (var s = 0; s < S; s++) {
            let uv = hm_uv(o.xy + d * r);
            let el = atan2(height_at(uv) - o.z, r);
            if el > cur {
                bounce += lit_at(uv) * side(tan(el) * r) * max(hz_int(a, b, el) - hz_int(a, b, cur), 0.0);
                cur = el;
            }
            r *= 1.75;
        }
        sky += max(hz_int(a, b, 0.5 * PI) - hz_int(a, b, cur), 0.0);
    }
    var out: Gi;
    let c = covered(p, n);
    out.e = mix((2.0 * PI / f32(K)) * (bounce * g.sky_dir.w + g.sky_l.rgb * sky), vec3f(dot(g.sky_l.rgb, vec3f(0.333)) * PI * UNDER), c);
    out.sky = mix(sky / max(open, 1e-3), UNDER, c);
    return out;
}
// The map holds the tops. Meeting a column well below its top means meeting its side, which is dimmer.
fn side(below: f32) -> f32 { return mix(1.0, 0.6, smoothstep(0.02, 0.14, below)); }
// Does a ray leave the height field between p and `reach` along d?
fn height_ray(p: vec3f, d: vec3f, reach: f32, jitter: f32) -> vec3f { // uv of the hit; z: 0 if none, else how much of the top's light the face there has
    var t = 0.012 * pow(1.3, jitter);
    for (var i = 0; i < 24; i++) {
        if t > reach { break; }
        let q = p + d * t;
        let uv = hm_uv(q.xy);
        let h = height_at(uv);
        if q.z < h - 0.004 { return vec3f(uv, side(h - q.z)); }
        if q.z > 0.75 { break; }
        t *= 1.3;
    }
    return vec3f(0.0);
}

// ------------------------------------------------------------------ passes
struct Pre { @location(0) normal: vec4f, @location(1) albedo: vec4f }
@fragment fn fs_pre(v: V) -> Pre {
    let s = surface(v);
    if s.screen { return Pre(vec4f(s.n, s.rough), vec4f(s.uv, 0.0, 0.0)); }
    return Pre(vec4f(s.n, s.rough), vec4f(s.albedo, 1.0));
}

struct Top { @location(0) height: f32, @location(1) lit: vec4f }
// Empties a part of the height map before it is drawn again (same values as the pass's clear).
@vertex fn vs_clear(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
    return vec4f(vec2f(f32((i << 1u) & 2u), f32(i & 2u)) * 2.0 - 1.0, 1.0, 1.0);
}
@fragment fn fs_clear() -> Top { return Top(-0.3, vec4f(0.0, 0.0, 0.0, 1.0)); }
@fragment fn fs_top(v: V) -> Top {
    var s = surface(v);
    let vis = pcf(sun_map, g.sun_vp, s.p + s.n * 0.012, s.n, g.sun_dir.xyz, 0.05, 8, 0.0, 2e-4);
    var e = g.sun_e.rgb * max(dot(s.n, g.sun_dir.xyz), 0.0) * vis + area_irr(s.p, s.n) + g.sky_l.rgb * PI * 0.65;
    if g.misc.w == 0u { e += video_irr(s.p, s.n); }
    return Top(s.p.z, vec4f(s.albedo / PI * e + s.emit, 1.0));
}

fn world_at(px: vec2i, depth: f32) -> vec3f {
    let ndc = (vec2f(px) + 0.5) * g.size.zw * vec2f(2.0, -2.0) + vec2f(-1.0, 1.0);
    let h = g.inv_view_proj * vec4f(ndc, depth, 1.0);
    return h.xyz / h.w;
}

// B: sun visibility, area visibility, sky visibility and indirect light, per pixel (noisy, blurred afterwards)
@compute @workgroup_size(8, 8) fn cs_vis(@builtin(global_invocation_id) id: vec3u) {
    let px = vec2i(id.xy);
    if any(vec2f(id.xy) >= g.size.xy) { return; }
    let depth = textureLoad(gdepth, px, 0);
    if depth <= 0.0 { textureStore(out0, px, vec4f(1.0)); textureStore(out1, px, vec4f(g.sky_l.rgb * PI, 1.0)); return; }
    let p = world_at(px, depth);
    let n = normalize(textureLoad(gnormal, px, 0).xyz);
    let noise = ign(vec2f(id.xy), 0u);
    let noise2 = ign(vec2f(id.yx) + 31.0, 0u);
    var sun = 0.0;
    if dot(n, g.sun_dir.xyz) > 0.0 { sun = pcss(sun_map, g.sun_vp, p, n, g.sun_dir.xyz, g.sun_dir.w, g.sun_e.w, false, 0.28, noise * 2.0 * PI); }
    let al = normalize(g.area_c.xyz - p);
    var area = 0.0;
    if dot(n, al) > 0.0 { area = pcss(area_map, g.area_vp, p, n, al, length(g.area_u.xyz) / length(g.area_c.xyz - p), g.screen.w, true, 0.45, noise2 * 2.0 * PI); }
    let gi = height_gi(p, n, noise, noise2);
    textureStore(out0, px, vec4f(sun, area, gi.sky, 1.0));
    textureStore(out1, px, vec4f(gi.e, 1.0));
}
fn blur(id: vec3u, dir: vec2i) {
    let px = vec2i(id.xy);
    if any(vec2f(id.xy) >= g.size.xy) { return; }
    let depth = textureLoad(gdepth, px, 0);
    if depth <= 0.0 { textureStore(out0, px, textureLoad(t0, px, 0)); textureStore(out1, px, textureLoad(t1, px, 0)); return; }
    let p = world_at(px, depth);
    let n = normalize(textureLoad(gnormal, px, 0).xyz);
    let scale = length(p - g.eye.xyz) * 0.004;
    var a = vec4f(0.0); var b = vec4f(0.0); var w = 0.0;
    for (var i = -5; i <= 5; i++) {
        let q = clamp(px + dir * i, vec2i(0), vec2i(g.size.xy) - 1);
        let dq = textureLoad(gdepth, q, 0);
        if dq <= 0.0 { continue; }
        let pq = world_at(q, dq);
        let nq = normalize(textureLoad(gnormal, q, 0).xyz);
        var k = exp(-f32(i * i) / 12.0) * pow(max(dot(n, nq), 0.0), 24.0) * exp(-abs(dot(pq - p, n)) / scale);
        if i == 0 { k = max(k, 1e-3); }
        a += textureLoad(t0, q, 0) * k;
        b += textureLoad(t1, q, 0) * k;
        w += k;
    }
    textureStore(out0, px, a / w);
    textureStore(out1, px, b / w);
}
@compute @workgroup_size(8, 8) fn cs_blur_x(@builtin(global_invocation_id) id: vec3u) { blur(id, vec2i(1, 0)); }
@compute @workgroup_size(8, 8) fn cs_blur_y(@builtin(global_invocation_id) id: vec3u) { blur(id, vec2i(0, 1)); }

// Level A: filtered sun shadow map plus ambient.
@fragment fn fs_a(v: V) -> @location(0) vec4f {
    let s = surface(v);
    if s.screen { return vec4f(s.emit, 1.0); }
    var sun = 0.0;
    if dot(s.n, g.sun_dir.xyz) > 0.0 { sun = pcf(sun_map, g.sun_vp, s.p + s.n * 0.012, s.n, g.sun_dir.xyz, 0.018, 9, 0.0, 2e-4); }
    return vec4f(brdf(s, g.sun_dir.xyz, 0.07, sun, 1.0, g.sky_l.rgb * PI, g.sky_l.rgb, 1.0), 1.0);
}
// Level B: reads the blurred visibility of its own surface (the 1x buffers, matched by depth at MSAA edges).
@fragment fn fs_b(v: V) -> @location(0) vec4f {
    let s = surface(v);
    if s.screen { return vec4f(s.emit, 1.0); }
    var px = vec2i(v.clip.xy);
    let mine = v.clip.z;
    var best = abs(textureLoad(gdepth, px, 0) - mine);
    if best > mine * 0.001 {
        let base = px;
        for (var i = 0; i < 4; i++) {
            var o = array<vec2i, 4>(vec2i(1, 0), vec2i(-1, 0), vec2i(0, 1), vec2i(0, -1));
            let q = clamp(base + o[i], vec2i(0), vec2i(g.size.xy) - 1);
            let d = abs(textureLoad(gdepth, q, 0) - mine);
            if d < best { best = d; px = q; }
        }
    }
    let vis = textureLoad(t0, px, 0);
    let ind = textureLoad(t1, px, 0).rgb;
    // one mirror ray through the height map: the sky, or what stands there
    let r = reflect(-normalize(g.eye.xyz - s.p), s.n);
    let hit = height_ray(s.p + s.n * 0.02, r, 3.0, 0.5);
    var env = g.sky_l.rgb;
    if hit.z > 0.0 { env = lit_at(hit.xy) * hit.z; }
    else if r.z < 0.0 { env = ind / PI; }
    env = mix(env, ind / PI, mix(0.25, 1.0, covered(s.p, s.n)));
    return vec4f(brdf(s, g.sun_dir.xyz, 0.07, vis.x, vis.y, ind, env, mix(1.0, vis.z, 0.7)), 1.0);
}
// Level C: one sample of the settled picture. Light directions and pixel position are jittered by the CPU.
@fragment fn fs_c(v: V) -> @location(0) vec4f {
    let s = surface(v);
    // alpha: how much of the pixel is the video picture (the split-video pass needs it)
    if s.screen { return vec4f(select(s.emit, vec3f(0.0), g.misc.w == 1u), 1.0); }
    let px = v.clip.xy;
    let k = g.misc.y;
    let p = s.p + s.n * 0.003;
    let l = g.sun_dir.xyz;
    var sun = 0.0;
    if dot(s.n, l) > 0.0 { sun = pcf(sun_map, g.sun_vp, p, s.n, l, 0.002, 4, ign(px, k) * 6.28, 3e-5); }
    let al = normalize(g.area_pt.xyz - p);
    let area = pcf(area_map, g.area_vp, p, s.n, al, 0.012, 4, ign(px + 7.0, k) * 6.28, 3e-5);
    let sd = g.sky_dir.xyz;
    var e = vec3f(0.0);
    if dot(s.n, sd) > 0.0 { e = 2.0 * PI * g.sky_l.rgb * dot(s.n, sd) * pcf(sky_map, g.sky_vp, p, s.n, sd, 0.003, 4, ign(px + 13.0, k) * 6.28, 6e-5); }
    // one cosine-weighted bounce ray through the height map
    let r1 = ign(px + 19.0, k * 7u + 3u); let r2 = fract(ign(px.yx + 29.0, k * 5u + 1u) + f32(k) * 0.6180339887);
    let phi = 2.0 * PI * r1; let st = sqrt(r2);
    let b = basis(s.n);
    let d = b[0] * cos(phi) * st + b[1] * sin(phi) * st + s.n * sqrt(1.0 - r2);
    let under = covered(s.p, s.n);
    let hit = height_ray(p + s.n * 0.025 * (1.0 - abs(s.n.z)), d, 5.0, ign(px + 41.0, k));
    e += vec3f(dot(g.sky_l.rgb, vec3f(0.333)) * PI * UNDER * 0.8) * under;
    e += PI * lit_at(hit.xy) * hit.z * g.sky_dir.w * (1.0 - under);
    // the mirror ray, spread over the glossy lobe
    let j1 = 2.0 * PI * ign(px + 71.0, k * 3u + 5u); let j2 = fract(ign(px.yx + 83.0, k * 11u + 7u) + f32(k) * 0.7548776662);
    let jr = sqrt(j2 / (1.0 - j2 * 0.97)) * 0.06;
    let mn = normalize(b[0] * cos(j1) * jr + b[1] * sin(j1) * jr + s.n);
    let r = reflect(-normalize(g.eye.xyz - s.p), mn);
    let rhit = height_ray(p, r, 3.0, ign(px + 97.0, k));
    var env = g.sky_l.rgb;
    if rhit.z > 0.0 { env = lit_at(rhit.xy) * rhit.z * g.sky_dir.w; }
    if under > 0.5 { env = e / PI; }
    var vid = 1.0;
    if g.misc.z == 1u && g.misc.w == 0u {
        let a = vec2f(ign(px + 53.0, k), ign(px.yx + 61.0, k * 3u + 2u));
        let t = g.scr_o.xyz + g.scr_u.xyz * a.x + g.scr_v.xyz * a.y - p;
        let len = length(t);
        if height_ray(p, t / len, len, ign(px + 67.0, k)).z > 0.0 { vid = 0.0; }
    }
    return vec4f(min(brdf(s, l, 0.0, sun, area, e, env, vid), vec3f(16.0)), 0.0);
}

// ------------------------------------------------------------------ fullscreen
struct F { @builtin(position) clip: vec4f, @location(0) uv: vec2f }
@vertex fn vs_full(@builtin(vertex_index) i: u32) -> F {
    let p = vec2f(f32((i << 1u) & 2u), f32(i & 2u));
    return F(vec4f(p * 2.0 - 1.0, 0.0, 1.0), vec2f(p.x, 1.0 - p.y));
}
@fragment fn fs_copy(f: F) -> @location(0) vec4f { return textureLoad(t0, vec2i(f.clip.xy), 0); }

// C with a playing video: add the video's light and picture to the settled picture (one pass, no geometry).
@fragment fn fs_video(f: F) -> @location(0) vec4f {
    let px = vec2i(f.clip.xy);
    let base = textureLoad(t0, px, 0);
    var c = base.rgb;
    let depth = textureLoad(gdepth, px, 0);
    var al = textureLoad(galbedo, px, 0);
    if depth > 0.0 && al.a > 0.5 {
        let p = world_at(px, depth);
        let n = normalize(textureLoad(gnormal, px, 0).xyz);
        c += al.rgb / PI * (1.0 - F0) * video_irr(p, n);
    }
    if base.a > 0.0 {
        // an edge pixel whose centre misses the picture borrows a neighbour's coordinates
        var o = array<vec2i, 4>(vec2i(2, 0), vec2i(-2, 0), vec2i(0, 2), vec2i(0, -2));
        for (var i = 0; i < 4 && al.a > 0.5; i++) {
            let q = textureLoad(galbedo, px + o[i], 0);
            if q.a < 0.5 { al = q; }
        }
        if al.a < 0.5 { c += base.a * textureSampleLevel(video, lin, al.xy, 0.0).rgb * g.screen.z; }
    }
    return vec4f(c, 1.0);
}

fn coc(depth: f32) -> f32 { // radius in half-res pixels; depth is reversed (near/z)
    let z = 0.1 / max(depth, 1e-6);
    return min(g.dof.y * abs(z - g.dof.x) / z * 0.5, 24.0);
}
@fragment fn fs_dof_down(f: F) -> @location(0) vec4f {
    let px = vec2i(f.clip.xy) * 2;
    var c = vec3f(0.0); var r = 0.0;
    for (var i = 0; i < 4; i++) {
        let q = min(px + vec2i(i & 1, i >> 1), vec2i(g.size.xy) - 1);
        c += textureLoad(t0, q, 0).rgb;
        r += coc(textureLoad(gdepth, q, 0));
    }
    return vec4f(c * 0.25, r * 0.25);
}
// Gather blur (after Dennis Gustafsson's "bokeh in one pass"), half resolution.
@fragment fn fs_dof_gather(f: F) -> @location(0) vec4f {
    let dim = vec2f(textureDimensions(t0));
    let uv = f.clip.xy / dim;
    let c0 = textureSampleLevel(t0, lin, uv, 0.0);
    var col = c0.rgb; var size = c0.a; var tot = 1.0;
    var radius = 0.7;
    var ang = ign(f.clip.xy, 0u) * 6.28;
    let big = 24.0;
    while radius < big {
        let s = textureSampleLevel(t0, lin, uv + vec2f(cos(ang), sin(ang)) * radius / dim, 0.0);
        var r = s.a;
        if r > c0.a { r = min(r, c0.a * 2.0 + 0.5); }
        let m = smoothstep(radius - 0.5, radius + 0.5, r);
        col += mix(col / tot, s.rgb, m);
        size += mix(size / tot, r, m);
        tot += 1.0;
        radius += 1.0 / radius;
        ang += 2.39996323;
    }
    return vec4f(col / tot, size / tot);
}
@fragment fn fs_dof_up(f: F) -> @location(0) vec4f {
    let px = vec2i(f.clip.xy);
    let sharp = textureLoad(t0, px, 0).rgb;
    let soft = textureSampleLevel(t1, lin, f.uv, 0.0);
    let need = max(coc(textureLoad(gdepth, px, 0)), soft.a) * 2.0;
    return vec4f(mix(sharp, soft.rgb, smoothstep(0.6, 2.2, need)), 1.0);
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
@fragment fn fs_tonemap(f: F) -> @location(0) vec4f {
    let px = vec2i(f.clip.xy);
    var c = textureLoad(t0, px, 0).rgb;
    if g.dof.z < 1.0 { c = mix(textureLoad(t1, px, 0).rgb, c, g.dof.z); }
    let o = srgb(clamp(pbr_neutral(max(c, vec3f(0.0))), vec3f(0.0), vec3f(1.0)));
    let dither = (ign(f.clip.xy, 0u) - 0.5) / 255.0;
    return vec4f(o + dither, 1.0);
}
// to an sRGB window surface
@fragment fn fs_present(f: F) -> @location(0) vec4f { return vec4f(unsrgb(textureSampleLevel(t0, lin, f.uv, 0.0).rgb), 1.0); }
