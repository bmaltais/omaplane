// Many copies of a shape (behind rich.wgsl): each from its place (thing.kind.Place), and the shadow that the
// model and they throw from its sun, as the sun sees them.

// which body and block, as `body_of` and `slot_of` read them: an instance number is the copy's own here
var<immediate> whose: u32;

struct Placed { @location(5) at: vec4f, @location(6) turn: vec4f, @location(7) tint: vec4f, @location(8) other: vec4f }
fn turned_by(v: vec3f, turn: vec4f) -> vec3f { return vec3f(v.x * turn.x - v.y * turn.y, v.x * turn.y + v.y * turn.x, v.z); }

@vertex fn vs_copy(@location(0) pos: vec3f, @location(1) normal: vec3f, @location(2) colour: vec3f, @location(3) material: f32, @location(4) skin: vec3f, @builtin(vertex_index) v: u32, i: Placed) -> Rv {
    let s = slot_of(whose);
    let k = coats[v];
    // taller than wide by turn.z: a face's way leans the other way
    let tall = max(i.turn.z, 0.05);
    // the tint goes over to the other by the share numbered turn.w, each copy in its own time
    let tint = mix(i.tint.rgb, i.other.rgb, saturate(share(s, u32(i.turn.w)) * 1.6 - i.other.w));
    // what settles lies on what looks up
    let white = slots[s].rich.lying.y * smoothstep(0.05, 0.7, normal.z) * 0.8;
    let now = settled(s, turned_colour(s, k, colour) * tint, stuff_of(material), k.hold, white);
    let own = i.at.xyz + turned_by(moved(s, k, pos) * vec3f(1.0, 1.0, tall), i.turn) * i.at.w;
    var out = rich_vertex(own, turned_by(normal * vec3f(1.0, 1.0, 1.0 / tall), i.turn), now[0], now[1], skin, whose);
    out.tint = tint;
    return out;
}
@fragment fn fs_copy(f: Rv) -> @location(0) vec4f { return rich_colour(f, normalize(f.normal)); }

// ---- what the sun sees: the depth of what is nearest to it, the greater the nearer ----
fn to_sun(s: u32, p: vec3f) -> vec3f {
    let r = slots[s].rich;
    return vec3f(dot(r.cast_x.xyz, p) + r.cast_x.w, dot(r.cast_y.xyz, p) + r.cast_y.w, dot(r.cast_z.xyz, p) + r.cast_z.w);
}
@vertex fn vs_shade(@location(0) at: vec3f, @builtin(vertex_index) v: u32, @builtin(instance_index) id: u32) -> @builtin(position) vec4f {
    let s = slot_of(whose);
    var pos = at;
    if (id & FITTED) != 0u { pos = swung(s, at); }
    return vec4f(to_sun(s, moved(s, coats[v], pos)), 1.0);
}
// the sun sees no colour: the place and the turn are all it is given
@vertex fn vs_shade_copy(@location(0) pos: vec3f, @location(5) at: vec4f, @location(6) turn: vec4f, @builtin(vertex_index) v: u32) -> @builtin(position) vec4f {
    let s = slot_of(whose);
    return vec4f(to_sun(s, at.xyz + turned_by(moved(s, coats[v], pos) * vec3f(1.0, 1.0, max(turn.z, 0.05)), turn) * at.w), 1.0);
}
@fragment fn fs_shade() {}
