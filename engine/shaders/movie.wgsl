// The movie drawing: light that bounces between things. A lit face looks round in the map (movie_map.wgsl) for
// what stands above its own horizon, and gets that light in place of a share of what it had of the room. From
// the reference's `height_gi` and `height_ray` (issue 8), with no noise: the far looks read the map's smaller
// levels, so that the picture depends on the world alone and nothing crawls when the camera moves.
@group(0) @binding(17) var top_map: texture_2d<f32>;

// while the map itself is drawn: no bounce and no lamp goes into it
var<private> mapping: bool = false;

const WAYS = 6;
const LOOKS = 6;
const LIGHT = 0.6;
const COLOUR = 3.0;
// The spill, which is a choice and not physics: the desk's marks and pictures lie flat, so that hardly any of
// their light would reach what is beside them. They are taken to glow a little: a strong colour tints the faces
// round it, and at night a picture brighter than the desk lights them.
const SPILL = 2.4;
const SHINE = 0.5;

fn top_at(q: vec2f, far: f32) -> vec4f {
    let lod = max(log2(far / movie.k.x), 0.0);
    return textureSampleLevel(top_map, shade_lin, (q - movie.area.xy) / movie.area.zw, lod);
}
// the map holds the tops: met well below its top, what is met is its side, which is dimmer
fn side(below: f32) -> f32 { return mix(1.0, 0.6, smoothstep(2.0, 14.0, below)); }
// How far under the top of what stands there a place is. The map's finest level: a coarser one is a mean of
// heights, whose outline is saw-toothed
fn mirror_in(at: vec3f) -> f32 { return top_at(at.xy, 0.0).a - at.z; }
fn horizon(a: f32, b: f32, e: f32) -> f32 { let c = cos(e); return a * (0.5 * e + 0.25 * sin(2.0 * e)) - 0.5 * b * c * c; }

// c: the face's linear colour as it is lit; albedo: in sRGB; n and p in sheet s
fn movie_over(c: vec3f, albedo: vec3f, s: u32, p: vec3f, n_in: vec3f) -> vec3f {
    let me = surfs[s];
    // a metal only mirrors; what lies over everything is in no bounce
    if mapping || brush.gain > 0.0 || g.pile.y > 0.5 || me.p.y > 0.5 { return c; }
    let q = me.origin.xyz + rot(p, me.origin.w);
    let n = rot(n_in, me.origin.w);
    // under something that floats the map holds only its top: left as it is, softly at its edge
    let under = select(0.0, smoothstep(12.0, 20.0, top_at(q.xy, 0.0).a - q.z), n.z > 0.6);
    if under >= 1.0 { return c; }
    // (a wall looks from a little way out, past its own foot)
    let start = q + n * (0.6 + 3.4 * (1.0 - abs(n.z)));
    var bounce = vec3f(0.0);
    var share = 0.0;
    // nothing within reach stands higher than the face: nothing to gather
    var above = false;
    if n.z > 0.99 {
        for (var i = 0; i < 4; i++) {
            let off = vec2f(f32(i & 1), f32(i >> 1)) * 96.0 - 48.0;
            above = above || top_at(q.xy + off, 96.0).a > q.z + 0.05;
        }
        above = above || top_at(q.xy, 8.0).a > q.z + 0.05;
    } else {
        above = true;
    }
    if above {
        for (var k = 0; k < WAYS; k++) {
            let phi = (f32(k) + 0.5) * (2.0 * PI / f32(WAYS));
            let d = vec2f(cos(phi), sin(phi));
            let a = dot(n.xy, d);
            let b = n.z;
            var lo = atan2(-a, max(b, 1e-3));
            if b < 0.0 { lo = select(0.5 * PI, -0.5 * PI, a > 0.0); }
            var cur = clamp(lo, -0.5 * PI, 0.5 * PI);
            var r = 2.5;
            for (var i = 0; i < LOOKS; i++) {
                let at = top_at(start.xy + d * r, r * 0.5);
                let up = at.a - start.z;
                let el = atan2(up, r);
                if el > cur {
                    let w = max(horizon(a, b, el) - horizon(a, b, cur), 0.0);
                    bounce += at.rgb * (side(up) * w);
                    share += w;
                    cur = el;
                }
                r *= 2.05;
            }
        }
        bounce *= 2.0 / f32(WAYS);
        share *= 2.0 / f32(WAYS);
    }
    let night = g.viewport.z > 0.5;
    // Light: walls only, so that the shade round a thing on flat ground stays; what a plain face half in shade
    // beside it would send is taken, so that white by white stays. Colour: how the hue seen differs from a plain face's, more of it than of the light,
    // so that orange tints what is beside it
    let plain = unsrgb(token(10u).rgb);
    let hue = plain / max(dot(plain, LUMA), 0.02);
    // (`luma` is of an sRGB colour; these are linear)
    let level = dot(bounce, LUMA);
    var change = (vec3f(max(level - share * dot(plain, LUMA) * movie.k.z, -0.04) * LIGHT * saturate(1.0 - n.z)) + (bounce - hue * level) * COLOUR) * movie.k.y;
    let own = unsrgb(albedo);
    change *= own + select(0.0, 0.04, night);
    // each ring twice as far as the one before, read from a level as coarse as it is wide
    var spill = vec3f(0.0);
    var r_s = 5.0;
    var w_s = 0.34;
    for (var i = 0; i < 5; i++) {
        let turn = 0.6 + f32(i) * 0.7;
        let e = vec2f(cos(turn), sin(turn)) * r_s;
        let seen = 0.25 * (top_at(q.xy + e, r_s) + top_at(q.xy - e, r_s) + top_at(q.xy + e.yx * vec2f(-1.0, 1.0), r_s) + top_at(q.xy + e.yx * vec2f(1.0, -1.0), r_s)).rgb;
        // only a strong colour glows, a grey does not: by day it tints, at night it is light of its own colour
        let most = max(seen.r, max(seen.g, seen.b));
        let strong = smoothstep(select(0.05, 0.15, night), select(0.25, 0.6, night), 1.0 - min(seen.r, min(seen.g, seen.b)) / max(most, 0.001));
        let glow = select(seen - hue * dot(seen, LUMA), seen, night) * strong;
        spill += w_s * (glow * select(SPILL * 1.4, SPILL, night) + max(seen - plain, vec3f(0.0)) * SHINE);
        r_s *= 2.2;
        w_s *= 0.72;
    }
    // by day a face with a strong colour of its own takes none: a coloured mat would light itself. At night it
    // may, as a lamp does
    spill *= 1.0 - smoothstep(0.15, 0.4, 1.0 - min(own.r, min(own.g, own.b)) / max(max(own.r, max(own.g, own.b)), 0.02)) * select(1.0, 0.0, night);
    change += spill * movie.k.y * (own + select(0.0, 0.09, night));
    // light added counts less the nearer the face is to white; what still passes white is cut with the rest
    var out = max(c + select(change, change * saturate(1.15 - c), change > vec3f(0.0)), c * 0.45);
    // one mirror ray for faces that see sideways: the hue of what stands there, in the gloss (it only takes
    // colour away, so nothing washes out, and a white thing mirrored leaves a white face as it was). A rough
    // face has no mirror image
    let v = g.eye.xyz;
    let way = reflect(-v, n);
    let polish = 1.0 - smoothstep(0.6, 0.85, face_rough);
    if above && way.z < 0.9 && polish > 0.0 {
        var t = 1.5;
        var short = 0.0;
        for (var i = 0; i < 24; i++) {
            if mirror_in(start + way * t) > 0.3 {
                // where it goes in, between the last look outside and this one: taken at the look itself, the
                // shape of what stands there was drawn again for each look, in stripes
                for (var j = 0; j < 4; j++) {
                    let mid = 0.5 * (short + t);
                    if mirror_in(start + way * mid) > 0.3 { t = mid; } else { short = mid; }
                }
                // taken a little past there, so that it follows the place without a jump (and at the foot of a
                // wall no nearer than the first look). Little of it met: the ray only clips an edge
                let past = max(t * 1.18, 1.5);
                let at = start + way * past;
                let in_it = mirror_in(at);
                let gloss = polish * movie.k.w * (0.3 + 0.6 * pow(1.0 - saturate(dot(n, v)), 3.0)) * saturate(in_it / 3.0) * (1.0 - past / 90.0);
                let seen = clamp(top_at(at.xy, 0.0).rgb * side(in_it) / max(dot(unsrgb(token(10u).rgb), LUMA), 0.02), vec3f(0.0), vec3f(1.0));
                out = mix(out, out * seen, saturate(gloss));
                break;
            }
            short = t;
            t *= 1.18;
        }
    }
    return mix(max(out, vec3f(0.0)), c, under);
}
