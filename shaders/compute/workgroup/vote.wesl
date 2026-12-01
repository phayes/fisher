// Generated from src/shaders/compute/workgroup/vote.wesl.j2. Do not edit.
//! Workgroup collectives that share one lane's value or combine a `bool` from every lane.
//!
//! - `broadcast`: share one lane's value (`f32`, `i32`, `u32` and their vectors).
//! - `any_true`: whether any lane's `predicate` is `true`.
//! - `all_true`: whether every lane's `predicate` is `true`.
//! - `count_true`: how many lanes' `predicate` is `true`.
//!
//! This example halves every lane's value until all reach zero, then stores the
//! number of rounds that took:
//!
//! ```wesl
//! public import fisher::compute_config::WORKGROUP_SIZE;
//! import fisher::compute_config::WorkgroupContext;
//! import fisher::compute::workgroup::vote::all_true;
//!
//! @group(0) @binding(0) var<storage, read_write> values: array<u32>;
//!
//! @compute @workgroup_size(WORKGROUP_SIZE)
//! fn main(ctx: WorkgroupContext) {
//!     var value = values[ctx.index];
//!     var rounds = 0u;
//!     loop {
//!         if all_true(value == 0u, ctx) {
//!             break;
//!         }
//!         value >>= 1u;
//!         rounds += 1u;
//!     }
//!     values[ctx.index] = rounds;
//! }
//! ```
//!
//! - Bind at least `WORKGROUP_SIZE` elements and dispatch one workgroup.
//! - Every lane must call each function, in the same order, passing its entry
//!   point's `ctx`. Lanes are numbered by `ctx.index`.
//! - Every result is workgroup-uniform, so it can control a branch or loop that
//!   contains more collectives, as `all_true` does in the example.
//! - For the sum, product, minimum or maximum of numbers across the workgroup, use
//!   `fisher::math::reduction::workgroup`.

import fisher::compute_config::{WORKGROUP_SIZE, WorkgroupContext, require_workgroup_config};
import fisher::math::reduction::workgroup::{reduce_max_u32, reduce_min_u32, reduce_sum_u32};

// All `broadcast` variants share this slot, which holds up to four 32-bit words.
var<workgroup> broadcast_slot: vec4<u32>;

/// Every lane receives the `value` passed by lane `source_lane`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the same `source_lane`, below `WORKGROUP_SIZE`, on every lane.
///
/// An invalid `source_lane` is not detected and gives an unspecified result.
/// Lanes other than the source may pass any `value`.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// Normal components arrive bit for bit. Subnormal components may arrive unchanged
/// or as zero; zeros may have either sign. NaNs and infinities are not supported.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// The feature does not change the result.
///
/// Uses 16 bytes of private workgroup storage per entry point and no
/// `fisher::scratch` bank. Back-to-back calls are safe. Device limits must cover
/// this storage plus your own.
///
/// @family broadcast
/// @variant type=f32
public fn broadcast_f32(value: f32, source_lane: u32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<u32>(value), 0u, 0u, 0u);
    }
    // Wait for the write, then give every lane the same value.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Every lane finishes reading before a later call writes the slot again.
    workgroupBarrier();
    return bitcast<f32>(bits.x);
}

/// Every lane receives the `value` passed by lane `source_lane`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the same `source_lane`, below `WORKGROUP_SIZE`, on every lane.
///
/// An invalid `source_lane` is not detected and gives an unspecified result.
/// Lanes other than the source may pass any `value`.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// Every bit of `value` arrives unchanged.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// The feature does not change the result.
///
/// Uses 16 bytes of private workgroup storage per entry point and no
/// `fisher::scratch` bank. Back-to-back calls are safe. Device limits must cover
/// this storage plus your own.
///
/// @family broadcast
/// @variant type=i32
public fn broadcast_i32(value: i32, source_lane: u32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<u32>(value), 0u, 0u, 0u);
    }
    // Wait for the write, then give every lane the same value.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Every lane finishes reading before a later call writes the slot again.
    workgroupBarrier();
    return bitcast<i32>(bits.x);
}

/// Every lane receives the `value` passed by lane `source_lane`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the same `source_lane`, below `WORKGROUP_SIZE`, on every lane.
///
/// An invalid `source_lane` is not detected and gives an unspecified result.
/// Lanes other than the source may pass any `value`.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// Every bit of `value` arrives unchanged.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// The feature does not change the result.
///
/// Uses 16 bytes of private workgroup storage per entry point and no
/// `fisher::scratch` bank. Back-to-back calls are safe. Device limits must cover
/// this storage plus your own.
///
/// @family broadcast
/// @variant type=u32
public fn broadcast_u32(value: u32, source_lane: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<u32>(value), 0u, 0u, 0u);
    }
    // Wait for the write, then give every lane the same value.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Every lane finishes reading before a later call writes the slot again.
    workgroupBarrier();
    return bitcast<u32>(bits.x);
}

/// Every lane receives the `value` passed by lane `source_lane`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the same `source_lane`, below `WORKGROUP_SIZE`, on every lane.
///
/// An invalid `source_lane` is not detected and gives an unspecified result.
/// Lanes other than the source may pass any `value`.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// Normal components arrive bit for bit. Subnormal components may arrive unchanged
/// or as zero; zeros may have either sign. NaNs and infinities are not supported.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// The feature does not change the result.
///
/// Uses 16 bytes of private workgroup storage per entry point and no
/// `fisher::scratch` bank. Back-to-back calls are safe. Device limits must cover
/// this storage plus your own.
///
/// @family broadcast
/// @variant type=vec2f
public fn broadcast_vec2f(value: vec2f, source_lane: u32, ctx: WorkgroupContext) -> vec2f {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<vec2<u32>>(value), 0u, 0u);
    }
    // Wait for the write, then give every lane the same value.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Every lane finishes reading before a later call writes the slot again.
    workgroupBarrier();
    return bitcast<vec2f>(bits.xy);
}

/// Every lane receives the `value` passed by lane `source_lane`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the same `source_lane`, below `WORKGROUP_SIZE`, on every lane.
///
/// An invalid `source_lane` is not detected and gives an unspecified result.
/// Lanes other than the source may pass any `value`.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// Every bit of `value` arrives unchanged.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// The feature does not change the result.
///
/// Uses 16 bytes of private workgroup storage per entry point and no
/// `fisher::scratch` bank. Back-to-back calls are safe. Device limits must cover
/// this storage plus your own.
///
/// @family broadcast
/// @variant type=vec2i
public fn broadcast_vec2i(value: vec2i, source_lane: u32, ctx: WorkgroupContext) -> vec2i {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<vec2<u32>>(value), 0u, 0u);
    }
    // Wait for the write, then give every lane the same value.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Every lane finishes reading before a later call writes the slot again.
    workgroupBarrier();
    return bitcast<vec2i>(bits.xy);
}

/// Every lane receives the `value` passed by lane `source_lane`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the same `source_lane`, below `WORKGROUP_SIZE`, on every lane.
///
/// An invalid `source_lane` is not detected and gives an unspecified result.
/// Lanes other than the source may pass any `value`.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// Every bit of `value` arrives unchanged.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// The feature does not change the result.
///
/// Uses 16 bytes of private workgroup storage per entry point and no
/// `fisher::scratch` bank. Back-to-back calls are safe. Device limits must cover
/// this storage plus your own.
///
/// @family broadcast
/// @variant type=vec2u
public fn broadcast_vec2u(value: vec2u, source_lane: u32, ctx: WorkgroupContext) -> vec2u {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<vec2<u32>>(value), 0u, 0u);
    }
    // Wait for the write, then give every lane the same value.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Every lane finishes reading before a later call writes the slot again.
    workgroupBarrier();
    return bitcast<vec2u>(bits.xy);
}

/// Every lane receives the `value` passed by lane `source_lane`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the same `source_lane`, below `WORKGROUP_SIZE`, on every lane.
///
/// An invalid `source_lane` is not detected and gives an unspecified result.
/// Lanes other than the source may pass any `value`.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// Normal components arrive bit for bit. Subnormal components may arrive unchanged
/// or as zero; zeros may have either sign. NaNs and infinities are not supported.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// The feature does not change the result.
///
/// Uses 16 bytes of private workgroup storage per entry point and no
/// `fisher::scratch` bank. Back-to-back calls are safe. Device limits must cover
/// this storage plus your own.
///
/// @family broadcast
/// @variant type=vec3f
public fn broadcast_vec3f(value: vec3f, source_lane: u32, ctx: WorkgroupContext) -> vec3f {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<vec3<u32>>(value), 0u);
    }
    // Wait for the write, then give every lane the same value.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Every lane finishes reading before a later call writes the slot again.
    workgroupBarrier();
    return bitcast<vec3f>(bits.xyz);
}

/// Every lane receives the `value` passed by lane `source_lane`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the same `source_lane`, below `WORKGROUP_SIZE`, on every lane.
///
/// An invalid `source_lane` is not detected and gives an unspecified result.
/// Lanes other than the source may pass any `value`.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// Every bit of `value` arrives unchanged.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// The feature does not change the result.
///
/// Uses 16 bytes of private workgroup storage per entry point and no
/// `fisher::scratch` bank. Back-to-back calls are safe. Device limits must cover
/// this storage plus your own.
///
/// @family broadcast
/// @variant type=vec3i
public fn broadcast_vec3i(value: vec3i, source_lane: u32, ctx: WorkgroupContext) -> vec3i {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<vec3<u32>>(value), 0u);
    }
    // Wait for the write, then give every lane the same value.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Every lane finishes reading before a later call writes the slot again.
    workgroupBarrier();
    return bitcast<vec3i>(bits.xyz);
}

/// Every lane receives the `value` passed by lane `source_lane`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the same `source_lane`, below `WORKGROUP_SIZE`, on every lane.
///
/// An invalid `source_lane` is not detected and gives an unspecified result.
/// Lanes other than the source may pass any `value`.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// Every bit of `value` arrives unchanged.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// The feature does not change the result.
///
/// Uses 16 bytes of private workgroup storage per entry point and no
/// `fisher::scratch` bank. Back-to-back calls are safe. Device limits must cover
/// this storage plus your own.
///
/// @family broadcast
/// @variant type=vec3u
public fn broadcast_vec3u(value: vec3u, source_lane: u32, ctx: WorkgroupContext) -> vec3u {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<vec3<u32>>(value), 0u);
    }
    // Wait for the write, then give every lane the same value.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Every lane finishes reading before a later call writes the slot again.
    workgroupBarrier();
    return bitcast<vec3u>(bits.xyz);
}

/// Every lane receives the `value` passed by lane `source_lane`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the same `source_lane`, below `WORKGROUP_SIZE`, on every lane.
///
/// An invalid `source_lane` is not detected and gives an unspecified result.
/// Lanes other than the source may pass any `value`.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// Normal components arrive bit for bit. Subnormal components may arrive unchanged
/// or as zero; zeros may have either sign. NaNs and infinities are not supported.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// The feature does not change the result.
///
/// Uses 16 bytes of private workgroup storage per entry point and no
/// `fisher::scratch` bank. Back-to-back calls are safe. Device limits must cover
/// this storage plus your own.
///
/// @family broadcast
/// @variant type=vec4f
public fn broadcast_vec4f(value: vec4f, source_lane: u32, ctx: WorkgroupContext) -> vec4f {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = bitcast<vec4<u32>>(value);
    }
    // Wait for the write, then give every lane the same value.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Every lane finishes reading before a later call writes the slot again.
    workgroupBarrier();
    return bitcast<vec4f>(bits);
}

/// Every lane receives the `value` passed by lane `source_lane`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the same `source_lane`, below `WORKGROUP_SIZE`, on every lane.
///
/// An invalid `source_lane` is not detected and gives an unspecified result.
/// Lanes other than the source may pass any `value`.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// Every bit of `value` arrives unchanged.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// The feature does not change the result.
///
/// Uses 16 bytes of private workgroup storage per entry point and no
/// `fisher::scratch` bank. Back-to-back calls are safe. Device limits must cover
/// this storage plus your own.
///
/// @family broadcast
/// @variant type=vec4i
public fn broadcast_vec4i(value: vec4i, source_lane: u32, ctx: WorkgroupContext) -> vec4i {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = bitcast<vec4<u32>>(value);
    }
    // Wait for the write, then give every lane the same value.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Every lane finishes reading before a later call writes the slot again.
    workgroupBarrier();
    return bitcast<vec4i>(bits);
}

/// Every lane receives the `value` passed by lane `source_lane`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the same `source_lane`, below `WORKGROUP_SIZE`, on every lane.
///
/// An invalid `source_lane` is not detected and gives an unspecified result.
/// Lanes other than the source may pass any `value`.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// Every bit of `value` arrives unchanged.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// The feature does not change the result.
///
/// Uses 16 bytes of private workgroup storage per entry point and no
/// `fisher::scratch` bank. Back-to-back calls are safe. Device limits must cover
/// this storage plus your own.
///
/// @family broadcast
/// @variant type=vec4u
public fn broadcast_vec4u(value: vec4u, source_lane: u32, ctx: WorkgroupContext) -> vec4u {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = bitcast<vec4<u32>>(value);
    }
    // Wait for the write, then give every lane the same value.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Every lane finishes reading before a later call writes the slot again.
    workgroupBarrier();
    return bitcast<vec4u>(bits);
}

/// Every lane receives `true` if at least one lane passes `true` as `predicate`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass `false` from inactive lanes, which have nothing to vote on.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// No fixed subgroup size, divisibility requirement or subgroup-size override is
/// needed.
///
/// Overwrites the `fisher::scratch` bank listed below and preserves other banks.
/// With `subgroups`, also uses 4 bytes of private workgroup storage per entry
/// point, separate from the `fisher::scratch` banks. That variable counts as 16
/// bytes toward the device's workgroup storage limit. Back-to-back calls are safe.
/// Device limits must cover the bank, this variable, and your own workgroup storage.
///
/// @scratch 1a
public fn any_true(predicate: bool, ctx: WorkgroupContext) -> bool {
    // Encode votes as `0` or `1`; the maximum detects any `true` vote.
    return reduce_max_u32(select(0u, 1u, predicate), ctx) == 1u;
}

/// Every lane receives `true` if every lane passes `true` as `predicate`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass `true` from inactive lanes, which have nothing to vote on.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// No fixed subgroup size, divisibility requirement or subgroup-size override is
/// needed.
///
/// Overwrites the `fisher::scratch` bank listed below and preserves other banks.
/// With `subgroups`, also uses 4 bytes of private workgroup storage per entry
/// point, separate from the `fisher::scratch` banks. That variable counts as 16
/// bytes toward the device's workgroup storage limit. Back-to-back calls are safe.
/// Device limits must cover the bank, this variable, and your own workgroup storage.
///
/// @scratch 1a
public fn all_true(predicate: bool, ctx: WorkgroupContext) -> bool {
    // Encode votes as `0` or `1`; the minimum detects whether all votes are `true`.
    return reduce_min_u32(select(0u, 1u, predicate), ctx) == 1u;
}

/// Every lane receives the number of lanes that pass `true` as `predicate`, at most
/// `WORKGROUP_SIZE`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass `false` from inactive lanes, which have nothing to vote on.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// Without `subgroups`, any workgroup shape works. Enabling it requires the same
/// WESL feature setting throughout the shader and subgroup support enabled on the
/// device. The current Naga toolchain then requires a one-dimensional workgroup.
/// No fixed subgroup size, divisibility requirement or subgroup-size override is
/// needed.
///
/// Overwrites the `fisher::scratch` bank listed below and preserves other banks.
/// With `subgroups`, also uses 4 bytes of private workgroup storage per entry
/// point, separate from the `fisher::scratch` banks. That variable counts as 16
/// bytes toward the device's workgroup storage limit. Back-to-back calls are safe.
/// Device limits must cover the bank, this variable, and your own workgroup storage.
///
/// @scratch 1a
public fn count_true(predicate: bool, ctx: WorkgroupContext) -> u32 {
    // Count `true` votes by adding `1` for each, and `0` for each `false` vote.
    return reduce_sum_u32(select(0u, 1u, predicate), ctx);
}
