public import taadle::compute_config::{WORKGROUP_SIZE_X, WORKGROUP_SIZE_Y, WORKGROUP_SIZE_Z};
import taadle::compute_config::{WORKGROUP_SIZE, require_dimensional_config};

var<workgroup> scratch: array<u32, WORKGROUP_SIZE>;

@compute @workgroup_size(WORKGROUP_SIZE_X, WORKGROUP_SIZE_Y, WORKGROUP_SIZE_Z)
fn main(@builtin(local_invocation_index) lane: u32) {
    require_dimensional_config();
    scratch[lane] = lane;
}
