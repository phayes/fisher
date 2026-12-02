public import tadle::compute_config::WORKGROUP_SIZE;
import tadle::compute_config::WorkgroupContext;
import tadle::compute::workgroup::vote::all_true;

@group(0) @binding(0) var<storage, read_write> values: array<u32>;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext) {
    var value = values[ctx.index];
    var rounds = 0u;
    loop {
        if all_true(value == 0u, ctx) {
            break;
        }
        value >>= 1u;
        rounds += 1u;
    }
    values[ctx.index] = rounds;
}
