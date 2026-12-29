// Many copies of a shape (behind rich.wgsl): each from its place (thing.kind.Place), and the shadow that the
// model and they throw from its sun, as the sun sees them.

// which body and block, as `body_of` and `slot_of` read them: an instance number is the copy's own here
var<immediate> whose: u32;

struct Placed { @location(5) at: vec4f, @location(6) turn: vec4f, @location(7) tint: vec4f }
fn turned_by(v: vec3f, turn: vec4f) -> vec3f { return vec3f(v.x * turn.x - v.y * turn.y, v.x * turn.y + v.y * turn.x, v.z); }

@vertex fn vs_copy(@location(0) pos: vec3f, @location(1) normal: vec3f, @location(2) colour: vec3f, @location(3) material: f32, @location(4) skin: vec3f, i: Placed) -> Rv {
    // taller than wide by turn.z: a face's way leans the other way
    let tall = max(i.turn.z, 0.05);
    var out = rich_vertex(i.at.xyz + turned_by(pos * vec3f(1.0, 1.0, tall), i.turn) * i.at.w, turned_by(normal * vec3f(1.0, 1.0, 1.0 / tall), i.turn), colour, material, skin, whose);
    out.colour = colour * i.tint.rgb;
    out.tint = i.tint.rgb;
    return out;
}
@fragment fn fs_copy(f: Rv) -> @location(0) vec4f { return rich_colour(f, normalize(f.normal)); }

// ---- what the sun sees: the depth of what is nearest to it, the greater the nearer ----
fn to_sun(s: u32, p: vec3f) -> vec3f {
    let r = slots[s].rich;
    return vec3f(dot(r.cast_x.xyz, p) + r.cast_x.w, dot(r.cast_y.xyz, p) + r.cast_y.w, dot(r.cast_z.xyz, p) + r.cast_z.w);
}
@vertex fn vs_shade(@location(0) pos: vec3f) -> @builtin(position) vec4f { return vec4f(to_sun(slot_of(whose), pos), 1.0); }
// the sun sees no colour: the place and the turn are all it is given
@vertex fn vs_shade_copy(@location(0) pos: vec3f, @location(5) at: vec4f, @location(6) turn: vec4f) -> @builtin(position) vec4f {
    return vec4f(to_sun(slot_of(whose), at.xyz + turned_by(pos * vec3f(1.0, 1.0, max(turn.z, 0.05)), turn) * at.w), 1.0);
}
@fragment fn fs_shade() {}
