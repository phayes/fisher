public import fisher::compute_config::WORKGROUP_SIZE;
import fisher::compute_config::WorkgroupContext;
import fisher::compute::workgroup::scan::exclusive_scan_sum_u32;

@group(0) @binding(0) var<storage, read> counts: array<u32>;
@group(0) @binding(1) var<storage, read_write> offsets: array<u32>;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext) {
    // Lanes with no count pass zero so they contribute nothing to the sum.
    let in_range = ctx.index < arrayLength(&counts);
    var count = 0u;
    if in_range {
        count = counts[ctx.index];
    }
    // All lanes must call the scan, including those that skip the buffer accesses.
    let offset = exclusive_scan_sum_u32(count, ctx);
    if in_range {
        offsets[ctx.index] = offset;
    }
}
