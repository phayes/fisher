// Generated from src/shaders/collectives/broadcast.wesl.j2. Do not edit.
//! Workgroup collectives that share one lane's value with every lane.
//!
//! This example overwrites every lane's value with the value the last lane read:
//!
//! ```wesl
//! public import nibe_gpu::workgroup::WORKGROUP_SIZE;
//! import nibe_gpu::workgroup::WorkgroupContext;
//! import nibe_gpu::collectives::broadcast::broadcast_u32;
//!
//! @group(0) @binding(0) var<storage, read_write> values: array<u32>;
//!
//! @compute @workgroup_size(WORKGROUP_SIZE)
//! fn main(ctx: WorkgroupContext) {
//!     let last = broadcast_u32(values[ctx.index], WORKGROUP_SIZE - 1u, ctx);
//!     values[ctx.index] = last;
//! }
//! ```
//!
//! - Bind at least `WORKGROUP_SIZE` elements and dispatch one workgroup.
//! - Every lane must call each function, in the same order, passing its entry
//!   point's `ctx`. Lanes are numbered by `ctx.index`.
//! - Every result is workgroup-uniform, so it can control a branch or loop that
//!   contains more collectives.
//! - To combine a `bool` from every lane, use `nibe_gpu::collectives::vote`.

import nibe_gpu::workgroup::{WorkgroupContext, require_workgroup_config};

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
/// or as zero; zeros may have either sign.
///
/// Uses one 16-byte workgroup variable per entry point.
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
/// Uses one 16-byte workgroup variable per entry point.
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
/// Uses one 16-byte workgroup variable per entry point.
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
/// or as zero; zeros may have either sign.
///
/// Uses one 16-byte workgroup variable per entry point.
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
/// Uses one 16-byte workgroup variable per entry point.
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
/// Uses one 16-byte workgroup variable per entry point.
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
/// or as zero; zeros may have either sign.
///
/// Uses one 16-byte workgroup variable per entry point.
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
/// Uses one 16-byte workgroup variable per entry point.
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
/// Uses one 16-byte workgroup variable per entry point.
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
/// or as zero; zeros may have either sign.
///
/// Uses one 16-byte workgroup variable per entry point.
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
/// Uses one 16-byte workgroup variable per entry point.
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
/// Uses one 16-byte workgroup variable per entry point.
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
