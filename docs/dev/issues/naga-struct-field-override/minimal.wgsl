@id(0) override W: u32 = 4u;
struct Pair { a: u32, b: f32 }
@group(0) @binding(0) var<storage, read_write> out: array<u32, 1>;

fn near(x: f32, y: f32) -> bool {
    return abs(x - y) < 0.5;
}

fn matches(actual: Pair) -> bool {
    let want = Pair(5u, 1.0);
    return near(actual.b, want.b);
}

@compute @workgroup_size(1)
fn main() {
    out[0] = u32(matches(Pair(W, 1.0)));
}
