// Generated from src/shaders/compute/workgroup/vote.wesl.j2. Do not edit.
//! Share values and combine yes-or-no answers across a workgroup.
//!
//! Each invocation in a workgroup is called a lane. `broadcast` shares one lane's
//! value with every lane and supports `f32`, `i32`, `u32`, and their vectors.
//! `any_true`, `all_true`, and `count_true` combine a `bool` condition from each
//! lane. These functions are workgroup collectives: all lanes must take part,
//! and every lane receives the result. Lane numbers come from `ctx.index`, the
//! linear local invocation index.
//!
//! WGSL's uniformity analysis recognizes every result as workgroup-uniform.
//! This means a result can control a branch or loop containing more collectives
//! or barriers, which require lanes to participate together. This example halves
//! each lane's value until all values reach zero, then stores the number of rounds:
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
//! Bind a buffer with at least `WORKGROUP_SIZE` elements and dispatch one workgroup.
//! All lanes call `all_true` on each round and leave the loop together.

import fisher::compute_config::{WORKGROUP_SIZE, WorkgroupContext, require_workgroup_config};
import fisher::math::reduction::workgroup::{reduce_max_u32, reduce_min_u32, reduce_sum_u32};

// Shared storage for the value sent to all lanes, holding up to four 32-bit words
// encoded with `bitcast`. Every function in this module uses this slot and ends
// with a barrier after its last read, allowing the next call to reuse it.
var<workgroup> broadcast_slot: vec4<u32>;

/// Gives every lane in the workgroup the `value` supplied by lane `source_lane`.
/// Workgroup collective: all lanes in the workgroup must participate. Compute stage only.
///
/// `source_lane` identifies the source by its linear local invocation index,
/// using the same numbering as `ctx.index`. Every lane must pass the same
/// `source_lane`, and it must be less than `WORKGROUP_SIZE`. These requirements
/// are not checked; if either is violated, the result is unspecified. Lanes other
/// than the source may pass any `value`.
///
/// Copies every bit of each normal floating-point component exactly. Subnormal
/// components (very small nonzero values) may become zero, and zero components may
/// have either sign. NaNs and infinities are not supported inputs.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations. It must
/// be positive; one invocation and sizes that are not powers of two are supported.
/// All lanes must make these calls in the same order and in workgroup-uniform
/// control flow: no lane may skip a call or leave a surrounding loop on its own.
/// Pass the entry point's `WorkgroupContext` unchanged as `ctx`.
/// The result is workgroup-uniform and can control later collective calls.
/// Supports workgroups of any dimensional shape. Enabling the WESL `subgroups`
/// feature does not change its behavior; it uses no subgroup operations.
///
/// Uses 16 bytes of private workgroup storage shared by this module's functions.
/// Each entry point that calls any of them allocates this storage once, in addition
/// to any `fisher::scratch` bank listed below. Device limits must cover these
/// allocations and the caller's own workgroup storage. Internal workgroup barriers
/// synchronize all workgroup memory used by the function. Every execution path
/// ends with a barrier, so consecutive calls can safely reuse the storage.
/// Does not use any `fisher::scratch` bank.
///
/// @family broadcast
/// @variant type=f32
public fn broadcast_f32(value: f32, source_lane: u32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<u32>(value), 0u, 0u, 0u);
    }
    // Wait for the write and load a workgroup-uniform value on every lane.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Wait until all lanes have read the slot before allowing another call to write it.
    workgroupBarrier();
    return bitcast<f32>(bits.x);
}

/// Gives every lane in the workgroup the `value` supplied by lane `source_lane`.
/// Workgroup collective: all lanes in the workgroup must participate. Compute stage only.
///
/// `source_lane` identifies the source by its linear local invocation index,
/// using the same numbering as `ctx.index`. Every lane must pass the same
/// `source_lane`, and it must be less than `WORKGROUP_SIZE`. These requirements
/// are not checked; if either is violated, the result is unspecified. Lanes other
/// than the source may pass any `value`.
///
/// Copies all bits of `value` without changes.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations. It must
/// be positive; one invocation and sizes that are not powers of two are supported.
/// All lanes must make these calls in the same order and in workgroup-uniform
/// control flow: no lane may skip a call or leave a surrounding loop on its own.
/// Pass the entry point's `WorkgroupContext` unchanged as `ctx`.
/// The result is workgroup-uniform and can control later collective calls.
/// Supports workgroups of any dimensional shape. Enabling the WESL `subgroups`
/// feature does not change its behavior; it uses no subgroup operations.
///
/// Uses 16 bytes of private workgroup storage shared by this module's functions.
/// Each entry point that calls any of them allocates this storage once, in addition
/// to any `fisher::scratch` bank listed below. Device limits must cover these
/// allocations and the caller's own workgroup storage. Internal workgroup barriers
/// synchronize all workgroup memory used by the function. Every execution path
/// ends with a barrier, so consecutive calls can safely reuse the storage.
/// Does not use any `fisher::scratch` bank.
///
/// @family broadcast
/// @variant type=i32
public fn broadcast_i32(value: i32, source_lane: u32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<u32>(value), 0u, 0u, 0u);
    }
    // Wait for the write and load a workgroup-uniform value on every lane.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Wait until all lanes have read the slot before allowing another call to write it.
    workgroupBarrier();
    return bitcast<i32>(bits.x);
}

/// Gives every lane in the workgroup the `value` supplied by lane `source_lane`.
/// Workgroup collective: all lanes in the workgroup must participate. Compute stage only.
///
/// `source_lane` identifies the source by its linear local invocation index,
/// using the same numbering as `ctx.index`. Every lane must pass the same
/// `source_lane`, and it must be less than `WORKGROUP_SIZE`. These requirements
/// are not checked; if either is violated, the result is unspecified. Lanes other
/// than the source may pass any `value`.
///
/// Copies all bits of `value` without changes.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations. It must
/// be positive; one invocation and sizes that are not powers of two are supported.
/// All lanes must make these calls in the same order and in workgroup-uniform
/// control flow: no lane may skip a call or leave a surrounding loop on its own.
/// Pass the entry point's `WorkgroupContext` unchanged as `ctx`.
/// The result is workgroup-uniform and can control later collective calls.
/// Supports workgroups of any dimensional shape. Enabling the WESL `subgroups`
/// feature does not change its behavior; it uses no subgroup operations.
///
/// Uses 16 bytes of private workgroup storage shared by this module's functions.
/// Each entry point that calls any of them allocates this storage once, in addition
/// to any `fisher::scratch` bank listed below. Device limits must cover these
/// allocations and the caller's own workgroup storage. Internal workgroup barriers
/// synchronize all workgroup memory used by the function. Every execution path
/// ends with a barrier, so consecutive calls can safely reuse the storage.
/// Does not use any `fisher::scratch` bank.
///
/// @family broadcast
/// @variant type=u32
public fn broadcast_u32(value: u32, source_lane: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<u32>(value), 0u, 0u, 0u);
    }
    // Wait for the write and load a workgroup-uniform value on every lane.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Wait until all lanes have read the slot before allowing another call to write it.
    workgroupBarrier();
    return bitcast<u32>(bits.x);
}

/// Gives every lane in the workgroup the `value` supplied by lane `source_lane`.
/// Workgroup collective: all lanes in the workgroup must participate. Compute stage only.
///
/// `source_lane` identifies the source by its linear local invocation index,
/// using the same numbering as `ctx.index`. Every lane must pass the same
/// `source_lane`, and it must be less than `WORKGROUP_SIZE`. These requirements
/// are not checked; if either is violated, the result is unspecified. Lanes other
/// than the source may pass any `value`.
///
/// Copies every bit of each normal floating-point component exactly. Subnormal
/// components (very small nonzero values) may become zero, and zero components may
/// have either sign. NaNs and infinities are not supported inputs.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations. It must
/// be positive; one invocation and sizes that are not powers of two are supported.
/// All lanes must make these calls in the same order and in workgroup-uniform
/// control flow: no lane may skip a call or leave a surrounding loop on its own.
/// Pass the entry point's `WorkgroupContext` unchanged as `ctx`.
/// The result is workgroup-uniform and can control later collective calls.
/// Supports workgroups of any dimensional shape. Enabling the WESL `subgroups`
/// feature does not change its behavior; it uses no subgroup operations.
///
/// Uses 16 bytes of private workgroup storage shared by this module's functions.
/// Each entry point that calls any of them allocates this storage once, in addition
/// to any `fisher::scratch` bank listed below. Device limits must cover these
/// allocations and the caller's own workgroup storage. Internal workgroup barriers
/// synchronize all workgroup memory used by the function. Every execution path
/// ends with a barrier, so consecutive calls can safely reuse the storage.
/// Does not use any `fisher::scratch` bank.
///
/// @family broadcast
/// @variant type=vec2f
public fn broadcast_vec2f(value: vec2f, source_lane: u32, ctx: WorkgroupContext) -> vec2f {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<vec2<u32>>(value), 0u, 0u);
    }
    // Wait for the write and load a workgroup-uniform value on every lane.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Wait until all lanes have read the slot before allowing another call to write it.
    workgroupBarrier();
    return bitcast<vec2f>(bits.xy);
}

/// Gives every lane in the workgroup the `value` supplied by lane `source_lane`.
/// Workgroup collective: all lanes in the workgroup must participate. Compute stage only.
///
/// `source_lane` identifies the source by its linear local invocation index,
/// using the same numbering as `ctx.index`. Every lane must pass the same
/// `source_lane`, and it must be less than `WORKGROUP_SIZE`. These requirements
/// are not checked; if either is violated, the result is unspecified. Lanes other
/// than the source may pass any `value`.
///
/// Copies all bits of `value` without changes.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations. It must
/// be positive; one invocation and sizes that are not powers of two are supported.
/// All lanes must make these calls in the same order and in workgroup-uniform
/// control flow: no lane may skip a call or leave a surrounding loop on its own.
/// Pass the entry point's `WorkgroupContext` unchanged as `ctx`.
/// The result is workgroup-uniform and can control later collective calls.
/// Supports workgroups of any dimensional shape. Enabling the WESL `subgroups`
/// feature does not change its behavior; it uses no subgroup operations.
///
/// Uses 16 bytes of private workgroup storage shared by this module's functions.
/// Each entry point that calls any of them allocates this storage once, in addition
/// to any `fisher::scratch` bank listed below. Device limits must cover these
/// allocations and the caller's own workgroup storage. Internal workgroup barriers
/// synchronize all workgroup memory used by the function. Every execution path
/// ends with a barrier, so consecutive calls can safely reuse the storage.
/// Does not use any `fisher::scratch` bank.
///
/// @family broadcast
/// @variant type=vec2i
public fn broadcast_vec2i(value: vec2i, source_lane: u32, ctx: WorkgroupContext) -> vec2i {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<vec2<u32>>(value), 0u, 0u);
    }
    // Wait for the write and load a workgroup-uniform value on every lane.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Wait until all lanes have read the slot before allowing another call to write it.
    workgroupBarrier();
    return bitcast<vec2i>(bits.xy);
}

/// Gives every lane in the workgroup the `value` supplied by lane `source_lane`.
/// Workgroup collective: all lanes in the workgroup must participate. Compute stage only.
///
/// `source_lane` identifies the source by its linear local invocation index,
/// using the same numbering as `ctx.index`. Every lane must pass the same
/// `source_lane`, and it must be less than `WORKGROUP_SIZE`. These requirements
/// are not checked; if either is violated, the result is unspecified. Lanes other
/// than the source may pass any `value`.
///
/// Copies all bits of `value` without changes.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations. It must
/// be positive; one invocation and sizes that are not powers of two are supported.
/// All lanes must make these calls in the same order and in workgroup-uniform
/// control flow: no lane may skip a call or leave a surrounding loop on its own.
/// Pass the entry point's `WorkgroupContext` unchanged as `ctx`.
/// The result is workgroup-uniform and can control later collective calls.
/// Supports workgroups of any dimensional shape. Enabling the WESL `subgroups`
/// feature does not change its behavior; it uses no subgroup operations.
///
/// Uses 16 bytes of private workgroup storage shared by this module's functions.
/// Each entry point that calls any of them allocates this storage once, in addition
/// to any `fisher::scratch` bank listed below. Device limits must cover these
/// allocations and the caller's own workgroup storage. Internal workgroup barriers
/// synchronize all workgroup memory used by the function. Every execution path
/// ends with a barrier, so consecutive calls can safely reuse the storage.
/// Does not use any `fisher::scratch` bank.
///
/// @family broadcast
/// @variant type=vec2u
public fn broadcast_vec2u(value: vec2u, source_lane: u32, ctx: WorkgroupContext) -> vec2u {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<vec2<u32>>(value), 0u, 0u);
    }
    // Wait for the write and load a workgroup-uniform value on every lane.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Wait until all lanes have read the slot before allowing another call to write it.
    workgroupBarrier();
    return bitcast<vec2u>(bits.xy);
}

/// Gives every lane in the workgroup the `value` supplied by lane `source_lane`.
/// Workgroup collective: all lanes in the workgroup must participate. Compute stage only.
///
/// `source_lane` identifies the source by its linear local invocation index,
/// using the same numbering as `ctx.index`. Every lane must pass the same
/// `source_lane`, and it must be less than `WORKGROUP_SIZE`. These requirements
/// are not checked; if either is violated, the result is unspecified. Lanes other
/// than the source may pass any `value`.
///
/// Copies every bit of each normal floating-point component exactly. Subnormal
/// components (very small nonzero values) may become zero, and zero components may
/// have either sign. NaNs and infinities are not supported inputs.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations. It must
/// be positive; one invocation and sizes that are not powers of two are supported.
/// All lanes must make these calls in the same order and in workgroup-uniform
/// control flow: no lane may skip a call or leave a surrounding loop on its own.
/// Pass the entry point's `WorkgroupContext` unchanged as `ctx`.
/// The result is workgroup-uniform and can control later collective calls.
/// Supports workgroups of any dimensional shape. Enabling the WESL `subgroups`
/// feature does not change its behavior; it uses no subgroup operations.
///
/// Uses 16 bytes of private workgroup storage shared by this module's functions.
/// Each entry point that calls any of them allocates this storage once, in addition
/// to any `fisher::scratch` bank listed below. Device limits must cover these
/// allocations and the caller's own workgroup storage. Internal workgroup barriers
/// synchronize all workgroup memory used by the function. Every execution path
/// ends with a barrier, so consecutive calls can safely reuse the storage.
/// Does not use any `fisher::scratch` bank.
///
/// @family broadcast
/// @variant type=vec3f
public fn broadcast_vec3f(value: vec3f, source_lane: u32, ctx: WorkgroupContext) -> vec3f {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<vec3<u32>>(value), 0u);
    }
    // Wait for the write and load a workgroup-uniform value on every lane.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Wait until all lanes have read the slot before allowing another call to write it.
    workgroupBarrier();
    return bitcast<vec3f>(bits.xyz);
}

/// Gives every lane in the workgroup the `value` supplied by lane `source_lane`.
/// Workgroup collective: all lanes in the workgroup must participate. Compute stage only.
///
/// `source_lane` identifies the source by its linear local invocation index,
/// using the same numbering as `ctx.index`. Every lane must pass the same
/// `source_lane`, and it must be less than `WORKGROUP_SIZE`. These requirements
/// are not checked; if either is violated, the result is unspecified. Lanes other
/// than the source may pass any `value`.
///
/// Copies all bits of `value` without changes.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations. It must
/// be positive; one invocation and sizes that are not powers of two are supported.
/// All lanes must make these calls in the same order and in workgroup-uniform
/// control flow: no lane may skip a call or leave a surrounding loop on its own.
/// Pass the entry point's `WorkgroupContext` unchanged as `ctx`.
/// The result is workgroup-uniform and can control later collective calls.
/// Supports workgroups of any dimensional shape. Enabling the WESL `subgroups`
/// feature does not change its behavior; it uses no subgroup operations.
///
/// Uses 16 bytes of private workgroup storage shared by this module's functions.
/// Each entry point that calls any of them allocates this storage once, in addition
/// to any `fisher::scratch` bank listed below. Device limits must cover these
/// allocations and the caller's own workgroup storage. Internal workgroup barriers
/// synchronize all workgroup memory used by the function. Every execution path
/// ends with a barrier, so consecutive calls can safely reuse the storage.
/// Does not use any `fisher::scratch` bank.
///
/// @family broadcast
/// @variant type=vec3i
public fn broadcast_vec3i(value: vec3i, source_lane: u32, ctx: WorkgroupContext) -> vec3i {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<vec3<u32>>(value), 0u);
    }
    // Wait for the write and load a workgroup-uniform value on every lane.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Wait until all lanes have read the slot before allowing another call to write it.
    workgroupBarrier();
    return bitcast<vec3i>(bits.xyz);
}

/// Gives every lane in the workgroup the `value` supplied by lane `source_lane`.
/// Workgroup collective: all lanes in the workgroup must participate. Compute stage only.
///
/// `source_lane` identifies the source by its linear local invocation index,
/// using the same numbering as `ctx.index`. Every lane must pass the same
/// `source_lane`, and it must be less than `WORKGROUP_SIZE`. These requirements
/// are not checked; if either is violated, the result is unspecified. Lanes other
/// than the source may pass any `value`.
///
/// Copies all bits of `value` without changes.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations. It must
/// be positive; one invocation and sizes that are not powers of two are supported.
/// All lanes must make these calls in the same order and in workgroup-uniform
/// control flow: no lane may skip a call or leave a surrounding loop on its own.
/// Pass the entry point's `WorkgroupContext` unchanged as `ctx`.
/// The result is workgroup-uniform and can control later collective calls.
/// Supports workgroups of any dimensional shape. Enabling the WESL `subgroups`
/// feature does not change its behavior; it uses no subgroup operations.
///
/// Uses 16 bytes of private workgroup storage shared by this module's functions.
/// Each entry point that calls any of them allocates this storage once, in addition
/// to any `fisher::scratch` bank listed below. Device limits must cover these
/// allocations and the caller's own workgroup storage. Internal workgroup barriers
/// synchronize all workgroup memory used by the function. Every execution path
/// ends with a barrier, so consecutive calls can safely reuse the storage.
/// Does not use any `fisher::scratch` bank.
///
/// @family broadcast
/// @variant type=vec3u
public fn broadcast_vec3u(value: vec3u, source_lane: u32, ctx: WorkgroupContext) -> vec3u {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = vec4<u32>(bitcast<vec3<u32>>(value), 0u);
    }
    // Wait for the write and load a workgroup-uniform value on every lane.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Wait until all lanes have read the slot before allowing another call to write it.
    workgroupBarrier();
    return bitcast<vec3u>(bits.xyz);
}

/// Gives every lane in the workgroup the `value` supplied by lane `source_lane`.
/// Workgroup collective: all lanes in the workgroup must participate. Compute stage only.
///
/// `source_lane` identifies the source by its linear local invocation index,
/// using the same numbering as `ctx.index`. Every lane must pass the same
/// `source_lane`, and it must be less than `WORKGROUP_SIZE`. These requirements
/// are not checked; if either is violated, the result is unspecified. Lanes other
/// than the source may pass any `value`.
///
/// Copies every bit of each normal floating-point component exactly. Subnormal
/// components (very small nonzero values) may become zero, and zero components may
/// have either sign. NaNs and infinities are not supported inputs.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations. It must
/// be positive; one invocation and sizes that are not powers of two are supported.
/// All lanes must make these calls in the same order and in workgroup-uniform
/// control flow: no lane may skip a call or leave a surrounding loop on its own.
/// Pass the entry point's `WorkgroupContext` unchanged as `ctx`.
/// The result is workgroup-uniform and can control later collective calls.
/// Supports workgroups of any dimensional shape. Enabling the WESL `subgroups`
/// feature does not change its behavior; it uses no subgroup operations.
///
/// Uses 16 bytes of private workgroup storage shared by this module's functions.
/// Each entry point that calls any of them allocates this storage once, in addition
/// to any `fisher::scratch` bank listed below. Device limits must cover these
/// allocations and the caller's own workgroup storage. Internal workgroup barriers
/// synchronize all workgroup memory used by the function. Every execution path
/// ends with a barrier, so consecutive calls can safely reuse the storage.
/// Does not use any `fisher::scratch` bank.
///
/// @family broadcast
/// @variant type=vec4f
public fn broadcast_vec4f(value: vec4f, source_lane: u32, ctx: WorkgroupContext) -> vec4f {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = bitcast<vec4<u32>>(value);
    }
    // Wait for the write and load a workgroup-uniform value on every lane.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Wait until all lanes have read the slot before allowing another call to write it.
    workgroupBarrier();
    return bitcast<vec4f>(bits);
}

/// Gives every lane in the workgroup the `value` supplied by lane `source_lane`.
/// Workgroup collective: all lanes in the workgroup must participate. Compute stage only.
///
/// `source_lane` identifies the source by its linear local invocation index,
/// using the same numbering as `ctx.index`. Every lane must pass the same
/// `source_lane`, and it must be less than `WORKGROUP_SIZE`. These requirements
/// are not checked; if either is violated, the result is unspecified. Lanes other
/// than the source may pass any `value`.
///
/// Copies all bits of `value` without changes.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations. It must
/// be positive; one invocation and sizes that are not powers of two are supported.
/// All lanes must make these calls in the same order and in workgroup-uniform
/// control flow: no lane may skip a call or leave a surrounding loop on its own.
/// Pass the entry point's `WorkgroupContext` unchanged as `ctx`.
/// The result is workgroup-uniform and can control later collective calls.
/// Supports workgroups of any dimensional shape. Enabling the WESL `subgroups`
/// feature does not change its behavior; it uses no subgroup operations.
///
/// Uses 16 bytes of private workgroup storage shared by this module's functions.
/// Each entry point that calls any of them allocates this storage once, in addition
/// to any `fisher::scratch` bank listed below. Device limits must cover these
/// allocations and the caller's own workgroup storage. Internal workgroup barriers
/// synchronize all workgroup memory used by the function. Every execution path
/// ends with a barrier, so consecutive calls can safely reuse the storage.
/// Does not use any `fisher::scratch` bank.
///
/// @family broadcast
/// @variant type=vec4i
public fn broadcast_vec4i(value: vec4i, source_lane: u32, ctx: WorkgroupContext) -> vec4i {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = bitcast<vec4<u32>>(value);
    }
    // Wait for the write and load a workgroup-uniform value on every lane.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Wait until all lanes have read the slot before allowing another call to write it.
    workgroupBarrier();
    return bitcast<vec4i>(bits);
}

/// Gives every lane in the workgroup the `value` supplied by lane `source_lane`.
/// Workgroup collective: all lanes in the workgroup must participate. Compute stage only.
///
/// `source_lane` identifies the source by its linear local invocation index,
/// using the same numbering as `ctx.index`. Every lane must pass the same
/// `source_lane`, and it must be less than `WORKGROUP_SIZE`. These requirements
/// are not checked; if either is violated, the result is unspecified. Lanes other
/// than the source may pass any `value`.
///
/// Copies all bits of `value` without changes.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations. It must
/// be positive; one invocation and sizes that are not powers of two are supported.
/// All lanes must make these calls in the same order and in workgroup-uniform
/// control flow: no lane may skip a call or leave a surrounding loop on its own.
/// Pass the entry point's `WorkgroupContext` unchanged as `ctx`.
/// The result is workgroup-uniform and can control later collective calls.
/// Supports workgroups of any dimensional shape. Enabling the WESL `subgroups`
/// feature does not change its behavior; it uses no subgroup operations.
///
/// Uses 16 bytes of private workgroup storage shared by this module's functions.
/// Each entry point that calls any of them allocates this storage once, in addition
/// to any `fisher::scratch` bank listed below. Device limits must cover these
/// allocations and the caller's own workgroup storage. Internal workgroup barriers
/// synchronize all workgroup memory used by the function. Every execution path
/// ends with a barrier, so consecutive calls can safely reuse the storage.
/// Does not use any `fisher::scratch` bank.
///
/// @family broadcast
/// @variant type=vec4u
public fn broadcast_vec4u(value: vec4u, source_lane: u32, ctx: WorkgroupContext) -> vec4u {
    require_workgroup_config();
    // The source lane writes its value and fills unused words with zero.
    if ctx.index == source_lane {
        broadcast_slot = bitcast<vec4<u32>>(value);
    }
    // Wait for the write and load a workgroup-uniform value on every lane.
    let bits = workgroupUniformLoad(&broadcast_slot);
    // Wait until all lanes have read the slot before allowing another call to write it.
    workgroupBarrier();
    return bitcast<vec4u>(bits);
}

/// Returns `true` on every lane if at least one lane passes `true` as `predicate`.
/// Workgroup collective: all lanes in the workgroup must participate. Compute stage only.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations. It must
/// be positive; one invocation and sizes that are not powers of two are supported.
/// All lanes must make these calls in the same order and in workgroup-uniform
/// control flow: no lane may skip a call or leave a surrounding loop on its own.
/// Pass the entry point's `WorkgroupContext` unchanged as `ctx`.
/// The result is workgroup-uniform and can control later collective calls.
/// With the WESL `subgroups` feature, first combines votes within each subgroup
/// (a smaller group of lanes), then combines the `ctx.num_subgroups` results.
/// This requires subgroup operations and IDs. The current Naga toolchain supports
/// this mode only for 1D workgroups. No fixed subgroup size, divisibility requirement,
/// or subgroup-size override is needed. Without this feature, combines votes in a
/// workgroup tree and supports any workgroup dimensional shape.
///
/// Lanes with no logical element to process must still call this function, passing
/// `false` so they do not affect the result for the active lanes.
///
/// Uses 16 bytes of private workgroup storage shared by this module's functions.
/// Each entry point that calls any of them allocates this storage once, in addition
/// to any `fisher::scratch` bank listed below. Device limits must cover these
/// allocations and the caller's own workgroup storage. Internal workgroup barriers
/// synchronize all workgroup memory used by the function. Every execution path
/// ends with a barrier, so consecutive calls can safely reuse the storage.
/// The `fisher::scratch` bank used by this function may be overwritten during the
/// call. All other banks keep their contents.
///
/// @scratch 1a
public fn any_true(predicate: bool, ctx: WorkgroupContext) -> bool {
    // Broadcast the maximum from lane `0` as a result WGSL recognizes as uniform.
    return broadcast_u32(reduce_max_u32(select(0u, 1u, predicate), ctx), 0u, ctx) == 1u;
}

/// Returns `true` on every lane if all lanes pass `true` as `predicate`.
/// Workgroup collective: all lanes in the workgroup must participate. Compute stage only.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations. It must
/// be positive; one invocation and sizes that are not powers of two are supported.
/// All lanes must make these calls in the same order and in workgroup-uniform
/// control flow: no lane may skip a call or leave a surrounding loop on its own.
/// Pass the entry point's `WorkgroupContext` unchanged as `ctx`.
/// The result is workgroup-uniform and can control later collective calls.
/// With the WESL `subgroups` feature, first combines votes within each subgroup
/// (a smaller group of lanes), then combines the `ctx.num_subgroups` results.
/// This requires subgroup operations and IDs. The current Naga toolchain supports
/// this mode only for 1D workgroups. No fixed subgroup size, divisibility requirement,
/// or subgroup-size override is needed. Without this feature, combines votes in a
/// workgroup tree and supports any workgroup dimensional shape.
///
/// Lanes with no logical element to process must still call this function, passing
/// `true` so they do not affect the result for the active lanes.
///
/// Uses 16 bytes of private workgroup storage shared by this module's functions.
/// Each entry point that calls any of them allocates this storage once, in addition
/// to any `fisher::scratch` bank listed below. Device limits must cover these
/// allocations and the caller's own workgroup storage. Internal workgroup barriers
/// synchronize all workgroup memory used by the function. Every execution path
/// ends with a barrier, so consecutive calls can safely reuse the storage.
/// The `fisher::scratch` bank used by this function may be overwritten during the
/// call. All other banks keep their contents.
///
/// @scratch 1a
public fn all_true(predicate: bool, ctx: WorkgroupContext) -> bool {
    // Broadcast the minimum from lane `0` as a result WGSL recognizes as uniform.
    return broadcast_u32(reduce_min_u32(select(0u, 1u, predicate), ctx), 0u, ctx) == 1u;
}

/// Returns the number of lanes passing `true` as `predicate`. All lanes receive
/// the same count.
/// Workgroup collective: all lanes in the workgroup must participate. Compute stage only.
///
/// The count cannot exceed `WORKGROUP_SIZE`.
///
/// Set `WORKGROUP_SIZE` to the entry point's total number of invocations. It must
/// be positive; one invocation and sizes that are not powers of two are supported.
/// All lanes must make these calls in the same order and in workgroup-uniform
/// control flow: no lane may skip a call or leave a surrounding loop on its own.
/// Pass the entry point's `WorkgroupContext` unchanged as `ctx`.
/// The result is workgroup-uniform and can control later collective calls.
/// With the WESL `subgroups` feature, first combines votes within each subgroup
/// (a smaller group of lanes), then combines the `ctx.num_subgroups` results.
/// This requires subgroup operations and IDs. The current Naga toolchain supports
/// this mode only for 1D workgroups. No fixed subgroup size, divisibility requirement,
/// or subgroup-size override is needed. Without this feature, combines votes in a
/// workgroup tree and supports any workgroup dimensional shape.
///
/// Lanes with no logical element to process must still call this function, passing
/// `false` so they do not affect the result for the active lanes.
///
/// Uses 16 bytes of private workgroup storage shared by this module's functions.
/// Each entry point that calls any of them allocates this storage once, in addition
/// to any `fisher::scratch` bank listed below. Device limits must cover these
/// allocations and the caller's own workgroup storage. Internal workgroup barriers
/// synchronize all workgroup memory used by the function. Every execution path
/// ends with a barrier, so consecutive calls can safely reuse the storage.
/// The `fisher::scratch` bank used by this function may be overwritten during the
/// call. All other banks keep their contents.
///
/// @scratch 1a
public fn count_true(predicate: bool, ctx: WorkgroupContext) -> u32 {
    // Broadcast the sum from lane `0` as a result WGSL recognizes as uniform.
    return broadcast_u32(reduce_sum_u32(select(0u, 1u, predicate), ctx), 0u, ctx);
}
