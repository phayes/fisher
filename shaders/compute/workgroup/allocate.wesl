// Generated from src/shaders/compute/workgroup/allocate.wesl.j2. Do not edit.
//! A workgroup collective that gives each lane its own range of output slots, in no
//! particular order.
//!
//! - `allocate_ranges`: reserve `count` slots per lane; receive a `RangeAllocation`.
//! - `RangeAllocation`: this lane's `offset` and the workgroup's `total` slots.
//!
//! This entry point packs the nonzero values of `input` into the start of `output`,
//! in an unspecified order, and stores how many it kept:
//!
//! ```wesl
//! public import fisher::compute_config::WORKGROUP_SIZE;
//! import fisher::compute_config::WorkgroupContext;
//! import fisher::compute::workgroup::allocate::allocate_ranges;
//!
//! @group(0) @binding(0) var<storage, read> input: array<u32>;
//! @group(0) @binding(1) var<storage, read_write> output: array<u32>;
//! @group(0) @binding(2) var<storage, read_write> kept: u32;
//!
//! @compute @workgroup_size(WORKGROUP_SIZE)
//! fn main(ctx: WorkgroupContext) {
//!     // Lanes past the end of `input` still call `allocate_ranges`, asking for zero slots.
//!     var value = 0u;
//!     if ctx.index < arrayLength(&input) {
//!         value = input[ctx.index];
//!     }
//!     let keep = value != 0u;
//!     let range = allocate_ranges(select(0u, 1u, keep), ctx);
//!     if keep && range.offset < arrayLength(&output) {
//!         output[range.offset] = value;
//!     }
//!     if ctx.index == 0u {
//!         kept = range.total;
//!     }
//! }
//! ```
//!
//! - Bind `output` with room for every kept value and dispatch one workgroup.
//!   Only the first `WORKGROUP_SIZE` input values are processed.
//! - Use `allocate_ranges` when each lane needs its own space and the order does
//!   not matter. For output in lane order, use `exclusive_scan_sum_u32` from
//!   `fisher::compute::workgroup::scan` instead.
//! - `total` is the same on every lane but not workgroup-uniform. Before branching
//!   on it around more collectives, publish it with `broadcast_u32` from
//!   `fisher::compute::workgroup::vote`:
//!
//! ```wesl
//! let total = broadcast_u32(range.total, 0u, ctx);
//! ```

import fisher::compute_config::{WorkgroupContext, require_workgroup_config};

// The next free slot. Zero between calls: workgroup memory starts zeroed, and
// every call resets it before returning.
var<workgroup> allocation_counter: atomic<u32>;

/// One lane's share of an allocation made by `allocate_ranges`.
public struct RangeAllocation {
    /// This lane's first slot. Its range is `offset` up to, but not including,
    /// `offset + count`.
    offset: u32,
    /// The sum of every lane's `count`, modulo 2^32. The same on every lane, but
    /// not workgroup-uniform.
    total: u32,
}

/// Every lane receives its own range of `count` slots and the workgroup's total.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass a `count` of `0` from inactive lanes;
/// - keep the sum of all `count` values below 2^32.
///
/// The ranges of lanes with a nonzero `count` don't overlap and together cover `0`
/// up to, but not including, `total` exactly. Inactive lanes get an empty range
/// with `offset` at most `total`. If the sum reaches 2^32, this is not detected:
/// `total` and the offsets wrap and ranges may overlap.
///
/// There is no ordering guarantee: offsets need not follow `ctx.index`, and there
/// is no guarantee of the same order between runs, feature settings or adapters.
///
/// `offset` may differ between lanes. `total` is the same on every lane but not
/// workgroup-uniform; publish it with `broadcast_u32(result.total, 0u, ctx)` from
/// `fisher::compute::workgroup::vote` before branching on it around more
/// collectives.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// No fixed subgroup size, divisibility requirement or subgroup-size override is
/// needed.
///
/// Uses 4 bytes of private workgroup storage per entry point and no
/// `fisher::scratch` bank. That variable counts as 16 bytes toward the device's
/// workgroup storage limit. Back-to-back calls are safe. Device limits must cover
/// this storage plus your own.
public fn allocate_ranges(count: u32, ctx: WorkgroupContext) -> RangeAllocation {
    require_workgroup_config();
    var offset = 0u;

    @if(subgroups) {
        // Each subgroup makes one reservation for all its lanes, then splits it.
        let within = subgroupExclusiveAdd(count);
        let group_total = subgroupAdd(count);
        // Elect the subgroup's first active invocation using its workgroup index.
        let leader = subgroupBroadcastFirst(ctx.index);
        var reserved = 0u;
        if ctx.index == leader {
            reserved = atomicAdd(&allocation_counter, group_total);
        }
        // The first active invocation is the leader, so this shares its reservation.
        offset = subgroupBroadcastFirst(reserved) + within;
    }
    @if(!subgroups) {
        offset = atomicAdd(&allocation_counter, count);
    }

    // Every reservation is complete before any lane reads the total.
    workgroupBarrier();
    let total = atomicLoad(&allocation_counter);
    // Every lane has read the total before lane `0` resets the counter.
    workgroupBarrier();
    if ctx.index == 0u {
        atomicStore(&allocation_counter, 0u);
    }
    // The reset is visible before any later call reserves slots.
    workgroupBarrier();
    return RangeAllocation(offset, total);
}
