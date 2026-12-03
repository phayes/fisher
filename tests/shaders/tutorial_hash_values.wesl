import nibe_gpu::hash::float::hash_to_unit_f32;
import nibe_gpu::hash::integer::pcg_u32;

@group(0) @binding(0) var<storage, read_write> values: array<f32>;

@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= arrayLength(&values) {
        return;
    }
    // Scramble the index, then turn the bits into a value in [0, 1).
    values[id.x] = hash_to_unit_f32(pcg_u32(id.x));
}
