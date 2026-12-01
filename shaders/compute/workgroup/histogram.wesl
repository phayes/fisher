// Generated from src/shaders/compute/workgroup/histogram.wesl.j2. Do not edit.
//! Workgroup histograms: count how many values fall into each of a fixed number of bins.
//!
//! - `histogram_16`, `histogram_256`, `histogram_lanes`: 16, 256 or
//!   `WORKGROUP_SIZE` bins. Every lane contributes one bin and asks about one bin;
//!   each receives a `BinRange`.
//! - `_begin`, `_add`, `_finish` and `_read` of each size: the same count in
//!   steps, so that each lane can add any number of values.
//! - Each bin count has its own workgroup storage; an entry point pays only for
//!   the counts it calls. The one-shot function and the steps of one size share
//!   the same storage.
//! - `BinRange`: the asked-about bin's `count` and `start`, the number of values in
//!   lower bins.
//!
//! This entry point counts the low four bits of each key and stores all 16 counts,
//! as one block of a radix sort does:
//!
//! ```wesl
//! public import fisher::compute_config::WORKGROUP_SIZE;
//! import fisher::compute_config::WorkgroupContext;
//! import fisher::compute::workgroup::histogram::histogram_16;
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
//! To count a varying number of values per lane, accumulate in steps. This
//! entry point counts both endpoints of every edge, for vertices below 256, and
//! stores each vertex's edge count and where its row of neighbours starts:
//!
//! ```wesl
//! public import fisher::compute_config::WORKGROUP_SIZE;
//! import fisher::compute_config::WorkgroupContext;
//! import fisher::compute::workgroup::histogram::{
//!     histogram_256_add,
//!     histogram_256_begin,
//!     histogram_256_finish,
//!     histogram_256_read,
//! };
//!
//! @group(0) @binding(0) var<storage, read> edges: array<vec2<u32>>;
//! @group(0) @binding(1) var<storage, read_write> degrees: array<u32, 256>;
//! @group(0) @binding(2) var<storage, read_write> row_starts: array<u32, 256>;
//!
//! @compute @workgroup_size(WORKGROUP_SIZE)
//! fn main(ctx: WorkgroupContext) {
//!     histogram_256_begin(ctx);
//!     // Each lane counts every `WORKGROUP_SIZE`th edge. Vertices from 256 up are
//!     // past the last bin and not counted.
//!     for (var e = ctx.index; e < arrayLength(&edges); e += WORKGROUP_SIZE) {
//!         histogram_256_add(edges[e].x);
//!         histogram_256_add(edges[e].y);
//!     }
//!     histogram_256_finish(ctx);
//!     // Any lane may read any bin; here each lane reads every `WORKGROUP_SIZE`th one.
//!     for (var v = ctx.index; v < 256u; v += WORKGROUP_SIZE) {
//!         let range = histogram_256_read(v);
//!         degrees[v] = range.count;
//!         row_starts[v] = range.start;
//!     }
//! }
//! ```
//!
//! - Dispatch one workgroup. Every workgroup counts all the edges, so a larger
//!   dispatch only repeats the same writes.
//!
//! An accumulation of one size runs these steps in order:
//!
//! 1. `_begin(ctx)` sets every bin to zero.
//! 2. `_add(bin)` adds one to `bin`. Any lane may call it any number of times,
//!    including none.
//! 3. `_finish(ctx)` turns the counts into running totals.
//! 4. `_read(query)` returns bin `query`'s `BinRange`. Any lane may call it any
//!    number of times, until the next count of the same size begins.
//!
//! - `_begin` and `_finish` are workgroup collectives. They include every barrier
//!   the steps need, so adds and reads need none of their own, and one count may
//!   follow another directly.
//! - `_add` and `_read` are invocation-local and may run in non-uniform control flow.
//! - Other collectives, including counts of another size, may run between the steps.
//! - Each size has one set of bins per entry point, so counts of the same size
//!   can't overlap. Finish every read of one count before beginning the next:
//!   another accumulation, the one-shot function, or a function that uses it,
//!   such as `bucket_rank_16` in `fisher::compute::workgroup::sort`.

import fisher::compute_config::{WORKGROUP_SIZE, WorkgroupContext, require_workgroup_config};

/// The result of a histogram query for one bin.
public struct BinRange {
    /// The number of values counted in smaller bins. Grouping the counted values
    /// by bin in ascending order, the asked-about bin begins here.
    start: u32,
    /// The number of values counted in the asked-about bin.
    count: u32,
}

// Per-bin counts for the `histogram_16` functions, then running totals through
// each bin.
var<workgroup> histogram_16_bins: array<atomic<u32>, 16u>;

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
public fn histogram_16_finish(ctx: WorkgroupContext) {
    require_workgroup_config();
    // Every lane's adds land before lane `0` totals them.
    workgroupBarrier();
    if ctx.index == 0u {
        var running = 0u;
        for(var b = 0u; b < 16u; b++) {
            running += atomicLoad(&histogram_16_bins[b]);
            atomicStore(&histogram_16_bins[b], running);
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
public fn histogram_256_finish(ctx: WorkgroupContext) {
    require_workgroup_config();
    // Every lane's adds land before lane `0` totals them.
    workgroupBarrier();
    if ctx.index == 0u {
        var running = 0u;
        for(var b = 0u; b < 256u; b++) {
            running += atomicLoad(&histogram_256_bins[b]);
            atomicStore(&histogram_256_bins[b], running);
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
public fn histogram_lanes_finish(ctx: WorkgroupContext) {
    require_workgroup_config();
    // Every lane's adds land before lane `0` totals them.
    workgroupBarrier();
    if ctx.index == 0u {
        var running = 0u;
        for(var b = 0u; b < WORKGROUP_SIZE; b++) {
            running += atomicLoad(&histogram_lanes_bins[b]);
            atomicStore(&histogram_lanes_bins[b], running);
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
public fn histogram_lanes(bin: u32, query: u32, ctx: WorkgroupContext) -> BinRange {
    require_workgroup_config();
    histogram_lanes_begin(ctx);
    histogram_lanes_add(bin);
    histogram_lanes_finish(ctx);
    // No release barrier after the read: the bins are private to this module, and
    // every later use of them starts with `_begin`'s leading barrier.
    return histogram_lanes_read(query);
}
