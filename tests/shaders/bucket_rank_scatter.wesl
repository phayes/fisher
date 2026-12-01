public import fisher::compute_config::WORKGROUP_SIZE;
import fisher::compute_config::WorkgroupContext;
import fisher::compute::workgroup::sort::bucket_rank_16;

@group(0) @binding(0) var<storage, read> keys: array<u32>;
@group(0) @binding(1) var<storage, read> digit_offsets: array<u32, 16>;
@group(0) @binding(2) var<storage, read_write> sorted: array<u32>;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext) {
    // Lanes past the end of `keys` pass digit `16`, which ranks after every digit.
    let in_range = ctx.index < arrayLength(&keys);
    var key = 0u;
    var digit = 16u;
    if in_range {
        key = keys[ctx.index];
        digit = key & 15u;
    }
    // Every lane calls `bucket_rank_16`; only lanes with a key write one.
    let placed = bucket_rank_16(digit, ctx);
    if in_range {
        sorted[digit_offsets[digit] + placed.rank] = key;
    }
}
