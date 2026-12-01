public import fisher::compute_config::WORKGROUP_SIZE;
import fisher::compute_config::WorkgroupContext;
import fisher::compute::workgroup::histogram::histogram_16;

@group(0) @binding(0) var<storage, read> keys: array<u32>;
@group(0) @binding(1) var<storage, read_write> counts: array<u32, 16>;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext) {
    // Lanes past the end of `keys` pass bin `16`, which is not counted.
    var digit = 16u;
    if ctx.index < arrayLength(&keys) {
        digit = keys[ctx.index] & 15u;
    }
    // Each lane asks about one bin per call. Workgroups smaller than 16 lanes
    // call again for the remaining bins; every lane runs the same rounds.
    for (var first = 0u; first < 16u; first += WORKGROUP_SIZE) {
        let bin = first + ctx.index;
        let range = histogram_16(digit, bin, ctx);
        if bin < 16u {
            counts[bin] = range.count;
        }
    }
}
