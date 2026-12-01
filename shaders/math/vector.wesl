// Generated from src/shaders/math/vector.wesl.j2. Do not edit.
//! Floating-point vector length and normalization helpers.
//!
//! `length_squared` and `distance_squared` return a squared Euclidean length as an
//! `f32`, avoiding the square root when only comparisons or sums are needed.
//! `normalize_or_zero` and `normalize_or` return a unit-length vector, or a
//! zero or caller-supplied fallback for vectors too short to normalize
//! reliably. `angle_between` returns the angle between two vectors.

import fisher::math::consts::pi;

// The smallest squared length, 2^-102, that `normalize_or` scales to unit length.
// At or above it, squares lost to subnormal flushing (each below 2^-126) change
// the normalized length by at most 2^-23.
const min_normalizable_length_squared = 1.9721522630525295e-31;

/// Returns the squared Euclidean length of `value`, `dot(value, value)`, as an `f32`.
///
/// Requires finite components whose squared length is finite: below about
/// 3.4e38, so a length below about 1.8e19. NaNs and infinities are outside the
/// supported input domain.
///
/// Follows WGSL `f32` evaluation of `dot`. When every square and partial sum is
/// exactly representable, as for small integer components, the result is exact.
/// Components whose squares are subnormal, below 2^-126, may contribute zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may combine or reorder the operations in the sum of
/// squares, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family length_squared
/// @variant type=vec2f
@must_use public fn length_squared_vec2f(value: vec2f) -> f32 {
    return dot(value, value);
}

/// Returns the squared Euclidean length of `value`, `dot(value, value)`, as an `f32`.
///
/// Requires finite components whose squared length is finite: below about
/// 3.4e38, so a length below about 1.8e19. NaNs and infinities are outside the
/// supported input domain.
///
/// Follows WGSL `f32` evaluation of `dot`. When every square and partial sum is
/// exactly representable, as for small integer components, the result is exact.
/// Components whose squares are subnormal, below 2^-126, may contribute zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may combine or reorder the operations in the sum of
/// squares, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family length_squared
/// @variant type=vec3f
@must_use public fn length_squared_vec3f(value: vec3f) -> f32 {
    return dot(value, value);
}

/// Returns the squared Euclidean length of `value`, `dot(value, value)`, as an `f32`.
///
/// Requires finite components whose squared length is finite: below about
/// 3.4e38, so a length below about 1.8e19. NaNs and infinities are outside the
/// supported input domain.
///
/// Follows WGSL `f32` evaluation of `dot`. When every square and partial sum is
/// exactly representable, as for small integer components, the result is exact.
/// Components whose squares are subnormal, below 2^-126, may contribute zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may combine or reorder the operations in the sum of
/// squares, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family length_squared
/// @variant type=vec4f
@must_use public fn length_squared_vec4f(value: vec4f) -> f32 {
    return dot(value, value);
}

/// Returns the squared Euclidean distance between `a` and `b` as an `f32`.
///
/// The requirements below apply to the difference `b - a`, which must itself be
/// finite in every component, as well as to `a` and `b`.
///
/// Requires finite components whose squared length is finite: below about
/// 3.4e38, so a length below about 1.8e19. NaNs and infinities are outside the
/// supported input domain.
///
/// Follows WGSL `f32` evaluation of `dot`. When every square and partial sum is
/// exactly representable, as for small integer components, the result is exact.
/// Components whose squares are subnormal, below 2^-126, may contribute zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may combine or reorder the operations in the sum of
/// squares, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family distance_squared
/// @variant type=vec2f
@must_use public fn distance_squared_vec2f(a: vec2f, b: vec2f) -> f32 {
    let delta = b - a;
    return dot(delta, delta);
}

/// Returns the squared Euclidean distance between `a` and `b` as an `f32`.
///
/// The requirements below apply to the difference `b - a`, which must itself be
/// finite in every component, as well as to `a` and `b`.
///
/// Requires finite components whose squared length is finite: below about
/// 3.4e38, so a length below about 1.8e19. NaNs and infinities are outside the
/// supported input domain.
///
/// Follows WGSL `f32` evaluation of `dot`. When every square and partial sum is
/// exactly representable, as for small integer components, the result is exact.
/// Components whose squares are subnormal, below 2^-126, may contribute zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may combine or reorder the operations in the sum of
/// squares, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family distance_squared
/// @variant type=vec3f
@must_use public fn distance_squared_vec3f(a: vec3f, b: vec3f) -> f32 {
    let delta = b - a;
    return dot(delta, delta);
}

/// Returns the squared Euclidean distance between `a` and `b` as an `f32`.
///
/// The requirements below apply to the difference `b - a`, which must itself be
/// finite in every component, as well as to `a` and `b`.
///
/// Requires finite components whose squared length is finite: below about
/// 3.4e38, so a length below about 1.8e19. NaNs and infinities are outside the
/// supported input domain.
///
/// Follows WGSL `f32` evaluation of `dot`. When every square and partial sum is
/// exactly representable, as for small integer components, the result is exact.
/// Components whose squares are subnormal, below 2^-126, may contribute zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may combine or reorder the operations in the sum of
/// squares, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family distance_squared
/// @variant type=vec4f
@must_use public fn distance_squared_vec4f(a: vec4f, b: vec4f) -> f32 {
    let delta = b - a;
    return dot(delta, delta);
}

/// Returns `value` scaled to unit length, or the zero vector when `value` is too
/// short to normalize reliably.
///
/// The zero result is positive zero in every component, even for a negative
/// zero input.
///
/// Requires finite components whose squared length is finite: below about
/// 3.4e38, so a length below about 1.8e19. NaNs and infinities are outside the
/// supported input domain.
///
/// A vector counts as too short when its computed squared length is below
/// 2^-102, about 1.97e-31, which is a length below 2^-51, about 4.4e-16. This
/// covers exact zero, negative zero, and tiny nonzero vectors whose squares
/// underflow or flush to zero. Tiny vectors are not rescaled: one shorter than
/// 2^-51 is treated as too short even though its direction is defined. Near
/// the bound, rounding of the squared length decides which side a vector falls
/// on.
///
/// A normalized result has length within a few ULP of 1: WGSL computes the
/// squared length with correctly rounded steps and `inverseSqrt` within 2 ULP,
/// and any lanes lost to subnormal flushing change the length by at most 2^-23.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The result's length can differ from `1` by more than the stated
/// bound because the compiler may combine or reorder the operations used to
/// compute the squared length. The choice between normalizing and using the
/// fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family normalize_or_zero
/// @variant type=vec2f
@must_use public fn normalize_or_zero_vec2f(value: vec2f) -> vec2f {
    return normalize_or_vec2f(value, vec2f(0.0));
}

/// Returns `value` scaled to unit length, or the zero vector when `value` is too
/// short to normalize reliably.
///
/// The zero result is positive zero in every component, even for a negative
/// zero input.
///
/// Requires finite components whose squared length is finite: below about
/// 3.4e38, so a length below about 1.8e19. NaNs and infinities are outside the
/// supported input domain.
///
/// A vector counts as too short when its computed squared length is below
/// 2^-102, about 1.97e-31, which is a length below 2^-51, about 4.4e-16. This
/// covers exact zero, negative zero, and tiny nonzero vectors whose squares
/// underflow or flush to zero. Tiny vectors are not rescaled: one shorter than
/// 2^-51 is treated as too short even though its direction is defined. Near
/// the bound, rounding of the squared length decides which side a vector falls
/// on.
///
/// A normalized result has length within a few ULP of 1: WGSL computes the
/// squared length with correctly rounded steps and `inverseSqrt` within 2 ULP,
/// and any lanes lost to subnormal flushing change the length by at most 2^-23.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The result's length can differ from `1` by more than the stated
/// bound because the compiler may combine or reorder the operations used to
/// compute the squared length. The choice between normalizing and using the
/// fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family normalize_or_zero
/// @variant type=vec3f
@must_use public fn normalize_or_zero_vec3f(value: vec3f) -> vec3f {
    return normalize_or_vec3f(value, vec3f(0.0));
}

/// Returns `value` scaled to unit length, or the zero vector when `value` is too
/// short to normalize reliably.
///
/// The zero result is positive zero in every component, even for a negative
/// zero input.
///
/// Requires finite components whose squared length is finite: below about
/// 3.4e38, so a length below about 1.8e19. NaNs and infinities are outside the
/// supported input domain.
///
/// A vector counts as too short when its computed squared length is below
/// 2^-102, about 1.97e-31, which is a length below 2^-51, about 4.4e-16. This
/// covers exact zero, negative zero, and tiny nonzero vectors whose squares
/// underflow or flush to zero. Tiny vectors are not rescaled: one shorter than
/// 2^-51 is treated as too short even though its direction is defined. Near
/// the bound, rounding of the squared length decides which side a vector falls
/// on.
///
/// A normalized result has length within a few ULP of 1: WGSL computes the
/// squared length with correctly rounded steps and `inverseSqrt` within 2 ULP,
/// and any lanes lost to subnormal flushing change the length by at most 2^-23.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The result's length can differ from `1` by more than the stated
/// bound because the compiler may combine or reorder the operations used to
/// compute the squared length. The choice between normalizing and using the
/// fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family normalize_or_zero
/// @variant type=vec4f
@must_use public fn normalize_or_zero_vec4f(value: vec4f) -> vec4f {
    return normalize_or_vec4f(value, vec4f(0.0));
}

/// Returns `value` scaled to unit length, or `fallback` unchanged when `value` is too
/// short to normalize reliably.
///
/// `fallback` is returned as given; it need not have unit length.
///
/// Requires finite components whose squared length is finite: below about
/// 3.4e38, so a length below about 1.8e19. NaNs and infinities are outside the
/// supported input domain.
///
/// A vector counts as too short when its computed squared length is below
/// 2^-102, about 1.97e-31, which is a length below 2^-51, about 4.4e-16. This
/// covers exact zero, negative zero, and tiny nonzero vectors whose squares
/// underflow or flush to zero. Tiny vectors are not rescaled: one shorter than
/// 2^-51 is treated as too short even though its direction is defined. Near
/// the bound, rounding of the squared length decides which side a vector falls
/// on.
///
/// A normalized result has length within a few ULP of 1: WGSL computes the
/// squared length with correctly rounded steps and `inverseSqrt` within 2 ULP,
/// and any lanes lost to subnormal flushing change the length by at most 2^-23.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The result's length can differ from `1` by more than the stated
/// bound because the compiler may combine or reorder the operations used to
/// compute the squared length. The choice between normalizing and using the
/// fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family normalize_or
/// @variant type=vec2f
@must_use public fn normalize_or_vec2f(value: vec2f, fallback: vec2f) -> vec2f {
    let length_squared = dot(value, value);
    // Only take `inverseSqrt` of a squared length known to be normal and finite.
    let safe_length_squared = max(length_squared, min_normalizable_length_squared);
    let normalized = value * inverseSqrt(safe_length_squared);
    return select(fallback, normalized, length_squared >= min_normalizable_length_squared);
}

/// Returns `value` scaled to unit length, or `fallback` unchanged when `value` is too
/// short to normalize reliably.
///
/// `fallback` is returned as given; it need not have unit length.
///
/// Requires finite components whose squared length is finite: below about
/// 3.4e38, so a length below about 1.8e19. NaNs and infinities are outside the
/// supported input domain.
///
/// A vector counts as too short when its computed squared length is below
/// 2^-102, about 1.97e-31, which is a length below 2^-51, about 4.4e-16. This
/// covers exact zero, negative zero, and tiny nonzero vectors whose squares
/// underflow or flush to zero. Tiny vectors are not rescaled: one shorter than
/// 2^-51 is treated as too short even though its direction is defined. Near
/// the bound, rounding of the squared length decides which side a vector falls
/// on.
///
/// A normalized result has length within a few ULP of 1: WGSL computes the
/// squared length with correctly rounded steps and `inverseSqrt` within 2 ULP,
/// and any lanes lost to subnormal flushing change the length by at most 2^-23.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The result's length can differ from `1` by more than the stated
/// bound because the compiler may combine or reorder the operations used to
/// compute the squared length. The choice between normalizing and using the
/// fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family normalize_or
/// @variant type=vec3f
@must_use public fn normalize_or_vec3f(value: vec3f, fallback: vec3f) -> vec3f {
    let length_squared = dot(value, value);
    // Only take `inverseSqrt` of a squared length known to be normal and finite.
    let safe_length_squared = max(length_squared, min_normalizable_length_squared);
    let normalized = value * inverseSqrt(safe_length_squared);
    return select(fallback, normalized, length_squared >= min_normalizable_length_squared);
}

/// Returns `value` scaled to unit length, or `fallback` unchanged when `value` is too
/// short to normalize reliably.
///
/// `fallback` is returned as given; it need not have unit length.
///
/// Requires finite components whose squared length is finite: below about
/// 3.4e38, so a length below about 1.8e19. NaNs and infinities are outside the
/// supported input domain.
///
/// A vector counts as too short when its computed squared length is below
/// 2^-102, about 1.97e-31, which is a length below 2^-51, about 4.4e-16. This
/// covers exact zero, negative zero, and tiny nonzero vectors whose squares
/// underflow or flush to zero. Tiny vectors are not rescaled: one shorter than
/// 2^-51 is treated as too short even though its direction is defined. Near
/// the bound, rounding of the squared length decides which side a vector falls
/// on.
///
/// A normalized result has length within a few ULP of 1: WGSL computes the
/// squared length with correctly rounded steps and `inverseSqrt` within 2 ULP,
/// and any lanes lost to subnormal flushing change the length by at most 2^-23.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The result's length can differ from `1` by more than the stated
/// bound because the compiler may combine or reorder the operations used to
/// compute the squared length. The choice between normalizing and using the
/// fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family normalize_or
/// @variant type=vec4f
@must_use public fn normalize_or_vec4f(value: vec4f, fallback: vec4f) -> vec4f {
    let length_squared = dot(value, value);
    // Only take `inverseSqrt` of a squared length known to be normal and finite.
    let safe_length_squared = max(length_squared, min_normalizable_length_squared);
    let normalized = value * inverseSqrt(safe_length_squared);
    return select(fallback, normalized, length_squared >= min_normalizable_length_squared);
}

// The smallest normal `f32`, 2^-126. Angle parts below it are treated as zero.
const min_angle_part = 1.1754943508222875e-38;

// Returns the angle in [0, pi] whose sine and cosine are proportional to `sine`
// (nonnegative) and `cosine`, or 0 when both are below 2^-126.
fn angle_from_parts(sine: f32, cosine: f32) -> f32 {
    // Reduce to `atan` of a ratio in [0, 1]. WGSL bounds the accuracy of `atan`
    // for every input, but not that of `atan2` when either operand is zero.
    let abs_cosine = abs(cosine);
    let larger = max(sine, abs_cosine);
    let usable = larger >= min_angle_part;
    let reduced = atan(min(sine, abs_cosine) / select(1.0, larger, usable));

    // Map the reduced angle back to [0, pi]: measure it from 0 or pi when the
    // cosine part is larger, and from pi / 2 otherwise.
    let obtuse = cosine < 0.0;
    let near_axis = select(reduced, pi - reduced, obtuse);
    let near_right = select(0.5 * pi - reduced, 0.5 * pi + reduced, obtuse);
    let angle = select(near_right, near_axis, sine <= abs_cosine);
    return select(0.0, angle, usable);
}

/// Returns the angle between `u` and `v` in radians, from 0 to π.
///
/// Stays accurate near 0 and π, where `acos` of a dot product loses precision.
/// Returns 0 when `u` or `v` is a zero vector.
///
/// Requires components no larger than 2^62, about 4.6e18, in magnitude.
/// NaNs and infinities are outside the supported input domain.
///
/// The error is at most 4096 ULP of the result's distance to the nearest of 0,
/// π/2, and π, which is the bound WGSL gives `atan`, plus a few multiples of
/// 2^-24 radians. That is at most about 2.5e-4 radians; most GPUs are far more
/// accurate.
///
/// The bound holds when every component is zero or at least 2^-126, about 1.2e-38,
/// in magnitude, and the product of the vector lengths is at least
/// 2^-100, about 7.9e-31.
/// Otherwise underflow can add error. The result is 0 once the cross and dot
/// products both compute below 2^-126.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products, changing the last
/// bits of the result. See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family angle_between
/// @variant type=vec2f
@must_use public fn angle_between_vec2f(u: vec2f, v: vec2f) -> f32 {
    return angle_from_parts(abs(u.x * v.y - u.y * v.x), dot(u, v));
}

/// Returns the angle between `u` and `v` in radians, from 0 to π.
///
/// Stays accurate near 0 and π, where `acos` of a dot product loses precision.
/// Returns 0 when `u` or `v` is a zero vector.
///
/// Requires components no larger than 2^31, about 2.1e9, in magnitude.
/// NaNs and infinities are outside the supported input domain.
///
/// The error is at most 4096 ULP of the result's distance to the nearest of 0,
/// π/2, and π, which is the bound WGSL gives `atan`, plus a few multiples of
/// 2^-24 radians. That is at most about 2.5e-4 radians; most GPUs are far more
/// accurate.
///
/// The bound holds when every component is zero or at least 2^-63, about 1.1e-19,
/// in magnitude, and the product of the vector lengths is at least
/// 2^-38, about 3.6e-12.
/// Otherwise underflow can add error. The result is 0 once the cross and dot
/// products both compute below 2^-126.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products, changing the last
/// bits of the result. See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family angle_between
/// @variant type=vec3f
@must_use public fn angle_between_vec3f(u: vec3f, v: vec3f) -> f32 {
    return angle_from_parts(length(cross(u, v)), dot(u, v));
}
