// Generated from src/shaders/geom/triangle.wesl.j2. Do not edit.
//! Centroid, area, normal, and corner angles of a triangle given by its three
//! corners.
//!
//! `triangle_centroid` takes 2D, 3D, or 4D corners; the other functions take
//! `vec3f` corners. Sum `triangle_area_vector` over the faces around a vertex for
//! an area-weighted vertex normal. `triangle_corner_cotangent` gives the weights
//! of the cotangent Laplacian without trigonometric functions.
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

import fisher::math::vector::{angle_between_vec3f, normalize_or_zero_vec3f};
import fisher::math::float::reciprocal::div_or_zero_f32;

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

/// Returns the interior angle at `corner` of the triangle with corners `corner`,
/// `p`, and `q`, in radians from 0 to π.
///
/// Stays accurate near 0 and π. Returns 0 when `p` or `q` coincides with
/// `corner`.
///
/// Requires edge vectors `p - corner` and `q - corner` whose components are no
/// larger than 2^31, about 2.1e9, in magnitude.
///
/// The error is that of `angle_between` in `fisher::math::vector`: at most about
/// 2.5e-4 radians by the WGSL `atan` bound, and far smaller on most GPUs.
///
/// The accuracy bound holds when every edge component is zero or at least 2^-63,
/// about 1.1e-19, in magnitude, and the product of the two edge lengths is at
/// least 2^-38, about 3.6e-12. Otherwise underflow can add error.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_corner_angle
/// @variant type=vec3f
@must_use public fn triangle_corner_angle_vec3f(corner: vec3f, p: vec3f, q: vec3f) -> f32 {
    return angle_between_vec3f(p - corner, q - corner);
}

/// Returns the cotangent of the interior angle at `corner` of the triangle with
/// corners `corner`, `p`, and `q`, without trigonometric functions.
///
/// The cotangent is positive for an acute angle, zero for a right angle, and
/// negative for an obtuse one.
///
/// Returns 0 for a degenerate corner, where the angle is 0 or π: when the cross
/// product of the edge vectors has a computed length below 2^-126. This covers
/// collinear and coincident corners; as a Laplacian weight, 0 means the corner
/// contributes nothing. Nearly degenerate corners give large results,
/// and rounding can give a degenerate corner a large result instead of 0.
///
/// Requires edge vectors `p - corner` and `q - corner` whose components are no
/// larger than 2^31, about 2.1e9, in magnitude.
///
/// The result must stay below about 3.4e38 in magnitude, which nearly degenerate
/// corners can exceed.
///
/// For an angle θ with sin(θ) ≥ 2^-20, the absolute error is a few multiples of
/// 2^-24 / sin²(θ), plus 2.5 ULP. Closer to 0
/// or π, rounding of the cross product dominates and no bound is promised.
///
/// The accuracy bound holds when every edge component is zero or at least 2^-63,
/// about 1.1e-19, in magnitude, and the product of the two edge lengths is at
/// least 2^-38, about 3.6e-12. Otherwise underflow can add error.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_corner_cotangent
/// @variant type=vec3f
@must_use public fn triangle_corner_cotangent_vec3f(corner: vec3f, p: vec3f, q: vec3f) -> f32 {
    let u = p - corner;
    let v = q - corner;
    return div_or_zero_f32(dot(u, v), length(cross(u, v)));
}
