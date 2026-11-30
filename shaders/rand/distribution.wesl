// Generated from src/shaders/rand/distribution.wesl.j2. Do not edit.
//! Turn random bits into random values with a chosen distribution.
//!
//! - `uniform_range`: a value spread evenly between two endpoints.
//! - `normal_pair`: two standard normal (Gaussian) values.
//!
//! Pass well-mixed bits, such as a hash from `fisher::hash::integer`, not raw counters
//! or coordinates. To draw from a `Pcg32` generator instead, use
//! `pcg32_next_range_f32` and `pcg32_next_normal_pair_vec2f` in `fisher::rand::pcg`.
//! For a value in [0, 1), use `fisher::hash::float::hash_to_unit`.

import fisher::hash::float::{
    hash_to_unit_f32,
    hash_to_unit_vec2f,
    hash_to_unit_vec3f,
    hash_to_unit_vec4f
};

// The largest `f32` below pi, about 3.14159250 (bits `0x40490fda`). Scaling by
// this value keeps angles in [-pi, pi], where WGSL bounds `cos` and `sin` error.
const below_pi: f32 = 3.1415925025939941;

/// Returns a value chosen by `bits`, spread evenly from `low` to `high`.
/// Vectors use each component's own bits and endpoints.
///
/// Requires, per component:
///
/// - `low <= high`.
/// - `low`, `high` and `high - low` are finite.
///
/// Results:
///
/// - The result is never below `low` or above `high`.
/// - Bits whose top 24 bits are zero give exactly `low`.
/// - Rounding can return `high` itself; for example, all-ones bits with `low = 1.0`
///   and `high = 2.0` can give `2.0`. To exclude `high`, use
///   `select(result, low, result == high)` or draw again.
/// - Samples start from 2^24 evenly spaced positions in the range. After rounding to
///   `f32`, the results need not be equally likely or evenly spaced, particularly in
///   narrow ranges, and in wide ranges many `f32` values never occur.
/// - A subnormal endpoint (nonzero, smaller in magnitude than 2^-126) may be treated
///   as zero, and the guarantees above then apply to zero: a subnormal `low` can give
///   `0.0`. A zero result may have either sign.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family uniform_range
/// @variant type=f32
@must_use public fn uniform_range_f32(bits: u32, low: f32, high: f32) -> f32 {
    let unit = hash_to_unit_f32(bits);
    // Clamp to the endpoints because rounding in the subtraction, multiplication
    // or addition can put the result slightly outside the requested range.
    return clamp(low + (high - low) * unit, low, high);
}

/// Returns a value chosen by `bits`, spread evenly from `low` to `high`.
/// Vectors use each component's own bits and endpoints.
///
/// Requires, per component:
///
/// - `low <= high`.
/// - `low`, `high` and `high - low` are finite.
///
/// Results:
///
/// - The result is never below `low` or above `high`.
/// - Bits whose top 24 bits are zero give exactly `low`.
/// - Rounding can return `high` itself; for example, all-ones bits with `low = 1.0`
///   and `high = 2.0` can give `2.0`. To exclude `high`, use
///   `select(result, low, result == high)` or draw again.
/// - Samples start from 2^24 evenly spaced positions in the range. After rounding to
///   `f32`, the results need not be equally likely or evenly spaced, particularly in
///   narrow ranges, and in wide ranges many `f32` values never occur.
/// - A subnormal endpoint (nonzero, smaller in magnitude than 2^-126) may be treated
///   as zero, and the guarantees above then apply to zero: a subnormal `low` can give
///   `0.0`. A zero result may have either sign.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family uniform_range
/// @variant type=vec2f
@must_use public fn uniform_range_vec2f(bits: vec2u, low: vec2f, high: vec2f) -> vec2f {
    let unit = hash_to_unit_vec2f(bits);
    // Clamp to the endpoints because rounding in the subtraction, multiplication
    // or addition can put the result slightly outside the requested range.
    return clamp(low + (high - low) * unit, low, high);
}

/// Returns a value chosen by `bits`, spread evenly from `low` to `high`.
/// Vectors use each component's own bits and endpoints.
///
/// Requires, per component:
///
/// - `low <= high`.
/// - `low`, `high` and `high - low` are finite.
///
/// Results:
///
/// - The result is never below `low` or above `high`.
/// - Bits whose top 24 bits are zero give exactly `low`.
/// - Rounding can return `high` itself; for example, all-ones bits with `low = 1.0`
///   and `high = 2.0` can give `2.0`. To exclude `high`, use
///   `select(result, low, result == high)` or draw again.
/// - Samples start from 2^24 evenly spaced positions in the range. After rounding to
///   `f32`, the results need not be equally likely or evenly spaced, particularly in
///   narrow ranges, and in wide ranges many `f32` values never occur.
/// - A subnormal endpoint (nonzero, smaller in magnitude than 2^-126) may be treated
///   as zero, and the guarantees above then apply to zero: a subnormal `low` can give
///   `0.0`. A zero result may have either sign.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family uniform_range
/// @variant type=vec3f
@must_use public fn uniform_range_vec3f(bits: vec3u, low: vec3f, high: vec3f) -> vec3f {
    let unit = hash_to_unit_vec3f(bits);
    // Clamp to the endpoints because rounding in the subtraction, multiplication
    // or addition can put the result slightly outside the requested range.
    return clamp(low + (high - low) * unit, low, high);
}

/// Returns a value chosen by `bits`, spread evenly from `low` to `high`.
/// Vectors use each component's own bits and endpoints.
///
/// Requires, per component:
///
/// - `low <= high`.
/// - `low`, `high` and `high - low` are finite.
///
/// Results:
///
/// - The result is never below `low` or above `high`.
/// - Bits whose top 24 bits are zero give exactly `low`.
/// - Rounding can return `high` itself; for example, all-ones bits with `low = 1.0`
///   and `high = 2.0` can give `2.0`. To exclude `high`, use
///   `select(result, low, result == high)` or draw again.
/// - Samples start from 2^24 evenly spaced positions in the range. After rounding to
///   `f32`, the results need not be equally likely or evenly spaced, particularly in
///   narrow ranges, and in wide ranges many `f32` values never occur.
/// - A subnormal endpoint (nonzero, smaller in magnitude than 2^-126) may be treated
///   as zero, and the guarantees above then apply to zero: a subnormal `low` can give
///   `0.0`. A zero result may have either sign.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family uniform_range
/// @variant type=vec4f
@must_use public fn uniform_range_vec4f(bits: vec4u, low: vec4f, high: vec4f) -> vec4f {
    let unit = hash_to_unit_vec4f(bits);
    // Clamp to the endpoints because rounding in the subtraction, multiplication
    // or addition can put the result slightly outside the requested range.
    return clamp(low + (high - low) * unit, low, high);
}

/// Returns two independent standard normal values (mean `0.0`, standard deviation
/// `1.0`) chosen by the two words of `bits`.
///
/// Accepts every bit pattern.
///
/// - The result is always finite.
/// - Each component is within 0.003 of the exact Box–Muller value for the same bits,
///   when operations are evaluated in source order.
/// - The exact pair's distance from zero is at most `sqrt(48 * ln 2)`, about 5.768,
///   so neither exact component is farther from zero than that; computed components
///   can exceed it only by the error above. A true normal value is farther with
///   probability about 8e-9.
/// - When the top 24 bits of `bits.x` are zero, both components are within about
///   0.001 of zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family normal_pair
/// @variant type=vec2f
@must_use public fn normal_pair_vec2f(bits: vec2u) -> vec2f {
    // These transformations are exact: `u` is in [2^-24, 1] and `angle_unit` is
    // in [-1, 1 - 2^-23]. Both are multiples of 2^-24.
    let unit = hash_to_unit_vec2f(bits);
    let u = 1.0 - unit.x;
    let angle_unit = 2.0 * unit.y - 1.0;

    // Clamp the square root's input to zero if rounding makes `log(1.0)` positive.
    let distance = sqrt(max(-2.0 * log(u), 0.0));
    let angle = below_pi * angle_unit;
    return distance * vec2f(cos(angle), sin(angle));
}
