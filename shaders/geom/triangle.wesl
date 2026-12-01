// Generated from src/shaders/geom/triangle.wesl.j2. Do not edit.
//! Centroid, area, and normal of a triangle given by its three corners.
//!
//! `triangle_centroid` takes 2D, 3D, or 4D corners; the other functions take
//! `vec3f` corners. Sum `triangle_area_vector` over the faces around a vertex for
//! an area-weighted vertex normal.
//!
//! Corner order sets the orientation: the area vector and the normal point toward
//! the side from which `a`, `b`, `c` appear counter-clockwise.
//!
//! For corners with small integer coordinates the area vector is exact, so
//! collinear or coincident corners give exactly zero. For nearly collinear
//! corners, rounding can make the computed area vector zero or point the wrong
//! way.
//!
//! NaNs and infinities are outside the supported input domain of every function.

import fisher::math::vector::normalize_or_zero_vec3f;

/// Returns the mean of the corners `a`, `b`, and `c`.
///
/// Requires components no larger than 2^127, about 1.7e38, in magnitude. The
/// result stays finite even when the sum of the corners would overflow.
///
/// Each component is within a few ULP of the largest matching corner component.
/// A corner component below about 2^-124 in magnitude may contribute zero, since
/// its third can be subnormal and flushed.
///
/// Known issue: on Metal through wgpu, fast math may combine the three divisions
/// into a single division of the sum. Corners whose sum exceeds the `f32` range
/// can then give an infinite result, and the last bits of other results can
/// change. The tests pass on that backend. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_centroid
/// @variant type=vec2f
@must_use public fn triangle_centroid_vec2f(a: vec2f, b: vec2f, c: vec2f) -> vec2f {
    // Divide before adding so the sum cannot overflow.
    return a / 3.0 + b / 3.0 + c / 3.0;
}

/// Returns the mean of the corners `a`, `b`, and `c`.
///
/// Requires components no larger than 2^127, about 1.7e38, in magnitude. The
/// result stays finite even when the sum of the corners would overflow.
///
/// Each component is within a few ULP of the largest matching corner component.
/// A corner component below about 2^-124 in magnitude may contribute zero, since
/// its third can be subnormal and flushed.
///
/// Known issue: on Metal through wgpu, fast math may combine the three divisions
/// into a single division of the sum. Corners whose sum exceeds the `f32` range
/// can then give an infinite result, and the last bits of other results can
/// change. The tests pass on that backend. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_centroid
/// @variant type=vec3f
@must_use public fn triangle_centroid_vec3f(a: vec3f, b: vec3f, c: vec3f) -> vec3f {
    // Divide before adding so the sum cannot overflow.
    return a / 3.0 + b / 3.0 + c / 3.0;
}

/// Returns the mean of the corners `a`, `b`, and `c`.
///
/// Requires components no larger than 2^127, about 1.7e38, in magnitude. The
/// result stays finite even when the sum of the corners would overflow.
///
/// Each component is within a few ULP of the largest matching corner component.
/// A corner component below about 2^-124 in magnitude may contribute zero, since
/// its third can be subnormal and flushed.
///
/// Known issue: on Metal through wgpu, fast math may combine the three divisions
/// into a single division of the sum. Corners whose sum exceeds the `f32` range
/// can then give an infinite result, and the last bits of other results can
/// change. The tests pass on that backend. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_centroid
/// @variant type=vec4f
@must_use public fn triangle_centroid_vec4f(a: vec4f, b: vec4f, c: vec4f) -> vec4f {
    // Divide before adding so the sum cannot overflow.
    return a / 3.0 + b / 3.0 + c / 3.0;
}

/// Returns the area vector `cross(b - a, c - a)`: perpendicular to the triangle,
/// with length twice its area. A zero-area triangle gives the zero vector.
///
/// Requires edge vectors `b - a` and `c - a` whose components are below about
/// 1.3e19 in magnitude.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_area_vector
/// @variant type=vec3f
@must_use public fn triangle_area_vector_vec3f(a: vec3f, b: vec3f, c: vec3f) -> vec3f {
    return cross(b - a, c - a);
}

/// Returns the triangle's unit normal, or the zero vector when the triangle is too
/// small to normalize reliably.
///
/// Returns the zero vector, never NaN, when the computed squared length of the
/// area vector is below 2^-102: roughly, when twice the area is below 2^-51,
/// about 4.4e-16. This covers zero-area triangles. A nonzero result has length
/// within a few ULP of 1.
///
/// Requires edge vectors `b - a` and `c - a` whose components are below about
/// 1.3e19 in magnitude. The computed area vector's length must also stay
/// below about 1.8e19. Large, nearly cancelling edge products can push it there
/// even when the triangle's true area is small or zero.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic. This changes the last bits of the result and, for
/// nearly collinear corners, can decide whether the result is zero. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_normal
/// @variant type=vec3f
@must_use public fn triangle_normal_vec3f(a: vec3f, b: vec3f, c: vec3f) -> vec3f {
    return normalize_or_zero_vec3f(triangle_area_vector_vec3f(a, b, c));
}

/// Returns the triangle's area, which is never negative and does not depend on
/// the corner order. A zero-area triangle gives zero.
///
/// Requires edge vectors `b - a` and `c - a` whose components are below about
/// 1.3e19 in magnitude. The computed area vector's length must also stay
/// below about 1.8e19. Large, nearly cancelling edge products can push it there
/// even when the triangle's true area is small or zero.
///
/// The result is within a few ULP of half the computed area vector's length when
/// twice the area is at least 2^-51, about 4.4e-16. Smaller areas lose accuracy
/// as squares underflow or are flushed, and may compute as zero.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_area
/// @variant type=vec3f
@must_use public fn triangle_area_vec3f(a: vec3f, b: vec3f, c: vec3f) -> f32 {
    return 0.5 * length(triangle_area_vector_vec3f(a, b, c));
}
