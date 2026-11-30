// Generated from src/shaders/compute/reduce_sum.wesl.j2. Do not edit.
import fisher::compute_config::{WORKGROUP_SIZE, require_workgroup_config};


var<workgroup> scratch_sum_f32: array<f32, WORKGROUP_SIZE>;

/// Tree reduction returning the sum to every lane.
/// Workgroup collective; compute stage only.
///
/// Requires finite inputs and finite intermediate sums. Floating-point sums
/// are order-dependent and may lose precision; no fixed error bound is promised.
/// Subnormal values may be flushed to zero.
///
/// Requires a positive WORKGROUP_SIZE matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in workgroup-uniform control flow and in the same order,
/// using their local_invocation_index as lane.
///
/// Inactive logical lanes must participate with 0.0.
///
/// Uses 4 * WORKGROUP_SIZE bytes of module-owned workgroup scratch for this type.
/// Device limits must cover all retained types plus other workgroup allocations.
/// Internal workgroup barriers synchronize scratch reads and writes.
/// The final barrier allows sequential reuse; overlapping calls are unsupported.
///
/// @family reduce_sum
/// @variant type=f32
public fn reduce_sum_f32(value: f32, lane: u32) -> f32 {
    require_workgroup_config();
    scratch_sum_f32[lane] = value;
    workgroupBarrier();

    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when remaining_count is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            scratch_sum_f32[lane] += scratch_sum_f32[lane + remaining];
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = scratch_sum_f32[0];
    workgroupBarrier();
    return result;
}

var<workgroup> scratch_sum_i32: array<i32, WORKGROUP_SIZE>;

/// Tree reduction returning the sum to every lane.
/// Workgroup collective; compute stage only.
///
/// Integer sums wrap modulo 2^32.
///
/// Requires a positive WORKGROUP_SIZE matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in workgroup-uniform control flow and in the same order,
/// using their local_invocation_index as lane.
///
/// Inactive logical lanes must participate with 0i.
///
/// Uses 4 * WORKGROUP_SIZE bytes of module-owned workgroup scratch for this type.
/// Device limits must cover all retained types plus other workgroup allocations.
/// Internal workgroup barriers synchronize scratch reads and writes.
/// The final barrier allows sequential reuse; overlapping calls are unsupported.
///
/// @family reduce_sum
/// @variant type=i32
public fn reduce_sum_i32(value: i32, lane: u32) -> i32 {
    require_workgroup_config();
    scratch_sum_i32[lane] = value;
    workgroupBarrier();

    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when remaining_count is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            scratch_sum_i32[lane] += scratch_sum_i32[lane + remaining];
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = scratch_sum_i32[0];
    workgroupBarrier();
    return result;
}

var<workgroup> scratch_sum_u32: array<u32, WORKGROUP_SIZE>;

/// Tree reduction returning the sum to every lane.
/// Workgroup collective; compute stage only.
///
/// Integer sums wrap modulo 2^32.
///
/// Requires a positive WORKGROUP_SIZE matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in workgroup-uniform control flow and in the same order,
/// using their local_invocation_index as lane.
///
/// Inactive logical lanes must participate with 0u.
///
/// Uses 4 * WORKGROUP_SIZE bytes of module-owned workgroup scratch for this type.
/// Device limits must cover all retained types plus other workgroup allocations.
/// Internal workgroup barriers synchronize scratch reads and writes.
/// The final barrier allows sequential reuse; overlapping calls are unsupported.
///
/// @family reduce_sum
/// @variant type=u32
public fn reduce_sum_u32(value: u32, lane: u32) -> u32 {
    require_workgroup_config();
    scratch_sum_u32[lane] = value;
    workgroupBarrier();

    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when remaining_count is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            scratch_sum_u32[lane] += scratch_sum_u32[lane + remaining];
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = scratch_sum_u32[0];
    workgroupBarrier();
    return result;
}
