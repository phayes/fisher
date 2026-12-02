// Generated from src/shaders/collectives/reduce.wesl.j2. Do not edit.
//! Combine one number from each invocation (lane) in a workgroup into one result.
//!
//! Sum, product, minimum, and maximum support `f32`, `i32`, and `u32`; bitwise
//! AND, OR, and XOR support `i32` and `u32`. Every lane receives the same
//! result, and WGSL's uniformity analysis accepts it as workgroup-uniform. Use it
//! to control branches or loops that call more collectives, which require all
//! lanes to participate together.

import nibe::workgroup::{WORKGROUP_SIZE, WorkgroupContext, require_workgroup_config};
import nibe::collectives::scratch::scratch_1a;

// In workgroups of up to 128 lanes, lane `0` stores the subgroup count here for
// a workgroup-uniform read.
@if(subgroups)
var<workgroup> subgroup_count: u32;

// In larger workgroups, lane `0` stores the result bits here for a
// workgroup-uniform read.
@if(subgroups)
var<workgroup> subgroup_result: u32;

/// Returns the sum of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass `0.0` from lanes with no data to contribute; they must still call.
///
/// Requires finite intermediate sums.
/// Floating-point results are order-dependent and may lose precision;
/// no fixed error bound is promised.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// The `subgroups` feature changes the order in which values are combined, so the
/// result may differ between settings.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_sum
/// @variant type=f32
/// @scratch 1a
public fn reduce_sum_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupAdd(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = 0.0;
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<f32>(scratch_1a[slot]);
                upper = lower + upper;
            }
            let total = subgroupAdd(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<f32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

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
/// - pass `0i` from lanes with no data to contribute; they must still call.
///
/// Integer sums wrap modulo 2^32.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_sum
/// @variant type=i32
/// @scratch 1a
public fn reduce_sum_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupAdd(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = 0i;
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<i32>(scratch_1a[slot]);
                upper = lower + upper;
            }
            let total = subgroupAdd(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<i32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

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
/// - pass `0u` from lanes with no data to contribute; they must still call.
///
/// Integer sums wrap modulo 2^32.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_sum
/// @variant type=u32
/// @scratch 1a
public fn reduce_sum_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupAdd(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = 0u;
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<u32>(scratch_1a[slot]);
                upper = lower + upper;
            }
            let total = subgroupAdd(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<u32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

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
/// - pass `1.0` from lanes with no data to contribute; they must still call.
///
/// Requires finite intermediate products.
/// Floating-point results are order-dependent and may lose precision;
/// no fixed error bound is promised.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// The `subgroups` feature changes the order in which values are combined, so the
/// result may differ between settings.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_product
/// @variant type=f32
/// @scratch 1a
public fn reduce_product_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupMul(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = 1.0;
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<f32>(scratch_1a[slot]);
                upper = lower * upper;
            }
            let total = subgroupMul(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<f32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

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
/// - pass `1i` from lanes with no data to contribute; they must still call.
///
/// Integer products wrap modulo 2^32.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_product
/// @variant type=i32
/// @scratch 1a
public fn reduce_product_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupMul(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = 1i;
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<i32>(scratch_1a[slot]);
                upper = lower * upper;
            }
            let total = subgroupMul(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<i32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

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
/// - pass `1u` from lanes with no data to contribute; they must still call.
///
/// Integer products wrap modulo 2^32.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_product
/// @variant type=u32
/// @scratch 1a
public fn reduce_product_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupMul(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = 1u;
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<u32>(scratch_1a[slot]);
                upper = lower * upper;
            }
            let total = subgroupMul(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<u32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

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
/// - pass `bitcast<f32>(0x7f7fffffu)` from lanes with no data to contribute; they must still call.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_min
/// @variant type=f32
/// @scratch 1a
public fn reduce_min_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupMin(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = bitcast<f32>(0x7f7fffffu);
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<f32>(scratch_1a[slot]);
                upper = min(lower, upper);
            }
            let total = subgroupMin(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<f32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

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
/// - pass `2147483647i` from lanes with no data to contribute; they must still call.
///
/// Compares integers exactly across the full input range.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_min
/// @variant type=i32
/// @scratch 1a
public fn reduce_min_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupMin(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = 2147483647i;
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<i32>(scratch_1a[slot]);
                upper = min(lower, upper);
            }
            let total = subgroupMin(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<i32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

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
/// - pass `4294967295u` from lanes with no data to contribute; they must still call.
///
/// Compares integers exactly across the full input range.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_min
/// @variant type=u32
/// @scratch 1a
public fn reduce_min_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupMin(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = 4294967295u;
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<u32>(scratch_1a[slot]);
                upper = min(lower, upper);
            }
            let total = subgroupMin(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<u32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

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
/// - pass `-bitcast<f32>(0x7f7fffffu)` from lanes with no data to contribute; they must still call.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_max
/// @variant type=f32
/// @scratch 1a
public fn reduce_max_f32(value: f32, ctx: WorkgroupContext) -> f32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupMax(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = -bitcast<f32>(0x7f7fffffu);
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<f32>(scratch_1a[slot]);
                upper = max(lower, upper);
            }
            let total = subgroupMax(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<f32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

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
/// - pass `(-2147483647i - 1i)` from lanes with no data to contribute; they must still call.
///
/// Compares integers exactly across the full input range.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_max
/// @variant type=i32
/// @scratch 1a
public fn reduce_max_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupMax(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = (-2147483647i - 1i);
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<i32>(scratch_1a[slot]);
                upper = max(lower, upper);
            }
            let total = subgroupMax(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<i32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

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
/// - pass `0u` from lanes with no data to contribute; they must still call.
///
/// Compares integers exactly across the full input range.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_max
/// @variant type=u32
/// @scratch 1a
public fn reduce_max_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupMax(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = 0u;
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<u32>(scratch_1a[slot]);
                upper = max(lower, upper);
            }
            let total = subgroupMax(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<u32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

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

/// Returns the bitwise AND of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass `-1i` from lanes with no data to contribute; they must still call.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_and
/// @variant type=i32
/// @scratch 1a
public fn reduce_and_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupAnd(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = -1i;
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<i32>(scratch_1a[slot]);
                upper = lower & upper;
            }
            let total = subgroupAnd(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<i32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupAnd(value);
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
            scratch_1a[lane] = bitcast<u32>(lower & upper);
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

/// Returns the bitwise AND of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass `0xffffffffu` from lanes with no data to contribute; they must still call.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_and
/// @variant type=u32
/// @scratch 1a
public fn reduce_and_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupAnd(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = 0xffffffffu;
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<u32>(scratch_1a[slot]);
                upper = lower & upper;
            }
            let total = subgroupAnd(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<u32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupAnd(value);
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
            scratch_1a[lane] = bitcast<u32>(lower & upper);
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

/// Returns the bitwise OR of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass `0i` from lanes with no data to contribute; they must still call.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_or
/// @variant type=i32
/// @scratch 1a
public fn reduce_or_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupOr(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = 0i;
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<i32>(scratch_1a[slot]);
                upper = lower | upper;
            }
            let total = subgroupOr(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<i32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupOr(value);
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
            scratch_1a[lane] = bitcast<u32>(lower | upper);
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

/// Returns the bitwise OR of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass `0u` from lanes with no data to contribute; they must still call.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_or
/// @variant type=u32
/// @scratch 1a
public fn reduce_or_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupOr(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = 0u;
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<u32>(scratch_1a[slot]);
                upper = lower | upper;
            }
            let total = subgroupOr(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<u32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupOr(value);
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
            scratch_1a[lane] = bitcast<u32>(lower | upper);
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

/// Returns the bitwise XOR of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass `0i` from lanes with no data to contribute; they must still call.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_xor
/// @variant type=i32
/// @scratch 1a
public fn reduce_xor_i32(value: i32, ctx: WorkgroupContext) -> i32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupXor(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = 0i;
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<i32>(scratch_1a[slot]);
                upper = lower ^ upper;
            }
            let total = subgroupXor(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<i32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupXor(value);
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
            scratch_1a[lane] = bitcast<u32>(lower ^ upper);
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

/// Returns the bitwise XOR of all lanes' `value` contributions to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass `0u` from lanes with no data to contribute; they must still call.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @family reduce_xor
/// @variant type=u32
/// @scratch 1a
public fn reduce_xor_u32(value: u32, ctx: WorkgroupContext) -> u32 {
    require_workgroup_config();
    let lane = ctx.index;

    // In large workgroups, every subgroup combines all the partials itself
    // instead of halving them over several barrier rounds. On Apple M1 Max, with
    // 32-lane subgroups, this was faster from 256 lanes up and slower up to 128.
    // `WORKGROUP_SIZE` is fixed at pipeline creation, so each pipeline compiles
    // only one of the two stages.
    @if(subgroups) {
        if WORKGROUP_SIZE > 128u {
            let partial = subgroupXor(value);
            // `rank` is this lane's position among its subgroup's active lanes,
            // and `lanes` their number. Rank `0` writes the partial; this assumes
            // nothing about how lanes map to subgroups.
            let rank = subgroupExclusiveAdd(1u);
            let lanes = subgroupAdd(1u);
            if rank == 0u {
                scratch_1a[ctx.subgroup_id] = bitcast<u32>(partial);
            }
            // Every partial is stored before any lane reads them.
            workgroupBarrier();

            // Each lane combines every `lanes`-th partial, then its subgroup
            // combines its lanes, so every subgroup holds the full result.
            var upper = 0u;
            for(var slot = rank; slot < ctx.num_subgroups; slot += lanes) {
                let lower = bitcast<u32>(scratch_1a[slot]);
                upper = lower ^ upper;
            }
            let total = subgroupXor(upper);

            // The result is the same everywhere but not workgroup-uniform to
            // WGSL's analysis; publish it through a workgroup variable. The
            // previous call's readers finished before its release barrier.
            if lane == 0u {
                subgroup_result = bitcast<u32>(total);
            }
            let published = bitcast<u32>(workgroupUniformLoad(&subgroup_result));
            // Let every lane finish reading before another collective overwrites
            // `scratch_1a` or another reduction overwrites the result.
            workgroupBarrier();
            return published;
        }
    }

    // Store one contribution per subgroup, or per lane without `subgroups`.
    @if(subgroups) {
        let partial = subgroupXor(value);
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
            scratch_1a[lane] = bitcast<u32>(lower ^ upper);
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
