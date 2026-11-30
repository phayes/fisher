// Generated from src/shaders/math/reduction/workgroup.wesl.j2. Do not edit.
//! Workgroup reductions: `reduce_sum`, `reduce_product`, `reduce_min`, and `reduce_max`.
//! Each operation supports `f32`, `i32`, and `u32` and returns its result to every lane.

import fisher::compute_config::{WORKGROUP_SIZE, WorkgroupContext, require_workgroup_config};
import fisher::scratch::scratch_1a;

/// Reduction returning the sum to every lane.
/// Workgroup collective; compute stage only.
///
/// Requires finite inputs and finite intermediate sums.
/// Floating-point results are order-dependent and may lose precision;
/// no fixed error bound is promised. Subnormal values may be flushed to zero.
///
/// Requires a positive `WORKGROUP_SIZE` matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in workgroup-uniform control flow and in the same order,
/// passing their entry-point `WorkgroupContext` unchanged as `ctx`.
/// With the WESL `subgroups` feature, reduces within each subgroup first, then
/// combines `ctx.num_subgroups` partials. Requires subgroup operations and IDs;
/// the current Naga toolchain supports this path only for 1D workgroups.
/// No fixed subgroup size, divisibility, or subgroup-size override is required.
/// Without that feature, uses a workgroup tree for any dimensional shape.
///
/// Inactive logical lanes must participate with `0.0`.
///
/// Device limits must cover the workgroup scratch this function uses plus your
/// own workgroup allocations. Internal workgroup barriers synchronize scratch reads
/// and writes. Every scratch-using path ends with a barrier for sequential reuse;
/// Callers must not rely on `scratch_1a` contents surviving; other banks are preserved.
/// Size one returns the input unchanged without arithmetic or scratch access.
///
/// @family reduce_sum
/// @variant type=f32
/// @scratch 1a
public fn reduce_sum_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // Preserve single-invocation values without floating-point arithmetic.
    // This path uses no scratch and needs no barrier.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    @if(subgroups) {
        let partial = subgroupAdd(value);
        // One writer per subgroup; no assumption about local lane mapping.
        // Naga 30 has no `subgroupElect`; elect the lane whose unique workgroup
        // index is broadcast from the subgroup's first active invocation.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }
    workgroupBarrier();

    @if(subgroups)
    var remaining_count = ctx.num_subgroups;
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when `remaining_count` is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<f32>(scratch_1a[lane]);
            let upper = bitcast<f32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(lower + upper);
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = bitcast<f32>(scratch_1a[0]);
    // Every lane reads the result before any later collective reuses `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Reduction returning the sum to every lane.
/// Workgroup collective; compute stage only.
///
/// Integer sums wrap modulo 2^32.
///
/// Requires a positive `WORKGROUP_SIZE` matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in workgroup-uniform control flow and in the same order,
/// passing their entry-point `WorkgroupContext` unchanged as `ctx`.
/// With the WESL `subgroups` feature, reduces within each subgroup first, then
/// combines `ctx.num_subgroups` partials. Requires subgroup operations and IDs;
/// the current Naga toolchain supports this path only for 1D workgroups.
/// No fixed subgroup size, divisibility, or subgroup-size override is required.
/// Without that feature, uses a workgroup tree for any dimensional shape.
///
/// Inactive logical lanes must participate with `0i`.
///
/// Device limits must cover the workgroup scratch this function uses plus your
/// own workgroup allocations. Internal workgroup barriers synchronize scratch reads
/// and writes. Every scratch-using path ends with a barrier for sequential reuse;
/// Callers must not rely on `scratch_1a` contents surviving; other banks are preserved.
/// Size one returns the input unchanged without arithmetic or scratch access.
///
/// @family reduce_sum
/// @variant type=i32
/// @scratch 1a
public fn reduce_sum_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // Preserve single-invocation values without floating-point arithmetic.
    // This path uses no scratch and needs no barrier.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    @if(subgroups) {
        let partial = subgroupAdd(value);
        // One writer per subgroup; no assumption about local lane mapping.
        // Naga 30 has no `subgroupElect`; elect the lane whose unique workgroup
        // index is broadcast from the subgroup's first active invocation.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }
    workgroupBarrier();

    @if(subgroups)
    var remaining_count = ctx.num_subgroups;
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when `remaining_count` is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<i32>(scratch_1a[lane]);
            let upper = bitcast<i32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(lower + upper);
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = bitcast<i32>(scratch_1a[0]);
    // Every lane reads the result before any later collective reuses `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Reduction returning the sum to every lane.
/// Workgroup collective; compute stage only.
///
/// Integer sums wrap modulo 2^32.
///
/// Requires a positive `WORKGROUP_SIZE` matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in workgroup-uniform control flow and in the same order,
/// passing their entry-point `WorkgroupContext` unchanged as `ctx`.
/// With the WESL `subgroups` feature, reduces within each subgroup first, then
/// combines `ctx.num_subgroups` partials. Requires subgroup operations and IDs;
/// the current Naga toolchain supports this path only for 1D workgroups.
/// No fixed subgroup size, divisibility, or subgroup-size override is required.
/// Without that feature, uses a workgroup tree for any dimensional shape.
///
/// Inactive logical lanes must participate with `0u`.
///
/// Device limits must cover the workgroup scratch this function uses plus your
/// own workgroup allocations. Internal workgroup barriers synchronize scratch reads
/// and writes. Every scratch-using path ends with a barrier for sequential reuse;
/// Callers must not rely on `scratch_1a` contents surviving; other banks are preserved.
/// Size one returns the input unchanged without arithmetic or scratch access.
///
/// @family reduce_sum
/// @variant type=u32
/// @scratch 1a
public fn reduce_sum_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // Preserve single-invocation values without floating-point arithmetic.
    // This path uses no scratch and needs no barrier.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    @if(subgroups) {
        let partial = subgroupAdd(value);
        // One writer per subgroup; no assumption about local lane mapping.
        // Naga 30 has no `subgroupElect`; elect the lane whose unique workgroup
        // index is broadcast from the subgroup's first active invocation.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }
    workgroupBarrier();

    @if(subgroups)
    var remaining_count = ctx.num_subgroups;
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when `remaining_count` is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<u32>(scratch_1a[lane]);
            let upper = bitcast<u32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(lower + upper);
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = bitcast<u32>(scratch_1a[0]);
    // Every lane reads the result before any later collective reuses `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Reduction returning the product to every lane.
/// Workgroup collective; compute stage only.
///
/// Requires finite inputs and finite intermediate products.
/// Floating-point results are order-dependent and may lose precision;
/// no fixed error bound is promised. Subnormal values may be flushed to zero.
///
/// Requires a positive `WORKGROUP_SIZE` matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in workgroup-uniform control flow and in the same order,
/// passing their entry-point `WorkgroupContext` unchanged as `ctx`.
/// With the WESL `subgroups` feature, reduces within each subgroup first, then
/// combines `ctx.num_subgroups` partials. Requires subgroup operations and IDs;
/// the current Naga toolchain supports this path only for 1D workgroups.
/// No fixed subgroup size, divisibility, or subgroup-size override is required.
/// Without that feature, uses a workgroup tree for any dimensional shape.
///
/// Inactive logical lanes must participate with `1.0`.
///
/// Device limits must cover the workgroup scratch this function uses plus your
/// own workgroup allocations. Internal workgroup barriers synchronize scratch reads
/// and writes. Every scratch-using path ends with a barrier for sequential reuse;
/// Callers must not rely on `scratch_1a` contents surviving; other banks are preserved.
/// Size one returns the input unchanged without arithmetic or scratch access.
///
/// @family reduce_product
/// @variant type=f32
/// @scratch 1a
public fn reduce_product_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // Preserve single-invocation values without floating-point arithmetic.
    // This path uses no scratch and needs no barrier.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    @if(subgroups) {
        let partial = subgroupMul(value);
        // One writer per subgroup; no assumption about local lane mapping.
        // Naga 30 has no `subgroupElect`; elect the lane whose unique workgroup
        // index is broadcast from the subgroup's first active invocation.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }
    workgroupBarrier();

    @if(subgroups)
    var remaining_count = ctx.num_subgroups;
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when `remaining_count` is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<f32>(scratch_1a[lane]);
            let upper = bitcast<f32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(lower * upper);
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = bitcast<f32>(scratch_1a[0]);
    // Every lane reads the result before any later collective reuses `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Reduction returning the product to every lane.
/// Workgroup collective; compute stage only.
///
/// Integer products wrap modulo 2^32.
///
/// Requires a positive `WORKGROUP_SIZE` matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in workgroup-uniform control flow and in the same order,
/// passing their entry-point `WorkgroupContext` unchanged as `ctx`.
/// With the WESL `subgroups` feature, reduces within each subgroup first, then
/// combines `ctx.num_subgroups` partials. Requires subgroup operations and IDs;
/// the current Naga toolchain supports this path only for 1D workgroups.
/// No fixed subgroup size, divisibility, or subgroup-size override is required.
/// Without that feature, uses a workgroup tree for any dimensional shape.
///
/// Inactive logical lanes must participate with `1i`.
///
/// Device limits must cover the workgroup scratch this function uses plus your
/// own workgroup allocations. Internal workgroup barriers synchronize scratch reads
/// and writes. Every scratch-using path ends with a barrier for sequential reuse;
/// Callers must not rely on `scratch_1a` contents surviving; other banks are preserved.
/// Size one returns the input unchanged without arithmetic or scratch access.
///
/// @family reduce_product
/// @variant type=i32
/// @scratch 1a
public fn reduce_product_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // Preserve single-invocation values without floating-point arithmetic.
    // This path uses no scratch and needs no barrier.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    @if(subgroups) {
        let partial = subgroupMul(value);
        // One writer per subgroup; no assumption about local lane mapping.
        // Naga 30 has no `subgroupElect`; elect the lane whose unique workgroup
        // index is broadcast from the subgroup's first active invocation.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }
    workgroupBarrier();

    @if(subgroups)
    var remaining_count = ctx.num_subgroups;
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when `remaining_count` is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<i32>(scratch_1a[lane]);
            let upper = bitcast<i32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(lower * upper);
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = bitcast<i32>(scratch_1a[0]);
    // Every lane reads the result before any later collective reuses `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Reduction returning the product to every lane.
/// Workgroup collective; compute stage only.
///
/// Integer products wrap modulo 2^32.
///
/// Requires a positive `WORKGROUP_SIZE` matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in workgroup-uniform control flow and in the same order,
/// passing their entry-point `WorkgroupContext` unchanged as `ctx`.
/// With the WESL `subgroups` feature, reduces within each subgroup first, then
/// combines `ctx.num_subgroups` partials. Requires subgroup operations and IDs;
/// the current Naga toolchain supports this path only for 1D workgroups.
/// No fixed subgroup size, divisibility, or subgroup-size override is required.
/// Without that feature, uses a workgroup tree for any dimensional shape.
///
/// Inactive logical lanes must participate with `1u`.
///
/// Device limits must cover the workgroup scratch this function uses plus your
/// own workgroup allocations. Internal workgroup barriers synchronize scratch reads
/// and writes. Every scratch-using path ends with a barrier for sequential reuse;
/// Callers must not rely on `scratch_1a` contents surviving; other banks are preserved.
/// Size one returns the input unchanged without arithmetic or scratch access.
///
/// @family reduce_product
/// @variant type=u32
/// @scratch 1a
public fn reduce_product_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // Preserve single-invocation values without floating-point arithmetic.
    // This path uses no scratch and needs no barrier.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    @if(subgroups) {
        let partial = subgroupMul(value);
        // One writer per subgroup; no assumption about local lane mapping.
        // Naga 30 has no `subgroupElect`; elect the lane whose unique workgroup
        // index is broadcast from the subgroup's first active invocation.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }
    workgroupBarrier();

    @if(subgroups)
    var remaining_count = ctx.num_subgroups;
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when `remaining_count` is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<u32>(scratch_1a[lane]);
            let upper = bitcast<u32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(lower * upper);
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = bitcast<u32>(scratch_1a[0]);
    // Every lane reads the result before any later collective reuses `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Reduction returning the min to every lane.
/// Workgroup collective; compute stage only.
///
/// Requires finite inputs; NaNs and infinities are outside the input domain.
/// Subnormal values may be flushed to zero. The sign of a zero result is unspecified.
///
/// Requires a positive `WORKGROUP_SIZE` matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in workgroup-uniform control flow and in the same order,
/// passing their entry-point `WorkgroupContext` unchanged as `ctx`.
/// With the WESL `subgroups` feature, reduces within each subgroup first, then
/// combines `ctx.num_subgroups` partials. Requires subgroup operations and IDs;
/// the current Naga toolchain supports this path only for 1D workgroups.
/// No fixed subgroup size, divisibility, or subgroup-size override is required.
/// Without that feature, uses a workgroup tree for any dimensional shape.
///
/// Inactive logical lanes must participate with `3.4028234663852886e38f`.
///
/// Device limits must cover the workgroup scratch this function uses plus your
/// own workgroup allocations. Internal workgroup barriers synchronize scratch reads
/// and writes. Every scratch-using path ends with a barrier for sequential reuse;
/// Callers must not rely on `scratch_1a` contents surviving; other banks are preserved.
/// Size one returns the input unchanged without arithmetic or scratch access.
///
/// @family reduce_min
/// @variant type=f32
/// @scratch 1a
public fn reduce_min_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // Preserve single-invocation values without floating-point arithmetic.
    // This path uses no scratch and needs no barrier.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    @if(subgroups) {
        let partial = subgroupMin(value);
        // One writer per subgroup; no assumption about local lane mapping.
        // Naga 30 has no `subgroupElect`; elect the lane whose unique workgroup
        // index is broadcast from the subgroup's first active invocation.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }
    workgroupBarrier();

    @if(subgroups)
    var remaining_count = ctx.num_subgroups;
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when `remaining_count` is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<f32>(scratch_1a[lane]);
            let upper = bitcast<f32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(min(lower, upper));
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = bitcast<f32>(scratch_1a[0]);
    // Every lane reads the result before any later collective reuses `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Reduction returning the min to every lane.
/// Workgroup collective; compute stage only.
///
/// Compares integers exactly across the full input range.
///
/// Requires a positive `WORKGROUP_SIZE` matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in workgroup-uniform control flow and in the same order,
/// passing their entry-point `WorkgroupContext` unchanged as `ctx`.
/// With the WESL `subgroups` feature, reduces within each subgroup first, then
/// combines `ctx.num_subgroups` partials. Requires subgroup operations and IDs;
/// the current Naga toolchain supports this path only for 1D workgroups.
/// No fixed subgroup size, divisibility, or subgroup-size override is required.
/// Without that feature, uses a workgroup tree for any dimensional shape.
///
/// Inactive logical lanes must participate with `2147483647i`.
///
/// Device limits must cover the workgroup scratch this function uses plus your
/// own workgroup allocations. Internal workgroup barriers synchronize scratch reads
/// and writes. Every scratch-using path ends with a barrier for sequential reuse;
/// Callers must not rely on `scratch_1a` contents surviving; other banks are preserved.
/// Size one returns the input unchanged without arithmetic or scratch access.
///
/// @family reduce_min
/// @variant type=i32
/// @scratch 1a
public fn reduce_min_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // Preserve single-invocation values without floating-point arithmetic.
    // This path uses no scratch and needs no barrier.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    @if(subgroups) {
        let partial = subgroupMin(value);
        // One writer per subgroup; no assumption about local lane mapping.
        // Naga 30 has no `subgroupElect`; elect the lane whose unique workgroup
        // index is broadcast from the subgroup's first active invocation.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }
    workgroupBarrier();

    @if(subgroups)
    var remaining_count = ctx.num_subgroups;
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when `remaining_count` is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<i32>(scratch_1a[lane]);
            let upper = bitcast<i32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(min(lower, upper));
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = bitcast<i32>(scratch_1a[0]);
    // Every lane reads the result before any later collective reuses `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Reduction returning the min to every lane.
/// Workgroup collective; compute stage only.
///
/// Compares integers exactly across the full input range.
///
/// Requires a positive `WORKGROUP_SIZE` matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in workgroup-uniform control flow and in the same order,
/// passing their entry-point `WorkgroupContext` unchanged as `ctx`.
/// With the WESL `subgroups` feature, reduces within each subgroup first, then
/// combines `ctx.num_subgroups` partials. Requires subgroup operations and IDs;
/// the current Naga toolchain supports this path only for 1D workgroups.
/// No fixed subgroup size, divisibility, or subgroup-size override is required.
/// Without that feature, uses a workgroup tree for any dimensional shape.
///
/// Inactive logical lanes must participate with `4294967295u`.
///
/// Device limits must cover the workgroup scratch this function uses plus your
/// own workgroup allocations. Internal workgroup barriers synchronize scratch reads
/// and writes. Every scratch-using path ends with a barrier for sequential reuse;
/// Callers must not rely on `scratch_1a` contents surviving; other banks are preserved.
/// Size one returns the input unchanged without arithmetic or scratch access.
///
/// @family reduce_min
/// @variant type=u32
/// @scratch 1a
public fn reduce_min_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // Preserve single-invocation values without floating-point arithmetic.
    // This path uses no scratch and needs no barrier.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    @if(subgroups) {
        let partial = subgroupMin(value);
        // One writer per subgroup; no assumption about local lane mapping.
        // Naga 30 has no `subgroupElect`; elect the lane whose unique workgroup
        // index is broadcast from the subgroup's first active invocation.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }
    workgroupBarrier();

    @if(subgroups)
    var remaining_count = ctx.num_subgroups;
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when `remaining_count` is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<u32>(scratch_1a[lane]);
            let upper = bitcast<u32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(min(lower, upper));
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = bitcast<u32>(scratch_1a[0]);
    // Every lane reads the result before any later collective reuses `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Reduction returning the max to every lane.
/// Workgroup collective; compute stage only.
///
/// Requires finite inputs; NaNs and infinities are outside the input domain.
/// Subnormal values may be flushed to zero. The sign of a zero result is unspecified.
///
/// Requires a positive `WORKGROUP_SIZE` matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in workgroup-uniform control flow and in the same order,
/// passing their entry-point `WorkgroupContext` unchanged as `ctx`.
/// With the WESL `subgroups` feature, reduces within each subgroup first, then
/// combines `ctx.num_subgroups` partials. Requires subgroup operations and IDs;
/// the current Naga toolchain supports this path only for 1D workgroups.
/// No fixed subgroup size, divisibility, or subgroup-size override is required.
/// Without that feature, uses a workgroup tree for any dimensional shape.
///
/// Inactive logical lanes must participate with `-3.4028234663852886e38f`.
///
/// Device limits must cover the workgroup scratch this function uses plus your
/// own workgroup allocations. Internal workgroup barriers synchronize scratch reads
/// and writes. Every scratch-using path ends with a barrier for sequential reuse;
/// Callers must not rely on `scratch_1a` contents surviving; other banks are preserved.
/// Size one returns the input unchanged without arithmetic or scratch access.
///
/// @family reduce_max
/// @variant type=f32
/// @scratch 1a
public fn reduce_max_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;
    // Preserve single-invocation values without floating-point arithmetic.
    // This path uses no scratch and needs no barrier.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    @if(subgroups) {
        let partial = subgroupMax(value);
        // One writer per subgroup; no assumption about local lane mapping.
        // Naga 30 has no `subgroupElect`; elect the lane whose unique workgroup
        // index is broadcast from the subgroup's first active invocation.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }
    workgroupBarrier();

    @if(subgroups)
    var remaining_count = ctx.num_subgroups;
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when `remaining_count` is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<f32>(scratch_1a[lane]);
            let upper = bitcast<f32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(max(lower, upper));
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = bitcast<f32>(scratch_1a[0]);
    // Every lane reads the result before any later collective reuses `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Reduction returning the max to every lane.
/// Workgroup collective; compute stage only.
///
/// Compares integers exactly across the full input range.
///
/// Requires a positive `WORKGROUP_SIZE` matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in workgroup-uniform control flow and in the same order,
/// passing their entry-point `WorkgroupContext` unchanged as `ctx`.
/// With the WESL `subgroups` feature, reduces within each subgroup first, then
/// combines `ctx.num_subgroups` partials. Requires subgroup operations and IDs;
/// the current Naga toolchain supports this path only for 1D workgroups.
/// No fixed subgroup size, divisibility, or subgroup-size override is required.
/// Without that feature, uses a workgroup tree for any dimensional shape.
///
/// Inactive logical lanes must participate with `(-2147483647i - 1i)`.
///
/// Device limits must cover the workgroup scratch this function uses plus your
/// own workgroup allocations. Internal workgroup barriers synchronize scratch reads
/// and writes. Every scratch-using path ends with a barrier for sequential reuse;
/// Callers must not rely on `scratch_1a` contents surviving; other banks are preserved.
/// Size one returns the input unchanged without arithmetic or scratch access.
///
/// @family reduce_max
/// @variant type=i32
/// @scratch 1a
public fn reduce_max_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;
    // Preserve single-invocation values without floating-point arithmetic.
    // This path uses no scratch and needs no barrier.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    @if(subgroups) {
        let partial = subgroupMax(value);
        // One writer per subgroup; no assumption about local lane mapping.
        // Naga 30 has no `subgroupElect`; elect the lane whose unique workgroup
        // index is broadcast from the subgroup's first active invocation.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }
    workgroupBarrier();

    @if(subgroups)
    var remaining_count = ctx.num_subgroups;
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when `remaining_count` is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<i32>(scratch_1a[lane]);
            let upper = bitcast<i32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(max(lower, upper));
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = bitcast<i32>(scratch_1a[0]);
    // Every lane reads the result before any later collective reuses `scratch_1a`.
    workgroupBarrier();
    return result;
}

/// Reduction returning the max to every lane.
/// Workgroup collective; compute stage only.
///
/// Compares integers exactly across the full input range.
///
/// Requires a positive `WORKGROUP_SIZE` matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in workgroup-uniform control flow and in the same order,
/// passing their entry-point `WorkgroupContext` unchanged as `ctx`.
/// With the WESL `subgroups` feature, reduces within each subgroup first, then
/// combines `ctx.num_subgroups` partials. Requires subgroup operations and IDs;
/// the current Naga toolchain supports this path only for 1D workgroups.
/// No fixed subgroup size, divisibility, or subgroup-size override is required.
/// Without that feature, uses a workgroup tree for any dimensional shape.
///
/// Inactive logical lanes must participate with `0u`.
///
/// Device limits must cover the workgroup scratch this function uses plus your
/// own workgroup allocations. Internal workgroup barriers synchronize scratch reads
/// and writes. Every scratch-using path ends with a barrier for sequential reuse;
/// Callers must not rely on `scratch_1a` contents surviving; other banks are preserved.
/// Size one returns the input unchanged without arithmetic or scratch access.
///
/// @family reduce_max
/// @variant type=u32
/// @scratch 1a
public fn reduce_max_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;
    // Preserve single-invocation values without floating-point arithmetic.
    // This path uses no scratch and needs no barrier.
    if WORKGROUP_SIZE == 1u {
        return value;
    }

    @if(subgroups) {
        let partial = subgroupMax(value);
        // One writer per subgroup; no assumption about local lane mapping.
        // Naga 30 has no `subgroupElect`; elect the lane whose unique workgroup
        // index is broadcast from the subgroup's first active invocation.
        let leader = subgroupBroadcastFirst(lane);
        if lane == leader {
            scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
        }
    }
    @if(!subgroups) {
        scratch_1a[lane] = bitcast<u32>(value);
    }
    workgroupBarrier();

    @if(subgroups)
    var remaining_count = ctx.num_subgroups;
    @if(!subgroups)
    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when `remaining_count` is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            let lower = bitcast<u32>(scratch_1a[lane]);
            let upper = bitcast<u32>(scratch_1a[lane + remaining]);
            scratch_1a[lane] = bitcast<u32>(max(lower, upper));
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = bitcast<u32>(scratch_1a[0]);
    // Every lane reads the result before any later collective reuses `scratch_1a`.
    workgroupBarrier();
    return result;
}
