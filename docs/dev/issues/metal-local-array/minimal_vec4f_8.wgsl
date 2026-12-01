@group(0) @binding(0) var<storage, read_write> out: vec4f;
fn data() -> array<vec4f, 8> { return array<vec4f, 8>(vec4f(2.0, -2.0, 101.0, 1.0), vec4f(4.0, -4.0, 102.0, 5.0), vec4f(4.0, -4.0, 102.0, 5.0), vec4f(4.0, -4.0, 102.0, 5.0), vec4f(5.0, -5.0, 102.5, 7.0), vec4f(5.0, -5.0, 102.5, 7.0), vec4f(7.0, -7.0, 103.5, 11.0), vec4f(9.0, -9.0, 104.5, 15.0)); }
struct S { count: u32, mean: vec4f }
fn push(s: S, v: vec4f) -> S { let c = s.count + 1u; return S(c, s.mean + (v - s.mean) / f32(c)); }
fn over(s0: S, start: u32, end: u32) -> S { var local = data(); var r = s0; for (var i = start; i < end; i++) { r = push(r, local[i]); } return r; }
@compute @workgroup_size(1) fn main() {
    let a = over(S(0u, vec4f(0.0)), 0u, 3u);
    let b = over(S(0u, vec4f(0.0)), 3u, 6u);
    let m = over(S(6u, a.mean + (b.mean - a.mean) * (f32(b.count) / f32(a.count + b.count))), 6u, 8u).mean;
    out = vec4f(m);
}
