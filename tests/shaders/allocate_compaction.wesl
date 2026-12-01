public import fisher::compute_config::WORKGROUP_SIZE;
import fisher::compute_config::WorkgroupContext;
import fisher::compute::workgroup::allocate::allocate_ranges;

@group(0) @binding(0) var<storage, read> input: array<u32>;
@group(0) @binding(1) var<storage, read_write> output: array<u32>;
@group(0) @binding(2) var<storage, read_write> kept: u32;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext) {
    // Lanes past the end of `input` still call `allocate_ranges`, asking for zero slots.
    var value = 0u;
    if ctx.index < arrayLength(&input) {
        value = input[ctx.index];
    }
    let keep = value != 0u;
    let range = allocate_ranges(select(0u, 1u, keep), ctx);
    if keep && range.offset < arrayLength(&output) {
        output[range.offset] = value;
    }
    if ctx.index == 0u {
        kept = range.total;
    }
}
