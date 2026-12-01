// Generated from src/shaders/compute/workgroup/histogram.wesl.j2. Do not edit.
//! Workgroup histograms: count how many lanes fall into each of a fixed number of bins.
//!
//! - `histogram_16`, `histogram_256`: every lane contributes one bin and asks about
//!   one bin; each receives a `BinRange`.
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
// Every call clears it before counting.
var<workgroup> histogram_16_bins: array<atomic<u32>, 16>;

/// Counts how many lanes pass each `bin` from `0` to `15`, and returns
/// the range of bin `query`.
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
/// don't contribute. To read every bin when `WORKGROUP_SIZE` is below `16`,
/// call again with other queries, as the module example does.
///
/// Results may differ between lanes and are not workgroup-uniform.
///
/// Uses one 64-byte workgroup variable per entry point.
public fn histogram_16(bin: u32, query: u32, ctx: WorkgroupContext) -> BinRange {
    require_workgroup_config();
    let lane = ctx.index;

    // Clear every bin, striding when there are more bins than lanes.
    for(var b = lane; b < 16u; b += WORKGROUP_SIZE) {
        atomicStore(&histogram_16_bins[b], 0u);
    }
    workgroupBarrier();

    // Count each lane's bin; out-of-range bins are ignored.
    if bin < 16u {
        atomicAdd(&histogram_16_bins[bin], 1u);
    }
    workgroupBarrier();

    // Lane `0` replaces each count with the running total through its bin.
    if lane == 0u {
        var running = 0u;
        for(var b = 0u; b < 16u; b++) {
            running += atomicLoad(&histogram_16_bins[b]);
            atomicStore(&histogram_16_bins[b], running);
        }
    }
    workgroupBarrier();

    // A bin's range runs from the previous bin's running total up to its own.
    // Queries past the last bin get an empty range at the overall total.
    let through = atomicLoad(&histogram_16_bins[min(query, 15u)]);
    var before = through;
    if query < 16u {
        before = 0u;
        if query > 0u {
            before = atomicLoad(&histogram_16_bins[query - 1u]);
        }
    }
    // Every lane finishes reading before a later call clears the bins.
    workgroupBarrier();
    return BinRange(before, through - before);
}

// Per-bin counts for `histogram_256`, then running totals through each bin.
// Every call clears it before counting.
var<workgroup> histogram_256_bins: array<atomic<u32>, 256>;

/// Counts how many lanes pass each `bin` from `0` to `255`, and returns
/// the range of bin `query`.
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
/// don't contribute. To read every bin when `WORKGROUP_SIZE` is below `256`,
/// call again with other queries, as the module example does.
///
/// Results may differ between lanes and are not workgroup-uniform.
///
/// Uses one 1024-byte workgroup variable per entry point.
public fn histogram_256(bin: u32, query: u32, ctx: WorkgroupContext) -> BinRange {
    require_workgroup_config();
    let lane = ctx.index;

    // Clear every bin, striding when there are more bins than lanes.
    for(var b = lane; b < 256u; b += WORKGROUP_SIZE) {
        atomicStore(&histogram_256_bins[b], 0u);
    }
    workgroupBarrier();

    // Count each lane's bin; out-of-range bins are ignored.
    if bin < 256u {
        atomicAdd(&histogram_256_bins[bin], 1u);
    }
    workgroupBarrier();

    // Lane `0` replaces each count with the running total through its bin.
    if lane == 0u {
        var running = 0u;
        for(var b = 0u; b < 256u; b++) {
            running += atomicLoad(&histogram_256_bins[b]);
            atomicStore(&histogram_256_bins[b], running);
        }
    }
    workgroupBarrier();

    // A bin's range runs from the previous bin's running total up to its own.
    // Queries past the last bin get an empty range at the overall total.
    let through = atomicLoad(&histogram_256_bins[min(query, 255u)]);
    var before = through;
    if query < 256u {
        before = 0u;
        if query > 0u {
            before = atomicLoad(&histogram_256_bins[query - 1u]);
        }
    }
    // Every lane finishes reading before a later call clears the bins.
    workgroupBarrier();
    return BinRange(before, through - before);
}
