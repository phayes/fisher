const N: u32 = 31u;

var<workgroup> pairs: array<vec2<u32>, N>;

@group(0) @binding(0) var<storage, read_write> out: array<vec2<u32>, N>;

// Lane 0 moves to the last slot; every other lane moves down one slot.
@compute @workgroup_size(N)
fn main(@builtin(local_invocation_index) position: u32) {
    let destination = select(position - 1u, N - 1u, position == 0u);
    pairs[destination] = vec2u(100u + position, position);
    workgroupBarrier();
    out[position] = pairs[position];
}
