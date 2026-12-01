public import fisher::compute_config::WORKGROUP_SIZE;
import fisher::compute_config::WorkgroupContext;
import fisher::compute::workgroup::histogram::{
    histogram_256_add,
    histogram_256_begin,
    histogram_256_finish,
    histogram_256_read,
};

@group(0) @binding(0) var<storage, read> edges: array<vec2<u32>>;
@group(0) @binding(1) var<storage, read_write> degrees: array<u32, 256>;
@group(0) @binding(2) var<storage, read_write> row_starts: array<u32, 256>;

// Dispatch one workgroup. Every workgroup counts all the edges, so a larger
// dispatch only repeats the same writes.
@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext) {
    histogram_256_begin(ctx);
    // Each lane counts every `WORKGROUP_SIZE`th edge. Vertices from 256 up are
    // past the last bin and not counted.
    for (var e = ctx.index; e < arrayLength(&edges); e += WORKGROUP_SIZE) {
        histogram_256_add(edges[e].x);
        histogram_256_add(edges[e].y);
    }
    histogram_256_finish(ctx);
    // Any lane may read any bin; here each lane reads every `WORKGROUP_SIZE`th one.
    for (var v = ctx.index; v < 256u; v += WORKGROUP_SIZE) {
        let range = histogram_256_read(v);
        degrees[v] = range.count;
        row_starts[v] = range.start;
    }
}
