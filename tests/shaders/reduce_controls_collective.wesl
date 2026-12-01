public import fisher::compute_config::WORKGROUP_SIZE;
import fisher::compute_config::WorkgroupContext;
import fisher::math::reduction::workgroup::{reduce_max_u32, reduce_sum_u32};

@group(0) @binding(0) var<storage, read_write> values: array<u32>;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext) {
    // Check that WGSL uniformity analysis accepts a reduction result as the
    // condition for calling another collective: all lanes take the same branch.
    let value = values[ctx.index];
    var total = 0u;
    if reduce_max_u32(value, ctx) > 0u {
        total = reduce_sum_u32(value, ctx);
    }
    values[ctx.index] = total;
}
