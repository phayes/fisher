@group(0) @binding(0) var<storage, read_write> out: vec4f;
fn data() -> array<f32, 32> { return array<f32, 32>(2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0); }
struct S { count: u32, mean: f32 }
fn push(s: S, v: f32) -> S { let c = s.count + 1u; return S(c, s.mean + (v - s.mean) / f32(c)); }
fn over(s0: S, start: u32, end: u32) -> S { var local = data(); var r = s0; for (var i = start; i < end; i++) { r = push(r, local[i]); } return r; }
@compute @workgroup_size(1) fn main() {
    let a = over(S(0u, f32(0.0)), 0u, 3u);
    let b = over(S(0u, f32(0.0)), 3u, 6u);
    let m = over(S(6u, a.mean + (b.mean - a.mean) * (f32(b.count) / f32(a.count + b.count))), 6u, 8u).mean;
    out = vec4f(m, 0.0, 0.0, 0.0);
}
