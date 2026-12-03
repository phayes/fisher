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
//! public import nibe_gpu::workgroup::WORKGROUP_SIZE;
//! import nibe_gpu::workgroup::WorkgroupContext;
//! import nibe_gpu::collectives::segmented::segmented_reduce_sum_f32;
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
//!   single value over the whole workgroup, use `nibe_gpu::collectives::reduce` or
//!   `nibe_gpu::collectives::scan`.
//! - Cost: a scan takes `4 * ceil(log2(WORKGROUP_SIZE))` workgroup barriers, 24 at
//!   64 lanes. An exclusive scan takes up to 2 more, and a reduction or
//!   `segmented_inclusive_scan_sum_total_u32` 4 more. A one-lane workgroup takes
//!   none.
//! - With `subgroups`, a scan takes 2 barriers and a reduction or
//!   `segmented_inclusive_scan_sum_total_u32` 4, when the GPU numbers subgroup
//!   lanes in `ctx.index` order, as Apple M1 Max does. Otherwise they fall back
//!   to the cost above plus two barriers, one for this check and one for the
//!   rejected layout check inside the segment-start scan, and the discarded
//!   subgroup work.

import nibe_gpu::workgroup::{WORKGROUP_SIZE, WorkgroupContext, require_workgroup_config};
import nibe_gpu::collectives::scratch::scratch_1a;
import nibe_gpu::collectives::scan::inclusive_scan_max_u32;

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

// Returns, on every lane, the bits `through` holds on the last lane of its
// segment. `is_end` is `true` on that last lane, and `start` is the segment's
// first lane. All lanes must call together. Uses `scratch_1a` and releases it;
// the caller must have released it before.
fn share_segment_total(through: u32, is_end: bool, start: u32) -> u32 {
    // Each segment's last lane stores its result in the slot of the segment's
    // first lane, which no other segment uses.
    if is_end {
        scratch_1a[start] = through;
    }
    workgroupBarrier();
    let total = scratch_1a[start];
    workgroupBarrier();
    return total;
}

// Set to `1` once any subgroup finds its lanes out of `ctx.index` order, or
// its active lanes not leading the subgroup. The layout is fixed for the whole
// dispatch, so the flag is never cleared.
@if(subgroups)
var<workgroup> segment_layout_mismatch: atomic<u32>;

// The result of `last_head_rank` when no lane at or below the given rank
// starts a segment.
const NO_HEAD = 0xffffffffu;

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

// Returns the highest subgroup lane at or below `rank` whose bit is set in
// the ballot `heads`, or `NO_HEAD` when there is none.
@if(subgroups)
fn last_head_rank(heads: vec4u, rank: u32) -> u32 {
    // Take the highest nonempty word. Constant swizzles instead of indexing
    // by a runtime word number ran faster on Apple M1 Max.
    let below = heads & ballot_low_bits(rank + 1u);
    let top = vec4u(0u, 32u, 64u, 96u) + firstLeadingBit(below);
    var result = select(NO_HEAD, top.x, below.x != 0u);
    result = select(result, top.y, below.y != 0u);
    result = select(result, top.z, below.z != 0u);
    return select(result, top.w, below.w != 0u);
}

// Returns `true` when bit `rank` is set in the ballot `heads`.
@if(subgroups)
fn ballot_has(heads: vec4u, rank: u32) -> bool {
    // Keep only the word that holds `rank`, without indexing by a runtime word number.
    let words = select(vec4u(0u), heads, vec4u(rank / 32u) == vec4u(0u, 1u, 2u, 3u));
    return (((words.x | words.y | words.z | words.w) >> (rank % 32u)) & 1u) != 0u;
}

// Checks the subgroup layout and publishes this subgroup's results for later
// subgroups. `rank` is this lane's position among its subgroup's `lanes`
// active lanes, `heads` the ballot of segment starts, `local_start` this
// lane's `last_head_rank`, and `through` this lane's scan within its subgroup.
//
// When the subgroup is in order, its last lane stores `through` in
// `scratch_1a[ctx.subgroup_id]`, and a head word in `scratch_1a[WORKGROUP_SIZE - 1 - ctx.subgroup_id]`: one
// plus the `ctx.index` of the subgroup's last segment start, or `0` if it has
// none, with bit 31 set when its first lane starts a segment.
//
// Returns `true` when every subgroup covers consecutive `ctx.index` values in
// rank order and its active lanes lead it, so ranks match the lanes that
// shuffles and ballots number. Lanes in that order use at most
// `ceil(WORKGROUP_SIZE / 4)` subgroups, so the two kinds of slot never
// overlap from two lanes up. The result is workgroup-uniform. All lanes must
// call together. Ends with the barrier in `workgroupUniformLoad`; the caller
// must release `scratch_1a` after its last read.
@if(subgroups)
fn publish_segment_subgroup(
    through: u32,
    heads: vec4u,
    local_start: u32,
    rank: u32,
    lanes: u32,
    ctx: WorkgroupContext,
) -> bool {
    let leading = active_lanes_lead_subgroup(lanes);
    let in_order = subgroupAll(leading && ctx.index == ctx.subgroup_id * ctx.subgroup_size + rank);
    // Store only from in-order subgroups: in other layouts two subgroups'
    // slots can coincide, and the stores would race.
    if rank == lanes - 1u {
        if in_order {
            scratch_1a[ctx.subgroup_id] = through;
            let last = select(ctx.index - rank + local_start + 1u, 0u, local_start == NO_HEAD);
            let first = select(0u, 0x80000000u, ballot_has(heads, 0u));
            scratch_1a[WORKGROUP_SIZE - 1u - ctx.subgroup_id] = last | first;
        } else {
            atomicStore(&segment_layout_mismatch, 1u);
        }
    }
    return workgroupUniformLoad(&segment_layout_mismatch) == 0u;
}

// Returns the `ctx.index` of the latest segment start in a subgroup before
// this one, or `0` in subgroup `0`. Call only after `publish_segment_subgroup`
// returned `true`, with the same `rank` and `lanes`. Reads `scratch_1a`
// without releasing it.
@if(subgroups)
fn earlier_segment_start(rank: u32, lanes: u32, ctx: WorkgroupContext) -> u32 {
    // Each lane takes the latest of every `lanes`-th earlier head word, then
    // the subgroup takes the latest of its lanes.
    var latest = 0u;
    for(var slot = rank; slot < ctx.subgroup_id; slot += lanes) {
        latest = max(latest, scratch_1a[WORKGROUP_SIZE - 1u - slot] & 0x7fffffffu);
    }
    return max(subgroupMax(latest), 1u) - 1u;
}

// Returns `true` on the last lane of each segment. Call only after
// `publish_segment_subgroup` returned `true`, with the same `heads`, `rank`
// and `lanes`. Reads `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_segment_end(heads: vec4u, rank: u32, lanes: u32, ctx: WorkgroupContext) -> bool {
    // A lane ends its segment when the next lane starts one, or when it is the
    // last lane. The next subgroup's head word says whether its first lane does.
    if ctx.index + 1u == WORKGROUP_SIZE {
        return true;
    }
    if rank + 1u < lanes {
        return ballot_has(heads, rank + 1u);
    }
    return (scratch_1a[WORKGROUP_SIZE - 2u - ctx.subgroup_id] & 0x80000000u) != 0u;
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

// Returns the sum of `value` over this lane and every earlier lane of its
// subgroup from rank `cut` on, where `rank` is this lane's position among the
// subgroup's active lanes and `cut <= rank`. Correct only when
// `publish_segment_subgroup` then returns `true`; otherwise the result must be
// discarded. All lanes of the subgroup must call together, in
// workgroup-uniform control flow.
@if(subgroups)
fn subgroup_segmented_scan_sum_f32(value: f32, rank: u32, cut: u32) -> f32 {
    // Double the covered range, as `segmented_scan_sum_f32`
    // does, up to the largest subgroup of 128 lanes. The rounds are unrolled
    // with constant distances, which ran faster on Apple M1 Max than a loop.
    // Each condition on `WORKGROUP_SIZE` is fixed at pipeline creation and
    // keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        if rank >= cut + 1u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        if rank >= cut + 2u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        if rank >= cut + 4u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        if rank >= cut + 8u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        if rank >= cut + 16u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        if rank >= cut + 32u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        if rank >= cut + 64u {
            running = earlier + running;
        }
    }

    return running;
}

// Returns the sum of the values that the subgroups from `first` up to,
// but not including, this one stored in `scratch_1a` through
// `publish_segment_subgroup`, or `0.0` when there are none. Call
// only after it returned `true`, with the same `rank` and `lanes`. Reads
// `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_segment_carry_sum_f32(first: u32, rank: u32, lanes: u32, ctx: WorkgroupContext) -> f32 {
    // Each lane combines every `lanes`-th value, then the subgroup combines its lanes.
    var running = 0.0;
    for(var slot = first + rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<f32>(scratch_1a[slot]);
        running = earlier + running;
    }
    return subgroupAdd(running);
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_sum_f32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_sum_f32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = earlier + running;
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_sum_f32(value, rank, cut);

        // Shift by one lane, with the identity on the segment's first lane
        // in this subgroup.
        let below = subgroupShuffleUp(within, 1u);
        let local = select(0.0, below, rank > cut);

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_sum_f32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = earlier + running;
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_sum_f32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_sum_f32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = earlier + running;
            }

            let is_end = subgroup_segment_end(heads, rank, lanes, ctx);
            let start = select(lane - rank + local_start, earlier_start, local_start == NO_HEAD);
            // Every lane has read the published values before the total reuses `scratch_1a`.
            workgroupBarrier();
            let total = share_segment_total(bitcast<u32>(result), is_end, start);

            return bitcast<f32>(total);
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_sum_f32(value, lane, start, WORKGROUP_SIZE);
    let is_end = is_segment_end(starts_segment, lane);
    return bitcast<f32>(share_segment_total(bitcast<u32>(through), is_end, start));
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

// Returns the sum of `value` over this lane and every earlier lane of its
// subgroup from rank `cut` on, where `rank` is this lane's position among the
// subgroup's active lanes and `cut <= rank`. Correct only when
// `publish_segment_subgroup` then returns `true`; otherwise the result must be
// discarded. All lanes of the subgroup must call together, in
// workgroup-uniform control flow.
@if(subgroups)
fn subgroup_segmented_scan_sum_i32(value: i32, rank: u32, cut: u32) -> i32 {
    // Double the covered range, as `segmented_scan_sum_i32`
    // does, up to the largest subgroup of 128 lanes. The rounds are unrolled
    // with constant distances, which ran faster on Apple M1 Max than a loop.
    // Each condition on `WORKGROUP_SIZE` is fixed at pipeline creation and
    // keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        if rank >= cut + 1u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        if rank >= cut + 2u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        if rank >= cut + 4u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        if rank >= cut + 8u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        if rank >= cut + 16u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        if rank >= cut + 32u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        if rank >= cut + 64u {
            running = earlier + running;
        }
    }

    return running;
}

// Returns the sum of the values that the subgroups from `first` up to,
// but not including, this one stored in `scratch_1a` through
// `publish_segment_subgroup`, or `0i` when there are none. Call
// only after it returned `true`, with the same `rank` and `lanes`. Reads
// `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_segment_carry_sum_i32(first: u32, rank: u32, lanes: u32, ctx: WorkgroupContext) -> i32 {
    // Each lane combines every `lanes`-th value, then the subgroup combines its lanes.
    var running = 0i;
    for(var slot = first + rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<i32>(scratch_1a[slot]);
        running = earlier + running;
    }
    return subgroupAdd(running);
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_sum_i32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_sum_i32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = earlier + running;
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_sum_i32(value, rank, cut);

        // Shift by one lane, with the identity on the segment's first lane
        // in this subgroup.
        let below = subgroupShuffleUp(within, 1u);
        let local = select(0i, below, rank > cut);

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_sum_i32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = earlier + running;
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_sum_i32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_sum_i32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = earlier + running;
            }

            let is_end = subgroup_segment_end(heads, rank, lanes, ctx);
            let start = select(lane - rank + local_start, earlier_start, local_start == NO_HEAD);
            // Every lane has read the published values before the total reuses `scratch_1a`.
            workgroupBarrier();
            let total = share_segment_total(bitcast<u32>(result), is_end, start);

            return bitcast<i32>(total);
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_sum_i32(value, lane, start, WORKGROUP_SIZE);
    let is_end = is_segment_end(starts_segment, lane);
    return bitcast<i32>(share_segment_total(bitcast<u32>(through), is_end, start));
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

// Returns the sum of `value` over this lane and every earlier lane of its
// subgroup from rank `cut` on, where `rank` is this lane's position among the
// subgroup's active lanes and `cut <= rank`. Correct only when
// `publish_segment_subgroup` then returns `true`; otherwise the result must be
// discarded. All lanes of the subgroup must call together, in
// workgroup-uniform control flow.
@if(subgroups)
fn subgroup_segmented_scan_sum_u32(value: u32, rank: u32, cut: u32) -> u32 {
    // Double the covered range, as `segmented_scan_sum_u32`
    // does, up to the largest subgroup of 128 lanes. The rounds are unrolled
    // with constant distances, which ran faster on Apple M1 Max than a loop.
    // Each condition on `WORKGROUP_SIZE` is fixed at pipeline creation and
    // keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        if rank >= cut + 1u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        if rank >= cut + 2u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        if rank >= cut + 4u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        if rank >= cut + 8u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        if rank >= cut + 16u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        if rank >= cut + 32u {
            running = earlier + running;
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        if rank >= cut + 64u {
            running = earlier + running;
        }
    }

    return running;
}

// Returns the sum of the values that the subgroups from `first` up to,
// but not including, this one stored in `scratch_1a` through
// `publish_segment_subgroup`, or `0u` when there are none. Call
// only after it returned `true`, with the same `rank` and `lanes`. Reads
// `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_segment_carry_sum_u32(first: u32, rank: u32, lanes: u32, ctx: WorkgroupContext) -> u32 {
    // Each lane combines every `lanes`-th value, then the subgroup combines its lanes.
    var running = 0u;
    for(var slot = first + rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<u32>(scratch_1a[slot]);
        running = earlier + running;
    }
    return subgroupAdd(running);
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_sum_u32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_sum_u32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = earlier + running;
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_sum_u32(value, rank, cut);

        // Shift by one lane, with the identity on the segment's first lane
        // in this subgroup.
        let below = subgroupShuffleUp(within, 1u);
        let local = select(0u, below, rank > cut);

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_sum_u32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = earlier + running;
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_sum_u32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_sum_u32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = earlier + running;
            }

            let is_end = subgroup_segment_end(heads, rank, lanes, ctx);
            let start = select(lane - rank + local_start, earlier_start, local_start == NO_HEAD);
            // Every lane has read the published values before the total reuses `scratch_1a`.
            workgroupBarrier();
            let total = share_segment_total(bitcast<u32>(result), is_end, start);

            return bitcast<u32>(total);
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_sum_u32(value, lane, start, WORKGROUP_SIZE);
    let is_end = is_segment_end(starts_segment, lane);
    return bitcast<u32>(share_segment_total(bitcast<u32>(through), is_end, start));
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

// Returns the min of `value` over this lane and every earlier lane of its
// subgroup from rank `cut` on, where `rank` is this lane's position among the
// subgroup's active lanes and `cut <= rank`. Correct only when
// `publish_segment_subgroup` then returns `true`; otherwise the result must be
// discarded. All lanes of the subgroup must call together, in
// workgroup-uniform control flow.
@if(subgroups)
fn subgroup_segmented_scan_min_f32(value: f32, rank: u32, cut: u32) -> f32 {
    // Double the covered range, as `segmented_scan_min_f32`
    // does, up to the largest subgroup of 128 lanes. The rounds are unrolled
    // with constant distances, which ran faster on Apple M1 Max than a loop.
    // Each condition on `WORKGROUP_SIZE` is fixed at pipeline creation and
    // keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        if rank >= cut + 1u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        if rank >= cut + 2u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        if rank >= cut + 4u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        if rank >= cut + 8u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        if rank >= cut + 16u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        if rank >= cut + 32u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        if rank >= cut + 64u {
            running = min(earlier, running);
        }
    }

    return running;
}

// Returns the min of the values that the subgroups from `first` up to,
// but not including, this one stored in `scratch_1a` through
// `publish_segment_subgroup`, or `bitcast<f32>(0x7f7fffffu)` when there are none. Call
// only after it returned `true`, with the same `rank` and `lanes`. Reads
// `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_segment_carry_min_f32(first: u32, rank: u32, lanes: u32, ctx: WorkgroupContext) -> f32 {
    // Each lane combines every `lanes`-th value, then the subgroup combines its lanes.
    var running = bitcast<f32>(0x7f7fffffu);
    for(var slot = first + rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<f32>(scratch_1a[slot]);
        running = min(earlier, running);
    }
    return subgroupMin(running);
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_min_f32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_min_f32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = min(earlier, running);
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_min_f32(value, rank, cut);

        // Shift by one lane, with the identity on the segment's first lane
        // in this subgroup.
        let below = subgroupShuffleUp(within, 1u);
        let local = select(bitcast<f32>(0x7f7fffffu), below, rank > cut);

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_min_f32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = min(earlier, running);
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_min_f32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_min_f32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = min(earlier, running);
            }

            let is_end = subgroup_segment_end(heads, rank, lanes, ctx);
            let start = select(lane - rank + local_start, earlier_start, local_start == NO_HEAD);
            // Every lane has read the published values before the total reuses `scratch_1a`.
            workgroupBarrier();
            let total = share_segment_total(bitcast<u32>(result), is_end, start);

            return bitcast<f32>(total);
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_min_f32(value, lane, start, WORKGROUP_SIZE);
    let is_end = is_segment_end(starts_segment, lane);
    return bitcast<f32>(share_segment_total(bitcast<u32>(through), is_end, start));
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

// Returns the min of `value` over this lane and every earlier lane of its
// subgroup from rank `cut` on, where `rank` is this lane's position among the
// subgroup's active lanes and `cut <= rank`. Correct only when
// `publish_segment_subgroup` then returns `true`; otherwise the result must be
// discarded. All lanes of the subgroup must call together, in
// workgroup-uniform control flow.
@if(subgroups)
fn subgroup_segmented_scan_min_i32(value: i32, rank: u32, cut: u32) -> i32 {
    // Double the covered range, as `segmented_scan_min_i32`
    // does, up to the largest subgroup of 128 lanes. The rounds are unrolled
    // with constant distances, which ran faster on Apple M1 Max than a loop.
    // Each condition on `WORKGROUP_SIZE` is fixed at pipeline creation and
    // keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        if rank >= cut + 1u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        if rank >= cut + 2u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        if rank >= cut + 4u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        if rank >= cut + 8u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        if rank >= cut + 16u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        if rank >= cut + 32u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        if rank >= cut + 64u {
            running = min(earlier, running);
        }
    }

    return running;
}

// Returns the min of the values that the subgroups from `first` up to,
// but not including, this one stored in `scratch_1a` through
// `publish_segment_subgroup`, or `2147483647i` when there are none. Call
// only after it returned `true`, with the same `rank` and `lanes`. Reads
// `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_segment_carry_min_i32(first: u32, rank: u32, lanes: u32, ctx: WorkgroupContext) -> i32 {
    // Each lane combines every `lanes`-th value, then the subgroup combines its lanes.
    var running = 2147483647i;
    for(var slot = first + rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<i32>(scratch_1a[slot]);
        running = min(earlier, running);
    }
    return subgroupMin(running);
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_min_i32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_min_i32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = min(earlier, running);
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_min_i32(value, rank, cut);

        // Shift by one lane, with the identity on the segment's first lane
        // in this subgroup.
        let below = subgroupShuffleUp(within, 1u);
        let local = select(2147483647i, below, rank > cut);

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_min_i32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = min(earlier, running);
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_min_i32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_min_i32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = min(earlier, running);
            }

            let is_end = subgroup_segment_end(heads, rank, lanes, ctx);
            let start = select(lane - rank + local_start, earlier_start, local_start == NO_HEAD);
            // Every lane has read the published values before the total reuses `scratch_1a`.
            workgroupBarrier();
            let total = share_segment_total(bitcast<u32>(result), is_end, start);

            return bitcast<i32>(total);
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_min_i32(value, lane, start, WORKGROUP_SIZE);
    let is_end = is_segment_end(starts_segment, lane);
    return bitcast<i32>(share_segment_total(bitcast<u32>(through), is_end, start));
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

// Returns the min of `value` over this lane and every earlier lane of its
// subgroup from rank `cut` on, where `rank` is this lane's position among the
// subgroup's active lanes and `cut <= rank`. Correct only when
// `publish_segment_subgroup` then returns `true`; otherwise the result must be
// discarded. All lanes of the subgroup must call together, in
// workgroup-uniform control flow.
@if(subgroups)
fn subgroup_segmented_scan_min_u32(value: u32, rank: u32, cut: u32) -> u32 {
    // Double the covered range, as `segmented_scan_min_u32`
    // does, up to the largest subgroup of 128 lanes. The rounds are unrolled
    // with constant distances, which ran faster on Apple M1 Max than a loop.
    // Each condition on `WORKGROUP_SIZE` is fixed at pipeline creation and
    // keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        if rank >= cut + 1u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        if rank >= cut + 2u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        if rank >= cut + 4u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        if rank >= cut + 8u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        if rank >= cut + 16u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        if rank >= cut + 32u {
            running = min(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        if rank >= cut + 64u {
            running = min(earlier, running);
        }
    }

    return running;
}

// Returns the min of the values that the subgroups from `first` up to,
// but not including, this one stored in `scratch_1a` through
// `publish_segment_subgroup`, or `4294967295u` when there are none. Call
// only after it returned `true`, with the same `rank` and `lanes`. Reads
// `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_segment_carry_min_u32(first: u32, rank: u32, lanes: u32, ctx: WorkgroupContext) -> u32 {
    // Each lane combines every `lanes`-th value, then the subgroup combines its lanes.
    var running = 4294967295u;
    for(var slot = first + rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<u32>(scratch_1a[slot]);
        running = min(earlier, running);
    }
    return subgroupMin(running);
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_min_u32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_min_u32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = min(earlier, running);
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_min_u32(value, rank, cut);

        // Shift by one lane, with the identity on the segment's first lane
        // in this subgroup.
        let below = subgroupShuffleUp(within, 1u);
        let local = select(4294967295u, below, rank > cut);

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_min_u32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = min(earlier, running);
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_min_u32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_min_u32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = min(earlier, running);
            }

            let is_end = subgroup_segment_end(heads, rank, lanes, ctx);
            let start = select(lane - rank + local_start, earlier_start, local_start == NO_HEAD);
            // Every lane has read the published values before the total reuses `scratch_1a`.
            workgroupBarrier();
            let total = share_segment_total(bitcast<u32>(result), is_end, start);

            return bitcast<u32>(total);
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_min_u32(value, lane, start, WORKGROUP_SIZE);
    let is_end = is_segment_end(starts_segment, lane);
    return bitcast<u32>(share_segment_total(bitcast<u32>(through), is_end, start));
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

// Returns the max of `value` over this lane and every earlier lane of its
// subgroup from rank `cut` on, where `rank` is this lane's position among the
// subgroup's active lanes and `cut <= rank`. Correct only when
// `publish_segment_subgroup` then returns `true`; otherwise the result must be
// discarded. All lanes of the subgroup must call together, in
// workgroup-uniform control flow.
@if(subgroups)
fn subgroup_segmented_scan_max_f32(value: f32, rank: u32, cut: u32) -> f32 {
    // Double the covered range, as `segmented_scan_max_f32`
    // does, up to the largest subgroup of 128 lanes. The rounds are unrolled
    // with constant distances, which ran faster on Apple M1 Max than a loop.
    // Each condition on `WORKGROUP_SIZE` is fixed at pipeline creation and
    // keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        if rank >= cut + 1u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        if rank >= cut + 2u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        if rank >= cut + 4u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        if rank >= cut + 8u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        if rank >= cut + 16u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        if rank >= cut + 32u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        if rank >= cut + 64u {
            running = max(earlier, running);
        }
    }

    return running;
}

// Returns the max of the values that the subgroups from `first` up to,
// but not including, this one stored in `scratch_1a` through
// `publish_segment_subgroup`, or `-bitcast<f32>(0x7f7fffffu)` when there are none. Call
// only after it returned `true`, with the same `rank` and `lanes`. Reads
// `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_segment_carry_max_f32(first: u32, rank: u32, lanes: u32, ctx: WorkgroupContext) -> f32 {
    // Each lane combines every `lanes`-th value, then the subgroup combines its lanes.
    var running = -bitcast<f32>(0x7f7fffffu);
    for(var slot = first + rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<f32>(scratch_1a[slot]);
        running = max(earlier, running);
    }
    return subgroupMax(running);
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_max_f32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_max_f32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = max(earlier, running);
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_max_f32(value, rank, cut);

        // Shift by one lane, with the identity on the segment's first lane
        // in this subgroup.
        let below = subgroupShuffleUp(within, 1u);
        let local = select(-bitcast<f32>(0x7f7fffffu), below, rank > cut);

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_max_f32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = max(earlier, running);
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_max_f32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_max_f32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = max(earlier, running);
            }

            let is_end = subgroup_segment_end(heads, rank, lanes, ctx);
            let start = select(lane - rank + local_start, earlier_start, local_start == NO_HEAD);
            // Every lane has read the published values before the total reuses `scratch_1a`.
            workgroupBarrier();
            let total = share_segment_total(bitcast<u32>(result), is_end, start);

            return bitcast<f32>(total);
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_max_f32(value, lane, start, WORKGROUP_SIZE);
    let is_end = is_segment_end(starts_segment, lane);
    return bitcast<f32>(share_segment_total(bitcast<u32>(through), is_end, start));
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

// Returns the max of `value` over this lane and every earlier lane of its
// subgroup from rank `cut` on, where `rank` is this lane's position among the
// subgroup's active lanes and `cut <= rank`. Correct only when
// `publish_segment_subgroup` then returns `true`; otherwise the result must be
// discarded. All lanes of the subgroup must call together, in
// workgroup-uniform control flow.
@if(subgroups)
fn subgroup_segmented_scan_max_i32(value: i32, rank: u32, cut: u32) -> i32 {
    // Double the covered range, as `segmented_scan_max_i32`
    // does, up to the largest subgroup of 128 lanes. The rounds are unrolled
    // with constant distances, which ran faster on Apple M1 Max than a loop.
    // Each condition on `WORKGROUP_SIZE` is fixed at pipeline creation and
    // keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        if rank >= cut + 1u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        if rank >= cut + 2u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        if rank >= cut + 4u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        if rank >= cut + 8u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        if rank >= cut + 16u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        if rank >= cut + 32u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        if rank >= cut + 64u {
            running = max(earlier, running);
        }
    }

    return running;
}

// Returns the max of the values that the subgroups from `first` up to,
// but not including, this one stored in `scratch_1a` through
// `publish_segment_subgroup`, or `(-2147483647i - 1i)` when there are none. Call
// only after it returned `true`, with the same `rank` and `lanes`. Reads
// `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_segment_carry_max_i32(first: u32, rank: u32, lanes: u32, ctx: WorkgroupContext) -> i32 {
    // Each lane combines every `lanes`-th value, then the subgroup combines its lanes.
    var running = (-2147483647i - 1i);
    for(var slot = first + rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<i32>(scratch_1a[slot]);
        running = max(earlier, running);
    }
    return subgroupMax(running);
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_max_i32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_max_i32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = max(earlier, running);
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_max_i32(value, rank, cut);

        // Shift by one lane, with the identity on the segment's first lane
        // in this subgroup.
        let below = subgroupShuffleUp(within, 1u);
        let local = select((-2147483647i - 1i), below, rank > cut);

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_max_i32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = max(earlier, running);
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_max_i32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_max_i32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = max(earlier, running);
            }

            let is_end = subgroup_segment_end(heads, rank, lanes, ctx);
            let start = select(lane - rank + local_start, earlier_start, local_start == NO_HEAD);
            // Every lane has read the published values before the total reuses `scratch_1a`.
            workgroupBarrier();
            let total = share_segment_total(bitcast<u32>(result), is_end, start);

            return bitcast<i32>(total);
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_max_i32(value, lane, start, WORKGROUP_SIZE);
    let is_end = is_segment_end(starts_segment, lane);
    return bitcast<i32>(share_segment_total(bitcast<u32>(through), is_end, start));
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

// Returns the max of `value` over this lane and every earlier lane of its
// subgroup from rank `cut` on, where `rank` is this lane's position among the
// subgroup's active lanes and `cut <= rank`. Correct only when
// `publish_segment_subgroup` then returns `true`; otherwise the result must be
// discarded. All lanes of the subgroup must call together, in
// workgroup-uniform control flow.
@if(subgroups)
fn subgroup_segmented_scan_max_u32(value: u32, rank: u32, cut: u32) -> u32 {
    // Double the covered range, as `segmented_scan_max_u32`
    // does, up to the largest subgroup of 128 lanes. The rounds are unrolled
    // with constant distances, which ran faster on Apple M1 Max than a loop.
    // Each condition on `WORKGROUP_SIZE` is fixed at pipeline creation and
    // keeps the shuffles in uniform control flow.
    var running = value;

    if WORKGROUP_SIZE > 1u {
        let earlier = subgroupShuffleUp(running, 1u);
        if rank >= cut + 1u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 2u {
        let earlier = subgroupShuffleUp(running, 2u);
        if rank >= cut + 2u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 4u {
        let earlier = subgroupShuffleUp(running, 4u);
        if rank >= cut + 4u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 8u {
        let earlier = subgroupShuffleUp(running, 8u);
        if rank >= cut + 8u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 16u {
        let earlier = subgroupShuffleUp(running, 16u);
        if rank >= cut + 16u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 32u {
        let earlier = subgroupShuffleUp(running, 32u);
        if rank >= cut + 32u {
            running = max(earlier, running);
        }
    }

    if WORKGROUP_SIZE > 64u {
        let earlier = subgroupShuffleUp(running, 64u);
        if rank >= cut + 64u {
            running = max(earlier, running);
        }
    }

    return running;
}

// Returns the max of the values that the subgroups from `first` up to,
// but not including, this one stored in `scratch_1a` through
// `publish_segment_subgroup`, or `0u` when there are none. Call
// only after it returned `true`, with the same `rank` and `lanes`. Reads
// `scratch_1a` without releasing it.
@if(subgroups)
fn subgroup_segment_carry_max_u32(first: u32, rank: u32, lanes: u32, ctx: WorkgroupContext) -> u32 {
    // Each lane combines every `lanes`-th value, then the subgroup combines its lanes.
    var running = 0u;
    for(var slot = first + rank; slot < ctx.subgroup_id; slot += lanes) {
        let earlier = bitcast<u32>(scratch_1a[slot]);
        running = max(earlier, running);
    }
    return subgroupMax(running);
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_max_u32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_max_u32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = max(earlier, running);
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_max_u32(value, rank, cut);

        // Shift by one lane, with the identity on the segment's first lane
        // in this subgroup.
        let below = subgroupShuffleUp(within, 1u);
        let local = select(0u, below, rank > cut);

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_max_u32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = max(earlier, running);
            }

            // Every lane has read the published values before another collective reuses `scratch_1a`.
            workgroupBarrier();
            return result;
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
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
/// Every lane of a segment receives the same result, but the result is not
/// workgroup-uniform.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_max_u32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_max_u32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = max(earlier, running);
            }

            let is_end = subgroup_segment_end(heads, rank, lanes, ctx);
            let start = select(lane - rank + local_start, earlier_start, local_start == NO_HEAD);
            // Every lane has read the published values before the total reuses `scratch_1a`.
            workgroupBarrier();
            let total = share_segment_total(bitcast<u32>(result), is_end, start);

            return bitcast<u32>(total);
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
    }

    let start = segment_start(starts_segment, ctx);

    let through = segmented_scan_max_u32(value, lane, start, WORKGROUP_SIZE);
    let is_end = is_segment_end(starts_segment, lane);
    return bitcast<u32>(share_segment_total(bitcast<u32>(through), is_end, start));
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
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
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

    // Scan within each subgroup, then combine values from earlier subgroups
    // for lanes whose segment began in one.
    @if(subgroups) {
        let rank = subgroupExclusiveAdd(1u);
        let lanes = subgroupAdd(1u);
        // Bit `i` is set when subgroup lane `i` starts a segment; lane `0` always does.
        let heads = subgroupBallot(starts_segment || lane == 0u);
        let local_start = last_head_rank(heads, rank);
        let cut = select(local_start, 0u, local_start == NO_HEAD);
        let within = subgroup_segmented_scan_sum_u32(value, rank, cut);

        let local = within;

        if publish_segment_subgroup(bitcast<u32>(within), heads, local_start, rank, lanes, ctx) {
            // The carry is subgroup-uniform, so every lane computes it.
            let earlier_start = earlier_segment_start(rank, lanes, ctx);
            let carry = subgroup_segment_carry_sum_u32(
                    earlier_start / ctx.subgroup_size,
                    rank,
                    lanes,
                    ctx,
                );
            var result = local;
            if local_start == NO_HEAD {
                let earlier = carry;
                let running = local;
                result = earlier + running;
            }

            let is_end = subgroup_segment_end(heads, rank, lanes, ctx);
            let start = select(lane - rank + local_start, earlier_start, local_start == NO_HEAD);
            // Every lane has read the published values before the total reuses `scratch_1a`.
            workgroupBarrier();
            let total = share_segment_total(bitcast<u32>(result), is_end, start);

            return SegmentScanTotal(result, total);
        }
        // Lanes are not in `ctx.index` order; use the workgroup path below.
    }

    let start = segment_start(starts_segment, ctx);
    let through = segmented_scan_sum_u32(value, lane, start, WORKGROUP_SIZE);
    let is_end = is_segment_end(starts_segment, lane);
    let total = share_segment_total(through, is_end, start);
    return SegmentScanTotal(through, total);
}
