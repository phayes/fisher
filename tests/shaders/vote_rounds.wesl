public import nibe_gpu::workgroup::WORKGROUP_SIZE;
import nibe_gpu::workgroup::WorkgroupContext;
import nibe_gpu::collectives::vote::all_true;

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
