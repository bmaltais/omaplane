// Weather over the ground (src/gpu_weather.blood; desk/src/sky.blood says what falls): drops of water on the
// glass, what falls through the air before it, and the lift of the light in thunder. Drawn over the solid layer
// and under the ink, against its depth, so that all that stands above the ground hides it. What drops bend is the
// ground as it was drawn (`under`), whatever lies on it: no picture of its own. Lit by the desk's own sun.
//
// The drops and their trails are marks the desk's simulation lays down (desk/src/sky_water.blood), and so are the
// leaves, petals and motes, each a body with a state (desk/src/sky_fall.blood). Snow and ice keep none: a flake is
// found from its number and the time.
@group(1) @binding(0) var under: texture_multisampled_2d<f32>;

// A drop: a = x, y, radius, 0; b = from it to the drop it is taking in (x, y), that one's radius (0: none), how
// much taller than wide; c = lean, seed, how pointed, how much of it is there. A piece of trail: a = x, y, half width, 1; b = to its other
// end (x, y), age 0..1, seed. A leaf or petal: a = x, y, half length, 2; b = the screen's view of its two axes
// (across it x, y; toward its tip x, y), each 1 long face on; c = its face's x and y (y down), its distance in
// depths with the sign of what its face shows, and its row of the table plus its number by chance. A mote: a = x,
// y, radius, 3; c = 0, 0, distance, row plus chance. Plane px.
struct Mark { a: vec4f, b: vec4f, c: vec4f }
@group(1) @binding(1) var<storage, read> marks: array<Mark>;

// what: 0 the marks (rain, leaves, petals, motes), 1 snow and ice, 3 the lift of the light, 4 the grain of a film over all of it
struct Push {
    // what, time s, amount 0..1, plane px for 1 px of a window 1080 high
    head: vec4f,
    // what falls and the lift: the area they are in (left, top, wide, tall)
    a: vec4f,
    // what falls: its row of the table, how many of them go on falling, when the others stopped coming (s), and
    // how many were there before the newest came. The lift: how far it is. The grain: how much, 0..1 (its `t` is
    // the number of the film's picture)
    b: vec4f,
    // wind -1..1, the ground's height, how far the steady wind has carried (px of a window 1080 high), and when the
    // newest of what falls began to come (s)
    c: vec4f,
}
var<immediate> m: Push;

struct Out {
    @builtin(position) clip: vec4f,
    // the place on the ground (plane px), and on the drop or flake, 1 at its rim
    @location(0) p: vec2f,
    @location(1) q: vec2f,
    // kind (0 drop, 1 flake or mote, 2 trail, 3 lift, 5 a leaf or petal), radius, how pointed or how soft, how opaque
    @location(2) @interpolate(flat) look: vec4f,
    @location(3) @interpolate(flat) seed: f32,
    // a drop: the one it takes in (from its middle and radius, in its own radii), how much taller than wide.
    // A flake: its turn (cos, sin), how flat it is seen, its shape. A leaf (its face's x, y in p): how narrow it is
    // seen at the least, its face's z, how much of its face is seen, its shape
    @location(4) @interpolate(flat) more: vec4f,
    // a drop: its lean (cos, sin)
    @location(5) @interpolate(flat) lean: vec2f,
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
    return Out(vec4f(2.0, 2.0, 0.0, 1.0), vec2f(0.0), vec2f(0.0), vec4f(0.0), 0.0, vec4f(0.0), vec2f(1.0, 0.0));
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

// What falls through the air, one row a kind: a new kind is a row here and, if none of these fits, a shape. The
// motion of those from the petals on is the desk's (sky_fall.blood: `plate_of`): here only their shape and colours.
struct Falling {
    // the least and largest, mm, and the fall speed in m/s as `speed.x * size ^ speed.y`
    size: vec2f,
    speed: vec2f,
    // how far it sways as it falls, how much it turns over, how far the wind takes it; its shape: 0 a six-armed
    // star, 1 a ragged clump, 2 a hard pellet, 3 a petal, 4 a maple leaf, 5 oak, 6 birch, 7 ginkgo, 8 willow,
    // 9 a mote of dust or pollen
    flutter: f32,
    tumble: f32,
    carry: f32,
    shape: f32,
    // by day and by night. A leaf: still green, turning, and turned
    colour: vec3f,
    night: vec3f,
    late: vec3f,
}

fn kind_of(row: u32) -> Falling {
    var kinds = array<Falling, 10>(
        // Snow in the cold: single crystals, all much alike. Their speed hardly grows with their size (Locatelli
        // and Hobbs 1974: 0.8 D^0.16)
        Falling(vec2f(3.6, 7.5), vec2f(0.8, 0.16), 1.1, 0.4, 1.0, 0.0, vec3f(0.95, 0.97, 1.0), vec3f(0.74, 0.8, 0.92), vec3f(0.0)),
        // wet snow: heavy clumps that hardly sway
        Falling(vec2f(4.0, 11.0), vec2f(1.15, 0.2), 0.45, 0.3, 0.65, 1.0, vec3f(0.92, 0.95, 1.0), vec3f(0.7, 0.76, 0.9), vec3f(0.0)),
        // pellets of ice: small, round, fast and straight
        Falling(vec2f(1.3, 2.8), vec2f(2.8, 0.3), 0.08, 0.0, 0.35, 2.0, vec3f(0.9, 0.95, 1.0), vec3f(0.68, 0.76, 0.93), vec3f(0.0)),
        // petals off a blossoming tree: light, so they turn over and over and go where the wind does
        Falling(vec2f(0.0), vec2f(0.0), 0.0, 0.0, 0.0, 3.0, vec3f(1.0, 0.76, 0.84), vec3f(0.72, 0.52, 0.66), vec3f(0.0)),
        // maple: wide and lobed, glides far and now and then spins; green, orange, red
        Falling(vec2f(0.0), vec2f(0.0), 0.0, 0.0, 0.0, 4.0, vec3f(0.42, 0.58, 0.2), vec3f(0.95, 0.52, 0.12), vec3f(0.74, 0.16, 0.1)),
        // oak: long with round lobes, stiff and slow to turn; green, ochre, bronze
        Falling(vec2f(0.0), vec2f(0.0), 0.0, 0.0, 0.0, 5.0, vec3f(0.34, 0.48, 0.18), vec3f(0.72, 0.52, 0.16), vec3f(0.52, 0.3, 0.12)),
        // birch: small and pointed, light, turns over often; green to clear yellow
        Falling(vec2f(0.0), vec2f(0.0), 0.0, 0.0, 0.0, 6.0, vec3f(0.46, 0.62, 0.22), vec3f(0.84, 0.76, 0.2), vec3f(0.94, 0.7, 0.1)),
        // ginkgo: a broad fan that rocks widely as it comes down; green to gold
        Falling(vec2f(0.0), vec2f(0.0), 0.0, 0.0, 0.0, 7.0, vec3f(0.55, 0.68, 0.26), vec3f(0.9, 0.82, 0.22), vec3f(0.98, 0.78, 0.08)),
        // willow: a narrow blade that mostly spins about its length; pale green to straw
        Falling(vec2f(0.0), vec2f(0.0), 0.0, 0.0, 0.0, 8.0, vec3f(0.54, 0.66, 0.34), vec3f(0.78, 0.74, 0.3), vec3f(0.82, 0.66, 0.26)),
        // motes of dust and pollen: they hardly fall, but float and drift, and catch the light
        Falling(vec2f(0.0), vec2f(0.0), 0.0, 0.0, 0.0, 9.0, vec3f(1.0, 0.8, 0.4), vec3f(0.6, 0.55, 0.45), vec3f(0.0)),
    );
    return kinds[min(row, 9u)];
}

// The strength of gust number `n`, 0..1, and where gusts `long` s apart have the air at `t`: the ones that push
// the drops on the glass (sky_water.blood: `gust_at`, `gust_speed` is how fast this moves).
fn gust_at(n: u32) -> f32 {
    let k = n % 997u;
    return f32((k * k * 31u + k * 7919u) % 10007u) / 10007.0;
}

fn gust_pos(t: f32, long: f32) -> f32 {
    let u = max(t / long, 0.0);
    let n = floor(u);
    let f = u - n;
    return mix(gust_at(u32(n)), gust_at(u32(n) + 1u), f * f * (3.0 - 2.0 * f));
}

// The wind all of them share: how far it has carried by `t`, at a height `y` on the screen (the gusts pass down
// over it), for one at arm's length. `way` is the steady part's share (sky.blood: `sky_way`).
fn gust_way(t: f32, y: f32, way: f32) -> f32 {
    let at = t - y / 500.0;
    return way + 110.0 * (gust_pos(at, 5.0) - 0.5) + 28.0 * (gust_pos(at, 1.9) - 0.5);
}

// Three numbers by chance for a place in the film's picture number `n`, -1 to 1, mostly little.
fn chance3(at: vec2i, n: u32) -> vec3f {
    var h = vec3u(bitcast<u32>(at.x), bitcast<u32>(at.y), n + 7919u) * 1664525u + 1013904223u;
    h.x += h.y * h.z; h.y += h.z * h.x; h.z += h.x * h.y;
    h ^= h >> vec3u(16u);
    h.x += h.y * h.z; h.y += h.z * h.x; h.z += h.x * h.y;
    return (vec3f(h & vec3u(65535u)) - vec3f(h >> vec3u(16u))) / 65535.0;
}

// The grain of a film, by the pixels of the screen: single pixels and clumps of about two (turned, so that they make
// no weave of rows and columns), nearly grey, most in the middle tones and little in the dark and the light. Every
// picture of the film has its own. `c` is what it lies on; what it takes away and adds come as the blending wants them.
fn grain_over(c: vec3f, px: vec2f, n: u32, much: f32) -> vec4f {
    let one = chance3(vec2i(px), n);
    let q = vec2f(0.83 * px.x + 0.56 * px.y, 0.83 * px.y - 0.56 * px.x) / 1.7 + 8192.0;
    let i = vec2i(floor(q));
    let t = smoothstep(vec2f(0.0), vec2f(1.0), fract(q));
    let clump = mix(mix(chance3(i, n).x, chance3(i + vec2i(1, 0), n).x, t.x), mix(chance3(i + vec2i(0, 1), n).x, chance3(i + vec2i(1, 1), n).x, t.x), t.y);
    let l = saturate(luma(c));
    let d = much * 0.2 * mix(0.4, 1.0, sqrt(4.0 * l * (1.0 - l))) * (0.65 * mix(vec3f(one.x), one, 0.35) + 0.75 * clump);
    let less = max(-d, vec3f(0.0)) / max(c, vec3f(0.02));
    let a = saturate(max(less.r, max(less.g, less.b)));
    return vec4f(max(d + a * c, vec3f(0.0)), a);
}

@vertex fn vs_weather(@builtin(vertex_index) v: u32, @builtin(instance_index) i: u32) -> Out {
    let what = u32(m.head.x);
    let t = m.head.y;
    let unit = m.head.w;
    let c = corner(v);
    // the ground's height (the push says it: m.c.y)
    let floor_z = m.c.y;
    if what == 0u {
        let k = marks[i];
        if k.a.w > 1.5 {
            let row = u32(k.c.w);
            let seed = fract(k.c.w);
            let d = abs(k.c.z);
            // (out of focus near, and thin far off)
            let far = 0.35 + 1.05 * d;
            let near = 1.0 - smoothstep(1.0, 1.7, far);
            let soft = mix(0.42, 0.9, near);
            let opaque = mix(mix(0.95, 0.55, smoothstep(1.6, 4.6, far)), 0.42, near);
            let shape = kind_of(row).shape;
            let r = k.a.z;
            var p = k.a.xy + c * r * 1.7;
            var out = Out(vec4f(0.0), p, c * 1.7, vec4f(1.0, r, soft, opaque), seed, vec4f(1.0, 0.0, 1.0, shape), vec2f(f32(row), 0.0));
            if k.a.w < 2.5 {
                // the plate itself, as it is turned: its outline is found on it
                let local = c * 1.7;
                p = k.a.xy + r * (local.x * k.b.xy + local.y * k.b.zw);
                let det = abs(k.b.x * k.b.w - k.b.y * k.b.z);
                let narrow = det / max(max(length(k.b.xy), length(k.b.zw)), 1e-3);
                let nz = sign(k.c.z) * sqrt(max(1.0 - dot(k.c.xy, k.c.xy), 0.0));
                out = Out(vec4f(0.0), k.c.xy, vec2f(local.x, -local.y), vec4f(5.0, r, soft, opaque), seed, vec4f(max(narrow, 0.1), nz, abs(nz), shape), vec2f(f32(row), 0.0));
            }
            var clip = seen(p, floor_z + (30.0 + 260.0 / far) * unit);
            clip.z = ground_depth(clip, floor_z) * clip.w;
            out.clip = clip;
            return out;
        }
        if k.a.w > 0.5 {
            // a piece of trail, a strip from one end to the other
            let long = max(length(k.b.xy), 1e-3);
            let along = k.b.xy / long;
            let side = vec2f(along.y, -along.x);
            let p = k.a.xy + along * (c.y * 0.5 + 0.5) * long + side * c.x * k.a.z;
            return Out(seen(p, floor_z + 0.4), p, vec2f(c.x, k.b.z), vec4f(2.0, k.a.z, 0.0, 1.0), k.b.w, vec4f(0.0), vec2f(1.0, 0.0));
        }
        let r = max(k.a.z, 1e-3);
        let other = k.b.z / r;
        let off = k.b.xy / r;
        // room for the drop, the one it takes in and its shadow
        let tall = max(k.b.w, 1.0 / max(k.b.w, 0.5));
        let reach = vec2f(1.6 * tall + 0.35 * abs(sin(k.c.x)));
        let low = min(-reach, off - vec2f(other + 0.4));
        let high = max(reach, off + vec2f(other + 0.4));
        let q = mix(low, high, c * 0.5 + 0.5);
        let p = k.a.xy + q * r;
        return Out(seen(p, floor_z + 0.6), p, q, vec4f(0.0, r, k.c.z, k.c.w), k.c.y, vec4f(off, other, k.b.w), vec2f(cos(k.c.x), sin(k.c.x)));
    }
    if what == 1u {
        let kind = kind_of(u32(m.b.x));
        // how far off it is, most of them far: the near are larger, faster and out of focus
        let far = mix(0.8, 4.6, pow(hash(i, 3u, 7u), 0.48));
        let size = mix(kind.size.x, kind.size.y, pow(hash(i, 2u, 7u), 1.7));
        let r = size * 3.0 / far * unit;
        // px a second of a window 1080 high for a metre a second, at arm's length
        let speed = kind.speed.x * pow(size, kind.speed.y) * 78.0 / far * (0.82 + 0.36 * hash(i, 4u, 7u));
        let room = m.a.zw + 80.0 * unit;
        let w1 = 0.7 + 1.3 * hash(i, 5u, 7u);
        let w2 = 1.9 + 1.4 * hash(i, 6u, 7u);
        let phase = 6.283 * hash(i, 9u, 7u);
        // A flake falls now a little faster and now slower, and never back
        let bob = kind.flutter * speed * 0.22 / w1 * sin(w1 * t + phase);
        let fallen = hash(i, 11u, 7u) * room.y + (speed * t + bob) * unit;
        // each time through it comes in at a place of its own
        let lap = floor(fallen / room.y);
        let y = fallen - lap * room.y;
        // when there are to be fewer, those that had come in fall out of sight, and no more of them come
        if f32(i) >= m.b.y && (lap - hash(i, 11u, 7u)) * room.y / (speed * unit) > m.b.z { return nothing(); }
        let column = hash(i, 100u + u32(lap) % 100000u, 11u) * room.x;
        let sway = kind.flutter * (13.0 / sqrt(far)) * (sin(w1 * t + phase) + 0.45 * sin(w2 * t + 2.1 * phase));
        let blown = kind.carry * gust_way(t, y / unit, m.c.z) / far * 1.6;
        let x = column + (sway + blown) * unit;
        let mid = m.a.xy - 40.0 * unit + vec2f(x - floor(x / room.x) * room.x, y);
        let turn = phase + (hash(i, 13u, 7u) - 0.5) * 2.4 * kind.tumble * 3.0 * t;
        let flat_seen = 1.0 - kind.tumble * (0.5 + 0.5 * cos(w2 * 0.8 * t + 1.3 * phase));
        // out of focus near, and thin far off
        let near = 1.0 - smoothstep(1.0, 1.7, far);
        let soft = mix(0.42, 0.9, near);
        var opaque = mix(mix(0.95, 0.55, smoothstep(1.6, 4.6, far)), 0.42, near);
        // what is newly come grows in over some seconds; what is on its way out goes faint before it is no longer
        // drawn
        if f32(i) >= m.b.w { opaque *= saturate((t - m.c.w) / 6.0); }
        if f32(i) >= m.b.y { opaque *= saturate((90.0 - (t - m.b.z)) / 8.0); }
        let p = mid + c * r * 1.7;
        var clip = seen(p, floor_z + (30.0 + 260.0 / far) * unit);
        clip.z = ground_depth(clip, floor_z) * clip.w;
        return Out(clip, p, c * 1.7, vec4f(1.0, r, soft, opaque), hash(i, 12u, 7u), vec4f(cos(turn), sin(turn), flat_seen, kind.shape), vec2f(f32(u32(m.b.x)), 0.0));
    }
    // the lift of the light and the grain of a film, over all the ground
    let p = m.a.xy + (c * 0.5 + 0.5) * m.a.zw;
    return Out(seen(p, floor_z + 0.7), p, c, vec4f(m.head.x, 0.0, 0.0, m.b.x), 0.0, vec4f(0.0), vec2f(1.0, 0.0));
}

// The ground as drawn, at px of the window.
fn ground_at(at: vec2f) -> vec3f {
    let size = vec2i(textureDimensions(under));
    return textureLoad(under, clamp(vec2i(at), vec2i(0), size - 1), 0).rgb;
}

// premultiplied by how much of the pixel it has
fn veil(colour: vec3f, a: f32) -> vec4f { return vec4f(colour * a, a); }

// How far a willow's blade is bent aside at `up`, and no other leaf's.
fn leaf_bend(up: f32, shape: u32) -> f32 {
    return select(0.0, 0.16 * up * up - 0.05, shape == 8u);
}

// How far outside a leaf's outline `p` is (y up, the tip at 1, the stalk below), about.
fn leaf(p: vec2f, shape: u32) -> f32 {
    let y = p.y;
    let x = abs(p.x);
    let stalk = max(abs(p.x - leaf_bend(y, shape)) - 0.045, max(y + 0.55, -1.3 - y));
    let inside = max(1.0 - y * y, 0.0);
    var d: f32;
    if shape == 4u {
        // maple: five pointed lobes round a middle a little under the leaf's, their rims toothed
        let v = vec2f(x, y + 0.08);
        let th = atan2(v.x, v.y);
        let top = pow(saturate(1.0 - abs(th) / 0.52), 1.4);
        let side = pow(saturate(1.0 - abs(th - 1.12) / 0.5), 1.4) * 0.86;
        let low = pow(saturate(1.0 - abs(th - 2.15) / 0.48), 1.4) * 0.5;
        let reach = 0.46 + 0.66 * max(top, max(side, low)) + 0.035 * sin(th * 26.0) - 0.2 * smoothstep(2.6, 3.14, th);
        d = length(v) - reach;
    } else if shape == 5u {
        // oak: long, with round lobes, wider above the middle
        let wide = 0.5 * sqrt(inside) * (1.0 + 0.34 * cos(y * 10.5 - 0.6)) * (0.9 + 0.18 * y);
        d = max(x - wide, abs(y) - 1.08);
    } else if shape == 6u {
        // birch: egg-shaped to a point, finely toothed
        let wide = 0.66 * pow(inside, 0.8) * (1.0 - 0.34 * y) + 0.028 * sin(y * 27.0) * inside;
        d = max(x - wide, abs(y) - 1.0);
    } else if shape == 7u {
        // ginkgo: a fan off its stalk, waved at the rim and split in the middle
        let v = vec2f(p.x, y + 0.7);
        let rr = length(v);
        let th = atan2(v.x, v.y);
        let reach = 1.55 + 0.07 * sin(th * 13.0) - 0.62 * exp(-th * th * 60.0) + 0.06 * th * th;
        d = max(rr - reach, (abs(th) - 1.16) * max(rr, 0.15));
    } else {
        // willow: a narrow blade, pointed at both ends, a little bent
        d = max(abs(p.x - leaf_bend(y, shape)) - 0.22 * pow(inside, 0.75), abs(y) - 1.15);
    }
    return min(d, stalk);
}

// How far `p` is from the line from `a` to `b`.
fn from_line(p: vec2f, a: vec2f, b: vec2f) -> f32 {
    let along = b - a;
    return length(p - a - along * saturate(dot(p - a, along) / dot(along, along)));
}

// How far outside a snow crystal, 1 long from its middle to a tip: six arms alike with side points that run
// along the neighbouring arms, and in some a wide six-cornered plate at the heart (the habits of Libbrecht's
// guide: stellar dendrites and plates). `w`: how thick its arms are; `own`, 0..1: which one it is, for no two are
// quite alike.
fn star(p: vec2f, w: f32, own: f32) -> f32 {
    let sixth = PI / 3.0;
    let a = atan2(p.y, p.x);
    let b = a - sixth * floor(a / sixth + 0.5);
    let q = length(p) * vec2f(cos(b), abs(sin(b)));
    let side = vec2f(0.5, 0.866);
    let first = 0.34 + 0.08 * fract(own * 5.0);
    let second = 0.62 + 0.1 * fract(own * 11.0);
    let arm = from_line(q, vec2f(0.0), vec2f(0.94, 0.0));
    let near = from_line(q, vec2f(first, 0.0), vec2f(first, 0.0) + side * (0.14 + 0.3 * fract(own * 7.0)));
    let far = from_line(q, vec2f(second, 0.0), vec2f(second, 0.0) + side * (0.08 + 0.22 * fract(own * 13.0)));
    // a hexagon with its corners toward the arms
    let heart = select(0.24, 0.5, own > 0.78);
    let plate = q.x * 0.866 + q.y * 0.5 - heart * 0.866;
    return min(min(arm, min(near, far)) - w, plate);
}

// The least of two distances, with a neck of `k` between them.
fn joined(a: f32, b: f32, k: f32) -> f32 {
    let h = saturate(0.5 + 0.5 * (b - a) / k);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// A place on a drop as it would lie on a round one: as far from the middle as it is from the rim (z, 1 on the
// rim), and which way (xy, for the light). The drop leans the way it goes, is longer than wide, pointed at its
// tail, never quite round, and while it takes another in the two have one outline with a short neck.
fn shape_of(f: Out, at: vec2f) -> vec3f {
    let c = f.lean.x;
    let s = f.lean.y;
    // (the lean is from straight down toward the right)
    var q = vec2f(at.x * c - at.y * s, at.x * s + at.y * c);
    q = vec2f(q.x * f.more.w, q.y / f.more.w);
    let above = saturate(-q.y);
    q.x *= 1.0 + f.look.z * above * above * 1.1;
    q.y *= 1.0 - 0.1 * f.look.z * above;
    // a standing drop is held unevenly
    q *= 1.0 + 0.05 * sin(3.0 * atan2(q.y, q.x) + 40.0 * f.seed) + 0.03 * sin(2.0 * atan2(q.y, q.x) + 17.0 * f.seed);
    let other = f.more.z;
    if other <= 0.0 { return vec3f(q, length(q)); }
    let first = length(q) - 1.0;
    let second_q = at - f.more.xy;
    let second = length(second_q) - other;
    let far = joined(first, second, 0.55 * other + 0.1) + 1.0;
    // between the two the ways cancel: the neck's ridge is flat
    let way = mix(second_q / max(length(second_q), 1e-3), q / max(length(q), 1e-3), saturate(0.5 + (second - first) * 1.5));
    return vec3f(way * max(far, 0.0), far);
}

@fragment fn fs_weather(f: Out) -> @location(0) vec4f {
    let what = u32(f.look.x);
    if what == 4u { return grain_over(textureLoad(under, vec2i(f.clip.xy), 0).rgb, f.clip.xy, u32(m.head.y), m.b.x); }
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
    if what == 1u || what == 5u {
        let kind = kind_of(u32(f.lean.x));
        // a leaf or petal comes on its own flat, with its face's way
        let plate = what == 5u;
        // turned, and seen more or less flat
        let turned = vec2f(f.q.x * f.more.x + f.q.y * f.more.y, -f.q.x * f.more.y + f.q.y * f.more.x);
        // a leaf turns over about its midrib, the others about their width
        let flat_way = select(vec2f(1.0, 1.0 / max(f.more.z, 0.25)), vec2f(1.0 / max(f.more.z, 0.25), 1.0), f.more.w > 3.5 && f.more.w < 8.5);
        let q = select(turned * flat_way, f.q, plate);
        let a = atan2(q.y, q.x);
        let r_px = f.look.y / step;
        var cover: f32;
        if f.more.w > 8.5 {
            // a mote: a soft speck of light that comes and goes
            let glint = 0.62 + 0.38 * sin(0.035 * (f.p.x * fract(f.seed * 13.0) + f.p.y) + 40.0 * f.seed);
            // a bright grain in a faint halo
            let out = length(f.q / 1.7);
            let halo = saturate(1.0 - out);
            let a = (0.35 * halo * halo + 0.75 * (1.0 - smoothstep(0.12, 0.42, out))) * glint * f.look.w;
            if a <= 0.004 { discard; }
            // more added than covered: it glows on the dark and is still seen on the light
            return vec4f(mix(kind.colour, kind.night, night) * a, 0.6 * a);
        }
        if f.more.w > 3.5 {
            let soft = max(f.look.z * 0.25, min(step / f.look.y / f.more.x, 0.5));
            cover = 1.0 - smoothstep(-soft, soft, leaf(vec2f(q.x, -q.y), u32(f.more.w + 0.5)));
        } else if f.more.w < 0.5 {
            // a crystal: six arms, blurred when near; too small to show them it is a pale speck
            let edge = max(f.look.z * 0.28, 0.75 / r_px);
            let arms = 1.0 - smoothstep(-edge, edge, star(q, max(0.08, 0.65 / r_px), f.seed));
            let speck = 0.75 * (1.0 - smoothstep(0.35, 1.0, length(q)));
            cover = mix(speck, arms, saturate((r_px - 2.0) / 2.5));
        } else if f.more.w > 2.5 {
            // wide toward its free end, with a notch in it
            let width = 0.64 + 0.2 * q.y;
            let notch = 0.3 * saturate(1.0 - abs(q.x) * 3.5) * smoothstep(0.4, 1.0, q.y);
            let soft = max(f.look.z * 0.4, min(step / f.look.y / f.more.x, 0.7));
            cover = 1.0 - smoothstep(1.0 - soft, 1.0 + 0.6 * soft, length(vec2f(q.x / width, q.y)) + notch);
        } else {
            let ragged = select(0.06, 1.0, f.more.w < 1.5);
            let rim = 1.0 + ragged * (0.17 * sin(2.0 * a + 40.0 * f.seed) + 0.11 * sin(3.0 * a + 71.0 * f.seed) + 0.08 * sin(5.0 * a + 17.0 * f.seed));
            // the near ones are out of focus, the others only just sharp (a pellet's edge is hard)
            let soft = max(f.look.z * select(0.5, 1.0, f.more.w < 1.5), min(step / f.look.y, 0.7));
            cover = 1.0 - smoothstep(1.0 - soft, 1.0 + 0.6 * soft, length(q) / rim);
        }
        if cover <= 0.0 { discard; }
        // a small ball of ice: the side to the light is a little brighter
        var n = normalize(vec3f(f.q * 0.6, 1.0));
        // (the face toward the eye, which may be its underside)
        if plate { n = vec3f(f.p, f.more.y) * select(1.0, -1.0, f.more.y < 0.0); }
        let lit = saturate(dot(n, l));
        var shade = 0.88 + 0.12 * lit;
        if plate { shade = 0.62 + 0.46 * lit; }
        // a pellet is glassy: darker away from the light, with a glint
        if f.more.w > 1.5 && f.more.w < 2.5 { shade = 0.72 + 0.25 * saturate(dot(n, l)) + 0.5 * pow(saturate(dot(n, normalize(l + v))), 12.0); }
        var c = mix(kind.colour, kind.night, night) * tone * shade;
        // a leaf has its own share of autumn, a midrib and veins off it
        if f.more.w > 3.5 {
            let age = smoothstep(0.1, 0.9, fract(f.seed * 7.31));
            var own = mix(mix(kind.colour, kind.night, saturate(age * 2.0)), kind.late, saturate(age * 2.0 - 1.0));
            own *= mix(vec3f(1.0), vec3f(0.6, 0.66, 0.82), night) * (0.9 + 0.2 * fract(f.seed * 23.0));
            let up = -q.y;
            let rib = abs(q.x - leaf_bend(up, u32(f.more.w + 0.5)));
            let line = max(0.022, 0.6 * step / f.look.y);
            let vein = abs(fract((up - 1.1 * rib) * 3.2) - 0.5);
            var marked = max(1.0 - smoothstep(line, 2.0 * line, rib), 0.5 * (1.0 - smoothstep(0.03, 0.14, vein)) * smoothstep(0.02, 0.1, rib));
            // a ginkgo has no midrib: its veins spread from the stalk
            if u32(f.more.w + 0.5) == 7u { marked = 0.45 * (1.0 - smoothstep(0.06, 0.2, abs(fract(atan2(q.x, up + 0.7) * 5.5) - 0.5))) * smoothstep(0.25, 0.7, length(vec2f(q.x, up + 0.7))); }
            // lighter on the side the light comes from, and darker as it turns its edge to it
            c = own * tone * (0.6 + 0.52 * lit) * (0.84 + 0.16 * f.more.z) * (1.0 - 0.2 * marked) * (1.0 + 0.07 * sign(q.x) * sign(l.x));
            // underneath it is paler and duller
            if f.more.y < 0.0 { c = mix(c, vec3f(luma(c)), 0.28) * 1.08; }
        } else if f.more.w > 2.5 { c *= mix(vec3f(1.0, 1.0, 1.0), vec3f(0.96, 0.86, 0.9), saturate(q.y * 0.5 + 0.5)) * (0.94 + 0.08 * fract(f.seed * 9.0)); }
        return veil(c, cover * f.look.w);
    }
    let px = f.clip.xy;
    if what == 2u {
        // the wet left behind a drop: a thin roll of water that bends the ground across it, and as it ages grows
        // thin and breaks into beads (the film is unstable: Thiele and others 2002)
        let age = f.q.y;
        let along = f.p.y / max(f.look.y, 1e-3);
        let beads = 0.5 + 0.5 * cos(along * 1.9 + 40.0 * f.seed + 1.3 * sin(along * 0.73 + 9.0 * f.seed));
        let wide = (1.0 - 0.5 * age) * (1.0 - smoothstep(0.03, 0.5, age) * (1.0 - beads * beads) * 1.15);
        let x = f.q.x / max(wide, 1e-3);
        if wide <= 0.05 || abs(x) >= 1.0 { discard; }
        let there = (1.0 - x * x) * (1.0 - smoothstep(0.55, 1.0, age));
        var c = ground_at(px - vec2f(x * f.look.y * wide / step * 2.2, 0.0));
        c = c * (1.0 - 0.08 - 0.16 * smoothstep(0.35, 1.0, abs(x))) + tone * 0.11 * saturate(-x * sign(l.x));
        return veil(c, smoothstep(0.0, 0.3, there));
    }
    // a drop: a cap of water on the glass
    let r_px = f.look.y / step;
    let foot = shape_of(f, f.q).z;
    // (seen from the side, its top lies elsewhere than its foot)
    let tall = 0.62;
    let lift_by = v.xy / max(v.z, 0.25) * tall * sqrt(max(1.0 - foot * foot, 0.0));
    let shaped = shape_of(f, f.q - lift_by);
    let q = shaped.xy;
    let rr = shaped.z;
    let cover = saturate((1.0 - rr) * r_px + 0.5);
    // what it keeps of the sun from the glass under it, away from the light
    let thrown = l.xy / max(l.z, 0.3) * tall * 0.42;
    let shadow = 0.2 * (1.0 - smoothstep(0.75, 1.2, shape_of(f, f.q - lift_by + thrown).z)) * (1.0 - cover);
    if cover <= 0.0 {
        if shadow <= 0.003 { discard; }
        return vec4f(0.0, 0.0, 0.0, shadow * f.look.w);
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
    // (one that dries away is thinner and thinner)
    return vec4f(c * cover, a) * f.look.w;
}
