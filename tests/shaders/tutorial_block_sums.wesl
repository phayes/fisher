public import nibe::compute_config::WORKGROUP_SIZE;
import nibe::compute_config::WorkgroupContext;
import nibe::math::reduction::workgroup::reduce_sum_f32;

@group(0) @binding(0) var<storage, read> values: array<f32>;
@group(0) @binding(1) var<storage, read_write> block_sums: array<f32>;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext, @builtin(workgroup_id) group: vec3u) {
    let i = group.x * WORKGROUP_SIZE + ctx.index;

    // Lanes past the end add zero instead of returning early.
    var value = 0.0;
    if i < arrayLength(&values) {
        value = values[i];
    }

    let sum = reduce_sum_f32(value, ctx);
    if ctx.index == 0u {
        block_sums[group.x] = sum;
    }
}
