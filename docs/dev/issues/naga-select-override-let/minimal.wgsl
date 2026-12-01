// Fails in Naga 30.0.2 when `process_overrides` specializes `W` (any value):
//   Function [0] 'f' is invalid: Expression [N] can't be introduced - it's already in scope
// Parsing and validation before specialization succeed.

@id(0) override W: u32 = 4u;

@group(0) @binding(0) var<storage, read_write> out: array<u32, 8>;

fn f() -> bool {
    // A `let` bound to an override expression...
    let evens = (W + 1u) / 2u;
    // ...chosen by a `select` whose condition is a constant `false`.
    let one_bin = 15u == 0u;
    return out[2] == select(evens, 0u, one_bin);
}

@compute @workgroup_size(1)
fn main() {
    out[0] = u32(f());
}
