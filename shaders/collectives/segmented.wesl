// Generated from src/shaders/collectives/segmented.wesl.j2. Do not edit.
//! Running sums, minimums and maximums that restart at each segment of a
//! workgroup, and each segment's total.
//!
//! A segment is a run of consecutive lanes in `ctx.index` order, such as the
//! entries of one row of a [compressed sparse row](https://en.wikipedia.org/wiki/Sparse_matrix#Compressed_sparse_row_%28CSR,_CRS_or_Yale_format%29)
//! (CSR) structure. Each lane passes its value and `starts_segment`, which is
//! `true` on the first lane of its segment. Lane `0` always starts a segment,
//! whatever it passes.
//!
//! For values `3`, `1`, `4`, `1`, `5` with segment starts at lanes `0` and `2`:
//!
//! - `segmented_inclusive_scan_sum` gives `3`, `4`, `4`, `5`, `10`;
//! - `segmented_exclusive_scan_sum` gives `0`, `3`, `0`, `4`, `5`;
//! - `segmented_reduce_sum` gives `4`, `4`, `10`, `10`, `10`.
//!
//! The sum, min and max functions each have `f32`, `i32` and `u32` variants.
//! `segmented_inclusive_scan_sum_total_u32` returns both the running sum and
//! the segment's total.
//!
//! This example sums each row of entries stored row by row, where
//! `entry_rows[e]` is the row of entry `e`:
//!
//! ```wesl
//! public import nibe::workgroup::WORKGROUP_SIZE;
//! import nibe::workgroup::WorkgroupContext;
//! import nibe::collectives::segmented::segmented_reduce_sum_f32;
//!
//! @group(0) @binding(0) var<storage, read> entry_rows: array<u32>;
//! @group(0) @binding(1) var<storage, read> entries: array<f32>;
//! @group(0) @binding(2) var<storage, read_write> row_sums: array<f32>;
//!
//! @compute @workgroup_size(WORKGROUP_SIZE)
//! fn main(ctx: WorkgroupContext) {
//!     let e = ctx.index;
//!     let in_range = e < arrayLength(&entries);
//!     // Lanes past the end pass zero and start their own segments.
//!     var value = 0.0;
//!     var starts_row = true;
//!     if in_range {
//!         value = entries[e];
//!         starts_row = e == 0u || entry_rows[e] != entry_rows[e - 1u];
//!     }
//!     // All lanes must call, including those past the end.
//!     let row_sum = segmented_reduce_sum_f32(value, starts_row, ctx);
//!     if in_range && starts_row {
//!         row_sums[entry_rows[e]] = row_sum;
//!     }
//! }
//! ```
//!
//! Usage notes:
//!
//! - Every lane must reach each call. Lanes with nothing to contribute pass the
//!   identity, such as zero for a sum.
//! - Segments end at the workgroup's edge. The example handles at most
//!   `WORKGROUP_SIZE` entries in one dispatched workgroup; a row that spans two
//!   workgroups gets one partial result from each.
//! - An empty row owns no lanes, so it gets no result.
//! - Results differ between segments, so they are not workgroup-uniform. For a
//!   single value over the whole workgroup, use `nibe::collectives::reduce` or
//!   `nibe::collectives::scan`.
//! - Cost: a scan takes `4 * ceil(log2(WORKGROUP_SIZE))` workgroup barriers, 24 at
//!   64 lanes. An exclusive scan takes up to 2 more, and a reduction or
//!   `segmented_inclusive_scan_sum_total_u32` 4 more. A one-lane workgroup takes
//!   none. The `subgroups` feature doesn't change the cost.

import nibe::workgroup::{WORKGROUP_SIZE, WorkgroupContext, require_workgroup_config};
import nibe::collectives::scratch::scratch_1a;
import nibe::collectives::scan::inclusive_scan_max_u32;

/// One lane's result from `segmented_inclusive_scan_sum_total_u32`.
public struct SegmentScanTotal {
    /// The sum over this lane and every earlier lane of its segment, modulo 2^32.
    through: u32,
    /// The sum over every lane of this lane's segment, modulo 2^32.
    total: u32,
}

// Returns the `ctx.index` of the first lane of this lane's segment. All lanes
// must call together. Uses `scratch_1a` and releases it.
fn segment_start(starts_segment: bool, ctx: WorkgroupContext) -> u32 {
    // Lane `0` contributes `0` whatever it passes, so it always starts a segment.
    return inclusive_scan_max_u32(select(0u, ctx.index, starts_segment), ctx);
}

// Returns `true` on the last lane of each segment. All lanes must call
// together, with `lane` equal to their local invocation index. Uses
// `scratch_1a` and releases it.
fn is_segment_end(starts_segment: bool, lane: u32) -> bool {
    // A lane ends its segment when the next lane starts one, or when it is the last lane.
    scratch_1a[lane] = select(0u, 1u, starts_segment);
    workgroupBarrier();
    var is_end = true;
    if lane + 1u < WORKGROUP_SIZE {
        is_end = scratch_1a[lane + 1u] != 0u;
    }
    workgroupBarrier();
    return is_end;
}

// Computes an inclusive prefix within each segment, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it, but
// none before `start`, the first lane of its segment. Pass `WORKGROUP_SIZE` to
// cover every lane. All lanes must call together, with `lane` equal to their
// local invocation index and the same `span`. Uses `scratch_1a`. When `span`
// is above one, the last round ends with a workgroup barrier after the final
// scratch read; otherwise no scratch is touched.
fn segmented_scan_sum_f32(value: f32, lane: u32, start: u32, span: u32) -> f32 {
    var running = value;
    // After the round with `offset`, `running` covers up to `2 * offset` lanes
    // ending at `lane`, cut off at `start`. A lane takes the value `offset`
    // lanes below only when that lane is in the same segment; that value is
    // then cut off at the same `start`.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= start + offset {
            let earlier = bitcast<f32>(scratch_1a[lane - offset]);
            running = earlier + running;
        }
        workgroupBarrier();
    }
    return running;
}

// Returns, on every lane, the value `through` holds on the last lane of its
// segment; `start` is the segment's first lane. All lanes must call together,
// with `lane` equal to their local invocation index. Uses `scratch_1a` and
// releases it.
fn share_segment_total_sum_f32(through: f32, starts_segment: bool, lane: u32, start: u32) -> f32 {
    // Each segment's last lane stores its result in the slot of the segment's
    // first lane, which no other segment uses.
    if is_segment_end(starts_segment, lane) {
        scratch_1a[start] = bitcast<u32>(through);
    }
    workgroupBarrier();
    let total = bitcast<f32>(scratch_1a[start]);
    workgroupBarrier();
    return total;
}

/// Returns the sum of `value` over this lane and every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// left-to-right sum and from other workgroup sizes; no error bound is promised.
///
/// A lane that is its own segment receives its `value` unchanged.
///
/// @family segmented_inclusive_scan_sum
/// @variant type=f32
/// @scratch 1a
public fn segmented_inclusive_scan_sum_f32(
    value: f32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    return segmented_scan_sum_f32(value, lane, start, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// left-to-right sum and from other workgroup sizes; no error bound is promised.
///
/// The first lane of each segment receives `0.0`.
///
/// @family segmented_exclusive_scan_sum
/// @variant type=f32
/// @scratch 1a
public fn segmented_exclusive_scan_sum_f32(
    value: f32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return 0.0;
    }

    let start = segment_start(starts_segment, ctx);

    // Shift inputs by one lane, with the identity on each segment's first
    // lane, then scan. Only `WORKGROUP_SIZE - 1` shifted values are needed
    // above the identity. Finish scratch reads before the helper reuses the
    // bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = 0.0;
    if lane > start {
        shifted = bitcast<f32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return segmented_scan_sum_f32(shifted, lane, start, WORKGROUP_SIZE - 1u);
}

/// Returns the sum of `value` over every lane of this lane's segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// left-to-right sum and from other workgroup sizes; no error bound is promised.
///
/// A lane that is its own segment receives its `value` unchanged.
///
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// @family segmented_reduce_sum
/// @variant type=f32
/// @scratch 1a
public fn segmented_reduce_sum_f32(value: f32, starts_segment: bool, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_sum_f32(value, lane, start, WORKGROUP_SIZE);
    return share_segment_total_sum_f32(through, starts_segment, lane, start);
}

// Computes an inclusive prefix within each segment, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it, but
// none before `start`, the first lane of its segment. Pass `WORKGROUP_SIZE` to
// cover every lane. All lanes must call together, with `lane` equal to their
// local invocation index and the same `span`. Uses `scratch_1a`. When `span`
// is above one, the last round ends with a workgroup barrier after the final
// scratch read; otherwise no scratch is touched.
fn segmented_scan_sum_i32(value: i32, lane: u32, start: u32, span: u32) -> i32 {
    var running = value;
    // After the round with `offset`, `running` covers up to `2 * offset` lanes
    // ending at `lane`, cut off at `start`. A lane takes the value `offset`
    // lanes below only when that lane is in the same segment; that value is
    // then cut off at the same `start`.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= start + offset {
            let earlier = bitcast<i32>(scratch_1a[lane - offset]);
            running = earlier + running;
        }
        workgroupBarrier();
    }
    return running;
}

// Returns, on every lane, the value `through` holds on the last lane of its
// segment; `start` is the segment's first lane. All lanes must call together,
// with `lane` equal to their local invocation index. Uses `scratch_1a` and
// releases it.
fn share_segment_total_sum_i32(through: i32, starts_segment: bool, lane: u32, start: u32) -> i32 {
    // Each segment's last lane stores its result in the slot of the segment's
    // first lane, which no other segment uses.
    if is_segment_end(starts_segment, lane) {
        scratch_1a[start] = bitcast<u32>(through);
    }
    workgroupBarrier();
    let total = bitcast<i32>(scratch_1a[start]);
    workgroupBarrier();
    return total;
}

/// Returns the sum of `value` over this lane and every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// @family segmented_inclusive_scan_sum
/// @variant type=i32
/// @scratch 1a
public fn segmented_inclusive_scan_sum_i32(
    value: i32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    return segmented_scan_sum_i32(value, lane, start, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// The first lane of each segment receives `0i`.
///
/// @family segmented_exclusive_scan_sum
/// @variant type=i32
/// @scratch 1a
public fn segmented_exclusive_scan_sum_i32(
    value: i32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return 0i;
    }

    let start = segment_start(starts_segment, ctx);

    // Shift inputs by one lane, with the identity on each segment's first
    // lane, then scan. Only `WORKGROUP_SIZE - 1` shifted values are needed
    // above the identity. Finish scratch reads before the helper reuses the
    // bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = 0i;
    if lane > start {
        shifted = bitcast<i32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return segmented_scan_sum_i32(shifted, lane, start, WORKGROUP_SIZE - 1u);
}

/// Returns the sum of `value` over every lane of this lane's segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// @family segmented_reduce_sum
/// @variant type=i32
/// @scratch 1a
public fn segmented_reduce_sum_i32(value: i32, starts_segment: bool, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_sum_i32(value, lane, start, WORKGROUP_SIZE);
    return share_segment_total_sum_i32(through, starts_segment, lane, start);
}

// Computes an inclusive prefix within each segment, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it, but
// none before `start`, the first lane of its segment. Pass `WORKGROUP_SIZE` to
// cover every lane. All lanes must call together, with `lane` equal to their
// local invocation index and the same `span`. Uses `scratch_1a`. When `span`
// is above one, the last round ends with a workgroup barrier after the final
// scratch read; otherwise no scratch is touched.
fn segmented_scan_sum_u32(value: u32, lane: u32, start: u32, span: u32) -> u32 {
    var running = value;
    // After the round with `offset`, `running` covers up to `2 * offset` lanes
    // ending at `lane`, cut off at `start`. A lane takes the value `offset`
    // lanes below only when that lane is in the same segment; that value is
    // then cut off at the same `start`.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= start + offset {
            let earlier = bitcast<u32>(scratch_1a[lane - offset]);
            running = earlier + running;
        }
        workgroupBarrier();
    }
    return running;
}

// Returns, on every lane, the value `through` holds on the last lane of its
// segment; `start` is the segment's first lane. All lanes must call together,
// with `lane` equal to their local invocation index. Uses `scratch_1a` and
// releases it.
fn share_segment_total_sum_u32(through: u32, starts_segment: bool, lane: u32, start: u32) -> u32 {
    // Each segment's last lane stores its result in the slot of the segment's
    // first lane, which no other segment uses.
    if is_segment_end(starts_segment, lane) {
        scratch_1a[start] = bitcast<u32>(through);
    }
    workgroupBarrier();
    let total = bitcast<u32>(scratch_1a[start]);
    workgroupBarrier();
    return total;
}

/// Returns the sum of `value` over this lane and every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// @family segmented_inclusive_scan_sum
/// @variant type=u32
/// @scratch 1a
public fn segmented_inclusive_scan_sum_u32(
    value: u32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    return segmented_scan_sum_u32(value, lane, start, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// The first lane of each segment receives `0u`.
///
/// @family segmented_exclusive_scan_sum
/// @variant type=u32
/// @scratch 1a
public fn segmented_exclusive_scan_sum_u32(
    value: u32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return 0u;
    }

    let start = segment_start(starts_segment, ctx);

    // Shift inputs by one lane, with the identity on each segment's first
    // lane, then scan. Only `WORKGROUP_SIZE - 1` shifted values are needed
    // above the identity. Finish scratch reads before the helper reuses the
    // bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = 0u;
    if lane > start {
        shifted = bitcast<u32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return segmented_scan_sum_u32(shifted, lane, start, WORKGROUP_SIZE - 1u);
}

/// Returns the sum of `value` over every lane of this lane's segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// @family segmented_reduce_sum
/// @variant type=u32
/// @scratch 1a
public fn segmented_reduce_sum_u32(value: u32, starts_segment: bool, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_sum_u32(value, lane, start, WORKGROUP_SIZE);
    return share_segment_total_sum_u32(through, starts_segment, lane, start);
}

// Computes an inclusive prefix within each segment, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it, but
// none before `start`, the first lane of its segment. Pass `WORKGROUP_SIZE` to
// cover every lane. All lanes must call together, with `lane` equal to their
// local invocation index and the same `span`. Uses `scratch_1a`. When `span`
// is above one, the last round ends with a workgroup barrier after the final
// scratch read; otherwise no scratch is touched.
fn segmented_scan_min_f32(value: f32, lane: u32, start: u32, span: u32) -> f32 {
    var running = value;
    // After the round with `offset`, `running` covers up to `2 * offset` lanes
    // ending at `lane`, cut off at `start`. A lane takes the value `offset`
    // lanes below only when that lane is in the same segment; that value is
    // then cut off at the same `start`.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= start + offset {
            let earlier = bitcast<f32>(scratch_1a[lane - offset]);
            running = min(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns, on every lane, the value `through` holds on the last lane of its
// segment; `start` is the segment's first lane. All lanes must call together,
// with `lane` equal to their local invocation index. Uses `scratch_1a` and
// releases it.
fn share_segment_total_min_f32(through: f32, starts_segment: bool, lane: u32, start: u32) -> f32 {
    // Each segment's last lane stores its result in the slot of the segment's
    // first lane, which no other segment uses.
    if is_segment_end(starts_segment, lane) {
        scratch_1a[start] = bitcast<u32>(through);
    }
    workgroupBarrier();
    let total = bitcast<f32>(scratch_1a[start]);
    workgroupBarrier();
    return total;
}

/// Returns the min of `value` over this lane and every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// @family segmented_inclusive_scan_min
/// @variant type=f32
/// @scratch 1a
public fn segmented_inclusive_scan_min_f32(
    value: f32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    return segmented_scan_min_f32(value, lane, start, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// The first lane of each segment receives `bitcast<f32>(0x7f7fffffu)`.
///
/// @family segmented_exclusive_scan_min
/// @variant type=f32
/// @scratch 1a
public fn segmented_exclusive_scan_min_f32(
    value: f32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return bitcast<f32>(0x7f7fffffu);
    }

    let start = segment_start(starts_segment, ctx);

    // Shift inputs by one lane, with the identity on each segment's first
    // lane, then scan. Only `WORKGROUP_SIZE - 1` shifted values are needed
    // above the identity. Finish scratch reads before the helper reuses the
    // bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = bitcast<f32>(0x7f7fffffu);
    if lane > start {
        shifted = bitcast<f32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return segmented_scan_min_f32(shifted, lane, start, WORKGROUP_SIZE - 1u);
}

/// Returns the min of `value` over every lane of this lane's segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// @family segmented_reduce_min
/// @variant type=f32
/// @scratch 1a
public fn segmented_reduce_min_f32(value: f32, starts_segment: bool, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_min_f32(value, lane, start, WORKGROUP_SIZE);
    return share_segment_total_min_f32(through, starts_segment, lane, start);
}

// Computes an inclusive prefix within each segment, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it, but
// none before `start`, the first lane of its segment. Pass `WORKGROUP_SIZE` to
// cover every lane. All lanes must call together, with `lane` equal to their
// local invocation index and the same `span`. Uses `scratch_1a`. When `span`
// is above one, the last round ends with a workgroup barrier after the final
// scratch read; otherwise no scratch is touched.
fn segmented_scan_min_i32(value: i32, lane: u32, start: u32, span: u32) -> i32 {
    var running = value;
    // After the round with `offset`, `running` covers up to `2 * offset` lanes
    // ending at `lane`, cut off at `start`. A lane takes the value `offset`
    // lanes below only when that lane is in the same segment; that value is
    // then cut off at the same `start`.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= start + offset {
            let earlier = bitcast<i32>(scratch_1a[lane - offset]);
            running = min(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns, on every lane, the value `through` holds on the last lane of its
// segment; `start` is the segment's first lane. All lanes must call together,
// with `lane` equal to their local invocation index. Uses `scratch_1a` and
// releases it.
fn share_segment_total_min_i32(through: i32, starts_segment: bool, lane: u32, start: u32) -> i32 {
    // Each segment's last lane stores its result in the slot of the segment's
    // first lane, which no other segment uses.
    if is_segment_end(starts_segment, lane) {
        scratch_1a[start] = bitcast<u32>(through);
    }
    workgroupBarrier();
    let total = bitcast<i32>(scratch_1a[start]);
    workgroupBarrier();
    return total;
}

/// Returns the min of `value` over this lane and every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// @family segmented_inclusive_scan_min
/// @variant type=i32
/// @scratch 1a
public fn segmented_inclusive_scan_min_i32(
    value: i32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    return segmented_scan_min_i32(value, lane, start, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// The first lane of each segment receives `2147483647i`.
///
/// @family segmented_exclusive_scan_min
/// @variant type=i32
/// @scratch 1a
public fn segmented_exclusive_scan_min_i32(
    value: i32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return 2147483647i;
    }

    let start = segment_start(starts_segment, ctx);

    // Shift inputs by one lane, with the identity on each segment's first
    // lane, then scan. Only `WORKGROUP_SIZE - 1` shifted values are needed
    // above the identity. Finish scratch reads before the helper reuses the
    // bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = 2147483647i;
    if lane > start {
        shifted = bitcast<i32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return segmented_scan_min_i32(shifted, lane, start, WORKGROUP_SIZE - 1u);
}

/// Returns the min of `value` over every lane of this lane's segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// @family segmented_reduce_min
/// @variant type=i32
/// @scratch 1a
public fn segmented_reduce_min_i32(value: i32, starts_segment: bool, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_min_i32(value, lane, start, WORKGROUP_SIZE);
    return share_segment_total_min_i32(through, starts_segment, lane, start);
}

// Computes an inclusive prefix within each segment, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it, but
// none before `start`, the first lane of its segment. Pass `WORKGROUP_SIZE` to
// cover every lane. All lanes must call together, with `lane` equal to their
// local invocation index and the same `span`. Uses `scratch_1a`. When `span`
// is above one, the last round ends with a workgroup barrier after the final
// scratch read; otherwise no scratch is touched.
fn segmented_scan_min_u32(value: u32, lane: u32, start: u32, span: u32) -> u32 {
    var running = value;
    // After the round with `offset`, `running` covers up to `2 * offset` lanes
    // ending at `lane`, cut off at `start`. A lane takes the value `offset`
    // lanes below only when that lane is in the same segment; that value is
    // then cut off at the same `start`.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= start + offset {
            let earlier = bitcast<u32>(scratch_1a[lane - offset]);
            running = min(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns, on every lane, the value `through` holds on the last lane of its
// segment; `start` is the segment's first lane. All lanes must call together,
// with `lane` equal to their local invocation index. Uses `scratch_1a` and
// releases it.
fn share_segment_total_min_u32(through: u32, starts_segment: bool, lane: u32, start: u32) -> u32 {
    // Each segment's last lane stores its result in the slot of the segment's
    // first lane, which no other segment uses.
    if is_segment_end(starts_segment, lane) {
        scratch_1a[start] = bitcast<u32>(through);
    }
    workgroupBarrier();
    let total = bitcast<u32>(scratch_1a[start]);
    workgroupBarrier();
    return total;
}

/// Returns the min of `value` over this lane and every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// @family segmented_inclusive_scan_min
/// @variant type=u32
/// @scratch 1a
public fn segmented_inclusive_scan_min_u32(
    value: u32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    return segmented_scan_min_u32(value, lane, start, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// The first lane of each segment receives `4294967295u`.
///
/// @family segmented_exclusive_scan_min
/// @variant type=u32
/// @scratch 1a
public fn segmented_exclusive_scan_min_u32(
    value: u32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return 4294967295u;
    }

    let start = segment_start(starts_segment, ctx);

    // Shift inputs by one lane, with the identity on each segment's first
    // lane, then scan. Only `WORKGROUP_SIZE - 1` shifted values are needed
    // above the identity. Finish scratch reads before the helper reuses the
    // bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = 4294967295u;
    if lane > start {
        shifted = bitcast<u32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return segmented_scan_min_u32(shifted, lane, start, WORKGROUP_SIZE - 1u);
}

/// Returns the min of `value` over every lane of this lane's segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// @family segmented_reduce_min
/// @variant type=u32
/// @scratch 1a
public fn segmented_reduce_min_u32(value: u32, starts_segment: bool, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_min_u32(value, lane, start, WORKGROUP_SIZE);
    return share_segment_total_min_u32(through, starts_segment, lane, start);
}

// Computes an inclusive prefix within each segment, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it, but
// none before `start`, the first lane of its segment. Pass `WORKGROUP_SIZE` to
// cover every lane. All lanes must call together, with `lane` equal to their
// local invocation index and the same `span`. Uses `scratch_1a`. When `span`
// is above one, the last round ends with a workgroup barrier after the final
// scratch read; otherwise no scratch is touched.
fn segmented_scan_max_f32(value: f32, lane: u32, start: u32, span: u32) -> f32 {
    var running = value;
    // After the round with `offset`, `running` covers up to `2 * offset` lanes
    // ending at `lane`, cut off at `start`. A lane takes the value `offset`
    // lanes below only when that lane is in the same segment; that value is
    // then cut off at the same `start`.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= start + offset {
            let earlier = bitcast<f32>(scratch_1a[lane - offset]);
            running = max(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns, on every lane, the value `through` holds on the last lane of its
// segment; `start` is the segment's first lane. All lanes must call together,
// with `lane` equal to their local invocation index. Uses `scratch_1a` and
// releases it.
fn share_segment_total_max_f32(through: f32, starts_segment: bool, lane: u32, start: u32) -> f32 {
    // Each segment's last lane stores its result in the slot of the segment's
    // first lane, which no other segment uses.
    if is_segment_end(starts_segment, lane) {
        scratch_1a[start] = bitcast<u32>(through);
    }
    workgroupBarrier();
    let total = bitcast<f32>(scratch_1a[start]);
    workgroupBarrier();
    return total;
}

/// Returns the max of `value` over this lane and every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// @family segmented_inclusive_scan_max
/// @variant type=f32
/// @scratch 1a
public fn segmented_inclusive_scan_max_f32(
    value: f32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    return segmented_scan_max_f32(value, lane, start, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// The first lane of each segment receives `-bitcast<f32>(0x7f7fffffu)`.
///
/// @family segmented_exclusive_scan_max
/// @variant type=f32
/// @scratch 1a
public fn segmented_exclusive_scan_max_f32(
    value: f32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return -bitcast<f32>(0x7f7fffffu);
    }

    let start = segment_start(starts_segment, ctx);

    // Shift inputs by one lane, with the identity on each segment's first
    // lane, then scan. Only `WORKGROUP_SIZE - 1` shifted values are needed
    // above the identity. Finish scratch reads before the helper reuses the
    // bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = -bitcast<f32>(0x7f7fffffu);
    if lane > start {
        shifted = bitcast<f32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return segmented_scan_max_f32(shifted, lane, start, WORKGROUP_SIZE - 1u);
}

/// Returns the max of `value` over every lane of this lane's segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// @family segmented_reduce_max
/// @variant type=f32
/// @scratch 1a
public fn segmented_reduce_max_f32(value: f32, starts_segment: bool, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_max_f32(value, lane, start, WORKGROUP_SIZE);
    return share_segment_total_max_f32(through, starts_segment, lane, start);
}

// Computes an inclusive prefix within each segment, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it, but
// none before `start`, the first lane of its segment. Pass `WORKGROUP_SIZE` to
// cover every lane. All lanes must call together, with `lane` equal to their
// local invocation index and the same `span`. Uses `scratch_1a`. When `span`
// is above one, the last round ends with a workgroup barrier after the final
// scratch read; otherwise no scratch is touched.
fn segmented_scan_max_i32(value: i32, lane: u32, start: u32, span: u32) -> i32 {
    var running = value;
    // After the round with `offset`, `running` covers up to `2 * offset` lanes
    // ending at `lane`, cut off at `start`. A lane takes the value `offset`
    // lanes below only when that lane is in the same segment; that value is
    // then cut off at the same `start`.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= start + offset {
            let earlier = bitcast<i32>(scratch_1a[lane - offset]);
            running = max(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns, on every lane, the value `through` holds on the last lane of its
// segment; `start` is the segment's first lane. All lanes must call together,
// with `lane` equal to their local invocation index. Uses `scratch_1a` and
// releases it.
fn share_segment_total_max_i32(through: i32, starts_segment: bool, lane: u32, start: u32) -> i32 {
    // Each segment's last lane stores its result in the slot of the segment's
    // first lane, which no other segment uses.
    if is_segment_end(starts_segment, lane) {
        scratch_1a[start] = bitcast<u32>(through);
    }
    workgroupBarrier();
    let total = bitcast<i32>(scratch_1a[start]);
    workgroupBarrier();
    return total;
}

/// Returns the max of `value` over this lane and every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// @family segmented_inclusive_scan_max
/// @variant type=i32
/// @scratch 1a
public fn segmented_inclusive_scan_max_i32(
    value: i32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    return segmented_scan_max_i32(value, lane, start, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// The first lane of each segment receives `(-2147483647i - 1i)`.
///
/// @family segmented_exclusive_scan_max
/// @variant type=i32
/// @scratch 1a
public fn segmented_exclusive_scan_max_i32(
    value: i32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return -2147483647i - 1i;
    }

    let start = segment_start(starts_segment, ctx);

    // Shift inputs by one lane, with the identity on each segment's first
    // lane, then scan. Only `WORKGROUP_SIZE - 1` shifted values are needed
    // above the identity. Finish scratch reads before the helper reuses the
    // bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = (-2147483647i - 1i);
    if lane > start {
        shifted = bitcast<i32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return segmented_scan_max_i32(shifted, lane, start, WORKGROUP_SIZE - 1u);
}

/// Returns the max of `value` over every lane of this lane's segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// @family segmented_reduce_max
/// @variant type=i32
/// @scratch 1a
public fn segmented_reduce_max_i32(value: i32, starts_segment: bool, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_max_i32(value, lane, start, WORKGROUP_SIZE);
    return share_segment_total_max_i32(through, starts_segment, lane, start);
}

// Computes an inclusive prefix within each segment, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it, but
// none before `start`, the first lane of its segment. Pass `WORKGROUP_SIZE` to
// cover every lane. All lanes must call together, with `lane` equal to their
// local invocation index and the same `span`. Uses `scratch_1a`. When `span`
// is above one, the last round ends with a workgroup barrier after the final
// scratch read; otherwise no scratch is touched.
fn segmented_scan_max_u32(value: u32, lane: u32, start: u32, span: u32) -> u32 {
    var running = value;
    // After the round with `offset`, `running` covers up to `2 * offset` lanes
    // ending at `lane`, cut off at `start`. A lane takes the value `offset`
    // lanes below only when that lane is in the same segment; that value is
    // then cut off at the same `start`.
    for(var offset = 1u; offset < span; offset *= 2u) {
        scratch_1a[lane] = bitcast<u32>(running);
        workgroupBarrier();
        if lane >= start + offset {
            let earlier = bitcast<u32>(scratch_1a[lane - offset]);
            running = max(earlier, running);
        }
        workgroupBarrier();
    }
    return running;
}

// Returns, on every lane, the value `through` holds on the last lane of its
// segment; `start` is the segment's first lane. All lanes must call together,
// with `lane` equal to their local invocation index. Uses `scratch_1a` and
// releases it.
fn share_segment_total_max_u32(through: u32, starts_segment: bool, lane: u32, start: u32) -> u32 {
    // Each segment's last lane stores its result in the slot of the segment's
    // first lane, which no other segment uses.
    if is_segment_end(starts_segment, lane) {
        scratch_1a[start] = bitcast<u32>(through);
    }
    workgroupBarrier();
    let total = bitcast<u32>(scratch_1a[start]);
    workgroupBarrier();
    return total;
}

/// Returns the max of `value` over this lane and every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// @family segmented_inclusive_scan_max
/// @variant type=u32
/// @scratch 1a
public fn segmented_inclusive_scan_max_u32(
    value: u32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    return segmented_scan_max_u32(value, lane, start, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every earlier lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// The first lane of each segment receives `0u`.
///
/// @family segmented_exclusive_scan_max
/// @variant type=u32
/// @scratch 1a
public fn segmented_exclusive_scan_max_u32(
    value: u32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return 0u;
    }

    let start = segment_start(starts_segment, ctx);

    // Shift inputs by one lane, with the identity on each segment's first
    // lane, then scan. Only `WORKGROUP_SIZE - 1` shifted values are needed
    // above the identity. Finish scratch reads before the helper reuses the
    // bank, even with no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = 0u;
    if lane > start {
        shifted = bitcast<u32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return segmented_scan_max_u32(shifted, lane, start, WORKGROUP_SIZE - 1u);
}

/// Returns the max of `value` over every lane of this lane's segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// A lane that is its own segment receives its `value` unchanged.
///
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// @family segmented_reduce_max
/// @variant type=u32
/// @scratch 1a
public fn segmented_reduce_max_u32(value: u32, starts_segment: bool, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_max_u32(value, lane, start, WORKGROUP_SIZE);
    return share_segment_total_max_u32(through, starts_segment, lane, start);
}

/// Returns the sum of `value` over this lane and every earlier lane of its
/// segment, and the sum over every lane of its segment.
///
/// Workgroup collective; compute stage only.
///
/// `starts_segment` is `true` on the first lane of each segment. A segment
/// runs from such a lane up to the next one in `ctx.index` order, or to the
/// last lane. Lane `0` always starts a segment.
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
/// Sums wrap modulo 2^32. `through - value` is the sum before this lane, such
/// as its offset within a row. `total` is the same on every lane of a segment
/// but not workgroup-uniform.
///
/// @scratch 1a
public fn segmented_inclusive_scan_sum_total_u32(
    value: u32,
    starts_segment: bool,
    ctx: WorkgroupContext,
) -> SegmentScanTotal {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return SegmentScanTotal(value, value);
    }

    let start = segment_start(starts_segment, ctx);
    let through = segmented_scan_sum_u32(value, lane, start, WORKGROUP_SIZE);
    let total = share_segment_total_sum_u32(through, starts_segment, lane, start);
    return SegmentScanTotal(through, total);
}
