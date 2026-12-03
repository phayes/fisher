import nibe_gpu::rand::pcg::{pcg32_from_seed_stream, pcg32_next_range_f32};

@group(0) @binding(0) var<storage, read_write> points: array<vec2f>;

const POINTS_PER_INVOCATION: u32 = 4u;
const SEED: u32 = 1234u;

@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) id: vec3u) {
    // One generator per invocation. The stream keeps the sequences independent.
    var rng = pcg32_from_seed_stream(vec2u(SEED, 0u), vec2u(id.x, 0u));
    for (var i = 0u; i < POINTS_PER_INVOCATION; i++) {
        let slot = id.x * POINTS_PER_INVOCATION + i;
        if slot >= arrayLength(&points) {
            return;
        }
        let x = pcg32_next_range_f32(&rng, -1.0, 1.0);
        let y = pcg32_next_range_f32(&rng, -1.0, 1.0);
        points[slot] = vec2f(x, y);
    }
}
