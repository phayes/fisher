// Generated from src/shaders/geom/triangle.wesl.j2. Do not edit.
//! [Centroid](https://en.wikipedia.org/wiki/Centroid), area, [normal](https://en.wikipedia.org/wiki/Normal_%28geometry%29), and corner angles of a triangle given by its three
//! corners.
//!
//! Sum `triangle_area_vector` over the faces around a vertex for
//! an area-weighted vertex normal. Sum `triangle_signed_area` over a fan of
//! triangles for the signed [area of a polygon](https://en.wikipedia.org/wiki/Shoelace_formula). `triangle_corner_cotangent` gives
//! the weights of the [cotangent Laplacian](https://en.wikipedia.org/wiki/Discrete_Laplace_operator#Mesh_Laplacians) without trigonometric functions.
//!
//! Corner order sets the orientation: the area vector and the normal point toward
//! the side from which `a`, `b`, `c` appear counter-clockwise.
//!
//! For corners with small integer coordinates the area vector is exact, so
//! [collinear](https://en.wikipedia.org/wiki/Collinearity) or coincident corners give exactly zero. For nearly collinear
//! corners, rounding can make the computed area vector zero or point the wrong
//! way.

import nibe_gpu::math::vector::{
    angle_between_vec2f,
    angle_between_vec3f,
    cross_vec2f,
    normalize_or_zero_vec3f
};
import nibe_gpu::math::float::reciprocal::div_or_zero_f32;
import nibe_gpu::math::consts::sqrt_3;

// The smallest normal `f32`, 2^-126. Doubled areas and squared normals below
// it count as zero.
const min_normal = 1.1754943508222875e-38;

/// Returns the mean of the corners `a`, `b`, and `c`.
///
/// Requires components no larger than 2^127, about 1.7e38, in magnitude. The
/// result stays finite even when the sum of the corners would overflow.
///
/// Each component's error is at most a few [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) of the largest matching corner component.
///
/// Known issue: on Metal through wgpu, fast math may combine the three divisions
/// into a single division of the sum. Corners whose sum exceeds the `f32` range
/// can then give an infinite result. See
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
/// Each component's error is at most a few [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) of the largest matching corner component.
///
/// Known issue: on Metal through wgpu, fast math may combine the three divisions
/// into a single division of the sum. Corners whose sum exceeds the `f32` range
/// can then give an infinite result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_centroid
/// @variant type=vec3f
@must_use public fn triangle_centroid_vec3f(a: vec3f, b: vec3f, c: vec3f) -> vec3f {
    // Divide before adding so the sum cannot overflow.
    return a / 3.0 + b / 3.0 + c / 3.0;
}

/// Returns the area vector `cross(b - a, c - a)`: perpendicular to the triangle,
/// with length twice its area. A zero-area triangle gives the zero vector.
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
/// Requires a computed area vector whose length is below about 1.8e19. Large,
/// nearly cancelling edge products can push it there even when the triangle's
/// true area is small or zero.
///
/// @family triangle_normal
/// @variant type=vec3f
@must_use public fn triangle_normal_vec3f(a: vec3f, b: vec3f, c: vec3f) -> vec3f {
    return normalize_or_zero_vec3f(triangle_area_vector_vec3f(a, b, c));
}

/// Returns the triangle's area, which is never negative and does not depend on
/// the corner order. A zero-area triangle gives zero.
///
/// Requires a computed area vector whose length is below about 1.8e19. Large,
/// nearly cancelling edge products can push it there even when the triangle's
/// true area is small or zero.
///
/// The result is within a few ULP of half the computed area vector's length when
/// twice the area is at least 2^-51, about 4.4e-16. Smaller areas lose accuracy
/// as squares underflow, and may compute as zero.
///
/// @family triangle_area
/// @variant type=vec3f
@must_use public fn triangle_area_vec3f(a: vec3f, b: vec3f, c: vec3f) -> f32 {
    return 0.5 * length(triangle_area_vector_vec3f(a, b, c));
}

/// Returns the interior angle at `corner` of the triangle with corners `corner`,
/// `p`, and `q`, in radians from 0 to π.
///
/// Stays accurate even for angles close to 0 or π. Returns 0 when
/// `p` or `q` is the same point as `corner`.
///
/// The error is at most about 2.5e-4 radians, and far smaller on most GPUs.
/// This is the same bound as `angle_between` in `nibe_gpu::math::vector`,
/// based on WGSL’s accuracy requirement for `atan`.
///
/// The stated accuracy requires the product of the two edge lengths to be at
/// least 2^-100, about 7.9e-31.
/// For smaller products, underflow can increase the error.
///
/// @family triangle_corner_angle
/// @variant type=vec2f
@must_use public fn triangle_corner_angle_vec2f(corner: vec2f, p: vec2f, q: vec2f) -> f32 {
    return angle_between_vec2f(p - corner, q - corner);
}

/// Returns the cotangent of the interior angle at `corner` of the triangle with
/// corners `corner`, `p`, and `q`. The cotangent is cosine divided by sine;
/// it is often used as a weight when smoothing triangle meshes.
///
/// The result is positive for an angle below π/2, zero for a right angle,
/// and negative for an angle above π/2.
///
/// Returns 0 for a corner treated as degenerate (an angle of 0 or π), when the
/// magnitude of the cross product of the edge vectors computes below 2^-126.
/// This covers corners on a straight line or at the same point; a weight of 0
/// makes no contribution to a mesh Laplacian. Angles very close to 0 or π
/// can give large results. Rounding can also make a degenerate corner return
/// a large result instead of 0.
///
/// Requires a result below about 3.4e38 in magnitude. Angles very close to
/// 0 or π can exceed this limit.
///
/// For an angle θ with sin(θ) ≥ 2^-20, the absolute error is a few multiples of
/// 2^-24 / sin²(θ), plus 2.5 ULP (units in the last place). Closer to 0
/// or π, rounding of the cross product dominates; no error bound is promised.
///
/// The stated accuracy requires the product of the two edge lengths to be at
/// least 2^-100, about 7.9e-31.
/// For smaller products, underflow can increase the error.
///
/// @family triangle_corner_cotangent
/// @variant type=vec2f
@must_use public fn triangle_corner_cotangent_vec2f(corner: vec2f, p: vec2f, q: vec2f) -> f32 {
    let u = p - corner;
    let v = q - corner;
    return div_or_zero_f32(dot(u, v), abs(cross_vec2f(u, v)));
}

/// Returns the interior angle at `corner` of the triangle with corners `corner`,
/// `p`, and `q`, in radians from 0 to π.
///
/// Stays accurate even for angles close to 0 or π. Returns 0 when
/// `p` or `q` is the same point as `corner`.
///
/// Each component of the edges `p - corner` and `q - corner` must be no
/// larger than 2^31, about 2.1e9, in magnitude.
///
/// The error is at most about 2.5e-4 radians, and far smaller on most GPUs.
/// This is the same bound as `angle_between` in `nibe_gpu::math::vector`,
/// based on WGSL’s accuracy requirement for `atan`.
///
/// The stated accuracy requires the product of the two edge lengths to be at
/// least 2^-38, about 3.6e-12.
/// For smaller products, underflow can increase the error.
///
/// @family triangle_corner_angle
/// @variant type=vec3f
@must_use public fn triangle_corner_angle_vec3f(corner: vec3f, p: vec3f, q: vec3f) -> f32 {
    return angle_between_vec3f(p - corner, q - corner);
}

/// Returns the cotangent of the interior angle at `corner` of the triangle with
/// corners `corner`, `p`, and `q`. The cotangent is cosine divided by sine;
/// it is often used as a weight when smoothing triangle meshes.
///
/// The result is positive for an angle below π/2, zero for a right angle,
/// and negative for an angle above π/2.
///
/// Returns 0 for a corner treated as degenerate (an angle of 0 or π), when the
/// length of the cross product of the edge vectors computes below 2^-126.
/// This covers corners on a straight line or at the same point; a weight of 0
/// makes no contribution to a mesh Laplacian. Angles very close to 0 or π
/// can give large results. Rounding can also make a degenerate corner return
/// a large result instead of 0.
///
/// Each component of the edges `p - corner` and `q - corner` must be no
/// larger than 2^31, about 2.1e9, in magnitude.
///
/// Requires a result below about 3.4e38 in magnitude. Angles very close to
/// 0 or π can exceed this limit.
///
/// For an angle θ with sin(θ) ≥ 2^-20, the absolute error is a few multiples of
/// 2^-24 / sin²(θ), plus 2.5 ULP (units in the last place). Closer to 0
/// or π, rounding of the cross product dominates; no error bound is promised.
///
/// The stated accuracy requires the product of the two edge lengths to be at
/// least 2^-38, about 3.6e-12.
/// For smaller products, underflow can increase the error.
///
/// @family triangle_corner_cotangent
/// @variant type=vec3f
@must_use public fn triangle_corner_cotangent_vec3f(corner: vec3f, p: vec3f, q: vec3f) -> f32 {
    let u = p - corner;
    let v = q - corner;
    return div_or_zero_f32(dot(u, v), length(cross(u, v)));
}

/// Returns the signed area of the triangle `a`, `b`, `c`: positive when the
/// corners are counter-clockwise, negative when they are clockwise, and zero
/// when they are collinear or coincide.
///
/// To get the signed area of a simple polygon with corners `v[0]` to
/// `v[n - 1]`, sum `triangle_signed_area_vec2f(v[0], v[i], v[i + 1])` for `i`
/// from 1 to `n - 2`. The polygon need not be convex.
///
/// For nearly collinear corners, rounding can give the wrong sign or zero; use
/// `orient2d_grid_i32` from `nibe_gpu::geom::predicates` when the sign must be
/// exact.
///
/// @family triangle_signed_area
/// @variant type=vec2f
@must_use public fn triangle_signed_area_vec2f(a: vec2f, b: vec2f, c: vec2f) -> f32 {
    let ab = b - a;
    let ac = c - a;
    return 0.5 * cross_vec2f(ab, ac);
}

/// Returns the nonnegative area of the triangle with corners `a`, `b`, and
/// `c`, regardless of their order. Corners on a straight line or at the same
/// point give zero.
///
/// The area is exact for small integer coordinates. When the corners are
/// nearly on a straight line, rounding can give zero or a small nonzero area.
///
/// @family triangle_area
/// @variant type=vec2f
@must_use public fn triangle_area_vec2f(a: vec2f, b: vec2f, c: vec2f) -> f32 {
    return abs(triangle_signed_area_vec2f(a, b, c));
}

/// Returns the triangle's quality, `4 * sqrt(3) * area / (sum of squared edge
/// lengths)`: 1 for an equilateral triangle, smaller for less regular shapes,
/// and 0 for collinear corners.
///
/// The result is never negative or above 1, and doesn't depend on the corner
/// order up to rounding.
///
/// Returns 0 when the computed doubled area is below 2^-126 in magnitude. This
/// covers collinear and coincident corners, and also very small or nearly
/// collinear triangles whose doubled area underflows.
///
/// @family triangle_quality
/// @variant type=vec2f
@must_use public fn triangle_quality_vec2f(a: vec2f, b: vec2f, c: vec2f) -> f32 {
    let ab = b - a;
    let bc = c - b;
    let ca = a - c;
    // Degenerate or underflowing triangles first.

    let doubled_area = abs(cross_vec2f(ab, bc));
    if doubled_area < min_normal {
        return 0.0;
    }

    // 4 * sqrt(3) * area is 2 * sqrt(3) times the doubled area. The sum of
    // squared edges is at least that large, so it is normal here.
    let squared_edges = dot(ab, ab) + dot(bc, bc) + dot(ca, ca);
    return min(2.0 * sqrt_3 * doubled_area / squared_edges, 1.0);
}

/// Returns the triangle's quality, `4 * sqrt(3) * area / (sum of squared edge
/// lengths)`: 1 for an equilateral triangle, smaller for less regular shapes,
/// and 0 for collinear corners.
///
/// The result is never negative or above 1, and doesn't depend on the corner
/// order up to rounding.
///
/// Returns 0 when the computed squared length of `cross(b - a, c - b)`, the
/// squared doubled area, is below 2^-126. This covers collinear and coincident
/// corners, and also very small or nearly collinear triangles whose squared
/// doubled area underflows.
///
/// Requires each nonzero coordinate difference between the corners to be from
/// 2^-31 to 2^30 in magnitude, about 4.7e-10 to 1.1e9, so products of four
/// differences stay normal and their sums stay finite.
///
/// @family triangle_quality
/// @variant type=vec3f
@must_use public fn triangle_quality_vec3f(a: vec3f, b: vec3f, c: vec3f) -> f32 {
    let ab = b - a;
    let bc = c - b;
    let ca = a - c;
    // Degenerate or underflowing triangles first.

    let normal = cross(ab, bc);
    let normal_squared = dot(normal, normal);
    if normal_squared < min_normal {
        return 0.0;
    }
    let doubled_area = sqrt(normal_squared);

    // 4 * sqrt(3) * area is 2 * sqrt(3) times the doubled area. The sum of
    // squared edges is at least that large, so it is normal here.
    let squared_edges = dot(ab, ab) + dot(bc, bc) + dot(ca, ca);
    return min(2.0 * sqrt_3 * doubled_area / squared_edges, 1.0);
}
