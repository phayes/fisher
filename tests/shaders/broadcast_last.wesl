public import nibe::workgroup::WORKGROUP_SIZE;
import nibe::workgroup::WorkgroupContext;
import nibe::collectives::broadcast::broadcast_u32;

@group(0) @binding(0) var<storage, read_write> values: array<u32>;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext) {
    let last = broadcast_u32(values[ctx.index], WORKGROUP_SIZE - 1u, ctx);
    values[ctx.index] = last;
}
