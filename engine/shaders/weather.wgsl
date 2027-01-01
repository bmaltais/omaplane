// Weather over the ground (src/gpu_weather.blood; desk/src/sky.blood says what falls): drops of water on the
// glass, snow in the air before it, and the lift of the light in thunder. Drawn over the solid layer and under
// the ink, against its depth, so that all that stands above the ground hides it. What drops bend is the ground
// as it was drawn (`under`), whatever lies on it: no picture of its own. Lit by the desk's own sun.
//
// Nothing here keeps a state: a drop or a flake is found from its number and the time.
@group(1) @binding(0) var under: texture_multisampled_2d<f32>;

// what: 0 drops in a grid of cells, 1 flakes, 2 a running drop and its trail, 3 the lift of the light
struct Push {
    // what, time s, amount 0..1, plane px for 1 px of a window 1080 high
    head: vec4f,
    // drops: cell, first cell across and down, cells across. A runner: x, y, half width, trail. Flakes and the
    // lift: the area they are in (left, top, wide, tall)
    a: vec4f,
    // drops: least and most radius, the share of cells with one, the layer's seed. The lift: how far it is
    b: vec4f,
    // wind 0..1
    c: vec4f,
}
var<immediate> m: Push;

struct Out {
    @builtin(position) clip: vec4f,
    // the place on the ground (plane px), and on the drop or flake, 1 at its rim
    @location(0) p: vec2f,
    @location(1) q: vec2f,
    // kind (0 drop, 1 flake, 2 trail, 3 lift), radius, how pointed or how ragged, how opaque
    @location(2) @interpolate(flat) look: vec4f,
    @location(3) @interpolate(flat) seed: f32,
}

// 0..1 from three numbers, by integers: the same on every card
fn hash(a: u32, b: u32, c: u32) -> f32 {
    var h = a * 374761393u + b * 668265263u + c * 2246822519u;
    h = (h ^ (h >> 13u)) * 1274126177u;
    return f32((h ^ (h >> 16u)) & 0xffffffu) / 16777216.0;
}

fn corner(v: u32) -> vec2f {
    let c = array<vec2f, 6>(vec2f(-1.0, -1.0), vec2f(1.0, -1.0), vec2f(-1.0, 1.0), vec2f(-1.0, 1.0), vec2f(1.0, -1.0), vec2f(1.0, 1.0));
    return c[v];
}

fn nothing() -> Out {
    return Out(vec4f(2.0, 2.0, 0.0, 1.0), vec2f(0.0), vec2f(0.0), vec4f(0.0), 0.0);
}

// A point of the ground's sheet, `z` above the ground, as the camera sees it.
fn seen(p: vec2f, z: f32) -> vec4f {
    return surfs[0].m * vec4f(p, z, 1.0);
}

// The depth the ground has where `at` is on the screen, a hair above it: depth is linear over the screen on a
// plane, so three of its points say it. With it a flake high in the air is still under what stands on the ground.
fn ground_depth(at: vec4f, floor_z: f32) -> f32 {
    let o = seen(vec2f(0.0), floor_z + 0.5);
    let x = seen(vec2f(1000.0, 0.0), floor_z + 0.5);
    let y = seen(vec2f(0.0, 1000.0), floor_z + 0.5);
    let a = o.xyz / o.w;
    let n = cross(x.xyz / x.w - a, y.xyz / y.w - a);
    let q = at.xy / at.w;
    return a.z - dot(n.xy, q - a.xy) / n.z;
}

@vertex fn vs_weather(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Out {
    let what = u32(m.head.x);
    let t = m.head.y;
    let unit = m.head.w;
    let c = corner(v);
    // the ground's height (the push says it: m.c.y)
    let floor_z = m.c.y;
    if what == 0u {
        let across = u32(m.a.w);
        let id = vec2i(i32(m.a.y) + i32(i % across), i32(m.a.z) + i32(i / across));
        let u = vec2u(bitcast<u32>(id.x), bitcast<u32>(id.y));
        let layer = u32(m.b.w);
        // each cell has a drop for a while, then another or none: it comes whole, at once
        let long = 9.0 + 15.0 * hash(u.x, u.y, layer);
        let turn = u32(floor(t / long + hash(u.x, u.y, layer + 16u)));
        let k = layer + 32u + turn * 64u;
        if hash(u.x, u.y, k) >= m.b.z * m.head.z { return nothing(); }
        let r = mix(m.b.x, m.b.y, pow(hash(u.x, u.y, k + 1u), 1.6));
        let mid = (vec2f(id) + vec2f(hash(u.x, u.y, k + 2u), hash(u.x, u.y, k + 3u))) * m.a.x;
        // a little taller than wide; the larger ones some pointed at the top, and not all alike
        let half = r * vec2f(1.0 + 0.16 * (hash(u.x, u.y, k + 4u) - 0.5), 1.12 + 0.2 * (hash(u.x, u.y, k + 5u) - 0.5));
        let pointed = hash(u.x, u.y, k + 6u) * smoothstep(5.0 * unit, 12.0 * unit, r);
        let p = mid + c * half * 1.7;
        return Out(seen(p, floor_z + 0.5), p, c * 1.7, vec4f(0.0, r, pointed, 1.0), hash(u.x, u.y, k + 7u));
    }
    if what == 2u {
        // the trail, then the drop itself
        let r = m.a.z;
        if i == 0u {
            let half = vec2f(r * 0.36, m.a.w * 0.5);
            let mid = m.a.xy - vec2f(0.0, r * 0.8 + half.y);
            let p = mid + c * half;
            return Out(seen(p, floor_z + 0.4), p, c, vec4f(2.0, half.x, 0.0, 1.0), m.b.x);
        }
        let half = r * vec2f(1.0, 1.42);
        let p = m.a.xy + c * half * 1.7;
        return Out(seen(p, floor_z + 0.6), p, c * 1.7, vec4f(0.0, r, 0.85, 1.0), m.b.x);
    }
    if what == 1u {
        let pick = hash(i, 1u, 7u);
        // specks, small ragged flakes, and a few near ones, round and soft
        var r = mix(1.0, 2.2, hash(i, 2u, 7u));
        var high = 30.0 * hash(i, 3u, 7u);
        var fall = 12.0;
        var opaque = 0.6;
        var ragged = 0.0;
        if pick > 0.4 {
            r = mix(2.6, 7.5, pow(hash(i, 2u, 7u), 2.0));
            high = 40.0 + 110.0 * hash(i, 3u, 7u);
            fall = 15.0 + r * 0.7;
            opaque = 0.85;
            ragged = 1.0;
        }
        if pick > 0.92 {
            r = mix(14.0, 26.0, hash(i, 2u, 7u));
            high = 240.0 + 120.0 * hash(i, 3u, 7u);
            fall = 27.0 + 4.0 * hash(i, 4u, 7u);
            opaque = 0.3;
            ragged = 0.0;
        }
        r *= unit;
        // it falls, leans with the wind and sways a little, and comes in again at the other side
        let lean = (4.0 + 40.0 * m.c.x) * (0.7 + 0.6 * hash(i, 5u, 7u));
        let sway = (2.0 + 5.0 * hash(i, 6u, 7u)) * sin(t * (0.5 + hash(i, 8u, 7u)) + 6.28 * hash(i, 9u, 7u));
        let room = m.a.zw + 60.0 * unit;
        let at = vec2f(hash(i, 10u, 7u), hash(i, 11u, 7u)) * room + vec2f(lean, fall) * unit * t + vec2f(sway * unit, 0.0);
        let mid = m.a.xy - 30.0 * unit + at - floor(at / room) * room;
        let p = mid + c * r * 1.35;
        var clip = seen(p, floor_z + high * unit);
        clip.z = ground_depth(clip, floor_z) * clip.w;
        return Out(clip, p, c * 1.35, vec4f(1.0, r, ragged, opaque), hash(i, 12u, 7u));
    }
    // the lift of the light, over all the ground
    let p = m.a.xy + (c * 0.5 + 0.5) * m.a.zw;
    return Out(seen(p, floor_z + 0.7), p, c, vec4f(3.0, 0.0, 0.0, m.b.x), 0.0);
}

// The ground as drawn, at px of the window.
fn ground_at(at: vec2f) -> vec3f {
    let size = vec2i(textureDimensions(under));
    return textureLoad(under, clamp(vec2i(at), vec2i(0), size - 1), 0).rgb;
}

// premultiplied by how much of the pixel it has
fn veil(colour: vec3f, a: f32) -> vec4f { return vec4f(colour * a, a); }

@fragment fn fs_weather(f: Out) -> @location(0) vec4f {
    let what = u32(f.look.x);
    if what == 3u {
        // added light, bluish: the ground is lit, not covered
        return vec4f(vec3f(0.066, 0.075, 0.115) * f.look.w, 0.0);
    }
    // plane px for one px of the window here
    let step = max(length(fwidth(f.p)) * 0.707, 1e-4);
    // the sun and the eye in the ground's frame
    let turn = surfs[0].origin.w - surfs[0].p.x;
    let l = normalize(rot(g.sun.xyz, -turn));
    let v = normalize(rot(g.eye.xyz, -surfs[0].origin.w));
    let up = vec3f(0.0, 0.0, 1.0);
    // a white face lying on the ground, as this light and hour have it
    let white = g.sun_e.rgb * max(l.z, 0.0) + g.fill_e.rgb * 0.5 + g.sky.rgb * PI * g.amb.x;
    let tone = white / max(max(white.r, max(white.g, white.b)), 1e-3);
    let night = g.viewport.z;
    if what == 1u {
        let a = atan2(f.q.y, f.q.x);
        let edge = 1.0 + f.look.z * (0.14 * sin(2.0 * a + 40.0 * f.seed) + 0.09 * sin(3.0 * a + 71.0 * f.seed) + 0.06 * sin(5.0 * a + 17.0 * f.seed));
        let r = length(f.q) / edge;
        // the near ones are out of focus, the others only just sharp
        let soft = select(max(step / f.look.y, 0.4), 0.55, f.look.w < 0.5);
        let cover = 1.0 - smoothstep(1.0 - soft, 1.0 + 0.6 * soft, r);
        if cover <= 0.0 { discard; }
        // a small ball of ice: the side to the light is a little brighter
        let n = normalize(vec3f(f.q * 0.6, 1.0));
        let shade = 0.88 + 0.12 * saturate(dot(n, l));
        let c = mix(vec3f(0.95, 0.97, 1.0), vec3f(0.74, 0.8, 0.92), night) * tone * shade;
        return veil(c, cover * f.look.w);
    }
    let px = f.clip.xy;
    if what == 2u {
        // the wet left behind a runner: a thin roll of water that bends the ground across it
        let x = f.q.x;
        let there = (1.0 - x * x) * smoothstep(-1.0, 0.35, f.q.y);
        if there <= 0.0 { discard; }
        var c = ground_at(px - vec2f(x * f.look.y / step * 2.2, 0.0));
        c = c * (1.0 - 0.1 - 0.14 * smoothstep(0.35, 1.0, abs(x))) + tone * 0.08 * saturate(-x * sign(l.x)) * saturate(0.5 + f.q.y);
        return veil(c, smoothstep(0.0, 0.25, there));
    }
    // a drop: a cap of water on the glass, pinched at the top when it hangs down
    let r_px = f.look.y / step;
    var q = f.q;
    let above = saturate(-q.y);
    q.x *= 1.0 + f.look.z * above * above * 1.1;
    q.y *= 1.0 - 0.08 * f.look.z * above;
    // and never quite round
    q *= 1.0 + 0.05 * sin(3.0 * atan2(q.y, q.x) + 40.0 * f.seed);
    let tall = 0.62;
    // (seen from the side, its top lies elsewhere than its foot)
    let lift_by = v.xy / max(v.z, 0.25) * tall * sqrt(max(1.0 - dot(q, q), 0.0));
    q -= lift_by;
    let rr = length(q);
    let cover = saturate((1.0 - rr) * r_px + 0.5);
    // what it keeps of the sun from the glass under it, away from the light
    let thrown = l.xy / max(l.z, 0.3) * tall * 0.42;
    let shadow = 0.2 * (1.0 - smoothstep(0.75, 1.2, length(q + thrown))) * (1.0 - cover);
    if cover <= 0.0 {
        if shadow <= 0.003 { discard; }
        return vec4f(0.0, 0.0, 0.0, shadow);
    }
    let round = sqrt(max(1.0 - rr * rr, 0.06));
    let n = normalize(vec3f(q * tall / round, 1.0));
    // a lens: through it the ground round it is seen upside down
    var c = ground_at(px - n.xy * r_px * 2.6 - q * r_px * 1.4);
    // toward the sun on the screen
    let sunward = normalize(l.xy);
    let side = dot(q, sunward);
    // the rim turns the light away, most on the side of the sun
    let rim = smoothstep(0.55, 1.0, rr);
    c *= 1.0 - rim * (0.26 + 0.22 * saturate(side));
    // the light it gathers comes out on the far side, low down: a bright crescent, the sky seen upside down
    let far = normalize(vec2f(0.0, 1.0) - 0.5 * sunward);
    let gathered = saturate(dot(q, far) * 1.4) * (1.0 - rr * rr * rr * rr * rr * rr);
    c = c * (1.0 + 0.45 * gathered) + tone * mix(0.2, 0.19, night) * gathered * smoothstep(0.1, 0.75, rr);
    // the sun mirrored: the desk's own highlight, and the sky faintly at the rim
    let shine = min(ggx(n, v, l, 0.07) * 0.9, 1.0);
    c += tone * shine + tone * 0.06 * rim * saturate(-n.y);
    let a = cover + shadow;
    return vec4f(c * cover, a);
}
