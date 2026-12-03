import nibe_gpu::math::interpolation::smootherstep_f32;

@group(0) @binding(0) var<storage, read_write> values: array<f32>;

@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= arrayLength(&values) {
        return;
    }
    values[id.x] = smootherstep_f32(0.0, 1.0, values[id.x]);
}
