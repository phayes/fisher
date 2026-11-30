// Generated from src/shaders/compute/workgroup/scan.wesl.j2. Do not edit.
//! Workgroup prefix scans: each invocation (lane) gets the running sum, minimum or
//! maximum of the values passed by the lanes before it, in `ctx.index` order.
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

import fisher::compute_config::{WORKGROUP_SIZE, WorkgroupContext, require_workgroup_config};
import fisher::scratch::scratch_1a;

// Computes an inclusive prefix for each `lane`, combining at most `span`
// values: each lane covers itself and up to `span - 1` lanes below it. Pass
// `WORKGROUP_SIZE` to cover every lane. All lanes must call together, with
// `lane` equal to their local invocation index and the same `span`. Uses
// `scratch_1a`. When `span` is above one, the last round ends with a workgroup
// barrier after the final scratch read; otherwise no scratch is touched.
fn scan_sum_f32(value: f32, lane: u32, span: u32) -> f32 {
    var running = value;
    // Each round combines two adjacent ranges, doubling the covered range.
    // The first barrier makes every lane's partial result available to readers;
    // the second prevents the next round from overwriting it before they finish.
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

/// Returns the sum of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `0.0`.
/// They receive their own result too.
///
/// Requires finite inputs and finite intermediate sums. Additions are grouped
/// in parallel, so results can differ from a left-to-right sum, from other
/// workgroup sizes and from other backends; no error bound is promised.
/// Subnormal values may become zero, and the sign of a zero result is unspecified.
///
/// With one invocation, returns `value` unchanged.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
///
/// Known issue: on Metal through wgpu, fast math can reorder these additions or
/// merge them with your own arithmetic, changing the rounded result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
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

    return scan_sum_f32(value, lane, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `0.0`.
/// They receive their own result too.
///
/// Requires finite inputs and finite intermediate sums. Additions are grouped
/// in parallel, so results can differ from a left-to-right sum, from other
/// workgroup sizes and from other backends; no error bound is promised.
/// Subnormal values may become zero, and the sign of a zero result is unspecified.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `0.0`.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
///
/// Known issue: on Metal through wgpu, fast math can reorder these additions or
/// merge them with your own arithmetic, changing the rounded result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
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

    // Give each lane the preceding lane's input, with the identity in lane `0`.
    // An inclusive scan of these shifted inputs produces the exclusive result.
    // Lane `0` already holds the identity, so the last lane needs only the
    // `WORKGROUP_SIZE - 1` shifted values above it. This barrier finishes the
    // reads before the helper reuses `scratch_1a`, and is the final barrier
    // when the helper runs no rounds.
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
    // Each round combines two adjacent ranges, doubling the covered range.
    // The first barrier makes every lane's partial result available to readers;
    // the second prevents the next round from overwriting it before they finish.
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

/// Returns the sum of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `0i`.
/// They receive their own result too.
///
/// Integer sums wrap modulo 2^32.
///
/// With one invocation, returns `value` unchanged.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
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

    return scan_sum_i32(value, lane, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `0i`.
/// They receive their own result too.
///
/// Integer sums wrap modulo 2^32.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `0i`.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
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

    // Give each lane the preceding lane's input, with the identity in lane `0`.
    // An inclusive scan of these shifted inputs produces the exclusive result.
    // Lane `0` already holds the identity, so the last lane needs only the
    // `WORKGROUP_SIZE - 1` shifted values above it. This barrier finishes the
    // reads before the helper reuses `scratch_1a`, and is the final barrier
    // when the helper runs no rounds.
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
    // Each round combines two adjacent ranges, doubling the covered range.
    // The first barrier makes every lane's partial result available to readers;
    // the second prevents the next round from overwriting it before they finish.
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

/// Returns the sum of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `0u`.
/// They receive their own result too.
///
/// Integer sums wrap modulo 2^32.
///
/// With one invocation, returns `value` unchanged.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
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

    return scan_sum_u32(value, lane, WORKGROUP_SIZE);
}

/// Returns the sum of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `0u`.
/// They receive their own result too.
///
/// Integer sums wrap modulo 2^32.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `0u`.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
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

    // Give each lane the preceding lane's input, with the identity in lane `0`.
    // An inclusive scan of these shifted inputs produces the exclusive result.
    // Lane `0` already holds the identity, so the last lane needs only the
    // `WORKGROUP_SIZE - 1` shifted values above it. This barrier finishes the
    // reads before the helper reuses `scratch_1a`, and is the final barrier
    // when the helper runs no rounds.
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
    // Each round combines two adjacent ranges, doubling the covered range.
    // The first barrier makes every lane's partial result available to readers;
    // the second prevents the next round from overwriting it before they finish.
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

/// Returns the min of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `3.4028234663852886e38f`.
/// They receive their own result too.
///
/// Requires finite inputs. Subnormal values may become zero, and the sign of a
/// zero result is unspecified.
///
/// With one invocation, returns `value` unchanged.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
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

    return scan_min_f32(value, lane, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `3.4028234663852886e38f`.
/// They receive their own result too.
///
/// Requires finite inputs. Subnormal values may become zero, and the sign of a
/// zero result is unspecified.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `3.4028234663852886e38f`.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
///
/// @family exclusive_scan_min
/// @variant type=f32
/// @scratch 1a
public fn exclusive_scan_min_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return 3.4028234663852886e38f;
    }

    // Give each lane the preceding lane's input, with the identity in lane `0`.
    // An inclusive scan of these shifted inputs produces the exclusive result.
    // Lane `0` already holds the identity, so the last lane needs only the
    // `WORKGROUP_SIZE - 1` shifted values above it. This barrier finishes the
    // reads before the helper reuses `scratch_1a`, and is the final barrier
    // when the helper runs no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = 3.4028234663852886e38f;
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
    // Each round combines two adjacent ranges, doubling the covered range.
    // The first barrier makes every lane's partial result available to readers;
    // the second prevents the next round from overwriting it before they finish.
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

/// Returns the min of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `2147483647i`.
/// They receive their own result too.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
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

    return scan_min_i32(value, lane, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `2147483647i`.
/// They receive their own result too.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `2147483647i`.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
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

    // Give each lane the preceding lane's input, with the identity in lane `0`.
    // An inclusive scan of these shifted inputs produces the exclusive result.
    // Lane `0` already holds the identity, so the last lane needs only the
    // `WORKGROUP_SIZE - 1` shifted values above it. This barrier finishes the
    // reads before the helper reuses `scratch_1a`, and is the final barrier
    // when the helper runs no rounds.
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
    // Each round combines two adjacent ranges, doubling the covered range.
    // The first barrier makes every lane's partial result available to readers;
    // the second prevents the next round from overwriting it before they finish.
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

/// Returns the min of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `4294967295u`.
/// They receive their own result too.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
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

    return scan_min_u32(value, lane, WORKGROUP_SIZE);
}

/// Returns the min of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `4294967295u`.
/// They receive their own result too.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `4294967295u`.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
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

    // Give each lane the preceding lane's input, with the identity in lane `0`.
    // An inclusive scan of these shifted inputs produces the exclusive result.
    // Lane `0` already holds the identity, so the last lane needs only the
    // `WORKGROUP_SIZE - 1` shifted values above it. This barrier finishes the
    // reads before the helper reuses `scratch_1a`, and is the final barrier
    // when the helper runs no rounds.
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
    // Each round combines two adjacent ranges, doubling the covered range.
    // The first barrier makes every lane's partial result available to readers;
    // the second prevents the next round from overwriting it before they finish.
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

/// Returns the max of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `-3.4028234663852886e38f`.
/// They receive their own result too.
///
/// Requires finite inputs. Subnormal values may become zero, and the sign of a
/// zero result is unspecified.
///
/// With one invocation, returns `value` unchanged.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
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

    return scan_max_f32(value, lane, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `-3.4028234663852886e38f`.
/// They receive their own result too.
///
/// Requires finite inputs. Subnormal values may become zero, and the sign of a
/// zero result is unspecified.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `-3.4028234663852886e38f`.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
///
/// @family exclusive_scan_max
/// @variant type=f32
/// @scratch 1a
public fn exclusive_scan_max_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // With one lane, return directly; no scratch access or barrier is needed.
    if WORKGROUP_SIZE == 1u {
        return -3.4028234663852886e38f;
    }

    // Give each lane the preceding lane's input, with the identity in lane `0`.
    // An inclusive scan of these shifted inputs produces the exclusive result.
    // Lane `0` already holds the identity, so the last lane needs only the
    // `WORKGROUP_SIZE - 1` shifted values above it. This barrier finishes the
    // reads before the helper reuses `scratch_1a`, and is the final barrier
    // when the helper runs no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = -3.4028234663852886e38f;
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
    // Each round combines two adjacent ranges, doubling the covered range.
    // The first barrier makes every lane's partial result available to readers;
    // the second prevents the next round from overwriting it before they finish.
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

/// Returns the max of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `(-2147483647i - 1i)`.
/// They receive their own result too.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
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

    return scan_max_i32(value, lane, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `(-2147483647i - 1i)`.
/// They receive their own result too.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `(-2147483647i - 1i)`.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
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

    // Give each lane the preceding lane's input, with the identity in lane `0`.
    // An inclusive scan of these shifted inputs produces the exclusive result.
    // Lane `0` already holds the identity, so the last lane needs only the
    // `WORKGROUP_SIZE - 1` shifted values above it. This barrier finishes the
    // reads before the helper reuses `scratch_1a`, and is the final barrier
    // when the helper runs no rounds.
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
    // Each round combines two adjacent ranges, doubling the covered range.
    // The first barrier makes every lane's partial result available to readers;
    // the second prevents the next round from overwriting it before they finish.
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

/// Returns the max of `value` over this lane and every lane before it in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `0u`.
/// They receive their own result too.
///
/// Integer comparisons are exact across the full input range.
///
/// With one invocation, returns `value` unchanged.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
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

    return scan_max_u32(value, lane, WORKGROUP_SIZE);
}

/// Returns the max of `value` over every lane before this one in `ctx.index` order.
///
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size and any workgroup shape);
/// - call from every lane, in the same order and in workgroup-uniform control
///   flow, without returning early or leaving a surrounding loop early;
/// - pass the entry-point `WorkgroupContext` unchanged as `ctx`.
///
/// Lanes with nothing to contribute must still call, passing `0u`.
/// They receive their own result too.
///
/// Integer comparisons are exact across the full input range.
///
/// Lane `0`, and the only lane of a one-invocation workgroup, receive `0u`.
///
/// The WESL `subgroups` feature changes neither the result nor the order values
/// are combined in. With it enabled, the current toolchain requires a
/// one-dimensional workgroup.
///
/// Overwrites `scratch_1a`; other scratch banks are preserved, and back-to-back
/// calls need no extra barrier. Device limits must cover this scratch plus your
/// own workgroup storage.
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

    // Give each lane the preceding lane's input, with the identity in lane `0`.
    // An inclusive scan of these shifted inputs produces the exclusive result.
    // Lane `0` already holds the identity, so the last lane needs only the
    // `WORKGROUP_SIZE - 1` shifted values above it. This barrier finishes the
    // reads before the helper reuses `scratch_1a`, and is the final barrier
    // when the helper runs no rounds.
    scratch_1a[lane] = bitcast<u32>(value);
    workgroupBarrier();
    var shifted = 0u;
    if lane > 0u {
        shifted = bitcast<u32>(scratch_1a[lane - 1u]);
    }
    workgroupBarrier();
    return scan_max_u32(shifted, lane, WORKGROUP_SIZE - 1u);
}
