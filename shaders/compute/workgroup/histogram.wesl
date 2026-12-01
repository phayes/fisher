// Generated from src/shaders/compute/workgroup/histogram.wesl.j2. Do not edit.
//! Workgroup histograms: count how many lanes fall into each of a fixed number of bins.
//!
//! - `histogram_16`, `histogram_256`, `histogram_lanes`: 16, 256 or
//!   `WORKGROUP_SIZE` bins. Every lane contributes one bin and asks about one bin;
//!   each receives a `BinRange`.
//! - Each bin count has its own workgroup storage; an entry point pays only for
//!   the counts it calls.
//! - `BinRange`: the asked-about bin's `count` and `start`, the number of lanes in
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

import fisher::compute_config::{WORKGROUP_SIZE, WorkgroupContext, require_workgroup_config};

/// The result of a histogram query for one bin.
public struct BinRange {
    /// The number of lanes that passed a smaller bin. Grouping the counted lanes by
    /// bin in ascending order, the asked-about bin begins here.
    start: u32,
    /// The number of lanes that passed the asked-about bin.
    count: u32,
}

// Per-bin counts for `histogram_16`, then running totals through each bin.
// The helpers below are the steps of one count. Separate them with workgroup
// barriers: clear, add, finish, then read; end with a barrier after the last read.
var<workgroup> histogram_16_bins: array<atomic<u32>, 16u>;

// Zeroes every bin, striding when there are more bins than lanes.
fn histogram_16_clear(lane: u32) {
    for(var b = lane; b < 16u; b += WORKGROUP_SIZE) {
        atomicStore(&histogram_16_bins[b], 0u);
    }
}

// Adds one to `bin`; bins past the last one are ignored. Any lane may call it
// any number of times between clearing and finishing.
fn histogram_16_add(bin: u32) {
    if bin < 16u {
        atomicAdd(&histogram_16_bins[bin], 1u);
    }
}

// Lane `0` replaces each count with the running total through its bin.
fn histogram_16_finish(lane: u32) {
    if lane == 0u {
        var running = 0u;
        for(var b = 0u; b < 16u; b++) {
            running += atomicLoad(&histogram_16_bins[b]);
            atomicStore(&histogram_16_bins[b], running);
        }
    }
}

// Returns bin `query`'s range from the running totals. Queries past the last bin
// get an empty range at the overall total.
fn histogram_16_read(query: u32) -> BinRange {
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
/// - pass a `bin` of `16` or more from inactive lanes. Such lanes are not counted.
///
/// Each lane may pass a different `query`:
///
/// - Below `16`: `count` is the number of lanes that passed `query` as `bin`,
///   and `start` is the number that passed a smaller bin.
/// - `16` or more: `count` is `0` and `start` is the number of counted lanes.
///
/// Counts never exceed `WORKGROUP_SIZE`. Each call counts afresh; earlier calls
/// don't contribute.
///
/// To read every bin when `WORKGROUP_SIZE` is below `16`, call again
/// with other queries, as the module example does.
///
/// Results may differ between lanes and are not workgroup-uniform.
///
/// Uses one 64-byte workgroup variable per entry point.
public fn histogram_16(bin: u32, query: u32, ctx: WorkgroupContext) -> BinRange {
    require_workgroup_config();
    let lane = ctx.index;
    histogram_16_clear(lane);
    workgroupBarrier();
    histogram_16_add(bin);
    workgroupBarrier();
    histogram_16_finish(lane);
    workgroupBarrier();
    let range = histogram_16_read(query);
    // Every lane finishes reading before a later call clears the bins.
    workgroupBarrier();
    return range;
}

// Per-bin counts for `histogram_256`, then running totals through each bin.
// The helpers below are the steps of one count. Separate them with workgroup
// barriers: clear, add, finish, then read; end with a barrier after the last read.
var<workgroup> histogram_256_bins: array<atomic<u32>, 256u>;

// Zeroes every bin, striding when there are more bins than lanes.
fn histogram_256_clear(lane: u32) {
    for(var b = lane; b < 256u; b += WORKGROUP_SIZE) {
        atomicStore(&histogram_256_bins[b], 0u);
    }
}

// Adds one to `bin`; bins past the last one are ignored. Any lane may call it
// any number of times between clearing and finishing.
fn histogram_256_add(bin: u32) {
    if bin < 256u {
        atomicAdd(&histogram_256_bins[bin], 1u);
    }
}

// Lane `0` replaces each count with the running total through its bin.
fn histogram_256_finish(lane: u32) {
    if lane == 0u {
        var running = 0u;
        for(var b = 0u; b < 256u; b++) {
            running += atomicLoad(&histogram_256_bins[b]);
            atomicStore(&histogram_256_bins[b], running);
        }
    }
}

// Returns bin `query`'s range from the running totals. Queries past the last bin
// get an empty range at the overall total.
fn histogram_256_read(query: u32) -> BinRange {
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
/// - pass a `bin` of `256` or more from inactive lanes. Such lanes are not counted.
///
/// Each lane may pass a different `query`:
///
/// - Below `256`: `count` is the number of lanes that passed `query` as `bin`,
///   and `start` is the number that passed a smaller bin.
/// - `256` or more: `count` is `0` and `start` is the number of counted lanes.
///
/// Counts never exceed `WORKGROUP_SIZE`. Each call counts afresh; earlier calls
/// don't contribute.
///
/// To read every bin when `WORKGROUP_SIZE` is below `256`, call again
/// with other queries, as the module example does.
///
/// Results may differ between lanes and are not workgroup-uniform.
///
/// Uses one 1024-byte workgroup variable per entry point.
public fn histogram_256(bin: u32, query: u32, ctx: WorkgroupContext) -> BinRange {
    require_workgroup_config();
    let lane = ctx.index;
    histogram_256_clear(lane);
    workgroupBarrier();
    histogram_256_add(bin);
    workgroupBarrier();
    histogram_256_finish(lane);
    workgroupBarrier();
    let range = histogram_256_read(query);
    // Every lane finishes reading before a later call clears the bins.
    workgroupBarrier();
    return range;
}

// Per-bin counts for `histogram_lanes`, then running totals through each bin.
// The helpers below are the steps of one count. Separate them with workgroup
// barriers: clear, add, finish, then read; end with a barrier after the last read.
var<workgroup> histogram_lanes_bins: array<atomic<u32>, WORKGROUP_SIZE>;

// Zeroes every bin, striding when there are more bins than lanes.
fn histogram_lanes_clear(lane: u32) {
    for(var b = lane; b < WORKGROUP_SIZE; b += WORKGROUP_SIZE) {
        atomicStore(&histogram_lanes_bins[b], 0u);
    }
}

// Adds one to `bin`; bins past the last one are ignored. Any lane may call it
// any number of times between clearing and finishing.
fn histogram_lanes_add(bin: u32) {
    if bin < WORKGROUP_SIZE {
        atomicAdd(&histogram_lanes_bins[bin], 1u);
    }
}

// Lane `0` replaces each count with the running total through its bin.
fn histogram_lanes_finish(lane: u32) {
    if lane == 0u {
        var running = 0u;
        for(var b = 0u; b < WORKGROUP_SIZE; b++) {
            running += atomicLoad(&histogram_lanes_bins[b]);
            atomicStore(&histogram_lanes_bins[b], running);
        }
    }
}

// Returns bin `query`'s range from the running totals. Queries past the last bin
// get an empty range at the overall total.
fn histogram_lanes_read(query: u32) -> BinRange {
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
/// - pass a `bin` of `WORKGROUP_SIZE` or more from inactive lanes. Such lanes are not counted.
///
/// Each lane may pass a different `query`:
///
/// - Below `WORKGROUP_SIZE`: `count` is the number of lanes that passed `query` as `bin`,
///   and `start` is the number that passed a smaller bin.
/// - `WORKGROUP_SIZE` or more: `count` is `0` and `start` is the number of counted lanes.
///
/// Counts never exceed `WORKGROUP_SIZE`. Each call counts afresh; earlier calls
/// don't contribute.
///
/// There is one bin per lane, so passing `ctx.index` as `query` gives every bin to
/// the lane with the same index.
///
/// Results may differ between lanes and are not workgroup-uniform.
///
/// Uses one workgroup variable of `4 * WORKGROUP_SIZE` bytes per entry point. It
/// counts toward the device's workgroup storage limit rounded up to a multiple of
/// 16 bytes.
public fn histogram_lanes(bin: u32, query: u32, ctx: WorkgroupContext) -> BinRange {
    require_workgroup_config();
    let lane = ctx.index;
    histogram_lanes_clear(lane);
    workgroupBarrier();
    histogram_lanes_add(bin);
    workgroupBarrier();
    histogram_lanes_finish(lane);
    workgroupBarrier();
    let range = histogram_lanes_read(query);
    // Every lane finishes reading before a later call clears the bins.
    workgroupBarrier();
    return range;
}
