// Generated from src/shaders/math/reduction/workgroup.wesl.j2. Do not edit.
//! Combine one number from each invocation (lane) in a workgroup into one result.
//!
//! - `reduce_sum`: the sum of every lane's value.
//! - `reduce_product`: the product of every lane's value.
//! - `reduce_min`: the smallest value.
//! - `reduce_max`: the largest value.
//!
//! Each function supports `f32`, `i32`, and `u32`. Every lane receives the same
//! result, and WGSL's uniformity analysis accepts it as workgroup-uniform. Use it
//! to control branches or loops that call more collectives, which require all
//! lanes to participate together.

import fisher::compute_config::{WORKGROUP_SIZE, WorkgroupContext, require_workgroup_config};
import fisher::scratch::scratch_1a;

// Lane `0` stores the subgroup count here for a workgroup-uniform read.
@if(subgroups)
var<workgroup> subgroup_count: u32;

/// Returns the sum of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the identity from lanes with no data to contribute; they must still call.
///
/// The identity is `0.0`.
///
/// Requires finite inputs and finite intermediate sums.
/// Floating-point results are order-dependent and may lose precision;
/// no fixed error bound is promised. Subnormal values may be flushed to zero.
/// The sign of a zero result is unspecified.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// Without `subgroups`, any workgroup shape is supported. To enable `subgroups`:
///
/// - use the same WESL feature setting throughout the shader;
/// - enable subgroup support, including subgroup IDs, on the device;
/// - use a one-dimensional workgroup with the current Naga toolchain.
///
/// No fixed subgroup size or subgroup-size override is needed, and the workgroup
/// size need not be a multiple of the subgroup size.
/// The feature changes the order in which values are combined, so the result may
/// differ between settings.
///
/// Overwrites the `fisher::scratch` bank listed below and preserves other banks.
/// With `subgroups`, also uses 4 bytes of private workgroup storage per entry
/// point, separate from the `fisher::scratch` banks. That variable counts as 16
/// bytes toward the device's workgroup storage limit. Back-to-back calls are safe.
/// Device limits must cover the bank, this variable, and your own workgroup storage.
///
/// @family reduce_sum
/// @variant type=f32
/// @scratch 1a
public fn reduce_sum_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupAdd(value);
        // Choose one writer per subgroup without assuming how lanes map to subgroups.
        // Naga 30 has no `subgroupElect`, so use the first active lane's index.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
        // Uniformity analysis treats `ctx.num_subgroups` as non-uniform because
        // its struct also holds per-lane values. Store it for a uniform read below.
        if lane == 0u {
            subgroup_count = ctx.num_subgroups;
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }

    // Wait for contributions before combining them. `workgroupUniformLoad`
    // supplies this barrier with `subgroups`; otherwise, only multiple lanes
    // need a barrier here. A single contribution skips the combining loop.
    @if(subgroups)
    var remaining_count = workgroupUniformLoad(&subgroup_count);
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    @if(!subgroups) {
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    while remaining_count > 1u {
        // Combine pairs into the lower slots, leaving any unpaired value there.
        // Each participating lane reads a separate pair and writes its lower slot.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<f32>(scratch_1a[lane]);
            let upper = bitcast<f32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(lower + upper);
        }
        remaining_count = remaining;
        // Finish these writes before the next round reads them. The final round
        // relies on the barrier in `workgroupUniformLoad` below.
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    // Wait for the final write and read a workgroup-uniform result.
    let result = bitcast<f32>(workgroupUniformLoad(&scratch_1a[0]));
    // Let every lane finish reading before another collective overwrites `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Returns the sum of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the identity from lanes with no data to contribute; they must still call.
///
/// The identity is `0i`.
///
/// Integer sums wrap modulo 2^32.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// Without `subgroups`, any workgroup shape is supported. To enable `subgroups`:
///
/// - use the same WESL feature setting throughout the shader;
/// - enable subgroup support, including subgroup IDs, on the device;
/// - use a one-dimensional workgroup with the current Naga toolchain.
///
/// No fixed subgroup size or subgroup-size override is needed, and the workgroup
/// size need not be a multiple of the subgroup size.
///
/// Overwrites the `fisher::scratch` bank listed below and preserves other banks.
/// With `subgroups`, also uses 4 bytes of private workgroup storage per entry
/// point, separate from the `fisher::scratch` banks. That variable counts as 16
/// bytes toward the device's workgroup storage limit. Back-to-back calls are safe.
/// Device limits must cover the bank, this variable, and your own workgroup storage.
///
/// @family reduce_sum
/// @variant type=i32
/// @scratch 1a
public fn reduce_sum_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupAdd(value);
        // Choose one writer per subgroup without assuming how lanes map to subgroups.
        // Naga 30 has no `subgroupElect`, so use the first active lane's index.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
        // Uniformity analysis treats `ctx.num_subgroups` as non-uniform because
        // its struct also holds per-lane values. Store it for a uniform read below.
        if lane == 0u {
            subgroup_count = ctx.num_subgroups;
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }

    // Wait for contributions before combining them. `workgroupUniformLoad`
    // supplies this barrier with `subgroups`; otherwise, only multiple lanes
    // need a barrier here. A single contribution skips the combining loop.
    @if(subgroups)
    var remaining_count = workgroupUniformLoad(&subgroup_count);
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    @if(!subgroups) {
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    while remaining_count > 1u {
        // Combine pairs into the lower slots, leaving any unpaired value there.
        // Each participating lane reads a separate pair and writes its lower slot.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<i32>(scratch_1a[lane]);
            let upper = bitcast<i32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(lower + upper);
        }
        remaining_count = remaining;
        // Finish these writes before the next round reads them. The final round
        // relies on the barrier in `workgroupUniformLoad` below.
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    // Wait for the final write and read a workgroup-uniform result.
    let result = bitcast<i32>(workgroupUniformLoad(&scratch_1a[0]));
    // Let every lane finish reading before another collective overwrites `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Returns the sum of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the identity from lanes with no data to contribute; they must still call.
///
/// The identity is `0u`.
///
/// Integer sums wrap modulo 2^32.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// Without `subgroups`, any workgroup shape is supported. To enable `subgroups`:
///
/// - use the same WESL feature setting throughout the shader;
/// - enable subgroup support, including subgroup IDs, on the device;
/// - use a one-dimensional workgroup with the current Naga toolchain.
///
/// No fixed subgroup size or subgroup-size override is needed, and the workgroup
/// size need not be a multiple of the subgroup size.
///
/// Overwrites the `fisher::scratch` bank listed below and preserves other banks.
/// With `subgroups`, also uses 4 bytes of private workgroup storage per entry
/// point, separate from the `fisher::scratch` banks. That variable counts as 16
/// bytes toward the device's workgroup storage limit. Back-to-back calls are safe.
/// Device limits must cover the bank, this variable, and your own workgroup storage.
///
/// @family reduce_sum
/// @variant type=u32
/// @scratch 1a
public fn reduce_sum_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupAdd(value);
        // Choose one writer per subgroup without assuming how lanes map to subgroups.
        // Naga 30 has no `subgroupElect`, so use the first active lane's index.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
        // Uniformity analysis treats `ctx.num_subgroups` as non-uniform because
        // its struct also holds per-lane values. Store it for a uniform read below.
        if lane == 0u {
            subgroup_count = ctx.num_subgroups;
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }

    // Wait for contributions before combining them. `workgroupUniformLoad`
    // supplies this barrier with `subgroups`; otherwise, only multiple lanes
    // need a barrier here. A single contribution skips the combining loop.
    @if(subgroups)
    var remaining_count = workgroupUniformLoad(&subgroup_count);
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    @if(!subgroups) {
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    while remaining_count > 1u {
        // Combine pairs into the lower slots, leaving any unpaired value there.
        // Each participating lane reads a separate pair and writes its lower slot.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<u32>(scratch_1a[lane]);
            let upper = bitcast<u32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(lower + upper);
        }
        remaining_count = remaining;
        // Finish these writes before the next round reads them. The final round
        // relies on the barrier in `workgroupUniformLoad` below.
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    // Wait for the final write and read a workgroup-uniform result.
    let result = bitcast<u32>(workgroupUniformLoad(&scratch_1a[0]));
    // Let every lane finish reading before another collective overwrites `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Returns the product of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the identity from lanes with no data to contribute; they must still call.
///
/// The identity is `1.0`.
///
/// Requires finite inputs and finite intermediate products.
/// Floating-point results are order-dependent and may lose precision;
/// no fixed error bound is promised. Subnormal values may be flushed to zero.
/// The sign of a zero result is unspecified.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// Without `subgroups`, any workgroup shape is supported. To enable `subgroups`:
///
/// - use the same WESL feature setting throughout the shader;
/// - enable subgroup support, including subgroup IDs, on the device;
/// - use a one-dimensional workgroup with the current Naga toolchain.
///
/// No fixed subgroup size or subgroup-size override is needed, and the workgroup
/// size need not be a multiple of the subgroup size.
/// The feature changes the order in which values are combined, so the result may
/// differ between settings.
///
/// Overwrites the `fisher::scratch` bank listed below and preserves other banks.
/// With `subgroups`, also uses 4 bytes of private workgroup storage per entry
/// point, separate from the `fisher::scratch` banks. That variable counts as 16
/// bytes toward the device's workgroup storage limit. Back-to-back calls are safe.
/// Device limits must cover the bank, this variable, and your own workgroup storage.
///
/// @family reduce_product
/// @variant type=f32
/// @scratch 1a
public fn reduce_product_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupMul(value);
        // Choose one writer per subgroup without assuming how lanes map to subgroups.
        // Naga 30 has no `subgroupElect`, so use the first active lane's index.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
        // Uniformity analysis treats `ctx.num_subgroups` as non-uniform because
        // its struct also holds per-lane values. Store it for a uniform read below.
        if lane == 0u {
            subgroup_count = ctx.num_subgroups;
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }

    // Wait for contributions before combining them. `workgroupUniformLoad`
    // supplies this barrier with `subgroups`; otherwise, only multiple lanes
    // need a barrier here. A single contribution skips the combining loop.
    @if(subgroups)
    var remaining_count = workgroupUniformLoad(&subgroup_count);
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    @if(!subgroups) {
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    while remaining_count > 1u {
        // Combine pairs into the lower slots, leaving any unpaired value there.
        // Each participating lane reads a separate pair and writes its lower slot.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<f32>(scratch_1a[lane]);
            let upper = bitcast<f32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(lower * upper);
        }
        remaining_count = remaining;
        // Finish these writes before the next round reads them. The final round
        // relies on the barrier in `workgroupUniformLoad` below.
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    // Wait for the final write and read a workgroup-uniform result.
    let result = bitcast<f32>(workgroupUniformLoad(&scratch_1a[0]));
    // Let every lane finish reading before another collective overwrites `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Returns the product of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the identity from lanes with no data to contribute; they must still call.
///
/// The identity is `1i`.
///
/// Integer products wrap modulo 2^32.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// Without `subgroups`, any workgroup shape is supported. To enable `subgroups`:
///
/// - use the same WESL feature setting throughout the shader;
/// - enable subgroup support, including subgroup IDs, on the device;
/// - use a one-dimensional workgroup with the current Naga toolchain.
///
/// No fixed subgroup size or subgroup-size override is needed, and the workgroup
/// size need not be a multiple of the subgroup size.
///
/// Overwrites the `fisher::scratch` bank listed below and preserves other banks.
/// With `subgroups`, also uses 4 bytes of private workgroup storage per entry
/// point, separate from the `fisher::scratch` banks. That variable counts as 16
/// bytes toward the device's workgroup storage limit. Back-to-back calls are safe.
/// Device limits must cover the bank, this variable, and your own workgroup storage.
///
/// @family reduce_product
/// @variant type=i32
/// @scratch 1a
public fn reduce_product_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupMul(value);
        // Choose one writer per subgroup without assuming how lanes map to subgroups.
        // Naga 30 has no `subgroupElect`, so use the first active lane's index.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
        // Uniformity analysis treats `ctx.num_subgroups` as non-uniform because
        // its struct also holds per-lane values. Store it for a uniform read below.
        if lane == 0u {
            subgroup_count = ctx.num_subgroups;
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }

    // Wait for contributions before combining them. `workgroupUniformLoad`
    // supplies this barrier with `subgroups`; otherwise, only multiple lanes
    // need a barrier here. A single contribution skips the combining loop.
    @if(subgroups)
    var remaining_count = workgroupUniformLoad(&subgroup_count);
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    @if(!subgroups) {
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    while remaining_count > 1u {
        // Combine pairs into the lower slots, leaving any unpaired value there.
        // Each participating lane reads a separate pair and writes its lower slot.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<i32>(scratch_1a[lane]);
            let upper = bitcast<i32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(lower * upper);
        }
        remaining_count = remaining;
        // Finish these writes before the next round reads them. The final round
        // relies on the barrier in `workgroupUniformLoad` below.
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    // Wait for the final write and read a workgroup-uniform result.
    let result = bitcast<i32>(workgroupUniformLoad(&scratch_1a[0]));
    // Let every lane finish reading before another collective overwrites `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Returns the product of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the identity from lanes with no data to contribute; they must still call.
///
/// The identity is `1u`.
///
/// Integer products wrap modulo 2^32.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// Without `subgroups`, any workgroup shape is supported. To enable `subgroups`:
///
/// - use the same WESL feature setting throughout the shader;
/// - enable subgroup support, including subgroup IDs, on the device;
/// - use a one-dimensional workgroup with the current Naga toolchain.
///
/// No fixed subgroup size or subgroup-size override is needed, and the workgroup
/// size need not be a multiple of the subgroup size.
///
/// Overwrites the `fisher::scratch` bank listed below and preserves other banks.
/// With `subgroups`, also uses 4 bytes of private workgroup storage per entry
/// point, separate from the `fisher::scratch` banks. That variable counts as 16
/// bytes toward the device's workgroup storage limit. Back-to-back calls are safe.
/// Device limits must cover the bank, this variable, and your own workgroup storage.
///
/// @family reduce_product
/// @variant type=u32
/// @scratch 1a
public fn reduce_product_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupMul(value);
        // Choose one writer per subgroup without assuming how lanes map to subgroups.
        // Naga 30 has no `subgroupElect`, so use the first active lane's index.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
        // Uniformity analysis treats `ctx.num_subgroups` as non-uniform because
        // its struct also holds per-lane values. Store it for a uniform read below.
        if lane == 0u {
            subgroup_count = ctx.num_subgroups;
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }

    // Wait for contributions before combining them. `workgroupUniformLoad`
    // supplies this barrier with `subgroups`; otherwise, only multiple lanes
    // need a barrier here. A single contribution skips the combining loop.
    @if(subgroups)
    var remaining_count = workgroupUniformLoad(&subgroup_count);
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    @if(!subgroups) {
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    while remaining_count > 1u {
        // Combine pairs into the lower slots, leaving any unpaired value there.
        // Each participating lane reads a separate pair and writes its lower slot.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<u32>(scratch_1a[lane]);
            let upper = bitcast<u32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(lower * upper);
        }
        remaining_count = remaining;
        // Finish these writes before the next round reads them. The final round
        // relies on the barrier in `workgroupUniformLoad` below.
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    // Wait for the final write and read a workgroup-uniform result.
    let result = bitcast<u32>(workgroupUniformLoad(&scratch_1a[0]));
    // Let every lane finish reading before another collective overwrites `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Returns the minimum of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the identity from lanes with no data to contribute; they must still call.
///
/// The identity is `bitcast<f32>(0x7f7fffffu)`, the largest finite `f32`.
///
/// Requires finite inputs; NaNs and infinities are outside the input domain.
/// Subnormal values may be flushed to zero. The sign of a zero result is unspecified.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// Without `subgroups`, any workgroup shape is supported. To enable `subgroups`:
///
/// - use the same WESL feature setting throughout the shader;
/// - enable subgroup support, including subgroup IDs, on the device;
/// - use a one-dimensional workgroup with the current Naga toolchain.
///
/// No fixed subgroup size or subgroup-size override is needed, and the workgroup
/// size need not be a multiple of the subgroup size.
///
/// Overwrites the `fisher::scratch` bank listed below and preserves other banks.
/// With `subgroups`, also uses 4 bytes of private workgroup storage per entry
/// point, separate from the `fisher::scratch` banks. That variable counts as 16
/// bytes toward the device's workgroup storage limit. Back-to-back calls are safe.
/// Device limits must cover the bank, this variable, and your own workgroup storage.
///
/// @family reduce_min
/// @variant type=f32
/// @scratch 1a
public fn reduce_min_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupMin(value);
        // Choose one writer per subgroup without assuming how lanes map to subgroups.
        // Naga 30 has no `subgroupElect`, so use the first active lane's index.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
        // Uniformity analysis treats `ctx.num_subgroups` as non-uniform because
        // its struct also holds per-lane values. Store it for a uniform read below.
        if lane == 0u {
            subgroup_count = ctx.num_subgroups;
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }

    // Wait for contributions before combining them. `workgroupUniformLoad`
    // supplies this barrier with `subgroups`; otherwise, only multiple lanes
    // need a barrier here. A single contribution skips the combining loop.
    @if(subgroups)
    var remaining_count = workgroupUniformLoad(&subgroup_count);
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    @if(!subgroups) {
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    while remaining_count > 1u {
        // Combine pairs into the lower slots, leaving any unpaired value there.
        // Each participating lane reads a separate pair and writes its lower slot.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<f32>(scratch_1a[lane]);
            let upper = bitcast<f32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(min(lower, upper));
        }
        remaining_count = remaining;
        // Finish these writes before the next round reads them. The final round
        // relies on the barrier in `workgroupUniformLoad` below.
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    // Wait for the final write and read a workgroup-uniform result.
    let result = bitcast<f32>(workgroupUniformLoad(&scratch_1a[0]));
    // Let every lane finish reading before another collective overwrites `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Returns the minimum of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the identity from lanes with no data to contribute; they must still call.
///
/// The identity is `2147483647i`.
///
/// Compares integers exactly across the full input range.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// Without `subgroups`, any workgroup shape is supported. To enable `subgroups`:
///
/// - use the same WESL feature setting throughout the shader;
/// - enable subgroup support, including subgroup IDs, on the device;
/// - use a one-dimensional workgroup with the current Naga toolchain.
///
/// No fixed subgroup size or subgroup-size override is needed, and the workgroup
/// size need not be a multiple of the subgroup size.
///
/// Overwrites the `fisher::scratch` bank listed below and preserves other banks.
/// With `subgroups`, also uses 4 bytes of private workgroup storage per entry
/// point, separate from the `fisher::scratch` banks. That variable counts as 16
/// bytes toward the device's workgroup storage limit. Back-to-back calls are safe.
/// Device limits must cover the bank, this variable, and your own workgroup storage.
///
/// @family reduce_min
/// @variant type=i32
/// @scratch 1a
public fn reduce_min_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupMin(value);
        // Choose one writer per subgroup without assuming how lanes map to subgroups.
        // Naga 30 has no `subgroupElect`, so use the first active lane's index.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
        // Uniformity analysis treats `ctx.num_subgroups` as non-uniform because
        // its struct also holds per-lane values. Store it for a uniform read below.
        if lane == 0u {
            subgroup_count = ctx.num_subgroups;
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }

    // Wait for contributions before combining them. `workgroupUniformLoad`
    // supplies this barrier with `subgroups`; otherwise, only multiple lanes
    // need a barrier here. A single contribution skips the combining loop.
    @if(subgroups)
    var remaining_count = workgroupUniformLoad(&subgroup_count);
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    @if(!subgroups) {
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    while remaining_count > 1u {
        // Combine pairs into the lower slots, leaving any unpaired value there.
        // Each participating lane reads a separate pair and writes its lower slot.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<i32>(scratch_1a[lane]);
            let upper = bitcast<i32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(min(lower, upper));
        }
        remaining_count = remaining;
        // Finish these writes before the next round reads them. The final round
        // relies on the barrier in `workgroupUniformLoad` below.
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    // Wait for the final write and read a workgroup-uniform result.
    let result = bitcast<i32>(workgroupUniformLoad(&scratch_1a[0]));
    // Let every lane finish reading before another collective overwrites `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Returns the minimum of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the identity from lanes with no data to contribute; they must still call.
///
/// The identity is `4294967295u`.
///
/// Compares integers exactly across the full input range.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// Without `subgroups`, any workgroup shape is supported. To enable `subgroups`:
///
/// - use the same WESL feature setting throughout the shader;
/// - enable subgroup support, including subgroup IDs, on the device;
/// - use a one-dimensional workgroup with the current Naga toolchain.
///
/// No fixed subgroup size or subgroup-size override is needed, and the workgroup
/// size need not be a multiple of the subgroup size.
///
/// Overwrites the `fisher::scratch` bank listed below and preserves other banks.
/// With `subgroups`, also uses 4 bytes of private workgroup storage per entry
/// point, separate from the `fisher::scratch` banks. That variable counts as 16
/// bytes toward the device's workgroup storage limit. Back-to-back calls are safe.
/// Device limits must cover the bank, this variable, and your own workgroup storage.
///
/// @family reduce_min
/// @variant type=u32
/// @scratch 1a
public fn reduce_min_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupMin(value);
        // Choose one writer per subgroup without assuming how lanes map to subgroups.
        // Naga 30 has no `subgroupElect`, so use the first active lane's index.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
        // Uniformity analysis treats `ctx.num_subgroups` as non-uniform because
        // its struct also holds per-lane values. Store it for a uniform read below.
        if lane == 0u {
            subgroup_count = ctx.num_subgroups;
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }

    // Wait for contributions before combining them. `workgroupUniformLoad`
    // supplies this barrier with `subgroups`; otherwise, only multiple lanes
    // need a barrier here. A single contribution skips the combining loop.
    @if(subgroups)
    var remaining_count = workgroupUniformLoad(&subgroup_count);
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    @if(!subgroups) {
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    while remaining_count > 1u {
        // Combine pairs into the lower slots, leaving any unpaired value there.
        // Each participating lane reads a separate pair and writes its lower slot.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<u32>(scratch_1a[lane]);
            let upper = bitcast<u32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(min(lower, upper));
        }
        remaining_count = remaining;
        // Finish these writes before the next round reads them. The final round
        // relies on the barrier in `workgroupUniformLoad` below.
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    // Wait for the final write and read a workgroup-uniform result.
    let result = bitcast<u32>(workgroupUniformLoad(&scratch_1a[0]));
    // Let every lane finish reading before another collective overwrites `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Returns the maximum of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the identity from lanes with no data to contribute; they must still call.
///
/// The identity is `-bitcast<f32>(0x7f7fffffu)`, the most negative finite `f32`.
///
/// Requires finite inputs; NaNs and infinities are outside the input domain.
/// Subnormal values may be flushed to zero. The sign of a zero result is unspecified.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// Without `subgroups`, any workgroup shape is supported. To enable `subgroups`:
///
/// - use the same WESL feature setting throughout the shader;
/// - enable subgroup support, including subgroup IDs, on the device;
/// - use a one-dimensional workgroup with the current Naga toolchain.
///
/// No fixed subgroup size or subgroup-size override is needed, and the workgroup
/// size need not be a multiple of the subgroup size.
///
/// Overwrites the `fisher::scratch` bank listed below and preserves other banks.
/// With `subgroups`, also uses 4 bytes of private workgroup storage per entry
/// point, separate from the `fisher::scratch` banks. That variable counts as 16
/// bytes toward the device's workgroup storage limit. Back-to-back calls are safe.
/// Device limits must cover the bank, this variable, and your own workgroup storage.
///
/// @family reduce_max
/// @variant type=f32
/// @scratch 1a
public fn reduce_max_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupMax(value);
        // Choose one writer per subgroup without assuming how lanes map to subgroups.
        // Naga 30 has no `subgroupElect`, so use the first active lane's index.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
        // Uniformity analysis treats `ctx.num_subgroups` as non-uniform because
        // its struct also holds per-lane values. Store it for a uniform read below.
        if lane == 0u {
            subgroup_count = ctx.num_subgroups;
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }

    // Wait for contributions before combining them. `workgroupUniformLoad`
    // supplies this barrier with `subgroups`; otherwise, only multiple lanes
    // need a barrier here. A single contribution skips the combining loop.
    @if(subgroups)
    var remaining_count = workgroupUniformLoad(&subgroup_count);
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    @if(!subgroups) {
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    while remaining_count > 1u {
        // Combine pairs into the lower slots, leaving any unpaired value there.
        // Each participating lane reads a separate pair and writes its lower slot.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<f32>(scratch_1a[lane]);
            let upper = bitcast<f32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(max(lower, upper));
        }
        remaining_count = remaining;
        // Finish these writes before the next round reads them. The final round
        // relies on the barrier in `workgroupUniformLoad` below.
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    // Wait for the final write and read a workgroup-uniform result.
    let result = bitcast<f32>(workgroupUniformLoad(&scratch_1a[0]));
    // Let every lane finish reading before another collective overwrites `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Returns the maximum of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the identity from lanes with no data to contribute; they must still call.
///
/// The identity is `(-2147483647i - 1i)`.
///
/// Compares integers exactly across the full input range.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// Without `subgroups`, any workgroup shape is supported. To enable `subgroups`:
///
/// - use the same WESL feature setting throughout the shader;
/// - enable subgroup support, including subgroup IDs, on the device;
/// - use a one-dimensional workgroup with the current Naga toolchain.
///
/// No fixed subgroup size or subgroup-size override is needed, and the workgroup
/// size need not be a multiple of the subgroup size.
///
/// Overwrites the `fisher::scratch` bank listed below and preserves other banks.
/// With `subgroups`, also uses 4 bytes of private workgroup storage per entry
/// point, separate from the `fisher::scratch` banks. That variable counts as 16
/// bytes toward the device's workgroup storage limit. Back-to-back calls are safe.
/// Device limits must cover the bank, this variable, and your own workgroup storage.
///
/// @family reduce_max
/// @variant type=i32
/// @scratch 1a
public fn reduce_max_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupMax(value);
        // Choose one writer per subgroup without assuming how lanes map to subgroups.
        // Naga 30 has no `subgroupElect`, so use the first active lane's index.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
        // Uniformity analysis treats `ctx.num_subgroups` as non-uniform because
        // its struct also holds per-lane values. Store it for a uniform read below.
        if lane == 0u {
            subgroup_count = ctx.num_subgroups;
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }

    // Wait for contributions before combining them. `workgroupUniformLoad`
    // supplies this barrier with `subgroups`; otherwise, only multiple lanes
    // need a barrier here. A single contribution skips the combining loop.
    @if(subgroups)
    var remaining_count = workgroupUniformLoad(&subgroup_count);
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    @if(!subgroups) {
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    while remaining_count > 1u {
        // Combine pairs into the lower slots, leaving any unpaired value there.
        // Each participating lane reads a separate pair and writes its lower slot.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<i32>(scratch_1a[lane]);
            let upper = bitcast<i32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(max(lower, upper));
        }
        remaining_count = remaining;
        // Finish these writes before the next round reads them. The final round
        // relies on the barrier in `workgroupUniformLoad` below.
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    // Wait for the final write and read a workgroup-uniform result.
    let result = bitcast<i32>(workgroupUniformLoad(&scratch_1a[0]));
    // Let every lane finish reading before another collective overwrites `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Returns the maximum of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass the identity from lanes with no data to contribute; they must still call.
///
/// The identity is `0u`.
///
/// Compares integers exactly across the full input range.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// Without `subgroups`, any workgroup shape is supported. To enable `subgroups`:
///
/// - use the same WESL feature setting throughout the shader;
/// - enable subgroup support, including subgroup IDs, on the device;
/// - use a one-dimensional workgroup with the current Naga toolchain.
///
/// No fixed subgroup size or subgroup-size override is needed, and the workgroup
/// size need not be a multiple of the subgroup size.
///
/// Overwrites the `fisher::scratch` bank listed below and preserves other banks.
/// With `subgroups`, also uses 4 bytes of private workgroup storage per entry
/// point, separate from the `fisher::scratch` banks. That variable counts as 16
/// bytes toward the device's workgroup storage limit. Back-to-back calls are safe.
/// Device limits must cover the bank, this variable, and your own workgroup storage.
///
/// @family reduce_max
/// @variant type=u32
/// @scratch 1a
public fn reduce_max_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupMax(value);
        // Choose one writer per subgroup without assuming how lanes map to subgroups.
        // Naga 30 has no `subgroupElect`, so use the first active lane's index.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
        // Uniformity analysis treats `ctx.num_subgroups` as non-uniform because
        // its struct also holds per-lane values. Store it for a uniform read below.
        if lane == 0u {
            subgroup_count = ctx.num_subgroups;
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }

    // Wait for contributions before combining them. `workgroupUniformLoad`
    // supplies this barrier with `subgroups`; otherwise, only multiple lanes
    // need a barrier here. A single contribution skips the combining loop.
    @if(subgroups)
    var remaining_count = workgroupUniformLoad(&subgroup_count);
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    @if(!subgroups) {
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    while remaining_count > 1u {
        // Combine pairs into the lower slots, leaving any unpaired value there.
        // Each participating lane reads a separate pair and writes its lower slot.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<u32>(scratch_1a[lane]);
            let upper = bitcast<u32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(max(lower, upper));
        }
        remaining_count = remaining;
        // Finish these writes before the next round reads them. The final round
        // relies on the barrier in `workgroupUniformLoad` below.
        if remaining_count > 1u {
            workgroupBarrier();
        }
    }

    // Wait for the final write and read a workgroup-uniform result.
    let result = bitcast<u32>(workgroupUniformLoad(&scratch_1a[0]));
    // Let every lane finish reading before another collective overwrites `scratch_1a`.
    workgroupBarrier();
    return result;
}
