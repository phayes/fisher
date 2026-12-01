// Generated from src/shaders/compute/workgroup/scan.wesl.j2. Do not edit.
//! Running sums, minimums and maximums across a workgroup, in `ctx.index` order.
//! Each invocation (lane) receives the running value at its own position.
//!
//! - `inclusive_scan_sum`, `exclusive_scan_sum`: running sums.
//! - `inclusive_scan_min`, `exclusive_scan_min`: running minimums.
//! - `inclusive_scan_max`, `exclusive_scan_max`: running maximums.
//!
//! Each has `f32`, `i32` and `u32` variants. An inclusive scan includes the lane's
//! own value; an exclusive scan stops just before it. For inputs `3`, `1`, `4`, `1`,
//! the inclusive sums are `3`, `4`, `8`, `9` and the exclusive sums are `0`, `3`,
//! `4`, `8`.
//!
//! This example turns per-lane item counts into starting offsets in a packed
//! output buffer:
//!
//! ```wesl
//! public import fisher::compute_config::WORKGROUP_SIZE;
//! import fisher::compute_config::WorkgroupContext;
//! import fisher::compute::workgroup::scan::exclusive_scan_sum_u32;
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
//!   in `fisher::math::reduction::workgroup`.
//! - For `u32` offsets and their total from one call, use `allocate_ranges_ordered`
//!   in `fisher::compute::workgroup::allocate`.
//! - Cost: without `subgroups`, an inclusive scan takes `2 * ceil(log2(WORKGROUP_SIZE))`
//!   workgroup barriers, 12 at 64 lanes, and an exclusive scan up to 2 more. With
//!   `subgroups`, a scan takes 2 barriers when the GPU numbers subgroup lanes in
//!   `ctx.index` order, as Apple M1 Max does. Otherwise it falls back to the
//!   workgroup scan, which costs one barrier more than without `subgroups`,
//!   plus the discarded subgroup work. A one-lane workgroup takes no barriers.

import fisher::compute_config::{WORKGROUP_SIZE, WorkgroupContext, require_workgroup_config};
import fisher::scratch::scratch_1a;

// Set to `1` once any subgroup finds its lanes out of `ctx.index` order. The
// layout is fixed for the whole dispatch, so the flag is never cleared.
@if(subgroups)
var<workgroup> subgroup_layout_mismatch: atomic<u32>;

// Checks that this subgroup's lanes follow `ctx.index` order, and stores
// `through`, the subgroup's combined value, in `scratch_1a[ctx.subgroup_id]`.
// `rank` is this lane's position among its subgroup's active lanes, and `lanes`
// is their number. Returns `true` when every subgroup in the workgroup is in
// order; the result is workgroup-uniform. All lanes must call together. Ends
// with the barrier in `workgroupUniformLoad`, so every subgroup's value is
// visible; the caller must release `scratch_1a` after its last read.
@if(subgroups)
fn publish_subgroup_total(through: u32, rank: u32, lanes: u32, ctx: WorkgroupContext) -> bool {
    // In order means subgroups cover consecutive `ctx.index` ranges, one after another.
    let in_order = subgroupAll(ctx.index == ctx.subgroup_id * ctx.subgroup_size + rank);
    // The last lane holds the combined value of its whole subgroup.
    if rank == lanes - 1u {
        scratch_1a[ctx.subgroup_id] = through;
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

// Returns the inclusive sum of `value` over this lane and the lanes before it
// in its subgroup. `rank` is this lane's position among its subgroup's active
// lanes. All lanes must call together. Uses no workgroup memory.
@if(subgroups)
fn subgroup_scan_sum_f32(value: f32, rank: u32) -> f32 {
    return subgroupInclusiveAdd(value);
}

// Returns the sum of the values that earlier subgroups stored in
// `scratch_1a` through `publish_subgroup_total`, or `0.0` in
// subgroup `0`. Call only after it returned `true`; `rank` and `lanes` are the
// values passed to it. Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_sum_f32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> f32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup
    // combines its lanes.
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
/// Requires finite inputs and finite intermediate sums. Rounding can lose
/// precision, especially when positive and negative values nearly cancel.
/// Additions are grouped in parallel, so results can differ from a
/// left-to-right sum, from other workgroup sizes, from other backends and
/// between `subgroups` settings; no error bound is promised.
/// Subnormal values may become zero, and the sign of a zero result is unspecified.
///
/// With one invocation, returns `value` unchanged.
///
/// Known issue: on Metal through wgpu, fast math can reorder these additions or
/// merge them with your own arithmetic, changing the rounded result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroup_scan_sum_f32(value, rank);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            let running = through;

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
/// Requires finite inputs and finite intermediate sums. Rounding can lose
/// precision, especially when positive and negative values nearly cancel.
/// Additions are grouped in parallel, so results can differ from a
/// left-to-right sum, from other workgroup sizes, from other backends and
/// between `subgroups` settings; no error bound is promised.
/// Subnormal values may become zero, and the sign of a zero result is unspecified.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `0.0`.
///
/// Known issue: on Metal through wgpu, fast math can reorder these additions or
/// merge them with your own arithmetic, changing the rounded result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let before = subgroupExclusiveAdd(value);
        let through = before + value;

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            let running = before;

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

// Returns the inclusive sum of `value` over this lane and the lanes before it
// in its subgroup. `rank` is this lane's position among its subgroup's active
// lanes. All lanes must call together. Uses no workgroup memory.
@if(subgroups)
fn subgroup_scan_sum_i32(value: i32, rank: u32) -> i32 {
    return subgroupInclusiveAdd(value);
}

// Returns the sum of the values that earlier subgroups stored in
// `scratch_1a` through `publish_subgroup_total`, or `0i` in
// subgroup `0`. Call only after it returned `true`; `rank` and `lanes` are the
// values passed to it. Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_sum_i32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> i32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup
    // combines its lanes.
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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroup_scan_sum_i32(value, rank);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            let running = through;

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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let before = subgroupExclusiveAdd(value);
        let through = before + value;

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            let running = before;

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

// Returns the inclusive sum of `value` over this lane and the lanes before it
// in its subgroup. `rank` is this lane's position among its subgroup's active
// lanes. All lanes must call together. Uses no workgroup memory.
@if(subgroups)
fn subgroup_scan_sum_u32(value: u32, rank: u32) -> u32 {
    return subgroupInclusiveAdd(value);
}

// Returns the sum of the values that earlier subgroups stored in
// `scratch_1a` through `publish_subgroup_total`, or `0u` in
// subgroup `0`. Call only after it returned `true`; `rank` and `lanes` are the
// values passed to it. Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_sum_u32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> u32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup
    // combines its lanes.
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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroup_scan_sum_u32(value, rank);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            let running = through;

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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let before = subgroupExclusiveAdd(value);
        let through = before + value;

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            let running = before;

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

// Returns the inclusive min of `value` over this lane and the lanes before it
// in its subgroup. `rank` is this lane's position among its subgroup's active
// lanes. All lanes must call together. Uses no workgroup memory.
@if(subgroups)
fn subgroup_scan_min_f32(value: f32, rank: u32) -> f32 {
    // Double the covered range with shuffles. The round count covers the
    // largest possible subgroup, capped by the workgroup size, so that every
    // lane runs the same shuffles; extra rounds change nothing.
    //
    // Shuffles read by `subgroup_invocation_id`. In compute, those IDs start at
    // zero and are dense, and every lane is active because callers arrive in
    // uniform control flow, so `rank` equals the ID and needs no extra check.
    // A shuffle whose source would be below ID `0`, including any `offset` at or
    // above the subgroup size, returns an indeterminate value; the `rank` guard
    // discards it. WGSL only rejects a `delta` above 127, which `offset` never
    // reaches.
    var running = value;
    for(var offset = 1u; offset < min(WORKGROUP_SIZE, 128u); offset *= 2u) {
        let earlier = subgroupShuffleUp(running, offset);
        if rank >= offset {
            running = min(earlier, running);
        }
    }
    return running;
}

// Returns the min of the values that earlier subgroups stored in
// `scratch_1a` through `publish_subgroup_total`, or `bitcast<f32>(0x7f7fffffu)` in
// subgroup `0`. Call only after it returned `true`; `rank` and `lanes` are the
// values passed to it. Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_min_f32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> f32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup
    // combines its lanes.
    var running = bitcast<f32>(0x7f7fffffu);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<f32>(scratch_1a[slot]);
        running = min(earlier, running);
    }
    return subgroupMin(running);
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
/// Requires finite inputs. Subnormal values may become zero, and the sign of a
/// zero result is unspecified.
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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroup_scan_min_f32(value, rank);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            let running = through;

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
/// Requires finite inputs. Subnormal values may become zero, and the sign of a
/// zero result is unspecified.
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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroup_scan_min_f32(value, rank);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            // Shift the inclusive values up one lane, with the identity in the first lane.
            let shifted = subgroupShuffleUp(through, 1u);
            let running = select(bitcast<f32>(0x7f7fffffu), shifted, rank > 0u);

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

// Returns the inclusive min of `value` over this lane and the lanes before it
// in its subgroup. `rank` is this lane's position among its subgroup's active
// lanes. All lanes must call together. Uses no workgroup memory.
@if(subgroups)
fn subgroup_scan_min_i32(value: i32, rank: u32) -> i32 {
    // Double the covered range with shuffles. The round count covers the
    // largest possible subgroup, capped by the workgroup size, so that every
    // lane runs the same shuffles; extra rounds change nothing.
    //
    // Shuffles read by `subgroup_invocation_id`. In compute, those IDs start at
    // zero and are dense, and every lane is active because callers arrive in
    // uniform control flow, so `rank` equals the ID and needs no extra check.
    // A shuffle whose source would be below ID `0`, including any `offset` at or
    // above the subgroup size, returns an indeterminate value; the `rank` guard
    // discards it. WGSL only rejects a `delta` above 127, which `offset` never
    // reaches.
    var running = value;
    for(var offset = 1u; offset < min(WORKGROUP_SIZE, 128u); offset *= 2u) {
        let earlier = subgroupShuffleUp(running, offset);
        if rank >= offset {
            running = min(earlier, running);
        }
    }
    return running;
}

// Returns the min of the values that earlier subgroups stored in
// `scratch_1a` through `publish_subgroup_total`, or `2147483647i` in
// subgroup `0`. Call only after it returned `true`; `rank` and `lanes` are the
// values passed to it. Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_min_i32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> i32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup
    // combines its lanes.
    var running = 2147483647i;
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<i32>(scratch_1a[slot]);
        running = min(earlier, running);
    }
    return subgroupMin(running);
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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroup_scan_min_i32(value, rank);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            let running = through;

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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroup_scan_min_i32(value, rank);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            // Shift the inclusive values up one lane, with the identity in the first lane.
            let shifted = subgroupShuffleUp(through, 1u);
            let running = select(2147483647i, shifted, rank > 0u);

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

// Returns the inclusive min of `value` over this lane and the lanes before it
// in its subgroup. `rank` is this lane's position among its subgroup's active
// lanes. All lanes must call together. Uses no workgroup memory.
@if(subgroups)
fn subgroup_scan_min_u32(value: u32, rank: u32) -> u32 {
    // Double the covered range with shuffles. The round count covers the
    // largest possible subgroup, capped by the workgroup size, so that every
    // lane runs the same shuffles; extra rounds change nothing.
    //
    // Shuffles read by `subgroup_invocation_id`. In compute, those IDs start at
    // zero and are dense, and every lane is active because callers arrive in
    // uniform control flow, so `rank` equals the ID and needs no extra check.
    // A shuffle whose source would be below ID `0`, including any `offset` at or
    // above the subgroup size, returns an indeterminate value; the `rank` guard
    // discards it. WGSL only rejects a `delta` above 127, which `offset` never
    // reaches.
    var running = value;
    for(var offset = 1u; offset < min(WORKGROUP_SIZE, 128u); offset *= 2u) {
        let earlier = subgroupShuffleUp(running, offset);
        if rank >= offset {
            running = min(earlier, running);
        }
    }
    return running;
}

// Returns the min of the values that earlier subgroups stored in
// `scratch_1a` through `publish_subgroup_total`, or `4294967295u` in
// subgroup `0`. Call only after it returned `true`; `rank` and `lanes` are the
// values passed to it. Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_min_u32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> u32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup
    // combines its lanes.
    var running = 4294967295u;
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<u32>(scratch_1a[slot]);
        running = min(earlier, running);
    }
    return subgroupMin(running);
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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroup_scan_min_u32(value, rank);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            let running = through;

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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroup_scan_min_u32(value, rank);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            // Shift the inclusive values up one lane, with the identity in the first lane.
            let shifted = subgroupShuffleUp(through, 1u);
            let running = select(4294967295u, shifted, rank > 0u);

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

// Returns the inclusive max of `value` over this lane and the lanes before it
// in its subgroup. `rank` is this lane's position among its subgroup's active
// lanes. All lanes must call together. Uses no workgroup memory.
@if(subgroups)
fn subgroup_scan_max_f32(value: f32, rank: u32) -> f32 {
    // Double the covered range with shuffles. The round count covers the
    // largest possible subgroup, capped by the workgroup size, so that every
    // lane runs the same shuffles; extra rounds change nothing.
    //
    // Shuffles read by `subgroup_invocation_id`. In compute, those IDs start at
    // zero and are dense, and every lane is active because callers arrive in
    // uniform control flow, so `rank` equals the ID and needs no extra check.
    // A shuffle whose source would be below ID `0`, including any `offset` at or
    // above the subgroup size, returns an indeterminate value; the `rank` guard
    // discards it. WGSL only rejects a `delta` above 127, which `offset` never
    // reaches.
    var running = value;
    for(var offset = 1u; offset < min(WORKGROUP_SIZE, 128u); offset *= 2u) {
        let earlier = subgroupShuffleUp(running, offset);
        if rank >= offset {
            running = max(earlier, running);
        }
    }
    return running;
}

// Returns the max of the values that earlier subgroups stored in
// `scratch_1a` through `publish_subgroup_total`, or `-bitcast<f32>(0x7f7fffffu)` in
// subgroup `0`. Call only after it returned `true`; `rank` and `lanes` are the
// values passed to it. Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_max_f32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> f32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup
    // combines its lanes.
    var running = -bitcast<f32>(0x7f7fffffu);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<f32>(scratch_1a[slot]);
        running = max(earlier, running);
    }
    return subgroupMax(running);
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
/// Requires finite inputs. Subnormal values may become zero, and the sign of a
/// zero result is unspecified.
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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroup_scan_max_f32(value, rank);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            let running = through;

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
/// Requires finite inputs. Subnormal values may become zero, and the sign of a
/// zero result is unspecified.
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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroup_scan_max_f32(value, rank);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            // Shift the inclusive values up one lane, with the identity in the first lane.
            let shifted = subgroupShuffleUp(through, 1u);
            let running = select(-bitcast<f32>(0x7f7fffffu), shifted, rank > 0u);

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

// Returns the inclusive max of `value` over this lane and the lanes before it
// in its subgroup. `rank` is this lane's position among its subgroup's active
// lanes. All lanes must call together. Uses no workgroup memory.
@if(subgroups)
fn subgroup_scan_max_i32(value: i32, rank: u32) -> i32 {
    // Double the covered range with shuffles. The round count covers the
    // largest possible subgroup, capped by the workgroup size, so that every
    // lane runs the same shuffles; extra rounds change nothing.
    //
    // Shuffles read by `subgroup_invocation_id`. In compute, those IDs start at
    // zero and are dense, and every lane is active because callers arrive in
    // uniform control flow, so `rank` equals the ID and needs no extra check.
    // A shuffle whose source would be below ID `0`, including any `offset` at or
    // above the subgroup size, returns an indeterminate value; the `rank` guard
    // discards it. WGSL only rejects a `delta` above 127, which `offset` never
    // reaches.
    var running = value;
    for(var offset = 1u; offset < min(WORKGROUP_SIZE, 128u); offset *= 2u) {
        let earlier = subgroupShuffleUp(running, offset);
        if rank >= offset {
            running = max(earlier, running);
        }
    }
    return running;
}

// Returns the max of the values that earlier subgroups stored in
// `scratch_1a` through `publish_subgroup_total`, or `(-2147483647i - 1i)` in
// subgroup `0`. Call only after it returned `true`; `rank` and `lanes` are the
// values passed to it. Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_max_i32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> i32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup
    // combines its lanes.
    var running = (-2147483647i - 1i);
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<i32>(scratch_1a[slot]);
        running = max(earlier, running);
    }
    return subgroupMax(running);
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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroup_scan_max_i32(value, rank);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            let running = through;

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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroup_scan_max_i32(value, rank);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            // Shift the inclusive values up one lane, with the identity in the first lane.
            let shifted = subgroupShuffleUp(through, 1u);
            let running = select((-2147483647i - 1i), shifted, rank > 0u);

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

// Returns the inclusive max of `value` over this lane and the lanes before it
// in its subgroup. `rank` is this lane's position among its subgroup's active
// lanes. All lanes must call together. Uses no workgroup memory.
@if(subgroups)
fn subgroup_scan_max_u32(value: u32, rank: u32) -> u32 {
    // Double the covered range with shuffles. The round count covers the
    // largest possible subgroup, capped by the workgroup size, so that every
    // lane runs the same shuffles; extra rounds change nothing.
    //
    // Shuffles read by `subgroup_invocation_id`. In compute, those IDs start at
    // zero and are dense, and every lane is active because callers arrive in
    // uniform control flow, so `rank` equals the ID and needs no extra check.
    // A shuffle whose source would be below ID `0`, including any `offset` at or
    // above the subgroup size, returns an indeterminate value; the `rank` guard
    // discards it. WGSL only rejects a `delta` above 127, which `offset` never
    // reaches.
    var running = value;
    for(var offset = 1u; offset < min(WORKGROUP_SIZE, 128u); offset *= 2u) {
        let earlier = subgroupShuffleUp(running, offset);
        if rank >= offset {
            running = max(earlier, running);
        }
    }
    return running;
}

// Returns the max of the values that earlier subgroups stored in
// `scratch_1a` through `publish_subgroup_total`, or `0u` in
// subgroup `0`. Call only after it returned `true`; `rank` and `lanes` are the
// values passed to it. Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_prefix_max_u32(rank: u32, lanes: u32, ctx: WorkgroupContext) -> u32 {
    // Each lane combines every `lanes`-th earlier value, then the subgroup
    // combines its lanes.
    var running = 0u;
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<u32>(scratch_1a[slot]);
        running = max(earlier, running);
    }
    return subgroupMax(running);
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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroup_scan_max_u32(value, rank);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            let running = through;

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

    // Scan within each subgroup, then combine with the values of earlier subgroups.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // `through` covers this lane; the subgroup's last lane holds its total.

        let through = subgroup_scan_max_u32(value, rank);

        if publish_subgroup_total(bitcast<u32>(through), rank, lanes, ctx) {
            // Shift the inclusive values up one lane, with the identity in the first lane.
            let shifted = subgroupShuffleUp(through, 1u);
            let running = select(0u, shifted, rank > 0u);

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
