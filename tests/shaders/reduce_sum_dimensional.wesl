public import nibe_gpu::workgroup::{WORKGROUP_SIZE_X, WORKGROUP_SIZE_Y, WORKGROUP_SIZE_Z};
import nibe_gpu::workgroup::WorkgroupContext;
import nibe_gpu::collectives::reduce::reduce_sum_u32;

@group(0) @binding(0) var<storage, read_write> sums: array<u32>;

@compute @workgroup_size(WORKGROUP_SIZE_X, WORKGROUP_SIZE_Y, WORKGROUP_SIZE_Z)
fn main(ctx: WorkgroupContext) {
    // Flattened lane indices work for any workgroup shape.
    sums[ctx.index] = reduce_sum_u32(ctx.index, ctx);
}
