public import fisher::compute_config::{WORKGROUP_SIZE_X, WORKGROUP_SIZE_Y, WORKGROUP_SIZE_Z};
import fisher::math::reduction::workgroup::reduce_sum_u32;

@group(0) @binding(0) var<storage, read_write> sums: array<u32>;

@compute @workgroup_size(WORKGROUP_SIZE_X, WORKGROUP_SIZE_Y, WORKGROUP_SIZE_Z)
fn main(@builtin(local_invocation_index) lane: u32) {
    // Flattened lane indices work for any workgroup shape.
    sums[lane] = reduce_sum_u32(lane, lane);
}
