// Generated from src/shaders/compute/workgroup/histogram.wesl.j2. Do not edit.
//! Workgroup [histograms](https://en.wikipedia.org/wiki/Histogram): count how many values fall into each of a fixed number of bins.
//!
//! - `histogram_16`, `histogram_256`, `histogram_lanes`: 16, 256 or
//!   `WORKGROUP_SIZE` bins. Every lane contributes one bin and asks about one bin;
//!   each receives a `BinRange`.
//! - `_begin`, `_add`, `_finish` and `_read` of each size: the same count in
//!   steps, so that each lane can add any number of values.
//! - `_claim_start` and `_claim` of each size: hand out the slots of each bin's
//!   range one at a time, to fill per-bin lists after counting.
//! - Each bin count has its own workgroup storage; an entry point pays only for
//!   the counts it calls. The one-shot function and the steps of one size share
//!   the same storage. `_claim_start` and `_claim` use a second variable of the
//!   same size, so an entry point pays for it only if it claims. With
//!   `subgroups`, every size's `_finish` also shares one 16-byte variable.
//! - `BinRange`: the asked-about bin's `count` and `start`, the number of values in
//!   lower bins.
//!
//! This entry point counts the low four bits of each key and stores all 16 counts,
//! as one block of a [radix sort](https://en.wikipedia.org/wiki/Radix_sort) does:
//!
//! ```wesl
//! public import nibe::compute_config::WORKGROUP_SIZE;
//! import nibe::compute_config::WorkgroupContext;
//! import nibe::compute::workgroup::histogram::histogram_16;
//!
//! @group(0) @binding(0) var<storage, read> keys: array<u32>;
//! @group(0) @binding(1) var<storage, read_write> counts: array<u32, 16>;
//!
//! @compute @workgroup_size(WORKGROUP_SIZE)
//! fn main(ctx: WorkgroupContext) {
//!     // Lanes past the end of `keys` pass bin `16`, which is not counted.
//!     var digit = 16u;
//!     if ctx.index < arrayLength(&keys) {
//!         digit = keys[ctx.index] & 15u;
//!     }
//!     // Each lane asks about one bin per call. Workgroups smaller than 16 lanes
//!     // call again for the remaining bins; every lane runs the same rounds.
//!     for (var first = 0u; first < 16u; first += WORKGROUP_SIZE) {
//!         let bin = first + ctx.index;
//!         let range = histogram_16(digit, bin, ctx);
//!         if bin < 16u {
//!             counts[bin] = range.count;
//!         }
//!     }
//! }
//! ```
//!
//! - Dispatch one workgroup. Only the first `WORKGROUP_SIZE` keys are counted.
//! - Every lane must call each function, in the same order, passing its entry
//!   point's `ctx`. Lanes with nothing to count pass a bin past the last one.
//! - To place each lane among the others grouped by bin, ask about the lane's own
//!   bin: `histogram_16(digit, digit, ctx).start` is where that bin begins.
//!
//! To count a varying number of values per lane, accumulate in steps. With
//! `_claim`, the same steps group items by bin, as a [counting sort](https://en.wikipedia.org/wiki/Counting_sort) does: count
//! the items in each bin, lay the bins out one after another, then fill each
//! bin's range. This entry point builds a list of neighbours for each vertex
//! below 256, in [compressed sparse row](https://en.wikipedia.org/wiki/Sparse_matrix#Compressed_sparse_row_%28CSR,_CRS_or_Yale_format%29) (CSR) form:
//!
//! ```wesl
//! public import nibe::compute_config::WORKGROUP_SIZE;
//! import nibe::compute_config::WorkgroupContext;
//! import nibe::compute::workgroup::histogram::{
//!     histogram_256_add,
//!     histogram_256_begin,
//!     histogram_256_claim,
//!     histogram_256_claim_start,
//!     histogram_256_finish,
//!     histogram_256_read,
//! };
//!
//! @group(0) @binding(0) var<storage, read> edges: array<vec2<u32>>;
//! @group(0) @binding(1) var<storage, read_write> row_starts: array<u32, 257>;
//! @group(0) @binding(2) var<storage, read_write> neighbours: array<u32>;
//!
//! @compute @workgroup_size(WORKGROUP_SIZE)
//! fn main(ctx: WorkgroupContext) {
//!     // Count: each lane counts both endpoints of every `WORKGROUP_SIZE`th edge.
//!     // Vertices from 256 up are past the last bin and not counted.
//!     histogram_256_begin(ctx);
//!     for (var e = ctx.index; e < arrayLength(&edges); e += WORKGROUP_SIZE) {
//!         histogram_256_add(edges[e].x);
//!         histogram_256_add(edges[e].y);
//!     }
//!     // Plan: give each vertex a row of `neighbours` as long as its count.
//!     histogram_256_finish(ctx);
//!     // Fill: each endpoint claims a slot in its own row for the other endpoint.
//!     histogram_256_claim_start(ctx);
//!     for (var e = ctx.index; e < arrayLength(&edges); e += WORKGROUP_SIZE) {
//!         let edge = edges[e];
//!         if edge.x < 256u {
//!             neighbours[histogram_256_claim(edge.x)] = edge.y;
//!         }
//!         if edge.y < 256u {
//!             neighbours[histogram_256_claim(edge.y)] = edge.x;
//!         }
//!     }
//!     // Vertex `v`'s neighbours are `neighbours[row_starts[v]]` up to
//!     // `neighbours[row_starts[v + 1]]`, in no particular order. Bin 256 is past
//!     // the last, so its start is the total.
//!     for (var v = ctx.index; v <= 256u; v += WORKGROUP_SIZE) {
//!         row_starts[v] = histogram_256_read(v).start;
//!     }
//! }
//! ```
//!
//! - Dispatch exactly one workgroup. Every workgroup handles all the edges and
//!   claims slots in its own order, so with more than one, a row can end up
//!   with one neighbour twice and another missing.
//! - `neighbours` needs at least `row_starts[256]` elements: one for each
//!   endpoint below 256, so at most two per edge.
//!
//! An accumulation of one size runs these steps in order:
//!
//! 1. `_begin(ctx)` sets every bin to zero.
//! 2. `_add(bin)` adds one to `bin`. Any lane may call it any number of times,
//!    including none.
//! 3. `_finish(ctx)` turns the counts into running totals. From here until the
//!    next count of the same size begins, `_read(query)` returns bin `query`'s
//!    `BinRange`. Any lane may call it any number of times.
//! 4. Optionally, `_claim_start(ctx)`, once. After it, `_claim(bin)` returns the
//!    next unclaimed slot of bin `bin`'s range. Any lane may call it any number
//!    of times, mixed with reads.
//!
//! - `_begin`, `_finish` and `_claim_start` are workgroup collectives. They
//!   include every barrier the steps need, so adds, reads and claims need none of
//!   their own, and one count may follow another directly. Claiming costs one
//!   more barrier, in `_claim_start`.
//! - `_add`, `_read` and `_claim` are invocation-local and may run in non-uniform
//!   control flow.
//! - Other collectives, including counts of another size, may run between the steps.
//! - Each size has one set of bins per entry point, so counts of the same size
//!   can't overlap. Finish every read of one count before beginning the next:
//!   another accumulation, the one-shot function, or a function that uses it,
//!   such as `bucket_rank_16` in `nibe::compute::workgroup::sort`.

import nibe::compute_config::{WORKGROUP_SIZE, WorkgroupContext, require_workgroup_config};

/// The result of a histogram query for one bin.
public struct BinRange {
    /// The number of values counted in smaller bins. Grouping the counted values
    /// by bin in ascending order, the asked-about bin begins here.
    start: u32,
    /// The number of values counted in the asked-about bin.
    count: u32,
}

// The number of lanes in lane `0`'s subgroup, published by `_finish` so that every
// lane reads it as a workgroup-uniform chunk size.
@if(subgroups)
var<workgroup> histogram_chunk: u32;

// Per-bin counts for the `histogram_16` functions, then running totals through
// each bin.
var<workgroup> histogram_16_bins: array<atomic<u32>, 16u>;

// The number of slots claimed so far in each bin, for `histogram_16_claim`.
// Only `histogram_16_claim_start` and `histogram_16_claim` use it, so entry
// points that don't claim don't pay for it.
var<workgroup> histogram_16_cursors: array<atomic<u32>, 16u>;

/// Starts a count over bins `0` to `15`, with every bin at zero.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow, passing the entry
///   point's `WorkgroupContext` unchanged as `ctx`;
/// - call it only after every read of the previous `histogram_16` count.
///
/// When it returns, any lane may call `histogram_16_add`, and earlier counts
/// of this size can no longer be read.
///
/// Uses the 64-byte workgroup variable of `histogram_16`.
public fn histogram_16_begin(ctx: WorkgroupContext) {
    require_workgroup_config();
    // Every lane has finished reading the previous count before any bin is
    // cleared. This leading barrier is the release for the previous count, so
    // `_read` and the one-shot function end without one.
    workgroupBarrier();
    for(var b = ctx.index; b < 16u; b += WORKGROUP_SIZE) {
        atomicStore(&histogram_16_bins[b], 0u);
    }
    // Every bin is zero before any lane adds.
    workgroupBarrier();
}

/// Adds one to `bin` of the count started by `histogram_16_begin`.
/// Invocation-local; compute stage only.
///
/// - Any lane may call it any number of times, in any control flow, until the
///   workgroup calls `histogram_16_finish`.
/// - A `bin` of `16` or more is ignored.
/// - Adds are atomic; adds from different lanes need no ordering.
public fn histogram_16_add(bin: u32) {
    require_workgroup_config();
    if bin < 16u {
        atomicAdd(&histogram_16_bins[bin], 1u);
    }
}

/// Ends the adds of the count started by `histogram_16_begin`, so that
/// `histogram_16_read` can return each bin's range.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - call from every lane, in workgroup-uniform control flow, passing the entry
///   point's `WorkgroupContext` unchanged as `ctx`;
/// - call it once per count, after `histogram_16_begin`.
///
/// When it returns, every lane's adds are counted.
///
/// Cost: 2 workgroup barriers. Between them, one lane steps through all
/// 16 bins while the others wait; with `subgroups`, one subgroup does,
/// a subgroup's width of bins at a time.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// shared by every histogram size, which counts as 16 bytes toward the device's
/// workgroup storage limit.
public fn histogram_16_finish(ctx: WorkgroupContext) {
    require_workgroup_config();
    // Lane `0`'s subgroup turns counts into running totals, one chunk of bins
    // per step, each lane handling the bin at its `rank` in the chunk. Each lane
    // reads and writes only its own bin, so chunks need no barriers. Every
    // subgroup runs the subgroup operations; only the writer touches bins.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        let writer = subgroupAny(ctx.index == 0u);
        if ctx.index == 0u {
            histogram_chunk = lanes;
        }
        // Every lane's adds land, and the chunk size is visible, before the totals.
        let chunk = workgroupUniformLoad(&histogram_chunk);
        var carried = 0u;
        for(var base = 0u; base < 16u; base += chunk) {
            let b = base + rank;
            let owned = writer && b < 16u;
            var count = 0u;
            if owned {
                count = atomicLoad(&histogram_16_bins[b]);
            }
            let through = carried + subgroupInclusiveAdd(count);
            if owned {
                atomicStore(&histogram_16_bins[b], through);
            }
            carried += subgroupAdd(count);
        }
    }
    @if(!subgroups) {
        // Every lane's adds land before lane `0` totals them.
        workgroupBarrier();
        if ctx.index == 0u {
            var running = 0u;
            for(var b = 0u; b < 16u; b++) {
                running += atomicLoad(&histogram_16_bins[b]);
                atomicStore(&histogram_16_bins[b], running);
            }
        }
    }
    // The totals are complete before any lane reads.
    workgroupBarrier();
}

/// Returns the range of bin `query` in the count ended by `histogram_16_finish`.
/// Invocation-local; compute stage only.
///
/// Any lane may call it any number of times, in any control flow, until the next
/// `histogram_16` count begins. Other collectives may run between reads.
///
/// - Below `16`: `count` is the number of adds to bin `query`, and
///   `start` is the number of adds to smaller bins.
/// - `16` or more: `count` is `0` and `start` is the number of
///   counted adds.
///
/// Both fields wrap modulo 2^32. `count` is exact while its bin receives fewer
/// than 2^32 adds; `start` is exact while the bins it covers receive fewer than
/// 2^32 adds in all.
public fn histogram_16_read(query: u32) -> BinRange {
    require_workgroup_config();
    let through = atomicLoad(&histogram_16_bins[min(query, 16u - 1u)]);
    var before = through;
    if query < 16u {
        before = 0u;
        if query > 0u {
            before = atomicLoad(&histogram_16_bins[query - 1u]);
        }
    }
    return BinRange(before, through - before);
}

/// Prepares to hand out the slots of each bin's range with `histogram_16_claim`,
/// with no slot claimed yet.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - call from every lane, in workgroup-uniform control flow, passing the entry
///   point's `WorkgroupContext` unchanged as `ctx`;
/// - call it at most once per count, after `histogram_16_finish`.
///
/// Reads may come before it, during it and after it. It costs one workgroup barrier.
///
/// Uses a second 64-byte workgroup variable, shared with
/// `histogram_16_claim`. Entry points that don't claim don't pay for it.
public fn histogram_16_claim_start(ctx: WorkgroupContext) {
    require_workgroup_config();
    // The previous count's claims ended before `_begin`'s leading barrier, and
    // this count's claims start after the barrier below.
    for(var b = ctx.index; b < 16u; b += WORKGROUP_SIZE) {
        atomicStore(&histogram_16_cursors[b], 0u);
    }
    // Every cursor is zero before any lane claims.
    workgroupBarrier();
}

/// Returns the next unclaimed slot of bin `bin`'s range in the count ended by
/// `histogram_16_finish`: `start` for the first claim, then `start + 1`, and so on.
/// Invocation-local; compute stage only.
///
/// - Call it only after the workgroup's `histogram_16_claim_start` for this
///   count.
/// - Any lane may call it any number of times, in any control flow, until the
///   next `histogram_16` count begins. Claims are atomic and come in no
///   particular order between lanes.
/// - Claiming leaves `histogram_16_read`'s results unchanged.
/// - The first `count` claims of a bin return each slot from `start` up to
///   `start + count - 1` exactly once. Further claims keep counting up, into the
///   next bins' ranges and past the total, wrapping modulo 2^32.
/// - A `bin` of `16` or more claims nothing and returns the number
///   of counted adds.
public fn histogram_16_claim(bin: u32) -> u32 {
    require_workgroup_config();
    if bin >= 16u {
        return atomicLoad(&histogram_16_bins[16u - 1u]);
    }
    var start = 0u;
    if bin > 0u {
        start = atomicLoad(&histogram_16_bins[bin - 1u]);
    }
    return start + atomicAdd(&histogram_16_cursors[bin], 1u);
}

/// Counts how many lanes pass each `bin` from `0` to `15`, and
/// returns the range of bin `query`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass a `bin` of `16` or more from inactive lanes. Such lanes are not counted;
/// - call it only after every read of the previous `histogram_16_begin` count.
///
/// Each lane may pass a different `query`:
///
/// - Below `16`: `count` is the number of lanes that passed `query` as `bin`,
///   and `start` is the number that passed a smaller bin.
/// - `16` or more: `count` is `0` and `start` is the number of counted lanes.
///
/// Counts never exceed `WORKGROUP_SIZE`. Each call counts afresh; earlier calls
/// don't contribute. To count several values per lane, use `histogram_16_begin`
/// and the steps after it.
///
/// To read every bin when `WORKGROUP_SIZE` is below `16`, call again
/// with other queries, as the first module example does.
///
/// Results may differ between lanes and are not workgroup-uniform.
///
/// Uses one 64-byte workgroup variable per entry point,
/// shared with the other `histogram_16` functions.
/// With `subgroups`, also uses the 4-byte workgroup variable of
/// `histogram_16_finish`, which counts as 16 bytes.
public fn histogram_16(bin: u32, query: u32, ctx: WorkgroupContext) -> BinRange {
    require_workgroup_config();
    histogram_16_begin(ctx);
    histogram_16_add(bin);
    histogram_16_finish(ctx);
    // No release barrier after the read: the bins are private to this module, and
    // every later use of them starts with `_begin`'s leading barrier.
    return histogram_16_read(query);
}

// Per-bin counts for the `histogram_256` functions, then running totals through
// each bin.
var<workgroup> histogram_256_bins: array<atomic<u32>, 256u>;

// The number of slots claimed so far in each bin, for `histogram_256_claim`.
// Only `histogram_256_claim_start` and `histogram_256_claim` use it, so entry
// points that don't claim don't pay for it.
var<workgroup> histogram_256_cursors: array<atomic<u32>, 256u>;

/// Starts a count over bins `0` to `255`, with every bin at zero.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow, passing the entry
///   point's `WorkgroupContext` unchanged as `ctx`;
/// - call it only after every read of the previous `histogram_256` count.
///
/// When it returns, any lane may call `histogram_256_add`, and earlier counts
/// of this size can no longer be read.
///
/// Uses the 1024-byte workgroup variable of `histogram_256`.
public fn histogram_256_begin(ctx: WorkgroupContext) {
    require_workgroup_config();
    // Every lane has finished reading the previous count before any bin is
    // cleared. This leading barrier is the release for the previous count, so
    // `_read` and the one-shot function end without one.
    workgroupBarrier();
    for(var b = ctx.index; b < 256u; b += WORKGROUP_SIZE) {
        atomicStore(&histogram_256_bins[b], 0u);
    }
    // Every bin is zero before any lane adds.
    workgroupBarrier();
}

/// Adds one to `bin` of the count started by `histogram_256_begin`.
/// Invocation-local; compute stage only.
///
/// - Any lane may call it any number of times, in any control flow, until the
///   workgroup calls `histogram_256_finish`.
/// - A `bin` of `256` or more is ignored.
/// - Adds are atomic; adds from different lanes need no ordering.
public fn histogram_256_add(bin: u32) {
    require_workgroup_config();
    if bin < 256u {
        atomicAdd(&histogram_256_bins[bin], 1u);
    }
}

/// Ends the adds of the count started by `histogram_256_begin`, so that
/// `histogram_256_read` can return each bin's range.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - call from every lane, in workgroup-uniform control flow, passing the entry
///   point's `WorkgroupContext` unchanged as `ctx`;
/// - call it once per count, after `histogram_256_begin`.
///
/// When it returns, every lane's adds are counted.
///
/// Cost: 2 workgroup barriers. Between them, one lane steps through all
/// 256 bins while the others wait; with `subgroups`, one subgroup does,
/// a subgroup's width of bins at a time.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// shared by every histogram size, which counts as 16 bytes toward the device's
/// workgroup storage limit.
public fn histogram_256_finish(ctx: WorkgroupContext) {
    require_workgroup_config();
    // Lane `0`'s subgroup turns counts into running totals, one chunk of bins
    // per step, each lane handling the bin at its `rank` in the chunk. Each lane
    // reads and writes only its own bin, so chunks need no barriers. Every
    // subgroup runs the subgroup operations; only the writer touches bins.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        let writer = subgroupAny(ctx.index == 0u);
        if ctx.index == 0u {
            histogram_chunk = lanes;
        }
        // Every lane's adds land, and the chunk size is visible, before the totals.
        let chunk = workgroupUniformLoad(&histogram_chunk);
        var carried = 0u;
        for(var base = 0u; base < 256u; base += chunk) {
            let b = base + rank;
            let owned = writer && b < 256u;
            var count = 0u;
            if owned {
                count = atomicLoad(&histogram_256_bins[b]);
            }
            let through = carried + subgroupInclusiveAdd(count);
            if owned {
                atomicStore(&histogram_256_bins[b], through);
            }
            carried += subgroupAdd(count);
        }
    }
    @if(!subgroups) {
        // Every lane's adds land before lane `0` totals them.
        workgroupBarrier();
        if ctx.index == 0u {
            var running = 0u;
            for(var b = 0u; b < 256u; b++) {
                running += atomicLoad(&histogram_256_bins[b]);
                atomicStore(&histogram_256_bins[b], running);
            }
        }
    }
    // The totals are complete before any lane reads.
    workgroupBarrier();
}

/// Returns the range of bin `query` in the count ended by `histogram_256_finish`.
/// Invocation-local; compute stage only.
///
/// Any lane may call it any number of times, in any control flow, until the next
/// `histogram_256` count begins. Other collectives may run between reads.
///
/// - Below `256`: `count` is the number of adds to bin `query`, and
///   `start` is the number of adds to smaller bins.
/// - `256` or more: `count` is `0` and `start` is the number of
///   counted adds.
///
/// Both fields wrap modulo 2^32. `count` is exact while its bin receives fewer
/// than 2^32 adds; `start` is exact while the bins it covers receive fewer than
/// 2^32 adds in all.
public fn histogram_256_read(query: u32) -> BinRange {
    require_workgroup_config();
    let through = atomicLoad(&histogram_256_bins[min(query, 256u - 1u)]);
    var before = through;
    if query < 256u {
        before = 0u;
        if query > 0u {
            before = atomicLoad(&histogram_256_bins[query - 1u]);
        }
    }
    return BinRange(before, through - before);
}

/// Prepares to hand out the slots of each bin's range with `histogram_256_claim`,
/// with no slot claimed yet.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - call from every lane, in workgroup-uniform control flow, passing the entry
///   point's `WorkgroupContext` unchanged as `ctx`;
/// - call it at most once per count, after `histogram_256_finish`.
///
/// Reads may come before it, during it and after it. It costs one workgroup barrier.
///
/// Uses a second 1024-byte workgroup variable, shared with
/// `histogram_256_claim`. Entry points that don't claim don't pay for it.
public fn histogram_256_claim_start(ctx: WorkgroupContext) {
    require_workgroup_config();
    // The previous count's claims ended before `_begin`'s leading barrier, and
    // this count's claims start after the barrier below.
    for(var b = ctx.index; b < 256u; b += WORKGROUP_SIZE) {
        atomicStore(&histogram_256_cursors[b], 0u);
    }
    // Every cursor is zero before any lane claims.
    workgroupBarrier();
}

/// Returns the next unclaimed slot of bin `bin`'s range in the count ended by
/// `histogram_256_finish`: `start` for the first claim, then `start + 1`, and so on.
/// Invocation-local; compute stage only.
///
/// - Call it only after the workgroup's `histogram_256_claim_start` for this
///   count.
/// - Any lane may call it any number of times, in any control flow, until the
///   next `histogram_256` count begins. Claims are atomic and come in no
///   particular order between lanes.
/// - Claiming leaves `histogram_256_read`'s results unchanged.
/// - The first `count` claims of a bin return each slot from `start` up to
///   `start + count - 1` exactly once. Further claims keep counting up, into the
///   next bins' ranges and past the total, wrapping modulo 2^32.
/// - A `bin` of `256` or more claims nothing and returns the number
///   of counted adds.
public fn histogram_256_claim(bin: u32) -> u32 {
    require_workgroup_config();
    if bin >= 256u {
        return atomicLoad(&histogram_256_bins[256u - 1u]);
    }
    var start = 0u;
    if bin > 0u {
        start = atomicLoad(&histogram_256_bins[bin - 1u]);
    }
    return start + atomicAdd(&histogram_256_cursors[bin], 1u);
}

/// Counts how many lanes pass each `bin` from `0` to `255`, and
/// returns the range of bin `query`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass a `bin` of `256` or more from inactive lanes. Such lanes are not counted;
/// - call it only after every read of the previous `histogram_256_begin` count.
///
/// Each lane may pass a different `query`:
///
/// - Below `256`: `count` is the number of lanes that passed `query` as `bin`,
///   and `start` is the number that passed a smaller bin.
/// - `256` or more: `count` is `0` and `start` is the number of counted lanes.
///
/// Counts never exceed `WORKGROUP_SIZE`. Each call counts afresh; earlier calls
/// don't contribute. To count several values per lane, use `histogram_256_begin`
/// and the steps after it.
///
/// To read every bin when `WORKGROUP_SIZE` is below `256`, call again
/// with other queries, as the first module example does.
///
/// Results may differ between lanes and are not workgroup-uniform.
///
/// Uses one 1024-byte workgroup variable per entry point,
/// shared with the other `histogram_256` functions.
/// With `subgroups`, also uses the 4-byte workgroup variable of
/// `histogram_256_finish`, which counts as 16 bytes.
public fn histogram_256(bin: u32, query: u32, ctx: WorkgroupContext) -> BinRange {
    require_workgroup_config();
    histogram_256_begin(ctx);
    histogram_256_add(bin);
    histogram_256_finish(ctx);
    // No release barrier after the read: the bins are private to this module, and
    // every later use of them starts with `_begin`'s leading barrier.
    return histogram_256_read(query);
}

// Per-bin counts for the `histogram_lanes` functions, then running totals through
// each bin.
var<workgroup> histogram_lanes_bins: array<atomic<u32>, WORKGROUP_SIZE>;

// The number of slots claimed so far in each bin, for `histogram_lanes_claim`.
// Only `histogram_lanes_claim_start` and `histogram_lanes_claim` use it, so entry
// points that don't claim don't pay for it.
var<workgroup> histogram_lanes_cursors: array<atomic<u32>, WORKGROUP_SIZE>;

/// Starts a count over bins `0` to `WORKGROUP_SIZE - 1`, with every bin at zero.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow, passing the entry
///   point's `WorkgroupContext` unchanged as `ctx`;
/// - call it only after every read of the previous `histogram_lanes` count.
///
/// When it returns, any lane may call `histogram_lanes_add`, and earlier counts
/// of this size can no longer be read.
///
/// Uses the `4 * WORKGROUP_SIZE`-byte workgroup variable of `histogram_lanes`.
public fn histogram_lanes_begin(ctx: WorkgroupContext) {
    require_workgroup_config();
    // Every lane has finished reading the previous count before any bin is
    // cleared. This leading barrier is the release for the previous count, so
    // `_read` and the one-shot function end without one.
    workgroupBarrier();
    for(var b = ctx.index; b < WORKGROUP_SIZE; b += WORKGROUP_SIZE) {
        atomicStore(&histogram_lanes_bins[b], 0u);
    }
    // Every bin is zero before any lane adds.
    workgroupBarrier();
}

/// Adds one to `bin` of the count started by `histogram_lanes_begin`.
/// Invocation-local; compute stage only.
///
/// - Any lane may call it any number of times, in any control flow, until the
///   workgroup calls `histogram_lanes_finish`.
/// - A `bin` of `WORKGROUP_SIZE` or more is ignored.
/// - Adds are atomic; adds from different lanes need no ordering.
public fn histogram_lanes_add(bin: u32) {
    require_workgroup_config();
    if bin < WORKGROUP_SIZE {
        atomicAdd(&histogram_lanes_bins[bin], 1u);
    }
}

/// Ends the adds of the count started by `histogram_lanes_begin`, so that
/// `histogram_lanes_read` can return each bin's range.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - call from every lane, in workgroup-uniform control flow, passing the entry
///   point's `WorkgroupContext` unchanged as `ctx`;
/// - call it once per count, after `histogram_lanes_begin`.
///
/// When it returns, every lane's adds are counted.
///
/// Cost: 2 workgroup barriers. Between them, one lane steps through all
/// WORKGROUP_SIZE bins while the others wait; with `subgroups`, one subgroup does,
/// a subgroup's width of bins at a time.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// shared by every histogram size, which counts as 16 bytes toward the device's
/// workgroup storage limit.
public fn histogram_lanes_finish(ctx: WorkgroupContext) {
    require_workgroup_config();
    // Lane `0`'s subgroup turns counts into running totals, one chunk of bins
    // per step, each lane handling the bin at its `rank` in the chunk. Each lane
    // reads and writes only its own bin, so chunks need no barriers. Every
    // subgroup runs the subgroup operations; only the writer touches bins.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        let writer = subgroupAny(ctx.index == 0u);
        if ctx.index == 0u {
            histogram_chunk = lanes;
        }
        // Every lane's adds land, and the chunk size is visible, before the totals.
        let chunk = workgroupUniformLoad(&histogram_chunk);
        var carried = 0u;
        for(var base = 0u; base < WORKGROUP_SIZE; base += chunk) {
            let b = base + rank;
            let owned = writer && b < WORKGROUP_SIZE;
            var count = 0u;
            if owned {
                count = atomicLoad(&histogram_lanes_bins[b]);
            }
            let through = carried + subgroupInclusiveAdd(count);
            if owned {
                atomicStore(&histogram_lanes_bins[b], through);
            }
            carried += subgroupAdd(count);
        }
    }
    @if(!subgroups) {
        // Every lane's adds land before lane `0` totals them.
        workgroupBarrier();
        if ctx.index == 0u {
            var running = 0u;
            for(var b = 0u; b < WORKGROUP_SIZE; b++) {
                running += atomicLoad(&histogram_lanes_bins[b]);
                atomicStore(&histogram_lanes_bins[b], running);
            }
        }
    }
    // The totals are complete before any lane reads.
    workgroupBarrier();
}

/// Returns the range of bin `query` in the count ended by `histogram_lanes_finish`.
/// Invocation-local; compute stage only.
///
/// Any lane may call it any number of times, in any control flow, until the next
/// `histogram_lanes` count begins. Other collectives may run between reads.
///
/// - Below `WORKGROUP_SIZE`: `count` is the number of adds to bin `query`, and
///   `start` is the number of adds to smaller bins.
/// - `WORKGROUP_SIZE` or more: `count` is `0` and `start` is the number of
///   counted adds.
///
/// Both fields wrap modulo 2^32. `count` is exact while its bin receives fewer
/// than 2^32 adds; `start` is exact while the bins it covers receive fewer than
/// 2^32 adds in all.
public fn histogram_lanes_read(query: u32) -> BinRange {
    require_workgroup_config();
    let through = atomicLoad(&histogram_lanes_bins[min(query, WORKGROUP_SIZE - 1u)]);
    var before = through;
    if query < WORKGROUP_SIZE {
        before = 0u;
        if query > 0u {
            before = atomicLoad(&histogram_lanes_bins[query - 1u]);
        }
    }
    return BinRange(before, through - before);
}

/// Prepares to hand out the slots of each bin's range with `histogram_lanes_claim`,
/// with no slot claimed yet.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - call from every lane, in workgroup-uniform control flow, passing the entry
///   point's `WorkgroupContext` unchanged as `ctx`;
/// - call it at most once per count, after `histogram_lanes_finish`.
///
/// Reads may come before it, during it and after it. It costs one workgroup barrier.
///
/// Uses a second workgroup variable of `4 * WORKGROUP_SIZE` bytes, shared with
/// `histogram_lanes_claim`. Entry points that don't claim don't pay for it.
public fn histogram_lanes_claim_start(ctx: WorkgroupContext) {
    require_workgroup_config();
    // The previous count's claims ended before `_begin`'s leading barrier, and
    // this count's claims start after the barrier below.
    for(var b = ctx.index; b < WORKGROUP_SIZE; b += WORKGROUP_SIZE) {
        atomicStore(&histogram_lanes_cursors[b], 0u);
    }
    // Every cursor is zero before any lane claims.
    workgroupBarrier();
}

/// Returns the next unclaimed slot of bin `bin`'s range in the count ended by
/// `histogram_lanes_finish`: `start` for the first claim, then `start + 1`, and so on.
/// Invocation-local; compute stage only.
///
/// - Call it only after the workgroup's `histogram_lanes_claim_start` for this
///   count.
/// - Any lane may call it any number of times, in any control flow, until the
///   next `histogram_lanes` count begins. Claims are atomic and come in no
///   particular order between lanes.
/// - Claiming leaves `histogram_lanes_read`'s results unchanged.
/// - The first `count` claims of a bin return each slot from `start` up to
///   `start + count - 1` exactly once. Further claims keep counting up, into the
///   next bins' ranges and past the total, wrapping modulo 2^32.
/// - A `bin` of `WORKGROUP_SIZE` or more claims nothing and returns the number
///   of counted adds.
public fn histogram_lanes_claim(bin: u32) -> u32 {
    require_workgroup_config();
    if bin >= WORKGROUP_SIZE {
        return atomicLoad(&histogram_lanes_bins[WORKGROUP_SIZE - 1u]);
    }
    var start = 0u;
    if bin > 0u {
        start = atomicLoad(&histogram_lanes_bins[bin - 1u]);
    }
    return start + atomicAdd(&histogram_lanes_cursors[bin], 1u);
}

/// Counts how many lanes pass each `bin` from `0` to `WORKGROUP_SIZE - 1`, and
/// returns the range of bin `query`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass a `bin` of `WORKGROUP_SIZE` or more from inactive lanes. Such lanes are not counted;
/// - call it only after every read of the previous `histogram_lanes_begin` count.
///
/// Each lane may pass a different `query`:
///
/// - Below `WORKGROUP_SIZE`: `count` is the number of lanes that passed `query` as `bin`,
///   and `start` is the number that passed a smaller bin.
/// - `WORKGROUP_SIZE` or more: `count` is `0` and `start` is the number of counted lanes.
///
/// Counts never exceed `WORKGROUP_SIZE`. Each call counts afresh; earlier calls
/// don't contribute. To count several values per lane, use `histogram_lanes_begin`
/// and the steps after it.
///
/// There is one bin per lane, so passing `ctx.index` as `query` gives every bin to
/// the lane with the same index.
///
/// Results may differ between lanes and are not workgroup-uniform.
///
/// Uses one workgroup variable of `4 * WORKGROUP_SIZE` bytes per entry point,
/// shared with the other `histogram_lanes` functions. It counts toward the
/// device's workgroup storage limit rounded up to a multiple of 16 bytes.
/// With `subgroups`, also uses the 4-byte workgroup variable of
/// `histogram_lanes_finish`, which counts as 16 bytes.
public fn histogram_lanes(bin: u32, query: u32, ctx: WorkgroupContext) -> BinRange {
    require_workgroup_config();
    histogram_lanes_begin(ctx);
    histogram_lanes_add(bin);
    histogram_lanes_finish(ctx);
    // No release barrier after the read: the bins are private to this module, and
    // every later use of them starts with `_begin`'s leading barrier.
    return histogram_lanes_read(query);
}
