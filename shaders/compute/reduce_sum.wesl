// Generated from src/shaders/compute/reduce_sum.wesl.j2. Do not edit.


var<workgroup> scratch_sum_f32_32:
    array<f32, 32>;

// Tree reduction returning the sum to every lane.
// Floating-point sums are order-dependent and can overflow or lose precision.
// Requires exactly 32 invocations, all calling in uniform control flow.
// lane must be the unique local_invocation_index in [0, 32).
// Inactive logical lanes must participate with 0.0.
// Uses 128 bytes of workgroup scratch.
// The final barrier allows sequential reuse; overlapping calls are unsupported.
//
// Type: f32
// Workgroup size: 32
public fn reduce_sum_f32_32(
    value: f32, lane: u32
) -> f32 {
    scratch_sum_f32_32[lane] = value;
    workgroupBarrier();

    var stride = 16u;
    while stride > 0u {
        if lane < stride {
            scratch_sum_f32_32[lane] +=
                scratch_sum_f32_32[lane + stride];
        }
        workgroupBarrier();
        stride /= 2u;
    }

    let result = scratch_sum_f32_32[0];
    workgroupBarrier();
    return result;
}

var<workgroup> scratch_sum_f32_64:
    array<f32, 64>;

// Tree reduction returning the sum to every lane.
// Floating-point sums are order-dependent and can overflow or lose precision.
// Requires exactly 64 invocations, all calling in uniform control flow.
// lane must be the unique local_invocation_index in [0, 64).
// Inactive logical lanes must participate with 0.0.
// Uses 256 bytes of workgroup scratch.
// The final barrier allows sequential reuse; overlapping calls are unsupported.
//
// Type: f32
// Workgroup size: 64
public fn reduce_sum_f32_64(
    value: f32, lane: u32
) -> f32 {
    scratch_sum_f32_64[lane] = value;
    workgroupBarrier();

    var stride = 32u;
    while stride > 0u {
        if lane < stride {
            scratch_sum_f32_64[lane] +=
                scratch_sum_f32_64[lane + stride];
        }
        workgroupBarrier();
        stride /= 2u;
    }

    let result = scratch_sum_f32_64[0];
    workgroupBarrier();
    return result;
}

var<workgroup> scratch_sum_f32_128:
    array<f32, 128>;

// Tree reduction returning the sum to every lane.
// Floating-point sums are order-dependent and can overflow or lose precision.
// Requires exactly 128 invocations, all calling in uniform control flow.
// lane must be the unique local_invocation_index in [0, 128).
// Inactive logical lanes must participate with 0.0.
// Uses 512 bytes of workgroup scratch.
// The final barrier allows sequential reuse; overlapping calls are unsupported.
//
// Type: f32
// Workgroup size: 128
public fn reduce_sum_f32_128(
    value: f32, lane: u32
) -> f32 {
    scratch_sum_f32_128[lane] = value;
    workgroupBarrier();

    var stride = 64u;
    while stride > 0u {
        if lane < stride {
            scratch_sum_f32_128[lane] +=
                scratch_sum_f32_128[lane + stride];
        }
        workgroupBarrier();
        stride /= 2u;
    }

    let result = scratch_sum_f32_128[0];
    workgroupBarrier();
    return result;
}

var<workgroup> scratch_sum_f32_256:
    array<f32, 256>;

// Tree reduction returning the sum to every lane.
// Floating-point sums are order-dependent and can overflow or lose precision.
// Requires exactly 256 invocations, all calling in uniform control flow.
// lane must be the unique local_invocation_index in [0, 256).
// Inactive logical lanes must participate with 0.0.
// Uses 1024 bytes of workgroup scratch.
// The final barrier allows sequential reuse; overlapping calls are unsupported.
//
// Type: f32
// Workgroup size: 256
public fn reduce_sum_f32_256(
    value: f32, lane: u32
) -> f32 {
    scratch_sum_f32_256[lane] = value;
    workgroupBarrier();

    var stride = 128u;
    while stride > 0u {
        if lane < stride {
            scratch_sum_f32_256[lane] +=
                scratch_sum_f32_256[lane + stride];
        }
        workgroupBarrier();
        stride /= 2u;
    }

    let result = scratch_sum_f32_256[0];
    workgroupBarrier();
    return result;
}



var<workgroup> scratch_sum_i32_32:
    array<i32, 32>;

// Tree reduction returning the sum to every lane.
// Integer sums wrap modulo 2^32.
// Requires exactly 32 invocations, all calling in uniform control flow.
// lane must be the unique local_invocation_index in [0, 32).
// Inactive logical lanes must participate with 0i.
// Uses 128 bytes of workgroup scratch.
// The final barrier allows sequential reuse; overlapping calls are unsupported.
//
// Type: i32
// Workgroup size: 32
public fn reduce_sum_i32_32(
    value: i32, lane: u32
) -> i32 {
    scratch_sum_i32_32[lane] = value;
    workgroupBarrier();

    var stride = 16u;
    while stride > 0u {
        if lane < stride {
            scratch_sum_i32_32[lane] +=
                scratch_sum_i32_32[lane + stride];
        }
        workgroupBarrier();
        stride /= 2u;
    }

    let result = scratch_sum_i32_32[0];
    workgroupBarrier();
    return result;
}

var<workgroup> scratch_sum_i32_64:
    array<i32, 64>;

// Tree reduction returning the sum to every lane.
// Integer sums wrap modulo 2^32.
// Requires exactly 64 invocations, all calling in uniform control flow.
// lane must be the unique local_invocation_index in [0, 64).
// Inactive logical lanes must participate with 0i.
// Uses 256 bytes of workgroup scratch.
// The final barrier allows sequential reuse; overlapping calls are unsupported.
//
// Type: i32
// Workgroup size: 64
public fn reduce_sum_i32_64(
    value: i32, lane: u32
) -> i32 {
    scratch_sum_i32_64[lane] = value;
    workgroupBarrier();

    var stride = 32u;
    while stride > 0u {
        if lane < stride {
            scratch_sum_i32_64[lane] +=
                scratch_sum_i32_64[lane + stride];
        }
        workgroupBarrier();
        stride /= 2u;
    }

    let result = scratch_sum_i32_64[0];
    workgroupBarrier();
    return result;
}

var<workgroup> scratch_sum_i32_128:
    array<i32, 128>;

// Tree reduction returning the sum to every lane.
// Integer sums wrap modulo 2^32.
// Requires exactly 128 invocations, all calling in uniform control flow.
// lane must be the unique local_invocation_index in [0, 128).
// Inactive logical lanes must participate with 0i.
// Uses 512 bytes of workgroup scratch.
// The final barrier allows sequential reuse; overlapping calls are unsupported.
//
// Type: i32
// Workgroup size: 128
public fn reduce_sum_i32_128(
    value: i32, lane: u32
) -> i32 {
    scratch_sum_i32_128[lane] = value;
    workgroupBarrier();

    var stride = 64u;
    while stride > 0u {
        if lane < stride {
            scratch_sum_i32_128[lane] +=
                scratch_sum_i32_128[lane + stride];
        }
        workgroupBarrier();
        stride /= 2u;
    }

    let result = scratch_sum_i32_128[0];
    workgroupBarrier();
    return result;
}

var<workgroup> scratch_sum_i32_256:
    array<i32, 256>;

// Tree reduction returning the sum to every lane.
// Integer sums wrap modulo 2^32.
// Requires exactly 256 invocations, all calling in uniform control flow.
// lane must be the unique local_invocation_index in [0, 256).
// Inactive logical lanes must participate with 0i.
// Uses 1024 bytes of workgroup scratch.
// The final barrier allows sequential reuse; overlapping calls are unsupported.
//
// Type: i32
// Workgroup size: 256
public fn reduce_sum_i32_256(
    value: i32, lane: u32
) -> i32 {
    scratch_sum_i32_256[lane] = value;
    workgroupBarrier();

    var stride = 128u;
    while stride > 0u {
        if lane < stride {
            scratch_sum_i32_256[lane] +=
                scratch_sum_i32_256[lane + stride];
        }
        workgroupBarrier();
        stride /= 2u;
    }

    let result = scratch_sum_i32_256[0];
    workgroupBarrier();
    return result;
}



var<workgroup> scratch_sum_u32_32:
    array<u32, 32>;

// Tree reduction returning the sum to every lane.
// Integer sums wrap modulo 2^32.
// Requires exactly 32 invocations, all calling in uniform control flow.
// lane must be the unique local_invocation_index in [0, 32).
// Inactive logical lanes must participate with 0u.
// Uses 128 bytes of workgroup scratch.
// The final barrier allows sequential reuse; overlapping calls are unsupported.
//
// Type: u32
// Workgroup size: 32
public fn reduce_sum_u32_32(
    value: u32, lane: u32
) -> u32 {
    scratch_sum_u32_32[lane] = value;
    workgroupBarrier();

    var stride = 16u;
    while stride > 0u {
        if lane < stride {
            scratch_sum_u32_32[lane] +=
                scratch_sum_u32_32[lane + stride];
        }
        workgroupBarrier();
        stride /= 2u;
    }

    let result = scratch_sum_u32_32[0];
    workgroupBarrier();
    return result;
}

var<workgroup> scratch_sum_u32_64:
    array<u32, 64>;

// Tree reduction returning the sum to every lane.
// Integer sums wrap modulo 2^32.
// Requires exactly 64 invocations, all calling in uniform control flow.
// lane must be the unique local_invocation_index in [0, 64).
// Inactive logical lanes must participate with 0u.
// Uses 256 bytes of workgroup scratch.
// The final barrier allows sequential reuse; overlapping calls are unsupported.
//
// Type: u32
// Workgroup size: 64
public fn reduce_sum_u32_64(
    value: u32, lane: u32
) -> u32 {
    scratch_sum_u32_64[lane] = value;
    workgroupBarrier();

    var stride = 32u;
    while stride > 0u {
        if lane < stride {
            scratch_sum_u32_64[lane] +=
                scratch_sum_u32_64[lane + stride];
        }
        workgroupBarrier();
        stride /= 2u;
    }

    let result = scratch_sum_u32_64[0];
    workgroupBarrier();
    return result;
}

var<workgroup> scratch_sum_u32_128:
    array<u32, 128>;

// Tree reduction returning the sum to every lane.
// Integer sums wrap modulo 2^32.
// Requires exactly 128 invocations, all calling in uniform control flow.
// lane must be the unique local_invocation_index in [0, 128).
// Inactive logical lanes must participate with 0u.
// Uses 512 bytes of workgroup scratch.
// The final barrier allows sequential reuse; overlapping calls are unsupported.
//
// Type: u32
// Workgroup size: 128
public fn reduce_sum_u32_128(
    value: u32, lane: u32
) -> u32 {
    scratch_sum_u32_128[lane] = value;
    workgroupBarrier();

    var stride = 64u;
    while stride > 0u {
        if lane < stride {
            scratch_sum_u32_128[lane] +=
                scratch_sum_u32_128[lane + stride];
        }
        workgroupBarrier();
        stride /= 2u;
    }

    let result = scratch_sum_u32_128[0];
    workgroupBarrier();
    return result;
}

var<workgroup> scratch_sum_u32_256:
    array<u32, 256>;

// Tree reduction returning the sum to every lane.
// Integer sums wrap modulo 2^32.
// Requires exactly 256 invocations, all calling in uniform control flow.
// lane must be the unique local_invocation_index in [0, 256).
// Inactive logical lanes must participate with 0u.
// Uses 1024 bytes of workgroup scratch.
// The final barrier allows sequential reuse; overlapping calls are unsupported.
//
// Type: u32
// Workgroup size: 256
public fn reduce_sum_u32_256(
    value: u32, lane: u32
) -> u32 {
    scratch_sum_u32_256[lane] = value;
    workgroupBarrier();

    var stride = 128u;
    while stride > 0u {
        if lane < stride {
            scratch_sum_u32_256[lane] +=
                scratch_sum_u32_256[lane + stride];
        }
        workgroupBarrier();
        stride /= 2u;
    }

    let result = scratch_sum_u32_256[0];
    workgroupBarrier();
    return result;
}
