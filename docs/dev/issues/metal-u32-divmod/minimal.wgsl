// Smallest WGSL reproduction of the Metal u32 division defect.
//
// Bind a storage buffer of 16 u32 at binding 0 with inp[0] = 1, and a storage
// buffer of 64 u32 at binding 1. Dispatch one workgroup.
// Expected out[0] = 4294967291. On an affected Mac it is 4294967294.
@group(0) @binding(0) var<storage, read> inp: array<u32, 16>;
@group(0) @binding(1) var<storage, read_write> out: array<u32, 64>;

@compute @workgroup_size(1)
fn main() {
    let d = inp[0];
    out[0] = 4294967291u / d;
}
