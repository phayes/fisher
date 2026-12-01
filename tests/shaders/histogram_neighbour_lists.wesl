public import fisher::compute_config::WORKGROUP_SIZE;
import fisher::compute_config::WorkgroupContext;
import fisher::compute::workgroup::histogram::{
    histogram_256_add,
    histogram_256_begin,
    histogram_256_claim,
    histogram_256_claim_start,
    histogram_256_finish,
    histogram_256_read,
};

@group(0) @binding(0) var<storage, read> edges: array<vec2<u32>>;
@group(0) @binding(1) var<storage, read_write> row_starts: array<u32, 257>;
@group(0) @binding(2) var<storage, read_write> neighbours: array<u32>;

// Dispatch exactly one workgroup. Every workgroup handles all the edges and
// claims slots in its own order, so with more than one, a row can end up with
// one neighbour twice and another missing.
@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext) {
    // Count: each lane counts both endpoints of every `WORKGROUP_SIZE`th edge.
    // Vertices from 256 up are past the last bin and not counted.
    histogram_256_begin(ctx);
    for (var e = ctx.index; e < arrayLength(&edges); e += WORKGROUP_SIZE) {
        histogram_256_add(edges[e].x);
        histogram_256_add(edges[e].y);
    }
    // Plan: give each vertex a row of `neighbours` as long as its count.
    histogram_256_finish(ctx);
    // Fill: each endpoint claims a slot in its own row for the other endpoint.
    histogram_256_claim_start(ctx);
    for (var e = ctx.index; e < arrayLength(&edges); e += WORKGROUP_SIZE) {
        let edge = edges[e];
        if edge.x < 256u {
            neighbours[histogram_256_claim(edge.x)] = edge.y;
        }
        if edge.y < 256u {
            neighbours[histogram_256_claim(edge.y)] = edge.x;
        }
    }
    // Vertex `v`'s neighbours are `neighbours[row_starts[v]]` up to
    // `neighbours[row_starts[v + 1]]`, in no particular order. Bin 256 is past
    // the last, so its start is the total.
    for (var v = ctx.index; v <= 256u; v += WORKGROUP_SIZE) {
        row_starts[v] = histogram_256_read(v).start;
    }
}
