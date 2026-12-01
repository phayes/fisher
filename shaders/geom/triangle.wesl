// Generated from src/shaders/geom/triangle.wesl.j2. Do not edit.
//! Centroid, area, and normal of a triangle given by its three corners.
//!
//! `triangle_centroid` works in two, three, or four dimensions. The other
//! functions take `vec3f` corners. `triangle_area_vector` returns a vector that
//! carries both the triangle's orientation and its area; sum it over the faces
//! around a vertex for an area-weighted vertex normal. `triangle_normal` and
//! `triangle_area` return its direction and half its length.
//!
//! Corners `a`, `b`, `c` define the orientation: the area vector and normal point
//! toward the side from which `a`, `b`, `c` appear counter-clockwise.

import fisher::math::vector::normalize_or_zero_vec3f;

/// Returns the centroid of the triangle with corners `a`, `b`, and `c`: the mean
/// of the three corners.
///
/// Requires finite components no larger than 2^127, about 1.7e38, in magnitude.
/// Each corner is divided by 3 before the sum, so corners whose sum would overflow
/// still give a finite centroid.
///
/// Each component is within a few ULP of the largest corresponding corner
/// component, not of the result: when corners nearly cancel, the centroid's
/// relative error can be large.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may replace the divisions with a multiply by a
/// reciprocal, or reorder the sum, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_centroid
/// @variant type=vec2f
@must_use public fn triangle_centroid_vec2f(a: vec2f, b: vec2f, c: vec2f) -> vec2f {
    return a / 3.0 + b / 3.0 + c / 3.0;
}

/// Returns the centroid of the triangle with corners `a`, `b`, and `c`: the mean
/// of the three corners.
///
/// Requires finite components no larger than 2^127, about 1.7e38, in magnitude.
/// Each corner is divided by 3 before the sum, so corners whose sum would overflow
/// still give a finite centroid.
///
/// Each component is within a few ULP of the largest corresponding corner
/// component, not of the result: when corners nearly cancel, the centroid's
/// relative error can be large.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may replace the divisions with a multiply by a
/// reciprocal, or reorder the sum, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_centroid
/// @variant type=vec3f
@must_use public fn triangle_centroid_vec3f(a: vec3f, b: vec3f, c: vec3f) -> vec3f {
    return a / 3.0 + b / 3.0 + c / 3.0;
}

/// Returns the centroid of the triangle with corners `a`, `b`, and `c`: the mean
/// of the three corners.
///
/// Requires finite components no larger than 2^127, about 1.7e38, in magnitude.
/// Each corner is divided by 3 before the sum, so corners whose sum would overflow
/// still give a finite centroid.
///
/// Each component is within a few ULP of the largest corresponding corner
/// component, not of the result: when corners nearly cancel, the centroid's
/// relative error can be large.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may replace the divisions with a multiply by a
/// reciprocal, or reorder the sum, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_centroid
/// @variant type=vec4f
@must_use public fn triangle_centroid_vec4f(a: vec4f, b: vec4f, c: vec4f) -> vec4f {
    return a / 3.0 + b / 3.0 + c / 3.0;
}

/// Returns the area vector of the triangle with corners `a`, `b`, and `c`:
/// `cross(b - a, c - a)`.
///
/// The area vector is perpendicular to the triangle and points toward the side
/// from which `a`, `b`, `c` appear counter-clockwise. Its length is twice the
/// triangle's area. A triangle with zero area, such as one with collinear or
/// coincident corners, gives the zero vector.
///
/// Requires finite corners whose edge vectors `b - a` and `c - a` have components
/// below about 1.3e19 in magnitude, so the cross product stays finite. NaNs and
/// infinities are outside the supported input domain.
///
/// When the edge products and their differences are exact, as for corners with
/// small integer coordinates, the area vector is exact, and collinear or
/// coincident corners give exactly zero. For nearly collinear corners, rounding
/// can dominate: the computed area vector may be zero, or point the wrong way.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse the products and differences of the cross
/// product, changing the last bits of an inexact result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_area_vector
/// @variant type=vec3f
@must_use public fn triangle_area_vector_vec3f(a: vec3f, b: vec3f, c: vec3f) -> vec3f {
    return cross(b - a, c - a);
}

/// Returns the unit normal of the triangle with corners `a`, `b`, and `c`, or the
/// zero vector when the triangle is too small to normalize reliably.
///
/// The normal points toward the side from which `a`, `b`, `c` appear
/// counter-clockwise, as `triangle_area_vector` does. It is that vector scaled to
/// unit length by `normalize_or_zero` from `fisher::math::vector`.
///
/// Returns the zero vector, never NaN, when the area vector's squared length is
/// below 2^-102: that is, when twice the area is below 2^-51, about 4.4e-16. This
/// covers collinear and coincident corners. Tiny triangles below that bound get the
/// zero vector even though their orientation is defined.
///
/// Requires finite corners, and an area vector whose squared length is finite:
/// the area must be below about 9e18, which holds when every edge is shorter than
/// about 4.2e9. NaNs and infinities are outside the supported input domain.
///
/// When the edge products and their differences are exact, as for corners with
/// small integer coordinates, the area vector is exact, and collinear or
/// coincident corners give exactly zero. For nearly collinear corners, rounding
/// can dominate: the computed area vector may be zero, or point the wrong way.
///
/// A nonzero result has length within a few ULP of 1.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the cross product and the sum of
/// squares, changing the last bits of the result. The choice between a unit
/// normal and the zero vector is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_normal
/// @variant type=vec3f
@must_use public fn triangle_normal_vec3f(a: vec3f, b: vec3f, c: vec3f) -> vec3f {
    return normalize_or_zero_vec3f(triangle_area_vector_vec3f(a, b, c));
}

/// Returns the area of the triangle with corners `a`, `b`, and `c`.
///
/// The area is never negative and does not depend on the order of the corners.
/// Collinear or coincident corners give zero.
///
/// Requires finite corners, and an area vector whose squared length is finite:
/// the area must be below about 9e18, which holds when every edge is shorter than
/// about 4.2e9. NaNs and infinities are outside the supported input domain.
///
/// When the edge products and their differences are exact, as for corners with
/// small integer coordinates, the area vector is exact, and collinear or
/// coincident corners give exactly zero. For nearly collinear corners, rounding
/// can dominate: the computed area vector may be zero, or point the wrong way.
///
/// The result is within a few ULP of half the area vector's length.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the cross product and the sum of
/// squares, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_area
/// @variant type=vec3f
@must_use public fn triangle_area_vec3f(a: vec3f, b: vec3f, c: vec3f) -> f32 {
    return 0.5 * length(triangle_area_vector_vec3f(a, b, c));
}
