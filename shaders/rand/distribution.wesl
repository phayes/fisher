// Generated from src/shaders/rand/distribution.wesl.j2. Do not edit.
//! Convert random bits into values in a chosen range or a bell-shaped distribution.
//!
//! These functions keep no generator state. Supply well-mixed `u32` values from a
//! hash in `fisher::hash::integer` or a generator such as `fisher::rand::pcg`.
//! Results depend on the supplied bits, so use hashed or generated bits rather than
//! raw counters or coordinates. The same bits always give the same result.
//!
//! - `uniform_range` spreads values between two endpoints. For values in [0, 1),
//!   use `fisher::hash::float::hash_to_unit` directly.
//! - `normal_pair` produces two independent standard normal (Gaussian) values:
//!   a bell-shaped distribution with mean zero and standard deviation one.
//!   It uses the Box–Muller method to transform two random words into a pair.

import fisher::hash::float::{
    hash_to_unit_f32,
    hash_to_unit_vec2f,
    hash_to_unit_vec3f,
    hash_to_unit_vec4f
};

// The largest `f32` below pi, about 3.14159250 (bits `0x40490fda`). Scaling by
// this value keeps angles in [-pi, pi], where WGSL bounds `cos` and `sin` error.
const below_pi: f32 = 3.1415925025939941;

/// Maps random `bits` to a value between `low` and `high`. Well-mixed bits spread
/// results across the range. Vectors use each component's own bits and endpoints.
///
/// Computes `low + (high - low) * hash_to_unit(bits)` and clamps the rounded result
/// to the range, so it is never below `low` or above `high`. When the top 24 bits of
/// `bits` are zero, the result is exactly `low`.
///
/// Rounding can produce `high` even when the unrounded value is below it. A value
/// within half an `f32` step of `high` can round up to that endpoint, especially
/// when the range contains few `f32` values. For example, with `low = 1.0` and
/// `high = 2.0`, all-ones bits can give `2.0`. Use
/// `select(result, low, result == high)` or reject such results if `high` must be
/// excluded. There are only 2^24 possible positions, evenly spaced across the range,
/// so results are not spread evenly over the range's `f32` values: in a wide range
/// many of them are never returned, and in a narrow one some are returned more often
/// than others.
///
/// Subnormal endpoints (nonzero values smaller in magnitude than 2^-126) may be
/// treated as zero, because WGSL lets an implementation flush them. The range and
/// exact-`low` guarantees above then hold for the endpoints as the implementation
/// treats them: a subnormal `low` can give `0.0` instead of `low`. A zero result may
/// have either sign.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires `low <= high`, with finite `low`, `high` and `high - low` in every
/// component.
///
/// @family uniform_range
/// @variant type=f32
@must_use public fn uniform_range_f32(bits: u32, low: f32, high: f32) -> f32 {
    let unit = hash_to_unit_f32(bits);
    // Clamp to the endpoints because rounding in the subtraction, multiplication
    // or addition can put the result slightly outside the requested range.
    return clamp(low + (high - low) * unit, low, high);
}

/// Maps random `bits` to a value between `low` and `high`. Well-mixed bits spread
/// results across the range. Vectors use each component's own bits and endpoints.
///
/// Computes `low + (high - low) * hash_to_unit(bits)` and clamps the rounded result
/// to the range, so it is never below `low` or above `high`. When the top 24 bits of
/// `bits` are zero, the result is exactly `low`.
///
/// Rounding can produce `high` even when the unrounded value is below it. A value
/// within half an `f32` step of `high` can round up to that endpoint, especially
/// when the range contains few `f32` values. For example, with `low = 1.0` and
/// `high = 2.0`, all-ones bits can give `2.0`. Use
/// `select(result, low, result == high)` or reject such results if `high` must be
/// excluded. There are only 2^24 possible positions, evenly spaced across the range,
/// so results are not spread evenly over the range's `f32` values: in a wide range
/// many of them are never returned, and in a narrow one some are returned more often
/// than others.
///
/// Subnormal endpoints (nonzero values smaller in magnitude than 2^-126) may be
/// treated as zero, because WGSL lets an implementation flush them. The range and
/// exact-`low` guarantees above then hold for the endpoints as the implementation
/// treats them: a subnormal `low` can give `0.0` instead of `low`. A zero result may
/// have either sign.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires `low <= high`, with finite `low`, `high` and `high - low` in every
/// component.
///
/// @family uniform_range
/// @variant type=vec2f
@must_use public fn uniform_range_vec2f(bits: vec2u, low: vec2f, high: vec2f) -> vec2f {
    let unit = hash_to_unit_vec2f(bits);
    // Clamp to the endpoints because rounding in the subtraction, multiplication
    // or addition can put the result slightly outside the requested range.
    return clamp(low + (high - low) * unit, low, high);
}

/// Maps random `bits` to a value between `low` and `high`. Well-mixed bits spread
/// results across the range. Vectors use each component's own bits and endpoints.
///
/// Computes `low + (high - low) * hash_to_unit(bits)` and clamps the rounded result
/// to the range, so it is never below `low` or above `high`. When the top 24 bits of
/// `bits` are zero, the result is exactly `low`.
///
/// Rounding can produce `high` even when the unrounded value is below it. A value
/// within half an `f32` step of `high` can round up to that endpoint, especially
/// when the range contains few `f32` values. For example, with `low = 1.0` and
/// `high = 2.0`, all-ones bits can give `2.0`. Use
/// `select(result, low, result == high)` or reject such results if `high` must be
/// excluded. There are only 2^24 possible positions, evenly spaced across the range,
/// so results are not spread evenly over the range's `f32` values: in a wide range
/// many of them are never returned, and in a narrow one some are returned more often
/// than others.
///
/// Subnormal endpoints (nonzero values smaller in magnitude than 2^-126) may be
/// treated as zero, because WGSL lets an implementation flush them. The range and
/// exact-`low` guarantees above then hold for the endpoints as the implementation
/// treats them: a subnormal `low` can give `0.0` instead of `low`. A zero result may
/// have either sign.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires `low <= high`, with finite `low`, `high` and `high - low` in every
/// component.
///
/// @family uniform_range
/// @variant type=vec3f
@must_use public fn uniform_range_vec3f(bits: vec3u, low: vec3f, high: vec3f) -> vec3f {
    let unit = hash_to_unit_vec3f(bits);
    // Clamp to the endpoints because rounding in the subtraction, multiplication
    // or addition can put the result slightly outside the requested range.
    return clamp(low + (high - low) * unit, low, high);
}

/// Maps random `bits` to a value between `low` and `high`. Well-mixed bits spread
/// results across the range. Vectors use each component's own bits and endpoints.
///
/// Computes `low + (high - low) * hash_to_unit(bits)` and clamps the rounded result
/// to the range, so it is never below `low` or above `high`. When the top 24 bits of
/// `bits` are zero, the result is exactly `low`.
///
/// Rounding can produce `high` even when the unrounded value is below it. A value
/// within half an `f32` step of `high` can round up to that endpoint, especially
/// when the range contains few `f32` values. For example, with `low = 1.0` and
/// `high = 2.0`, all-ones bits can give `2.0`. Use
/// `select(result, low, result == high)` or reject such results if `high` must be
/// excluded. There are only 2^24 possible positions, evenly spaced across the range,
/// so results are not spread evenly over the range's `f32` values: in a wide range
/// many of them are never returned, and in a narrow one some are returned more often
/// than others.
///
/// Subnormal endpoints (nonzero values smaller in magnitude than 2^-126) may be
/// treated as zero, because WGSL lets an implementation flush them. The range and
/// exact-`low` guarantees above then hold for the endpoints as the implementation
/// treats them: a subnormal `low` can give `0.0` instead of `low`. A zero result may
/// have either sign.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires `low <= high`, with finite `low`, `high` and `high - low` in every
/// component.
///
/// @family uniform_range
/// @variant type=vec4f
@must_use public fn uniform_range_vec4f(bits: vec4u, low: vec4f, high: vec4f) -> vec4f {
    let unit = hash_to_unit_vec4f(bits);
    // Clamp to the endpoints because rounding in the subtraction, multiplication
    // or addition can put the result slightly outside the requested range.
    return clamp(low + (high - low) * unit, low, high);
}

/// Transforms the two words of `bits` into two independent standard normal values
/// using the Box–Muller method. The distribution has mean zero and standard
/// deviation one.
///
/// `bits.x` chooses the pair's distance from zero, `sqrt(-2 * log(u))`, with
/// `u = 1 - hash_to_unit_f32(bits.x)` in (0, 1]. This avoids taking the logarithm
/// of zero and keeps the result finite. The exact distance is at most
/// sqrt(48 * ln 2), about 5.768, so values farther from zero occur only through the
/// rounding error described below. A true normal value exceeds this cutoff with
/// probability about 8e-9. `bits.y` chooses the angle, giving
/// `distance * vec2f(cos(angle), sin(angle))`.
///
/// When the top 24 bits of `bits.x` are zero, `u` is `1.0` and the ideal distance
/// is zero. WGSL allows an error of up to 2^-21 in `log(1.0)`, so either component
/// can instead be up to about 0.001 from zero.
///
/// Each component is within 0.003 of the exact Box–Muller value for the same bits
/// when operations are evaluated in source order. Most of this allowance comes
/// from WGSL's permitted absolute error of 2^-11 for `cos` and `sin`; actual
/// implementations are often more accurate.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every bit pattern.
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
