// Compile every scalar/size variant and sequential scratch reuse.
// Runtime results are not checked until the GPU harness is implemented.

import fisher::compute::reduce::reduce_sum_f32_32;
import fisher::compute::reduce::reduce_sum_i32_32;
import fisher::compute::reduce::reduce_sum_u32_32;
import fisher::compute::reduce::reduce_sum_f32_64;
import fisher::compute::reduce::reduce_sum_i32_64;
import fisher::compute::reduce::reduce_sum_u32_64;
import fisher::compute::reduce::reduce_sum_f32_128;
import fisher::compute::reduce::reduce_sum_i32_128;
import fisher::compute::reduce::reduce_sum_u32_128;
import fisher::compute::reduce::reduce_sum_f32_256;
import fisher::compute::reduce::reduce_sum_i32_256;
import fisher::compute::reduce::reduce_sum_u32_256;

@group(0) @binding(0) var<storage, read_write> results_f32: array<f32>;

@group(0) @binding(1) var<storage, read_write> results_i32: array<i32>;

@group(0) @binding(2) var<storage, read_write> results_u32: array<u32>;

@compute @workgroup_size(32)
fn sum_32(@builtin(local_invocation_index) lane: u32) {
    let first_f32 = reduce_sum_f32_32(select(0.0, 1.0, lane < 29u), lane);
    let second_f32 = reduce_sum_f32_32(first_f32, lane);
    let first_i32 = reduce_sum_i32_32(select(0i, 1i, lane < 29u), lane);
    let second_i32 = reduce_sum_i32_32(first_i32, lane);
    let first_u32 = reduce_sum_u32_32(select(0u, 1u, lane < 29u), lane);
    let second_u32 = reduce_sum_u32_32(first_u32, lane);
    if lane == 0u {
        results_f32[0] = first_f32;
        results_f32[1] = second_f32;
        results_i32[0] = first_i32;
        results_i32[1] = second_i32;
        results_u32[0] = first_u32;
        results_u32[1] = second_u32;
    }
}

@compute @workgroup_size(64)
fn sum_64(@builtin(local_invocation_index) lane: u32) {
    let first_f32 = reduce_sum_f32_64(select(0.0, 1.0, lane < 61u), lane);
    let second_f32 = reduce_sum_f32_64(first_f32, lane);
    let first_i32 = reduce_sum_i32_64(select(0i, 1i, lane < 61u), lane);
    let second_i32 = reduce_sum_i32_64(first_i32, lane);
    let first_u32 = reduce_sum_u32_64(select(0u, 1u, lane < 61u), lane);
    let second_u32 = reduce_sum_u32_64(first_u32, lane);
    if lane == 0u {
        results_f32[2] = first_f32;
        results_f32[3] = second_f32;
        results_i32[2] = first_i32;
        results_i32[3] = second_i32;
        results_u32[2] = first_u32;
        results_u32[3] = second_u32;
    }
}

@compute @workgroup_size(128)
fn sum_128(@builtin(local_invocation_index) lane: u32) {
    let first_f32 = reduce_sum_f32_128(select(0.0, 1.0, lane < 125u), lane);
    let second_f32 = reduce_sum_f32_128(first_f32, lane);
    let first_i32 = reduce_sum_i32_128(select(0i, 1i, lane < 125u), lane);
    let second_i32 = reduce_sum_i32_128(first_i32, lane);
    let first_u32 = reduce_sum_u32_128(select(0u, 1u, lane < 125u), lane);
    let second_u32 = reduce_sum_u32_128(first_u32, lane);
    if lane == 0u {
        results_f32[4] = first_f32;
        results_f32[5] = second_f32;
        results_i32[4] = first_i32;
        results_i32[5] = second_i32;
        results_u32[4] = first_u32;
        results_u32[5] = second_u32;
    }
}

@compute @workgroup_size(256)
fn sum_256(@builtin(local_invocation_index) lane: u32) {
    let first_f32 = reduce_sum_f32_256(select(0.0, 1.0, lane < 253u), lane);
    let second_f32 = reduce_sum_f32_256(first_f32, lane);
    let first_i32 = reduce_sum_i32_256(select(0i, 1i, lane < 253u), lane);
    let second_i32 = reduce_sum_i32_256(first_i32, lane);
    let first_u32 = reduce_sum_u32_256(select(0u, 1u, lane < 253u), lane);
    let second_u32 = reduce_sum_u32_256(first_u32, lane);
    if lane == 0u {
        results_f32[6] = first_f32;
        results_f32[7] = second_f32;
        results_i32[6] = first_i32;
        results_i32[7] = second_i32;
        results_u32[6] = first_u32;
        results_u32[7] = second_u32;
    }
}
