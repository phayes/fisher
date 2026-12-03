public import nibe_gpu::workgroup::WORKGROUP_SIZE;
import nibe_gpu::workgroup::WorkgroupContext;
import nibe_gpu::collectives::segmented::segmented_reduce_sum_f32;

@group(0) @binding(0) var<storage, read> entry_rows: array<u32>;
@group(0) @binding(1) var<storage, read> entries: array<f32>;
@group(0) @binding(2) var<storage, read_write> row_sums: array<f32>;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext) {
    let e = ctx.index;
    let in_range = e < arrayLength(&entries);
    // Lanes past the end pass zero and start their own segments.
    var value = 0.0;
    var starts_row = true;
    if in_range {
        value = entries[e];
        starts_row = e == 0u || entry_rows[e] != entry_rows[e - 1u];
    }
    // All lanes must call, including those past the end.
    let row_sum = segmented_reduce_sum_f32(value, starts_row, ctx);
    if in_range && starts_row {
        row_sums[entry_rows[e]] = row_sum;
    }
}
