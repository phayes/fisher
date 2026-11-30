// Generated from src/shaders/compute/workgroup/scan.wesl.j2. Do not edit.
//! Workgroup prefix scans: `inclusive_scan_sum`, `exclusive_scan_sum`,
//! `inclusive_scan_min`, `exclusive_scan_min`, `inclusive_scan_max` and
//! `exclusive_scan_max`, each for `f32`, `i32` and `u32`.
//!
//! A prefix scan computes a running sum, minimum, or maximum within one workgroup.
//! Each invocation (also called a lane) receives a result for the values up to
//! its position in `ctx.index` order. An inclusive scan includes the lane's own
//! value; an exclusive scan includes only earlier lanes. For inputs `3`, `1`,
//! `4`, `1`, the inclusive sums are `3`, `4`, `8`, `9`, and the exclusive sums
//! are `0`, `3`, `4`, `8`.
//!
//! An exclusive sum can turn item counts into starting offsets in a packed
//! output buffer. Each lane's offset is the total count from earlier lanes.
//! This example computes offsets for up to `WORKGROUP_SIZE` counts:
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
//! Dispatch exactly one workgroup. Bind at most `WORKGROUP_SIZE` elements in
//! `counts` and at least as many elements in `offsets`. For counts `3`, `1`,
//! `4`, `1`, the example writes offsets `0`, `3`, `4`, `8`; it does not copy
//! the items themselves. Every lane must reach the scan, including lanes with
//! no count to read. Do not return early or put the scan inside `if in_range`.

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

/// Returns the running sum of the values passed by this lane and all earlier lanes.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Requires finite inputs and finite intermediate sums. Rounding can lose
/// precision, especially when positive and negative values nearly cancel.
/// No fixed error bound is promised. Subnormal values may become zero, and the
/// sign of a zero result is unspecified.
///
/// The scan groups additions in parallel rather than adding values one at a
/// time from left to right. In source order, it works in rounds with offsets
/// `1`, `2`, `4`, and so on, up to below `WORKGROUP_SIZE`. In each round, every
/// lane at or above `offset` adds the partial sum held by the lane `offset`
/// positions below it, placing that earlier partial sum on the left. The
/// grouping therefore depends only on the lane and `WORKGROUP_SIZE`, but
/// compiler transformations can change the evaluation. Do not rely on matching
/// a sequential sum, another workgroup size, or results from another backend.
///
/// Known issue: on Metal through wgpu, fast math allows the compiler to reorder
/// additions or combine them with the caller's arithmetic. This can change
/// rounding and the returned sum. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `0.0` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// With one invocation, returns `value` directly without arithmetic or scratch access.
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

/// Returns the running sum of the values passed by earlier lanes, excluding this lane.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Requires finite inputs and finite intermediate sums. Rounding can lose
/// precision, especially when positive and negative values nearly cancel.
/// No fixed error bound is promised. Subnormal values may become zero, and the
/// sign of a zero result is unspecified.
///
/// The scan groups additions in parallel rather than adding values one at a
/// time from left to right. In source order, it works in rounds with offsets
/// `1`, `2`, `4`, and so on, up to below `WORKGROUP_SIZE - 1`, applied to the
/// inputs shifted up one lane (lane `0` starts from zero). In each round, every
/// lane at or above `offset` adds the partial sum held by the lane `offset`
/// positions below it, placing that earlier partial sum on the left. The
/// grouping therefore depends only on the lane and `WORKGROUP_SIZE`, but
/// compiler transformations can change the evaluation. Do not rely on matching
/// a sequential sum, another workgroup size, or results from another backend.
///
/// Known issue: on Metal through wgpu, fast math allows the compiler to reorder
/// additions or combine them with the caller's arithmetic. This can change
/// rounding and the returned sum. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `0.0` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// Lane `0` receives `0.0`. With one invocation, returns this identity
/// without scratch access.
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

/// Returns the running sum of the values passed by this lane and all earlier lanes.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Integer sums wrap modulo 2^32 on overflow.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `0i` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// With one invocation, returns `value` directly without arithmetic or scratch access.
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

/// Returns the running sum of the values passed by earlier lanes, excluding this lane.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Integer sums wrap modulo 2^32 on overflow.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `0i` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// Lane `0` receives `0i`. With one invocation, returns this identity
/// without scratch access.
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

/// Returns the running sum of the values passed by this lane and all earlier lanes.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Integer sums wrap modulo 2^32 on overflow.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `0u` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// With one invocation, returns `value` directly without arithmetic or scratch access.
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

/// Returns the running sum of the values passed by earlier lanes, excluding this lane.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Integer sums wrap modulo 2^32 on overflow.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `0u` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// Lane `0` receives `0u`. With one invocation, returns this identity
/// without scratch access.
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

/// Returns the running min of the values passed by this lane and all earlier lanes.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Requires finite inputs; NaNs and infinities are unsupported. Subnormal
/// values may become zero, and the sign of a zero result is unspecified.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `3.4028234663852886e38f` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// With one invocation, returns `value` directly without arithmetic or scratch access.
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

/// Returns the running min of the values passed by earlier lanes, excluding this lane.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Requires finite inputs; NaNs and infinities are unsupported. Subnormal
/// values may become zero, and the sign of a zero result is unspecified.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `3.4028234663852886e38f` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// Lane `0` receives `3.4028234663852886e38f`. With one invocation, returns this identity
/// without scratch access.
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

/// Returns the running min of the values passed by this lane and all earlier lanes.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Integer comparisons are exact for all values of the input type.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `2147483647i` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// With one invocation, returns `value` directly without arithmetic or scratch access.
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

/// Returns the running min of the values passed by earlier lanes, excluding this lane.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Integer comparisons are exact for all values of the input type.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `2147483647i` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// Lane `0` receives `2147483647i`. With one invocation, returns this identity
/// without scratch access.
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

/// Returns the running min of the values passed by this lane and all earlier lanes.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Integer comparisons are exact for all values of the input type.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `4294967295u` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// With one invocation, returns `value` directly without arithmetic or scratch access.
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

/// Returns the running min of the values passed by earlier lanes, excluding this lane.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Integer comparisons are exact for all values of the input type.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `4294967295u` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// Lane `0` receives `4294967295u`. With one invocation, returns this identity
/// without scratch access.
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

/// Returns the running max of the values passed by this lane and all earlier lanes.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Requires finite inputs; NaNs and infinities are unsupported. Subnormal
/// values may become zero, and the sign of a zero result is unspecified.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `-3.4028234663852886e38f` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// With one invocation, returns `value` directly without arithmetic or scratch access.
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

/// Returns the running max of the values passed by earlier lanes, excluding this lane.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Requires finite inputs; NaNs and infinities are unsupported. Subnormal
/// values may become zero, and the sign of a zero result is unspecified.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `-3.4028234663852886e38f` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// Lane `0` receives `-3.4028234663852886e38f`. With one invocation, returns this identity
/// without scratch access.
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

/// Returns the running max of the values passed by this lane and all earlier lanes.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Integer comparisons are exact for all values of the input type.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `(-2147483647i - 1i)` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// With one invocation, returns `value` directly without arithmetic or scratch access.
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

/// Returns the running max of the values passed by earlier lanes, excluding this lane.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Integer comparisons are exact for all values of the input type.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `(-2147483647i - 1i)` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// Lane `0` receives `(-2147483647i - 1i)`. With one invocation, returns this identity
/// without scratch access.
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

/// Returns the running max of the values passed by this lane and all earlier lanes.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Integer comparisons are exact for all values of the input type.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `0u` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// With one invocation, returns `value` directly without arithmetic or scratch access.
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

/// Returns the running max of the values passed by earlier lanes, excluding this lane.
/// Lanes are ordered by `ctx.index`. Each lane passes its contribution as `value`.
/// Workgroup collective; compute stage only.
///
/// Integer comparisons are exact for all values of the input type.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations.
/// Any positive size is supported, including one and non-powers of two.
/// The scan supports any workgroup shape. Every lane must call in the same
/// order and in workgroup-uniform control flow: no lane may skip a call or
/// leave a surrounding loop early. Pass the entry-point `WorkgroupContext`
/// unchanged as `ctx`. Enabling the WESL `subgroups` feature does not change
/// the scan's algorithm or the order in which it combines values. With that
/// feature enabled, the current toolchain requires a one-dimensional workgroup.
///
/// Lanes with no input must still call, passing `0u` as the identity
/// (the contribution used for an empty prefix). They receive a prefix result too.
///
/// Device limits must cover this function's workgroup scratch and any workgroup
/// storage allocated by the caller. Internal workgroup barriers make scratch
/// writes visible to other lanes and finish all reads before scratch is reused.
/// Sequential calls need no extra barrier for scratch reuse. Do not rely on
/// `scratch_1a` contents surviving a call; other scratch banks are preserved.
///
/// Lane `0` receives `0u`. With one invocation, returns this identity
/// without scratch access.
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
