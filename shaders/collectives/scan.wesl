// Generated from src/shaders/collectives/scan.wesl.j2. Do not edit.
//! [Running sums](https://en.wikipedia.org/wiki/Prefix_sum), minimums and maximums across a workgroup, in `ctx.index` order.
//! Each invocation (lane) receives the running value at its own position.
//!
//! The sum, min and max scans each have `f32`, `i32` and `u32` variants, and
//! variants for vectors of two to four components of these types, which scan
//! each component separately;
//! `inclusive_scan_sum_total_u32` also returns the workgroup's total. An inclusive scan includes the lane's
//! own value; an exclusive scan stops just before it. For inputs `3`, `1`, `4`, `1`,
//! the inclusive sums are `3`, `4`, `8`, `9` and the exclusive sums are `0`, `3`,
//! `4`, `8`.
//!
//! This example turns per-lane item counts into starting offsets in a packed
//! output buffer:
//!
//! ```wesl
//! public import nibe_gpu::workgroup::WORKGROUP_SIZE;
//! import nibe_gpu::workgroup::WorkgroupContext;
//! import nibe_gpu::collectives::scan::exclusive_scan_sum_u32;
//!
//! @group(0) @binding(0) var<storage, read> counts: array<u32>;
//! @group(0) @binding(1) var<storage, read_write> offsets: array<u32>;
//!
//! @compute @workgroup_size(WORKGROUP_SIZE)
//! fn main(ctx: WorkgroupContext) {
//!     // Lanes with no count pass zero so they contribute nothing to the sum.
//!     let in_range = ctx.index < arrayLength(&counts);
//!     var count = 0u;
//!     if in_range {
//!         count = counts[ctx.index];
//!     }
//!     // All lanes must call the scan, including those that skip the buffer accesses.
//!     let offset = exclusive_scan_sum_u32(count, ctx);
//!     if in_range {
//!         offsets[ctx.index] = offset;
//!     }
//! }
//! ```
//!
//! Usage notes:
//!
//! - Every lane must reach each scan. Don't return early or call a scan inside
//!   a branch such as `if in_range`; lanes with nothing to contribute pass the
//!   identity, such as zero for a sum.
//! - Scans work within one workgroup. The example handles at most
//!   `WORKGROUP_SIZE` counts in one dispatched workgroup, with `offsets` at
//!   least as long as `counts`.
//! - For a single total rather than a running value per lane, use the reductions
//!   in `nibe_gpu::collectives::reduce`.
//! - For `u32` offsets and their total from one call, use `allocate_ranges_ordered`
//!   in `nibe_gpu::collectives::allocate`, or `inclusive_scan_sum_total_u32`.
//! - Cost: an inclusive scan takes `2 * ceil(log2(WORKGROUP_SIZE))` workgroup
//!   barriers, 12 at 64 lanes, and an exclusive scan up to 2 more. A one-lane
//!   workgroup takes none.
//! - With `subgroups`, a scan takes 2 barriers when the GPU numbers subgroup lanes
//!   in `ctx.index` order, as Apple M1 Max does. Otherwise it falls back to the
//!   cost above plus one barrier and the discarded subgroup work. Vector
//!   minimums and maximums take this path only above 128 lanes, and cost the
//!   same in both modes up to 128.

import nibe_gpu::workgroup::{WORKGROUP_SIZE, WorkgroupContext, require_workgroup_config};
import nibe_gpu::collectives::scratch::{scratch_1a, scratch_4a};

/// One lane's result from `inclusive_scan_sum_total_u32`.
public struct ScanTotal {
    /// The sum over this lane and every lane before it in `ctx.index` order,
    /// modulo 2^32.
    through: u32,
    /// The sum over every lane, modulo 2^32. The same on every lane, but not
    /// workgroup-uniform.
    total: u32,
}

// Set to `1` once any subgroup finds its lanes out of `ctx.index` order. The
// layout is fixed for the whole dispatch, so the flag is never cleared.
@if(subgroups)
var<workgroup> subgroup_layout_mismatch: atomic<u32>;

// Returns a subgroup ballot mask with the bits of the lowest `count` lanes
// set. Word `w` of a ballot covers lanes `32 * w` to `32 * w + 31`.
@if(subgroups)
fn ballot_low_bits(count: u32) -> vec4u {
    let counts = min(vec4u(count) - min(vec4u(count), vec4u(0u, 32u, 64u, 96u)), vec4u(32u));
    // A runtime shift by 32 wraps to a shift by 0, so full words use all ones
    // instead.
    let low_bits = (vec4u(1u) << (counts & vec4u(31u))) - vec4u(1u);
    return select(low_bits, vec4u(0xffffffffu), counts == vec4u(32u));
}

// Returns `true` when this subgroup's active lanes are its first `lanes`
// lanes, so that each lane's `rank` among them equals its subgroup invocation
// ID, the lane numbering that shuffles and ballots use. `lanes` is the number
// of active lanes. All lanes of the subgroup must call together.
@if(subgroups)
fn active_lanes_lead_subgroup(lanes: u32) -> bool {
    return all(subgroupBallot(true) == ballot_low_bits(lanes));
}

// Checks that this subgroup's lanes follow `ctx.index` order, and stores
// `through`, the subgroup's combined value, in `scratch_1a[ctx.subgroup_id]`.
// `rank` is this lane's position among its subgroup's active lanes, and `lanes`
// is their number. Pass `false` as `usable` from every lane of a subgroup whose
// own result can't be used, to force the workgroup path. Returns `true` when
// every subgroup in the workgroup is in order and usable; the result is
// workgroup-uniform. All lanes must call together. Ends with the barrier in
// `workgroupUniformLoad`, so every subgroup's value is visible; the caller
// must release `scratch_1a` after its last read.
@if(subgroups)
fn publish_subgroup_total(
    through: u32,
    rank: u32,
    lanes: u32,
    usable: bool,
    ctx: WorkgroupContext,
) -> bool {
    // In order means subgroups cover consecutive `ctx.index` ranges, one after another.
    let in_order = subgroupAll(usable && ctx.index == ctx.subgroup_id * ctx.subgroup_size + rank);
    // The last lane holds the combined value of its whole subgroup.
    if rank == lanes - 1u {
        scratch_1a[ctx.subgroup_id] = through;
        if !in_order {
            atomicStore(&subgroup_layout_mismatch, 1u);
        }
    }
    return workgroupUniformLoad(&subgroup_layout_mismatch) == 0u;
}

// Checks that this subgroup's lanes follow `ctx.index` order, and stores
// `through`, the subgroup's combined value, in `scratch_4a[ctx.subgroup_id]`.
// `rank` is this lane's position among its subgroup's active lanes, and `lanes`
// is their number. Pass `false` as `usable` from every lane of a subgroup whose
// own result can't be used, to force the workgroup path. Returns `true` when
// every subgroup in the workgroup is in order and usable; the result is
// workgroup-uniform. All lanes must call together. Ends with the barrier in
// `workgroupUniformLoad`, so every subgroup's value is visible; the caller
// must release `scratch_4a` after its last read.
@if(subgroups)
fn publish_subgroup_total_vector(
    through: vec4<u32>,
    rank: u32,
    lanes: u32,
    usable: bool,
    ctx: WorkgroupContext,
) -> bool {
    // In order means subgroups cover consecutive `ctx.index` ranges, one after another.
    let in_order = subgroupAll(usable && ctx.index == ctx.subgroup_id * ctx.subgroup_size + rank);
    // The last lane holds the combined value of its whole subgroup.
    if rank == lanes - 1u {
        scratch_4a[ctx.subgroup_id] = through;
        if !in_order {
            atomicStore(&subgroup_layout_mismatch, 1u);
        }
    }
    return workgroupUniformLoad(&subgroup_layout_mismatch) == 0u;
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_1a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_sum_f32(value: f32, lane: u32, span: u32) -> f32 {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<f32>(scratch_1a[lane - offset]);
            running = earlier + running;
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the sum of the values that earlier subgroups stored in `scratch_1a`
// through `publish_subgroup_total`, or `0.0` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_sum_f32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> f32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = 0.0;
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<f32>(scratch_1a[slot]);
        running = earlier + running;
    }
    return subgroupAdd(running);
}

/// Returns the sum of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `0.0` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Rounding can lose precision, especially when positive and negative values
/// nearly cancel.
/// Additions are grouped in parallel, so results can differ from a
/// left-to-right sum, from other workgroup sizes, from other backends and
/// between `subgroups` settings; no error bound is promised.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_sum
/// @variant type=f32
/// @scratch 1a
public fn inclusive_scan_sum_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroupInclusiveAdd(value);
        let running = through;
        let usable = true;

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_sum_f32(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_sum_f32(value, lane, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `0.0` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Rounding can lose precision, especially when positive and negative values
/// nearly cancel.
/// Additions are grouped in parallel, so results can differ from a
/// left-to-right sum, from other workgroup sizes, from other backends and
/// between `subgroups` settings; no error bound is promised.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `0.0`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_sum
/// @variant type=f32
/// @scratch 1a
public fn exclusive_scan_sum_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return 0.0;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let running = subgroupExclusiveAdd(value);
        let through = running + value;
        let usable = true;

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_sum_f32(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = 0.0;
    if lane > 0u {
        shifted = bitcast<f32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_sum_f32(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_1a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_sum_i32(value: i32, lane: u32, span: u32) -> i32 {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<i32>(scratch_1a[lane - offset]);
            running = earlier + running;
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the sum of the values that earlier subgroups stored in `scratch_1a`
// through `publish_subgroup_total`, or `0i` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_sum_i32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> i32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = 0i;
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<i32>(scratch_1a[slot]);
        running = earlier + running;
    }
    return subgroupAdd(running);
}

/// Returns the sum of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `0i` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Integer sums wrap modulo 2^32.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_sum
/// @variant type=i32
/// @scratch 1a
public fn inclusive_scan_sum_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroupInclusiveAdd(value);
        let running = through;
        let usable = true;

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_sum_i32(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_sum_i32(value, lane, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `0i` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Integer sums wrap modulo 2^32.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `0i`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_sum
/// @variant type=i32
/// @scratch 1a
public fn exclusive_scan_sum_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return 0i;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let running = subgroupExclusiveAdd(value);
        let through = running + value;
        let usable = true;

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_sum_i32(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = 0i;
    if lane > 0u {
        shifted = bitcast<i32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_sum_i32(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_1a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_sum_u32(value: u32, lane: u32, span: u32) -> u32 {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<u32>(scratch_1a[lane - offset]);
            running = earlier + running;
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the sum of the values that earlier subgroups stored in `scratch_1a`
// through `publish_subgroup_total`, or `0u` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_sum_u32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> u32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = 0u;
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<u32>(scratch_1a[slot]);
        running = earlier + running;
    }
    return subgroupAdd(running);
}

/// Returns the sum of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `0u` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Integer sums wrap modulo 2^32.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_sum
/// @variant type=u32
/// @scratch 1a
public fn inclusive_scan_sum_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroupInclusiveAdd(value);
        let running = through;
        let usable = true;

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_sum_u32(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_sum_u32(value, lane, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `0u` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Integer sums wrap modulo 2^32.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `0u`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_sum
/// @variant type=u32
/// @scratch 1a
public fn exclusive_scan_sum_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return 0u;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let running = subgroupExclusiveAdd(value);
        let through = running + value;
        let usable = true;

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_sum_u32(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = 0u;
    if lane > 0u {
        shifted = bitcast<u32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_sum_u32(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_sum_vec2f(value: vec2f, lane: u32, span: u32) -> vec2f {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec2u>(running), 0u, 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec2f>(scratch_4a[lane - offset].xy);
            running = earlier + running;
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the sum of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec2f(0.0)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_sum_vec2f(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec2f {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec2f(0.0);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec2f>(scratch_4a[slot].xy);
        running = earlier + running;
    }
    return subgroupAdd(running);
}

/// Returns the sum of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2f(0.0)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Rounding can lose precision, especially when positive and negative values
/// nearly cancel.
/// Additions are grouped in parallel, so results can differ from a
/// left-to-right sum, from other workgroup sizes, from other backends and
/// between `subgroups` settings; no error bound is promised.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_sum
/// @variant type=vec2f
/// @scratch 4a
public fn inclusive_scan_sum_vec2f(value: vec2f, ctx: WorkgroupContext) -> vec2f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroupInclusiveAdd(value);
        let running = through;
        let usable = true;

        if publish_subgroup_total_vector(
                vec4u(bitcast<vec2u>(through), 0u, 0u),
                rank,
                lanes,
                usable,
                ctx,
            ) {
            let earlier = subgroup_prefix_sum_vec2f(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_sum_vec2f(value, lane, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2f(0.0)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Rounding can lose precision, especially when positive and negative values
/// nearly cancel.
/// Additions are grouped in parallel, so results can differ from a
/// left-to-right sum, from other workgroup sizes, from other backends and
/// between `subgroups` settings; no error bound is promised.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec2f(0.0)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_sum
/// @variant type=vec2f
/// @scratch 4a
public fn exclusive_scan_sum_vec2f(value: vec2f, ctx: WorkgroupContext) -> vec2f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec2f(0.0);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let running = subgroupExclusiveAdd(value);
        let through = running + value;
        let usable = true;

        if publish_subgroup_total_vector(
                vec4u(bitcast<vec2u>(through), 0u, 0u),
                rank,
                lanes,
                usable,
                ctx,
            ) {
            let earlier = subgroup_prefix_sum_vec2f(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec2u>(value), 0u, 0u);
    workgroupBarrier();
    var shifted = vec2f(0.0);
    if lane > 0u {
        shifted = bitcast<vec2f>(scratch_4a[lane - 1u].xy);
    }
    workgroupBarrier();
    return scan_sum_vec2f(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_sum_vec2i(value: vec2i, lane: u32, span: u32) -> vec2i {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec2u>(running), 0u, 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec2i>(scratch_4a[lane - offset].xy);
            running = earlier + running;
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the sum of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec2i(0i)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_sum_vec2i(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec2i {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec2i(0i);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec2i>(scratch_4a[slot].xy);
        running = earlier + running;
    }
    return subgroupAdd(running);
}

/// Returns the sum of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2i(0i)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer sums wrap modulo 2^32.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_sum
/// @variant type=vec2i
/// @scratch 4a
public fn inclusive_scan_sum_vec2i(value: vec2i, ctx: WorkgroupContext) -> vec2i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroupInclusiveAdd(value);
        let running = through;
        let usable = true;

        if publish_subgroup_total_vector(
                vec4u(bitcast<vec2u>(through), 0u, 0u),
                rank,
                lanes,
                usable,
                ctx,
            ) {
            let earlier = subgroup_prefix_sum_vec2i(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_sum_vec2i(value, lane, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2i(0i)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer sums wrap modulo 2^32.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec2i(0i)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_sum
/// @variant type=vec2i
/// @scratch 4a
public fn exclusive_scan_sum_vec2i(value: vec2i, ctx: WorkgroupContext) -> vec2i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec2i(0i);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let running = subgroupExclusiveAdd(value);
        let through = running + value;
        let usable = true;

        if publish_subgroup_total_vector(
                vec4u(bitcast<vec2u>(through), 0u, 0u),
                rank,
                lanes,
                usable,
                ctx,
            ) {
            let earlier = subgroup_prefix_sum_vec2i(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec2u>(value), 0u, 0u);
    workgroupBarrier();
    var shifted = vec2i(0i);
    if lane > 0u {
        shifted = bitcast<vec2i>(scratch_4a[lane - 1u].xy);
    }
    workgroupBarrier();
    return scan_sum_vec2i(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_sum_vec2u(value: vec2u, lane: u32, span: u32) -> vec2u {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec2u>(running), 0u, 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec2u>(scratch_4a[lane - offset].xy);
            running = earlier + running;
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the sum of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec2u(0u)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_sum_vec2u(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec2u {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec2u(0u);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec2u>(scratch_4a[slot].xy);
        running = earlier + running;
    }
    return subgroupAdd(running);
}

/// Returns the sum of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2u(0u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer sums wrap modulo 2^32.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_sum
/// @variant type=vec2u
/// @scratch 4a
public fn inclusive_scan_sum_vec2u(value: vec2u, ctx: WorkgroupContext) -> vec2u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroupInclusiveAdd(value);
        let running = through;
        let usable = true;

        if publish_subgroup_total_vector(
                vec4u(bitcast<vec2u>(through), 0u, 0u),
                rank,
                lanes,
                usable,
                ctx,
            ) {
            let earlier = subgroup_prefix_sum_vec2u(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_sum_vec2u(value, lane, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2u(0u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer sums wrap modulo 2^32.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec2u(0u)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_sum
/// @variant type=vec2u
/// @scratch 4a
public fn exclusive_scan_sum_vec2u(value: vec2u, ctx: WorkgroupContext) -> vec2u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec2u(0u);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let running = subgroupExclusiveAdd(value);
        let through = running + value;
        let usable = true;

        if publish_subgroup_total_vector(
                vec4u(bitcast<vec2u>(through), 0u, 0u),
                rank,
                lanes,
                usable,
                ctx,
            ) {
            let earlier = subgroup_prefix_sum_vec2u(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec2u>(value), 0u, 0u);
    workgroupBarrier();
    var shifted = vec2u(0u);
    if lane > 0u {
        shifted = bitcast<vec2u>(scratch_4a[lane - 1u].xy);
    }
    workgroupBarrier();
    return scan_sum_vec2u(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_sum_vec3f(value: vec3f, lane: u32, span: u32) -> vec3f {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec3u>(running), 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec3f>(scratch_4a[lane - offset].xyz);
            running = earlier + running;
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the sum of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec3f(0.0)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_sum_vec3f(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec3f {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec3f(0.0);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec3f>(scratch_4a[slot].xyz);
        running = earlier + running;
    }
    return subgroupAdd(running);
}

/// Returns the sum of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3f(0.0)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Rounding can lose precision, especially when positive and negative values
/// nearly cancel.
/// Additions are grouped in parallel, so results can differ from a
/// left-to-right sum, from other workgroup sizes, from other backends and
/// between `subgroups` settings; no error bound is promised.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_sum
/// @variant type=vec3f
/// @scratch 4a
public fn inclusive_scan_sum_vec3f(value: vec3f, ctx: WorkgroupContext) -> vec3f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroupInclusiveAdd(value);
        let running = through;
        let usable = true;

        if publish_subgroup_total_vector(
                vec4u(bitcast<vec3u>(through), 0u),
                rank,
                lanes,
                usable,
                ctx,
            ) {
            let earlier = subgroup_prefix_sum_vec3f(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_sum_vec3f(value, lane, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3f(0.0)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Rounding can lose precision, especially when positive and negative values
/// nearly cancel.
/// Additions are grouped in parallel, so results can differ from a
/// left-to-right sum, from other workgroup sizes, from other backends and
/// between `subgroups` settings; no error bound is promised.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec3f(0.0)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_sum
/// @variant type=vec3f
/// @scratch 4a
public fn exclusive_scan_sum_vec3f(value: vec3f, ctx: WorkgroupContext) -> vec3f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec3f(0.0);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let running = subgroupExclusiveAdd(value);
        let through = running + value;
        let usable = true;

        if publish_subgroup_total_vector(
                vec4u(bitcast<vec3u>(through), 0u),
                rank,
                lanes,
                usable,
                ctx,
            ) {
            let earlier = subgroup_prefix_sum_vec3f(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec3u>(value), 0u);
    workgroupBarrier();
    var shifted = vec3f(0.0);
    if lane > 0u {
        shifted = bitcast<vec3f>(scratch_4a[lane - 1u].xyz);
    }
    workgroupBarrier();
    return scan_sum_vec3f(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_sum_vec3i(value: vec3i, lane: u32, span: u32) -> vec3i {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec3u>(running), 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec3i>(scratch_4a[lane - offset].xyz);
            running = earlier + running;
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the sum of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec3i(0i)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_sum_vec3i(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec3i {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec3i(0i);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec3i>(scratch_4a[slot].xyz);
        running = earlier + running;
    }
    return subgroupAdd(running);
}

/// Returns the sum of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3i(0i)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer sums wrap modulo 2^32.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_sum
/// @variant type=vec3i
/// @scratch 4a
public fn inclusive_scan_sum_vec3i(value: vec3i, ctx: WorkgroupContext) -> vec3i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroupInclusiveAdd(value);
        let running = through;
        let usable = true;

        if publish_subgroup_total_vector(
                vec4u(bitcast<vec3u>(through), 0u),
                rank,
                lanes,
                usable,
                ctx,
            ) {
            let earlier = subgroup_prefix_sum_vec3i(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_sum_vec3i(value, lane, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3i(0i)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer sums wrap modulo 2^32.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec3i(0i)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_sum
/// @variant type=vec3i
/// @scratch 4a
public fn exclusive_scan_sum_vec3i(value: vec3i, ctx: WorkgroupContext) -> vec3i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec3i(0i);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let running = subgroupExclusiveAdd(value);
        let through = running + value;
        let usable = true;

        if publish_subgroup_total_vector(
                vec4u(bitcast<vec3u>(through), 0u),
                rank,
                lanes,
                usable,
                ctx,
            ) {
            let earlier = subgroup_prefix_sum_vec3i(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec3u>(value), 0u);
    workgroupBarrier();
    var shifted = vec3i(0i);
    if lane > 0u {
        shifted = bitcast<vec3i>(scratch_4a[lane - 1u].xyz);
    }
    workgroupBarrier();
    return scan_sum_vec3i(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_sum_vec3u(value: vec3u, lane: u32, span: u32) -> vec3u {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec3u>(running), 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec3u>(scratch_4a[lane - offset].xyz);
            running = earlier + running;
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the sum of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec3u(0u)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_sum_vec3u(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec3u {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec3u(0u);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec3u>(scratch_4a[slot].xyz);
        running = earlier + running;
    }
    return subgroupAdd(running);
}

/// Returns the sum of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3u(0u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer sums wrap modulo 2^32.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_sum
/// @variant type=vec3u
/// @scratch 4a
public fn inclusive_scan_sum_vec3u(value: vec3u, ctx: WorkgroupContext) -> vec3u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroupInclusiveAdd(value);
        let running = through;
        let usable = true;

        if publish_subgroup_total_vector(
                vec4u(bitcast<vec3u>(through), 0u),
                rank,
                lanes,
                usable,
                ctx,
            ) {
            let earlier = subgroup_prefix_sum_vec3u(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_sum_vec3u(value, lane, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3u(0u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer sums wrap modulo 2^32.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec3u(0u)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_sum
/// @variant type=vec3u
/// @scratch 4a
public fn exclusive_scan_sum_vec3u(value: vec3u, ctx: WorkgroupContext) -> vec3u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec3u(0u);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let running = subgroupExclusiveAdd(value);
        let through = running + value;
        let usable = true;

        if publish_subgroup_total_vector(
                vec4u(bitcast<vec3u>(through), 0u),
                rank,
                lanes,
                usable,
                ctx,
            ) {
            let earlier = subgroup_prefix_sum_vec3u(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec3u>(value), 0u);
    workgroupBarrier();
    var shifted = vec3u(0u);
    if lane > 0u {
        shifted = bitcast<vec3u>(scratch_4a[lane - 1u].xyz);
    }
    workgroupBarrier();
    return scan_sum_vec3u(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_sum_vec4f(value: vec4f, lane: u32, span: u32) -> vec4f {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = bitcast<vec4u>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec4f>(scratch_4a[lane - offset]);
            running = earlier + running;
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the sum of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec4f(0.0)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_sum_vec4f(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec4f {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec4f(0.0);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec4f>(scratch_4a[slot]);
        running = earlier + running;
    }
    return subgroupAdd(running);
}

/// Returns the sum of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4f(0.0)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Rounding can lose precision, especially when positive and negative values
/// nearly cancel.
/// Additions are grouped in parallel, so results can differ from a
/// left-to-right sum, from other workgroup sizes, from other backends and
/// between `subgroups` settings; no error bound is promised.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_sum
/// @variant type=vec4f
/// @scratch 4a
public fn inclusive_scan_sum_vec4f(value: vec4f, ctx: WorkgroupContext) -> vec4f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroupInclusiveAdd(value);
        let running = through;
        let usable = true;

        if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_sum_vec4f(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_sum_vec4f(value, lane, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4f(0.0)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Rounding can lose precision, especially when positive and negative values
/// nearly cancel.
/// Additions are grouped in parallel, so results can differ from a
/// left-to-right sum, from other workgroup sizes, from other backends and
/// between `subgroups` settings; no error bound is promised.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec4f(0.0)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_sum
/// @variant type=vec4f
/// @scratch 4a
public fn exclusive_scan_sum_vec4f(value: vec4f, ctx: WorkgroupContext) -> vec4f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec4f(0.0);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let running = subgroupExclusiveAdd(value);
        let through = running + value;
        let usable = true;

        if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_sum_vec4f(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = bitcast<vec4u>(value);
    workgroupBarrier();
    var shifted = vec4f(0.0);
    if lane > 0u {
        shifted = bitcast<vec4f>(scratch_4a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_sum_vec4f(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_sum_vec4i(value: vec4i, lane: u32, span: u32) -> vec4i {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = bitcast<vec4u>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec4i>(scratch_4a[lane - offset]);
            running = earlier + running;
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the sum of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec4i(0i)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_sum_vec4i(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec4i {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec4i(0i);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec4i>(scratch_4a[slot]);
        running = earlier + running;
    }
    return subgroupAdd(running);
}

/// Returns the sum of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4i(0i)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer sums wrap modulo 2^32.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_sum
/// @variant type=vec4i
/// @scratch 4a
public fn inclusive_scan_sum_vec4i(value: vec4i, ctx: WorkgroupContext) -> vec4i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroupInclusiveAdd(value);
        let running = through;
        let usable = true;

        if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_sum_vec4i(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_sum_vec4i(value, lane, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4i(0i)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer sums wrap modulo 2^32.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec4i(0i)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_sum
/// @variant type=vec4i
/// @scratch 4a
public fn exclusive_scan_sum_vec4i(value: vec4i, ctx: WorkgroupContext) -> vec4i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec4i(0i);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let running = subgroupExclusiveAdd(value);
        let through = running + value;
        let usable = true;

        if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_sum_vec4i(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = bitcast<vec4u>(value);
    workgroupBarrier();
    var shifted = vec4i(0i);
    if lane > 0u {
        shifted = bitcast<vec4i>(scratch_4a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_sum_vec4i(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_sum_vec4u(value: vec4u, lane: u32, span: u32) -> vec4u {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = bitcast<vec4u>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec4u>(scratch_4a[lane - offset]);
            running = earlier + running;
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the sum of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec4u(0u)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_sum_vec4u(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec4u {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec4u(0u);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec4u>(scratch_4a[slot]);
        running = earlier + running;
    }
    return subgroupAdd(running);
}

/// Returns the sum of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4u(0u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer sums wrap modulo 2^32.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_sum
/// @variant type=vec4u
/// @scratch 4a
public fn inclusive_scan_sum_vec4u(value: vec4u, ctx: WorkgroupContext) -> vec4u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroupInclusiveAdd(value);
        let running = through;
        let usable = true;

        if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_sum_vec4u(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_sum_vec4u(value, lane, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4u(0u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer sums wrap modulo 2^32.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec4u(0u)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_sum
/// @variant type=vec4u
/// @scratch 4a
public fn exclusive_scan_sum_vec4u(value: vec4u, ctx: WorkgroupContext) -> vec4u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec4u(0u);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let running = subgroupExclusiveAdd(value);
        let through = running + value;
        let usable = true;

        if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_sum_vec4u(rank, lanes, ctx);
            let result = earlier + running;
            // Every lane has read the stored values before another collective reuses `scratch_4a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = bitcast<vec4u>(value);
    workgroupBarrier();
    var shifted = vec4u(0u);
    if lane > 0u {
        shifted = bitcast<vec4u>(scratch_4a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_sum_vec4u(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_1a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_min_f32(value: f32, lane: u32, span: u32) -> f32 {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<f32>(scratch_1a[lane - offset]);
            running = min(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the min of the values that earlier subgroups stored in `scratch_1a`
// through `publish_subgroup_total`, or `bitcast<f32>(0x7f7fffffu)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_min_f32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> f32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = bitcast<f32>(0x7f7fffffu);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<f32>(scratch_1a[slot]);
        running = min(earlier, running);
    }
    return subgroupMin(running);
}

// Returns the min of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_min_f32(value: f32, rank: u32) -> f32 {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = min(earlier, running);
        }
    }

    return running;
}

/// Returns the min of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `bitcast<f32>(0x7f7fffffu)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Float comparisons are exact.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_min
/// @variant type=f32
/// @scratch 1a
public fn inclusive_scan_min_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        // The shuffles need the active lanes to lead the subgroup.
        let through = subgroup_inclusive_min_f32(value, rank);
        let usable = active_lanes_lead_subgroup(lanes);

        let running = through;

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_min_f32(rank, lanes, ctx);
            let result = min(earlier, running);
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_min_f32(value, lane, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `bitcast<f32>(0x7f7fffffu)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Float comparisons are exact.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `bitcast<f32>(0x7f7fffffu)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_min
/// @variant type=f32
/// @scratch 1a
public fn exclusive_scan_min_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return bitcast<f32>(0x7f7fffffu);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        // The shuffles need the active lanes to lead the subgroup.
        let through = subgroup_inclusive_min_f32(value, rank);
        let usable = active_lanes_lead_subgroup(lanes);

        let below = subgroupShuffleUp(through, 1u);
        let running = select(bitcast<f32>(0x7f7fffffu), below, rank > 0u);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_min_f32(rank, lanes, ctx);
            let result = min(earlier, running);
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = bitcast<f32>(0x7f7fffffu);
    if lane > 0u {
        shifted = bitcast<f32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_min_f32(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_1a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_min_i32(value: i32, lane: u32, span: u32) -> i32 {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<i32>(scratch_1a[lane - offset]);
            running = min(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the min of the values that earlier subgroups stored in `scratch_1a`
// through `publish_subgroup_total`, or `2147483647i` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_min_i32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> i32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = 2147483647i;
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<i32>(scratch_1a[slot]);
        running = min(earlier, running);
    }
    return subgroupMin(running);
}

// Returns the min of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_min_i32(value: i32, rank: u32) -> i32 {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = min(earlier, running);
        }
    }

    return running;
}

/// Returns the min of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `2147483647i` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_min
/// @variant type=i32
/// @scratch 1a
public fn inclusive_scan_min_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        // The shuffles need the active lanes to lead the subgroup.
        let through = subgroup_inclusive_min_i32(value, rank);
        let usable = active_lanes_lead_subgroup(lanes);

        let running = through;

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_min_i32(rank, lanes, ctx);
            let result = min(earlier, running);
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_min_i32(value, lane, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `2147483647i` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `2147483647i`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_min
/// @variant type=i32
/// @scratch 1a
public fn exclusive_scan_min_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return 2147483647i;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        // The shuffles need the active lanes to lead the subgroup.
        let through = subgroup_inclusive_min_i32(value, rank);
        let usable = active_lanes_lead_subgroup(lanes);

        let below = subgroupShuffleUp(through, 1u);
        let running = select(2147483647i, below, rank > 0u);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_min_i32(rank, lanes, ctx);
            let result = min(earlier, running);
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = 2147483647i;
    if lane > 0u {
        shifted = bitcast<i32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_min_i32(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_1a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_min_u32(value: u32, lane: u32, span: u32) -> u32 {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<u32>(scratch_1a[lane - offset]);
            running = min(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the min of the values that earlier subgroups stored in `scratch_1a`
// through `publish_subgroup_total`, or `4294967295u` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_min_u32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> u32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = 4294967295u;
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<u32>(scratch_1a[slot]);
        running = min(earlier, running);
    }
    return subgroupMin(running);
}

// Returns the min of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_min_u32(value: u32, rank: u32) -> u32 {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = min(earlier, running);
        }
    }

    return running;
}

/// Returns the min of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `4294967295u` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_min
/// @variant type=u32
/// @scratch 1a
public fn inclusive_scan_min_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        // The shuffles need the active lanes to lead the subgroup.
        let through = subgroup_inclusive_min_u32(value, rank);
        let usable = active_lanes_lead_subgroup(lanes);

        let running = through;

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_min_u32(rank, lanes, ctx);
            let result = min(earlier, running);
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_min_u32(value, lane, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `4294967295u` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `4294967295u`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_min
/// @variant type=u32
/// @scratch 1a
public fn exclusive_scan_min_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return 4294967295u;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        // The shuffles need the active lanes to lead the subgroup.
        let through = subgroup_inclusive_min_u32(value, rank);
        let usable = active_lanes_lead_subgroup(lanes);

        let below = subgroupShuffleUp(through, 1u);
        let running = select(4294967295u, below, rank > 0u);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_min_u32(rank, lanes, ctx);
            let result = min(earlier, running);
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = 4294967295u;
    if lane > 0u {
        shifted = bitcast<u32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_min_u32(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_min_vec2f(value: vec2f, lane: u32, span: u32) -> vec2f {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec2u>(running), 0u, 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec2f>(scratch_4a[lane - offset].xy);
            running = min(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the min of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec2f(bitcast<f32>(0x7f7fffffu))` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_min_vec2f(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec2f {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec2f(bitcast<f32>(0x7f7fffffu));
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec2f>(scratch_4a[slot].xy);
        running = min(earlier, running);
    }
    return subgroupMin(running);
}

// Returns the min of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_min_vec2f(value: vec2f, rank: u32) -> vec2f {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = min(earlier, running);
        }
    }

    return running;
}

/// Returns the min of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2f(bitcast<f32>(0x7f7fffffu))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Float comparisons are exact.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_min
/// @variant type=vec2f
/// @scratch 4a
public fn inclusive_scan_min_vec2f(value: vec2f, ctx: WorkgroupContext) -> vec2f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec2f(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec2u>(through), 0u, 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_min_vec2f(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_min_vec2f(value, lane, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2f(bitcast<f32>(0x7f7fffffu))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Float comparisons are exact.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec2f(bitcast<f32>(0x7f7fffffu))`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_min
/// @variant type=vec2f
/// @scratch 4a
public fn exclusive_scan_min_vec2f(value: vec2f, ctx: WorkgroupContext) -> vec2f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec2f(bitcast<f32>(0x7f7fffffu));
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec2f(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec2f(bitcast<f32>(0x7f7fffffu)), below, rank > 0u);

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec2u>(through), 0u, 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_min_vec2f(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec2u>(value), 0u, 0u);
    workgroupBarrier();
    var shifted = vec2f(bitcast<f32>(0x7f7fffffu));
    if lane > 0u {
        shifted = bitcast<vec2f>(scratch_4a[lane - 1u].xy);
    }
    workgroupBarrier();
    return scan_min_vec2f(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_min_vec2i(value: vec2i, lane: u32, span: u32) -> vec2i {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec2u>(running), 0u, 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec2i>(scratch_4a[lane - offset].xy);
            running = min(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the min of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec2i(2147483647i)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_min_vec2i(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec2i {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec2i(2147483647i);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec2i>(scratch_4a[slot].xy);
        running = min(earlier, running);
    }
    return subgroupMin(running);
}

// Returns the min of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_min_vec2i(value: vec2i, rank: u32) -> vec2i {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = min(earlier, running);
        }
    }

    return running;
}

/// Returns the min of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2i(2147483647i)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_min
/// @variant type=vec2i
/// @scratch 4a
public fn inclusive_scan_min_vec2i(value: vec2i, ctx: WorkgroupContext) -> vec2i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec2i(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec2u>(through), 0u, 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_min_vec2i(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_min_vec2i(value, lane, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2i(2147483647i)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec2i(2147483647i)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_min
/// @variant type=vec2i
/// @scratch 4a
public fn exclusive_scan_min_vec2i(value: vec2i, ctx: WorkgroupContext) -> vec2i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec2i(2147483647i);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec2i(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec2i(2147483647i), below, rank > 0u);

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec2u>(through), 0u, 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_min_vec2i(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec2u>(value), 0u, 0u);
    workgroupBarrier();
    var shifted = vec2i(2147483647i);
    if lane > 0u {
        shifted = bitcast<vec2i>(scratch_4a[lane - 1u].xy);
    }
    workgroupBarrier();
    return scan_min_vec2i(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_min_vec2u(value: vec2u, lane: u32, span: u32) -> vec2u {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec2u>(running), 0u, 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec2u>(scratch_4a[lane - offset].xy);
            running = min(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the min of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec2u(4294967295u)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_min_vec2u(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec2u {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec2u(4294967295u);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec2u>(scratch_4a[slot].xy);
        running = min(earlier, running);
    }
    return subgroupMin(running);
}

// Returns the min of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_min_vec2u(value: vec2u, rank: u32) -> vec2u {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = min(earlier, running);
        }
    }

    return running;
}

/// Returns the min of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2u(4294967295u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_min
/// @variant type=vec2u
/// @scratch 4a
public fn inclusive_scan_min_vec2u(value: vec2u, ctx: WorkgroupContext) -> vec2u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec2u(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec2u>(through), 0u, 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_min_vec2u(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_min_vec2u(value, lane, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2u(4294967295u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec2u(4294967295u)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_min
/// @variant type=vec2u
/// @scratch 4a
public fn exclusive_scan_min_vec2u(value: vec2u, ctx: WorkgroupContext) -> vec2u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec2u(4294967295u);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec2u(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec2u(4294967295u), below, rank > 0u);

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec2u>(through), 0u, 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_min_vec2u(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec2u>(value), 0u, 0u);
    workgroupBarrier();
    var shifted = vec2u(4294967295u);
    if lane > 0u {
        shifted = bitcast<vec2u>(scratch_4a[lane - 1u].xy);
    }
    workgroupBarrier();
    return scan_min_vec2u(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_min_vec3f(value: vec3f, lane: u32, span: u32) -> vec3f {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec3u>(running), 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec3f>(scratch_4a[lane - offset].xyz);
            running = min(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the min of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec3f(bitcast<f32>(0x7f7fffffu))` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_min_vec3f(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec3f {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec3f(bitcast<f32>(0x7f7fffffu));
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec3f>(scratch_4a[slot].xyz);
        running = min(earlier, running);
    }
    return subgroupMin(running);
}

// Returns the min of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_min_vec3f(value: vec3f, rank: u32) -> vec3f {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = min(earlier, running);
        }
    }

    return running;
}

/// Returns the min of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3f(bitcast<f32>(0x7f7fffffu))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Float comparisons are exact.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_min
/// @variant type=vec3f
/// @scratch 4a
public fn inclusive_scan_min_vec3f(value: vec3f, ctx: WorkgroupContext) -> vec3f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec3f(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec3u>(through), 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_min_vec3f(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_min_vec3f(value, lane, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3f(bitcast<f32>(0x7f7fffffu))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Float comparisons are exact.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec3f(bitcast<f32>(0x7f7fffffu))`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_min
/// @variant type=vec3f
/// @scratch 4a
public fn exclusive_scan_min_vec3f(value: vec3f, ctx: WorkgroupContext) -> vec3f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec3f(bitcast<f32>(0x7f7fffffu));
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec3f(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec3f(bitcast<f32>(0x7f7fffffu)), below, rank > 0u);

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec3u>(through), 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_min_vec3f(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec3u>(value), 0u);
    workgroupBarrier();
    var shifted = vec3f(bitcast<f32>(0x7f7fffffu));
    if lane > 0u {
        shifted = bitcast<vec3f>(scratch_4a[lane - 1u].xyz);
    }
    workgroupBarrier();
    return scan_min_vec3f(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_min_vec3i(value: vec3i, lane: u32, span: u32) -> vec3i {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec3u>(running), 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec3i>(scratch_4a[lane - offset].xyz);
            running = min(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the min of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec3i(2147483647i)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_min_vec3i(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec3i {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec3i(2147483647i);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec3i>(scratch_4a[slot].xyz);
        running = min(earlier, running);
    }
    return subgroupMin(running);
}

// Returns the min of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_min_vec3i(value: vec3i, rank: u32) -> vec3i {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = min(earlier, running);
        }
    }

    return running;
}

/// Returns the min of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3i(2147483647i)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_min
/// @variant type=vec3i
/// @scratch 4a
public fn inclusive_scan_min_vec3i(value: vec3i, ctx: WorkgroupContext) -> vec3i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec3i(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec3u>(through), 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_min_vec3i(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_min_vec3i(value, lane, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3i(2147483647i)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec3i(2147483647i)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_min
/// @variant type=vec3i
/// @scratch 4a
public fn exclusive_scan_min_vec3i(value: vec3i, ctx: WorkgroupContext) -> vec3i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec3i(2147483647i);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec3i(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec3i(2147483647i), below, rank > 0u);

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec3u>(through), 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_min_vec3i(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec3u>(value), 0u);
    workgroupBarrier();
    var shifted = vec3i(2147483647i);
    if lane > 0u {
        shifted = bitcast<vec3i>(scratch_4a[lane - 1u].xyz);
    }
    workgroupBarrier();
    return scan_min_vec3i(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_min_vec3u(value: vec3u, lane: u32, span: u32) -> vec3u {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec3u>(running), 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec3u>(scratch_4a[lane - offset].xyz);
            running = min(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the min of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec3u(4294967295u)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_min_vec3u(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec3u {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec3u(4294967295u);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec3u>(scratch_4a[slot].xyz);
        running = min(earlier, running);
    }
    return subgroupMin(running);
}

// Returns the min of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_min_vec3u(value: vec3u, rank: u32) -> vec3u {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = min(earlier, running);
        }
    }

    return running;
}

/// Returns the min of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3u(4294967295u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_min
/// @variant type=vec3u
/// @scratch 4a
public fn inclusive_scan_min_vec3u(value: vec3u, ctx: WorkgroupContext) -> vec3u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec3u(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec3u>(through), 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_min_vec3u(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_min_vec3u(value, lane, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3u(4294967295u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec3u(4294967295u)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_min
/// @variant type=vec3u
/// @scratch 4a
public fn exclusive_scan_min_vec3u(value: vec3u, ctx: WorkgroupContext) -> vec3u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec3u(4294967295u);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec3u(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec3u(4294967295u), below, rank > 0u);

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec3u>(through), 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_min_vec3u(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec3u>(value), 0u);
    workgroupBarrier();
    var shifted = vec3u(4294967295u);
    if lane > 0u {
        shifted = bitcast<vec3u>(scratch_4a[lane - 1u].xyz);
    }
    workgroupBarrier();
    return scan_min_vec3u(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_min_vec4f(value: vec4f, lane: u32, span: u32) -> vec4f {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = bitcast<vec4u>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec4f>(scratch_4a[lane - offset]);
            running = min(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the min of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec4f(bitcast<f32>(0x7f7fffffu))` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_min_vec4f(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec4f {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec4f(bitcast<f32>(0x7f7fffffu));
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec4f>(scratch_4a[slot]);
        running = min(earlier, running);
    }
    return subgroupMin(running);
}

// Returns the min of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_min_vec4f(value: vec4f, rank: u32) -> vec4f {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = min(earlier, running);
        }
    }

    return running;
}

/// Returns the min of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4f(bitcast<f32>(0x7f7fffffu))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Float comparisons are exact.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_min
/// @variant type=vec4f
/// @scratch 4a
public fn inclusive_scan_min_vec4f(value: vec4f, ctx: WorkgroupContext) -> vec4f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec4f(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
                let earlier = subgroup_prefix_min_vec4f(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_min_vec4f(value, lane, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4f(bitcast<f32>(0x7f7fffffu))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Float comparisons are exact.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec4f(bitcast<f32>(0x7f7fffffu))`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_min
/// @variant type=vec4f
/// @scratch 4a
public fn exclusive_scan_min_vec4f(value: vec4f, ctx: WorkgroupContext) -> vec4f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec4f(bitcast<f32>(0x7f7fffffu));
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec4f(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec4f(bitcast<f32>(0x7f7fffffu)), below, rank > 0u);

            if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
                let earlier = subgroup_prefix_min_vec4f(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = bitcast<vec4u>(value);
    workgroupBarrier();
    var shifted = vec4f(bitcast<f32>(0x7f7fffffu));
    if lane > 0u {
        shifted = bitcast<vec4f>(scratch_4a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_min_vec4f(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_min_vec4i(value: vec4i, lane: u32, span: u32) -> vec4i {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = bitcast<vec4u>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec4i>(scratch_4a[lane - offset]);
            running = min(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the min of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec4i(2147483647i)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_min_vec4i(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec4i {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec4i(2147483647i);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec4i>(scratch_4a[slot]);
        running = min(earlier, running);
    }
    return subgroupMin(running);
}

// Returns the min of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_min_vec4i(value: vec4i, rank: u32) -> vec4i {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = min(earlier, running);
        }
    }

    return running;
}

/// Returns the min of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4i(2147483647i)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_min
/// @variant type=vec4i
/// @scratch 4a
public fn inclusive_scan_min_vec4i(value: vec4i, ctx: WorkgroupContext) -> vec4i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec4i(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
                let earlier = subgroup_prefix_min_vec4i(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_min_vec4i(value, lane, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4i(2147483647i)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec4i(2147483647i)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_min
/// @variant type=vec4i
/// @scratch 4a
public fn exclusive_scan_min_vec4i(value: vec4i, ctx: WorkgroupContext) -> vec4i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec4i(2147483647i);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec4i(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec4i(2147483647i), below, rank > 0u);

            if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
                let earlier = subgroup_prefix_min_vec4i(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = bitcast<vec4u>(value);
    workgroupBarrier();
    var shifted = vec4i(2147483647i);
    if lane > 0u {
        shifted = bitcast<vec4i>(scratch_4a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_min_vec4i(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_min_vec4u(value: vec4u, lane: u32, span: u32) -> vec4u {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = bitcast<vec4u>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec4u>(scratch_4a[lane - offset]);
            running = min(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the min of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec4u(4294967295u)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_min_vec4u(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec4u {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec4u(4294967295u);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec4u>(scratch_4a[slot]);
        running = min(earlier, running);
    }
    return subgroupMin(running);
}

// Returns the min of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_min_vec4u(value: vec4u, rank: u32) -> vec4u {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = min(earlier, running);
        }
    }

    return running;
}

/// Returns the min of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4u(4294967295u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_min
/// @variant type=vec4u
/// @scratch 4a
public fn inclusive_scan_min_vec4u(value: vec4u, ctx: WorkgroupContext) -> vec4u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec4u(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
                let earlier = subgroup_prefix_min_vec4u(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_min_vec4u(value, lane, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4u(4294967295u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec4u(4294967295u)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_min
/// @variant type=vec4u
/// @scratch 4a
public fn exclusive_scan_min_vec4u(value: vec4u, ctx: WorkgroupContext) -> vec4u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec4u(4294967295u);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_min_vec4u(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec4u(4294967295u), below, rank > 0u);

            if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
                let earlier = subgroup_prefix_min_vec4u(rank, lanes, ctx);
                let result = min(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = bitcast<vec4u>(value);
    workgroupBarrier();
    var shifted = vec4u(4294967295u);
    if lane > 0u {
        shifted = bitcast<vec4u>(scratch_4a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_min_vec4u(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_1a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_max_f32(value: f32, lane: u32, span: u32) -> f32 {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<f32>(scratch_1a[lane - offset]);
            running = max(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the max of the values that earlier subgroups stored in `scratch_1a`
// through `publish_subgroup_total`, or `-bitcast<f32>(0x7f7fffffu)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_max_f32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> f32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = -bitcast<f32>(0x7f7fffffu);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<f32>(scratch_1a[slot]);
        running = max(earlier, running);
    }
    return subgroupMax(running);
}

// Returns the max of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_max_f32(value: f32, rank: u32) -> f32 {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = max(earlier, running);
        }
    }

    return running;
}

/// Returns the max of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `-bitcast<f32>(0x7f7fffffu)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Float comparisons are exact.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_max
/// @variant type=f32
/// @scratch 1a
public fn inclusive_scan_max_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        // The shuffles need the active lanes to lead the subgroup.
        let through = subgroup_inclusive_max_f32(value, rank);
        let usable = active_lanes_lead_subgroup(lanes);

        let running = through;

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_max_f32(rank, lanes, ctx);
            let result = max(earlier, running);
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_max_f32(value, lane, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `-bitcast<f32>(0x7f7fffffu)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Float comparisons are exact.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `-bitcast<f32>(0x7f7fffffu)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_max
/// @variant type=f32
/// @scratch 1a
public fn exclusive_scan_max_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return -bitcast<f32>(0x7f7fffffu);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        // The shuffles need the active lanes to lead the subgroup.
        let through = subgroup_inclusive_max_f32(value, rank);
        let usable = active_lanes_lead_subgroup(lanes);

        let below = subgroupShuffleUp(through, 1u);
        let running = select(-bitcast<f32>(0x7f7fffffu), below, rank > 0u);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_max_f32(rank, lanes, ctx);
            let result = max(earlier, running);
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = -bitcast<f32>(0x7f7fffffu);
    if lane > 0u {
        shifted = bitcast<f32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_max_f32(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_1a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_max_i32(value: i32, lane: u32, span: u32) -> i32 {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<i32>(scratch_1a[lane - offset]);
            running = max(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the max of the values that earlier subgroups stored in `scratch_1a`
// through `publish_subgroup_total`, or `(-2147483647i - 1i)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_max_i32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> i32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = (-2147483647i - 1i);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<i32>(scratch_1a[slot]);
        running = max(earlier, running);
    }
    return subgroupMax(running);
}

// Returns the max of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_max_i32(value: i32, rank: u32) -> i32 {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = max(earlier, running);
        }
    }

    return running;
}

/// Returns the max of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `(-2147483647i - 1i)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_max
/// @variant type=i32
/// @scratch 1a
public fn inclusive_scan_max_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        // The shuffles need the active lanes to lead the subgroup.
        let through = subgroup_inclusive_max_i32(value, rank);
        let usable = active_lanes_lead_subgroup(lanes);

        let running = through;

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_max_i32(rank, lanes, ctx);
            let result = max(earlier, running);
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_max_i32(value, lane, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `(-2147483647i - 1i)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `(-2147483647i - 1i)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_max
/// @variant type=i32
/// @scratch 1a
public fn exclusive_scan_max_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return -2147483647i - 1i;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        // The shuffles need the active lanes to lead the subgroup.
        let through = subgroup_inclusive_max_i32(value, rank);
        let usable = active_lanes_lead_subgroup(lanes);

        let below = subgroupShuffleUp(through, 1u);
        let running = select((-2147483647i - 1i), below, rank > 0u);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_max_i32(rank, lanes, ctx);
            let result = max(earlier, running);
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = (-2147483647i - 1i);
    if lane > 0u {
        shifted = bitcast<i32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_max_i32(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_1a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_max_u32(value: u32, lane: u32, span: u32) -> u32 {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<u32>(scratch_1a[lane - offset]);
            running = max(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the max of the values that earlier subgroups stored in `scratch_1a`
// through `publish_subgroup_total`, or `0u` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_max_u32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> u32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = 0u;
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<u32>(scratch_1a[slot]);
        running = max(earlier, running);
    }
    return subgroupMax(running);
}

// Returns the max of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_max_u32(value: u32, rank: u32) -> u32 {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = max(earlier, running);
        }
    }

    return running;
}

/// Returns the max of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `0u` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_max
/// @variant type=u32
/// @scratch 1a
public fn inclusive_scan_max_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        // The shuffles need the active lanes to lead the subgroup.
        let through = subgroup_inclusive_max_u32(value, rank);
        let usable = active_lanes_lead_subgroup(lanes);

        let running = through;

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_max_u32(rank, lanes, ctx);
            let result = max(earlier, running);
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    return scan_max_u32(value, lane, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `0u` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `0u`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_max
/// @variant type=u32
/// @scratch 1a
public fn exclusive_scan_max_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return 0u;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        // The shuffles need the active lanes to lead the subgroup.
        let through = subgroup_inclusive_max_u32(value, rank);
        let usable = active_lanes_lead_subgroup(lanes);

        let below = subgroupShuffleUp(through, 1u);
        let running = select(0u, below, rank > 0u);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, usable, ctx) {
            let earlier = subgroup_prefix_max_u32(rank, lanes, ctx);
            let result = max(earlier, running);
            // Every lane has read the stored values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = 0u;
    if lane > 0u {
        shifted = bitcast<u32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_max_u32(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_max_vec2f(value: vec2f, lane: u32, span: u32) -> vec2f {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec2u>(running), 0u, 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec2f>(scratch_4a[lane - offset].xy);
            running = max(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the max of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec2f(-bitcast<f32>(0x7f7fffffu))` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_max_vec2f(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec2f {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec2f(-bitcast<f32>(0x7f7fffffu));
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec2f>(scratch_4a[slot].xy);
        running = max(earlier, running);
    }
    return subgroupMax(running);
}

// Returns the max of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_max_vec2f(value: vec2f, rank: u32) -> vec2f {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = max(earlier, running);
        }
    }

    return running;
}

/// Returns the max of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2f(-bitcast<f32>(0x7f7fffffu))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Float comparisons are exact.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_max
/// @variant type=vec2f
/// @scratch 4a
public fn inclusive_scan_max_vec2f(value: vec2f, ctx: WorkgroupContext) -> vec2f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec2f(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec2u>(through), 0u, 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_max_vec2f(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_max_vec2f(value, lane, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2f(-bitcast<f32>(0x7f7fffffu))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Float comparisons are exact.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec2f(-bitcast<f32>(0x7f7fffffu))`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_max
/// @variant type=vec2f
/// @scratch 4a
public fn exclusive_scan_max_vec2f(value: vec2f, ctx: WorkgroupContext) -> vec2f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec2f(-bitcast<f32>(0x7f7fffffu));
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec2f(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec2f(-bitcast<f32>(0x7f7fffffu)), below, rank > 0u);

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec2u>(through), 0u, 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_max_vec2f(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec2u>(value), 0u, 0u);
    workgroupBarrier();
    var shifted = vec2f(-bitcast<f32>(0x7f7fffffu));
    if lane > 0u {
        shifted = bitcast<vec2f>(scratch_4a[lane - 1u].xy);
    }
    workgroupBarrier();
    return scan_max_vec2f(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_max_vec2i(value: vec2i, lane: u32, span: u32) -> vec2i {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec2u>(running), 0u, 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec2i>(scratch_4a[lane - offset].xy);
            running = max(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the max of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec2i((-2147483647i - 1i))` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_max_vec2i(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec2i {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec2i((-2147483647i - 1i));
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec2i>(scratch_4a[slot].xy);
        running = max(earlier, running);
    }
    return subgroupMax(running);
}

// Returns the max of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_max_vec2i(value: vec2i, rank: u32) -> vec2i {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = max(earlier, running);
        }
    }

    return running;
}

/// Returns the max of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2i((-2147483647i - 1i))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_max
/// @variant type=vec2i
/// @scratch 4a
public fn inclusive_scan_max_vec2i(value: vec2i, ctx: WorkgroupContext) -> vec2i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec2i(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec2u>(through), 0u, 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_max_vec2i(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_max_vec2i(value, lane, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2i((-2147483647i - 1i))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec2i((-2147483647i - 1i))`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_max
/// @variant type=vec2i
/// @scratch 4a
public fn exclusive_scan_max_vec2i(value: vec2i, ctx: WorkgroupContext) -> vec2i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec2i((-2147483647i - 1i));
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec2i(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec2i((-2147483647i - 1i)), below, rank > 0u);

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec2u>(through), 0u, 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_max_vec2i(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec2u>(value), 0u, 0u);
    workgroupBarrier();
    var shifted = vec2i((-2147483647i - 1i));
    if lane > 0u {
        shifted = bitcast<vec2i>(scratch_4a[lane - 1u].xy);
    }
    workgroupBarrier();
    return scan_max_vec2i(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_max_vec2u(value: vec2u, lane: u32, span: u32) -> vec2u {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec2u>(running), 0u, 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec2u>(scratch_4a[lane - offset].xy);
            running = max(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the max of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec2u(0u)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_max_vec2u(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec2u {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec2u(0u);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec2u>(scratch_4a[slot].xy);
        running = max(earlier, running);
    }
    return subgroupMax(running);
}

// Returns the max of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_max_vec2u(value: vec2u, rank: u32) -> vec2u {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = max(earlier, running);
        }
    }

    return running;
}

/// Returns the max of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2u(0u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_max
/// @variant type=vec2u
/// @scratch 4a
public fn inclusive_scan_max_vec2u(value: vec2u, ctx: WorkgroupContext) -> vec2u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec2u(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec2u>(through), 0u, 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_max_vec2u(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_max_vec2u(value, lane, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec2u(0u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec2u(0u)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_max
/// @variant type=vec2u
/// @scratch 4a
public fn exclusive_scan_max_vec2u(value: vec2u, ctx: WorkgroupContext) -> vec2u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec2u(0u);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec2u(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec2u(0u), below, rank > 0u);

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec2u>(through), 0u, 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_max_vec2u(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec2u>(value), 0u, 0u);
    workgroupBarrier();
    var shifted = vec2u(0u);
    if lane > 0u {
        shifted = bitcast<vec2u>(scratch_4a[lane - 1u].xy);
    }
    workgroupBarrier();
    return scan_max_vec2u(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_max_vec3f(value: vec3f, lane: u32, span: u32) -> vec3f {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec3u>(running), 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec3f>(scratch_4a[lane - offset].xyz);
            running = max(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the max of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec3f(-bitcast<f32>(0x7f7fffffu))` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_max_vec3f(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec3f {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec3f(-bitcast<f32>(0x7f7fffffu));
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec3f>(scratch_4a[slot].xyz);
        running = max(earlier, running);
    }
    return subgroupMax(running);
}

// Returns the max of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_max_vec3f(value: vec3f, rank: u32) -> vec3f {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = max(earlier, running);
        }
    }

    return running;
}

/// Returns the max of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3f(-bitcast<f32>(0x7f7fffffu))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Float comparisons are exact.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_max
/// @variant type=vec3f
/// @scratch 4a
public fn inclusive_scan_max_vec3f(value: vec3f, ctx: WorkgroupContext) -> vec3f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec3f(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec3u>(through), 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_max_vec3f(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_max_vec3f(value, lane, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3f(-bitcast<f32>(0x7f7fffffu))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Float comparisons are exact.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec3f(-bitcast<f32>(0x7f7fffffu))`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_max
/// @variant type=vec3f
/// @scratch 4a
public fn exclusive_scan_max_vec3f(value: vec3f, ctx: WorkgroupContext) -> vec3f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec3f(-bitcast<f32>(0x7f7fffffu));
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec3f(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec3f(-bitcast<f32>(0x7f7fffffu)), below, rank > 0u);

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec3u>(through), 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_max_vec3f(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec3u>(value), 0u);
    workgroupBarrier();
    var shifted = vec3f(-bitcast<f32>(0x7f7fffffu));
    if lane > 0u {
        shifted = bitcast<vec3f>(scratch_4a[lane - 1u].xyz);
    }
    workgroupBarrier();
    return scan_max_vec3f(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_max_vec3i(value: vec3i, lane: u32, span: u32) -> vec3i {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec3u>(running), 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec3i>(scratch_4a[lane - offset].xyz);
            running = max(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the max of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec3i((-2147483647i - 1i))` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_max_vec3i(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec3i {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec3i((-2147483647i - 1i));
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec3i>(scratch_4a[slot].xyz);
        running = max(earlier, running);
    }
    return subgroupMax(running);
}

// Returns the max of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_max_vec3i(value: vec3i, rank: u32) -> vec3i {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = max(earlier, running);
        }
    }

    return running;
}

/// Returns the max of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3i((-2147483647i - 1i))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_max
/// @variant type=vec3i
/// @scratch 4a
public fn inclusive_scan_max_vec3i(value: vec3i, ctx: WorkgroupContext) -> vec3i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec3i(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec3u>(through), 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_max_vec3i(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_max_vec3i(value, lane, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3i((-2147483647i - 1i))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec3i((-2147483647i - 1i))`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_max
/// @variant type=vec3i
/// @scratch 4a
public fn exclusive_scan_max_vec3i(value: vec3i, ctx: WorkgroupContext) -> vec3i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec3i((-2147483647i - 1i));
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec3i(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec3i((-2147483647i - 1i)), below, rank > 0u);

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec3u>(through), 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_max_vec3i(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec3u>(value), 0u);
    workgroupBarrier();
    var shifted = vec3i((-2147483647i - 1i));
    if lane > 0u {
        shifted = bitcast<vec3i>(scratch_4a[lane - 1u].xyz);
    }
    workgroupBarrier();
    return scan_max_vec3i(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_max_vec3u(value: vec3u, lane: u32, span: u32) -> vec3u {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = vec4u(bitcast<vec3u>(running), 0u);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec3u>(scratch_4a[lane - offset].xyz);
            running = max(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the max of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec3u(0u)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_max_vec3u(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec3u {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec3u(0u);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec3u>(scratch_4a[slot].xyz);
        running = max(earlier, running);
    }
    return subgroupMax(running);
}

// Returns the max of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_max_vec3u(value: vec3u, rank: u32) -> vec3u {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = max(earlier, running);
        }
    }

    return running;
}

/// Returns the max of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3u(0u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_max
/// @variant type=vec3u
/// @scratch 4a
public fn inclusive_scan_max_vec3u(value: vec3u, ctx: WorkgroupContext) -> vec3u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec3u(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec3u>(through), 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_max_vec3u(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_max_vec3u(value, lane, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec3u(0u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec3u(0u)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_max
/// @variant type=vec3u
/// @scratch 4a
public fn exclusive_scan_max_vec3u(value: vec3u, ctx: WorkgroupContext) -> vec3u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec3u(0u);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec3u(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec3u(0u), below, rank > 0u);

            if publish_subgroup_total_vector(
                    vec4u(bitcast<vec3u>(through), 0u),
                    rank,
                    lanes,
                    usable,
                    ctx,
                ) {
                let earlier = subgroup_prefix_max_vec3u(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = vec4u(bitcast<vec3u>(value), 0u);
    workgroupBarrier();
    var shifted = vec3u(0u);
    if lane > 0u {
        shifted = bitcast<vec3u>(scratch_4a[lane - 1u].xyz);
    }
    workgroupBarrier();
    return scan_max_vec3u(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_max_vec4f(value: vec4f, lane: u32, span: u32) -> vec4f {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = bitcast<vec4u>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec4f>(scratch_4a[lane - offset]);
            running = max(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the max of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec4f(-bitcast<f32>(0x7f7fffffu))` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_max_vec4f(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec4f {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec4f(-bitcast<f32>(0x7f7fffffu));
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec4f>(scratch_4a[slot]);
        running = max(earlier, running);
    }
    return subgroupMax(running);
}

// Returns the max of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_max_vec4f(value: vec4f, rank: u32) -> vec4f {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = max(earlier, running);
        }
    }

    return running;
}

/// Returns the max of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4f(-bitcast<f32>(0x7f7fffffu))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Float comparisons are exact.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_max
/// @variant type=vec4f
/// @scratch 4a
public fn inclusive_scan_max_vec4f(value: vec4f, ctx: WorkgroupContext) -> vec4f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec4f(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
                let earlier = subgroup_prefix_max_vec4f(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_max_vec4f(value, lane, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4f(-bitcast<f32>(0x7f7fffffu))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Float comparisons are exact.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec4f(-bitcast<f32>(0x7f7fffffu))`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_max
/// @variant type=vec4f
/// @scratch 4a
public fn exclusive_scan_max_vec4f(value: vec4f, ctx: WorkgroupContext) -> vec4f {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec4f(-bitcast<f32>(0x7f7fffffu));
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec4f(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec4f(-bitcast<f32>(0x7f7fffffu)), below, rank > 0u);

            if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
                let earlier = subgroup_prefix_max_vec4f(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = bitcast<vec4u>(value);
    workgroupBarrier();
    var shifted = vec4f(-bitcast<f32>(0x7f7fffffu));
    if lane > 0u {
        shifted = bitcast<vec4f>(scratch_4a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_max_vec4f(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_max_vec4i(value: vec4i, lane: u32, span: u32) -> vec4i {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = bitcast<vec4u>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec4i>(scratch_4a[lane - offset]);
            running = max(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the max of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec4i((-2147483647i - 1i))` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_max_vec4i(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec4i {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec4i((-2147483647i - 1i));
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec4i>(scratch_4a[slot]);
        running = max(earlier, running);
    }
    return subgroupMax(running);
}

// Returns the max of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_max_vec4i(value: vec4i, rank: u32) -> vec4i {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = max(earlier, running);
        }
    }

    return running;
}

/// Returns the max of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4i((-2147483647i - 1i))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_max
/// @variant type=vec4i
/// @scratch 4a
public fn inclusive_scan_max_vec4i(value: vec4i, ctx: WorkgroupContext) -> vec4i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec4i(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
                let earlier = subgroup_prefix_max_vec4i(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_max_vec4i(value, lane, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4i((-2147483647i - 1i))` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec4i((-2147483647i - 1i))`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_max
/// @variant type=vec4i
/// @scratch 4a
public fn exclusive_scan_max_vec4i(value: vec4i, ctx: WorkgroupContext) -> vec4i {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec4i((-2147483647i - 1i));
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec4i(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec4i((-2147483647i - 1i)), below, rank > 0u);

            if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
                let earlier = subgroup_prefix_max_vec4i(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = bitcast<vec4u>(value);
    workgroupBarrier();
    var shifted = vec4i((-2147483647i - 1i));
    if lane > 0u {
        shifted = bitcast<vec4i>(scratch_4a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_max_vec4i(shifted, lane, WORKGROUP_SIZE - 1u);
}

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_4a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_max_vec4u(value: vec4u, lane: u32, span: u32) -> vec4u {
    var running = value;
    // Double the covered range; barriers protect scratch reads and reuse.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_4a[lane] = bitcast<vec4u>(running);
        workgroupBarrier();
        if lane >= offset {
            let earlier = bitcast<vec4u>(scratch_4a[lane - offset]);
            running = max(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns the max of the values that earlier subgroups stored in `scratch_4a`
// through `publish_subgroup_total_vector`, or `vec4u(0u)` in subgroup `0`. Call only
// after it returned `true`; `rank` and `lanes` are the values passed to it.
// Reads `scratch_4a` without releasing it.
@if(subgroups)
fn subgroup_prefix_max_vec4u(rank: u32, lanes: u32, ctx: WorkgroupContext) -> vec4u {
    // Each lane combines every `lanes`-th earlier value, then the subgroup combines its lanes.
    var running = vec4u(0u);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<vec4u>(scratch_4a[slot]);
        running = max(earlier, running);
    }
    return subgroupMax(running);
}

// Returns the max of `value` over this lane and every earlier lane of its
// subgroup, where `rank` is this lane's position among the subgroup's active
// lanes. Correct only when `active_lanes_lead_subgroup` holds for the
// subgroup; otherwise the result must be discarded. All lanes of the subgroup
// must call together, in workgroup-uniform control flow.
@if(subgroups)
fn subgroup_inclusive_max_vec4u(value: vec4u, rank: u32) -> vec4u {
    // Double the covered range, up to the largest subgroup of 128 lanes. The
    // rounds are unrolled with constant distances, which ran faster on Apple
    // M1 Max than a loop. Each condition on `WORKGROUP_SIZE` is fixed at
    // pipeline creation and keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        // The source lane exists only 1 or more lanes into the subgroup.
        if rank >= 1u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        // The source lane exists only 2 or more lanes into the subgroup.
        if rank >= 2u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        // The source lane exists only 4 or more lanes into the subgroup.
        if rank >= 4u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        // The source lane exists only 8 or more lanes into the subgroup.
        if rank >= 8u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        // The source lane exists only 16 or more lanes into the subgroup.
        if rank >= 16u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        // The source lane exists only 32 or more lanes into the subgroup.
        if rank >= 32u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        // The source lane exists only 64 or more lanes into the subgroup.
        if rank >= 64u {
            running = max(earlier, running);
        }
    }

    return running;
}

/// Returns the max of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4u(0u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family inclusive_scan_max
/// @variant type=vec4u
/// @scratch 4a
public fn inclusive_scan_max_vec4u(value: vec4u, ctx: WorkgroupContext) -> vec4u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec4u(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let running = through;

            if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
                let earlier = subgroup_prefix_max_vec4u(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    return scan_max_vec4u(value, lane, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `vec4u(0u)` from lanes with nothing to contribute; they still
///   receive their own result.
///
/// Scans each component separately.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `vec4u(0u)`.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @family exclusive_scan_max
/// @variant type=vec4u
/// @scratch 4a
public fn exclusive_scan_max_vec4u(value: vec4u, ctx: WorkgroupContext) -> vec4u {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return vec4u(0u);
    }

    // Scan within each subgroup, then combine the totals of earlier subgroups.
    @if(subgroups) {
        // On Apple M1 Max, vector shuffles made this path slower than the
        // workgroup scan up to 128 lanes, and faster from 256 lanes up.
        // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline
        // compiles only one of the two paths.
        if WORKGROUP_SIZE > 128u {
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            // `through` covers this lane; the subgroup's last lane holds its total.

            // The shuffles need the active lanes to lead the subgroup.
            let through = subgroup_inclusive_max_vec4u(value, rank);
            let usable = active_lanes_lead_subgroup(lanes);

            let below = subgroupShuffleUp(through, 1u);
            let running = select(vec4u(0u), below, rank > 0u);

            if publish_subgroup_total_vector(bitcast<vec4u>(through), rank, lanes, usable, ctx) {
                let earlier = subgroup_prefix_max_vec4u(rank, lanes, ctx);
                let result = max(earlier, running);
                // Every lane has read the stored values before another collective reuses `scratch_4a`.
                workgroupBarrier();
                return result;
            }
            // Lanes are not in `ctx.index` order; use the workgroup scan below.
        }
    }

    // Shift inputs by one lane, with the identity in lane `0`, then scan.
    // Only `WORKGROUP_SIZE - 1` shifted values are needed above the identity.
    // Finish scratch reads before the helper reuses the bank, even with no rounds.
    scratch_4a[lane] = bitcast<vec4u>(value);
    workgroupBarrier();
    var shifted = vec4u(0u);
    if lane > 0u {
        shifted = bitcast<vec4u>(scratch_4a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_max_vec4u(shifted, lane, WORKGROUP_SIZE - 1u);
}

/// Returns the sum of `value` over this lane and every lane before it in
/// `ctx.index` order, and the sum over every lane.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`;
/// - pass `0u` from lanes with nothing to contribute; they still receive their
///   own result.
///
/// Sums wrap modulo 2^32. `through` may differ between lanes. `total` is the same
/// on every lane but not workgroup-uniform; publish it with `broadcast_u32` from
/// `nibe_gpu::collectives::broadcast` before branching on it around more
/// collectives.
///
/// To get each lane's range of slots, use `allocate_ranges_ordered` in
/// `nibe_gpu::collectives::allocate`, which returns `through - value` as the
/// offset.
///
/// Cost: the barriers of `inclusive_scan_sum_u32`, plus 2 more on its workgroup
/// path. With `subgroups`, when the GPU numbers subgroup lanes in `ctx.index`
/// order, the total costs 1 more barrier: 3 in all.
///
/// With `subgroups`, also uses one 4-byte workgroup variable per entry point,
/// which counts as 16 bytes toward the device's workgroup storage limit.
///
/// @scratch 1a
public fn inclusive_scan_sum_total_u32(value: u32, ctx: WorkgroupContext) -> ScanTotal {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return ScanTotal(value, value);
    }

    // Scan within each subgroup and add the totals of earlier subgroups; the last
    // lane's running sum is then the total.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        let within = subgroupInclusiveAdd(value);
        if publish_subgroup_total(within, rank, lanes, true, ctx) {
            let through = subgroup_prefix_sum_u32(rank, lanes, ctx) + within;
            // Lanes read only the totals of subgroups before their own, so the
            // last subgroup's slot is never read as a total. The last slot is
            // either that slot or one no subgroup uses, so lane
            // `WORKGROUP_SIZE - 1`, the last subgroup's writer, may reuse it.
            if lane == WORKGROUP_SIZE - 1u {
                scratch_1a[WORKGROUP_SIZE - 1u] = through;
            }
            // Every lane has read the subgroup totals, and the total is visible.
            workgroupBarrier();
            let last = scratch_1a[WORKGROUP_SIZE - 1u];
            // Every lane has read the total before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return ScanTotal(through, last);
        }
        // Lanes are not in `ctx.index` order; use the workgroup scan below.
    }

    // The last lane's running sum is the total; share it through `scratch_1a`,
    // which the scan has released.
    let running = scan_sum_u32(value, lane, WORKGROUP_SIZE);
    if lane == WORKGROUP_SIZE - 1u {
        scratch_1a[0] = running;
    }
    workgroupBarrier();
    let total = scratch_1a[0];
    workgroupBarrier();
    return ScanTotal(running, total);
}
