// Generated from src/shaders/geom/triangle.wesl.j2. Do not edit.
//! [Centroid](https://en.wikipedia.org/wiki/Centroid), area, [normal](https://en.wikipedia.org/wiki/Normal_%28geometry%29), and corner angles of a triangle given by its three
//! corners. Also finds where a [ray](https://en.wikipedia.org/wiki/Ray_casting) hits the triangle and which point on it is nearest to a query point.
//!
//! `triangle_ray_intersection` finds ray hits; `triangle_closest_point` finds
//! nearest points. For a hit or nearest point, they return [barycentric coordinates](https://en.wikipedia.org/wiki/Barycentric_coordinate_system):
//! weights `(wa, wb, wc)` for corners `a`, `b`, and `c`. The weights sum to 1
//! up to rounding and describe the point `wa * a + wb * b + wc * c`.
//! Use `barycentric_interpolate` from `nibe_gpu::geom::barycentric` to blend
//! corner values, such as normals or texture coordinates, at that point:
//!
//! ```wesl
//! import nibe_gpu::geom::triangle::triangle_ray_intersection_vec3f;
//! import nibe_gpu::geom::barycentric::barycentric_interpolate_vec3f;
//!
//! // Blends the corner normals at a hit with t in [0, 100], then normalizes
//! // the result. The blended normal must be nonzero. Returns zero on a miss.
//! fn shading_normal(a: vec3f, b: vec3f, c: vec3f, normals: array<vec3f, 3>, origin: vec3f, direction: vec3f) -> vec3f {
//!     let hit = triangle_ray_intersection_vec3f(a, b, c, origin, direction, 0.0, 100.0);
//!     if (!hit.hit) {
//!         return vec3f(0.0);
//!     }
//!     return normalize(barycentric_interpolate_vec3f(hit.weights, normals[0], normals[1], normals[2]));
//! }
//! ```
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
import nibe_gpu::geom::segment::{segment_closest_parameter_vec2f, segment_closest_parameter_vec3f};

// Provenance: original Nibe implementations written from memory of published
// algorithms. The ray test follows Woop, Benthin and Wald, "Watertight
// Ray/Triangle Intersection", JCGT 2013. The paper requires that reversing
// an edge's endpoints exactly negate its test result, so rays cannot slip
// between triangles sharing that edge. A fixed endpoint order preserves this
// property here, even when the compiler fuses multiplication and addition.
// The closest-point test follows the corner, edge and interior regions in
// Ericson, Real-Time Collision Detection, section 5.1.5.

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

// Settings for viewing the triangle along the ray. `axes` lists the original
// axes in local x/y/z order. `shear` removes sideways ray motion, and `along`
// stores the ray direction's component on the chosen z axis.
struct RayShear {
    axes: vec3u,
    shear: vec2f,
    along: f32,
}

// Chooses a view along the nonzero `direction`, using its largest-magnitude
// component as local z. For a negative component, swapping x and y keeps the
// projected area's sign consistent with the triangle's front and back faces.
fn ray_shear(direction: vec3f) -> RayShear {
    let size = abs(direction);
    var kz = 2u;
    if size.x >= size.y && size.x >= size.z {
        kz = 0u;
    } else if size.y >= size.z {
        kz = 1u;
    }
    var kx = (kz + 1u) % 3u;
    var ky = (kx + 1u) % 3u;
    if direction[kz] < 0.0 {
        let swap = kx;
        kx = ky;
        ky = swap;
    }
    let along = direction[kz];
    return RayShear(vec3u(kx, ky, kz), vec2f(direction[kx], direction[ky]) / along, along);
}

// Moves a corner into coordinates where the ray starts at zero and follows
// local z. Applying the same transform to shared corners gives identical
// coordinates for neighbouring triangles tested against the same ray.
fn sheared_corner(corner: vec3f, origin: vec3f, ray: RayShear) -> vec3f {
    let offset = corner - origin;
    let z = offset[ray.axes.z];
    return vec3f(offset[ray.axes.x] - ray.shear.x * z, offset[ray.axes.y] - ray.shear.y * z, z);
}

// Returns `q.x * p.y - q.y * p.x`; its sign tells which side of the
// projected edge contains the ray. Sorting endpoints makes a reversed edge
// use the same arithmetic and then the opposite sign, even if the compiler
// combines multiplication and subtraction into one operation.
fn edge_function(p: vec2f, q: vec2f) -> f32 {
    let swapped = p.x > q.x || (p.x == q.x && p.y > q.y);
    let low = select(p, q, swapped);
    let high = select(q, p, swapped);
    let area = high.x * low.y - high.y * low.x;
    return select(area, -area, swapped);
}

/// The hit or miss result from `triangle_ray_intersection_vec3f`, including
/// the hit location and which face was hit.
/// @family TriangleRayHit
/// @variant type=vec3f
public struct TriangleRayHit_vec3f {
    /// Whether the ray hit the triangle between `t_min` and `t_max`, inclusive.
    hit: bool,

    /// Ray parameter at the hit: `origin + t * direction` locates the point.
    /// This is a distance only when `direction` has unit length. Zero on a miss.
    t: f32,

    /// Corner weights in `(a, b, c)` order. On a hit, each lies in `[0, 1]`
    /// and they sum to 1 up to rounding. All three are zero on a miss.
    weights: vec3f,

    /// Whether the ray hit the front face: the side from which `a`, `b`, `c`
    /// appear counter-clockwise. A front hit has
    /// `dot(direction, cross(b - a, c - a)) < 0`. False on a miss.
    front: bool,
}

/// Finds where a ray meets triangle `a`, `b`, `c`. A hit must lie at
/// `origin + t * direction` with `t_min <= t <= t_max`.
///
/// `direction` must be nonzero but need not have unit length. The parameter
/// `t` measures multiples of `direction`; it is a distance only for a unit
/// direction. Negative `t` values describe points behind `origin`.
///
/// - On a hit, `hit` is `true`; `t` and `weights` locate the intersection.
///   Both faces can be hit. Use `front` to distinguish them or reject back faces.
/// - On a miss, `hit` and `front` are `false`, and `t` and all weights are zero.
///   Intersections outside the range miss. If `t_min > t_max`, every ray misses.
///
/// For the hit point, `barycentric_interpolate_vec3f(weights, a, b, c)` from
/// `nibe_gpu::geom::barycentric` is more accurate than `origin + t * direction`.
///
/// The test is watertight, meaning rounding leaves no gaps between triangles that
/// share an edge with identical corner values, in either order. A ray through
/// that edge hits at least one triangle. The same applies to a corner surrounded
/// by a fan of triangles. A ray exactly on an edge or corner can hit every
/// triangle sharing it. This guarantee requires testing the same ray, with the
/// same arguments, against each triangle in the same shader. It does not cover
/// the triangles that always miss, described next.
///
/// These triangles always miss:
///
/// - **Coincident corners**: two or more corners occupy the same point.
/// - **Zero area**: the computed squared length of `cross(b - a, c - a)` is
///   below $`2^{-126}`$. Corners on a straight line meet this condition when
///   the cross product is exact, as for small integer coordinates. Otherwise,
///   rounding may make corners on or nearly on a line count as a thin triangle
///   that a ray through its corners or edges can hit.
/// - **Edge-on**: viewed along the ray, the triangle appears too thin to hit.
///   The test aligns the ray with the axis of its largest direction component
///   and projects the triangle onto the other two axes. It misses when the
///   computed doubled area of this projection has magnitude below
///   $`2^{-126}`$, as when the ray lies in the triangle's plane. Such a ray
///   can miss this triangle without hitting any neighbouring triangle.
///
/// How rounding affects the result:
///
/// - Within a few [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place)
///   (spacings between representable numbers) of an edge, rounding can change
///   whether a ray hits, but never so that it falls between two triangles.
/// - A ray computed to lie exactly on an edge counts as a hit. For a very small
///   or needle-shaped triangle far from `origin`, rounding can make a ray that
///   misses by much more than a few ULP appear to lie on an edge. Such rays
///   usually miss the triangle's bounding box. A
///   [BVH](https://en.wikipedia.org/wiki/Bounding_volume_hierarchy), which uses
///   boxes to skip groups of triangles, therefore rarely tests them.
/// - Rounding acts as if the corners moved slightly, so a hit point can lie
///   slightly outside the box around `a`, `b` and `c`. A BVH must enlarge its
///   boxes, or test them conservatively, to find every hit.
/// - Errors in `t` and `weights` grow as the triangle turns edge-on.
///
/// A ray that starts on the triangle, such as a shadow ray leaving a hit point,
/// can hit that triangle again near `t = 0` when `t_min` is 0. Start such a ray
/// with a small positive `t_min`, or move its origin off the surface.
///
/// Each nonzero coordinate difference between `a`, `b` and `c` must have
/// magnitude from $`2^{-31}`$ to $`2^{30}`$ (about `4.7e-10` to `1.1e9`), so the
/// zero-area test stays finite and exact for zero-area triangles with small
/// integer corners.
///
/// Known issue: on Metal through wgpu, fast math can change `hit` for rays
/// within a few ULP of an edge. It can also evaluate a shared edge differently
/// for the two triangles, so the watertight guarantee is not promised there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_ray_intersection
/// @variant type=vec3f
@must_use
public fn triangle_ray_intersection_vec3f(
    a: vec3f,
    b: vec3f,
    c: vec3f,
    origin: vec3f,
    direction: vec3f,
    t_min: f32,
    t_max: f32,
) -> TriangleRayHit_vec3f {
    let miss = TriangleRayHit_vec3f(false, 0.0, vec3f(0.0), false);

    // Check for zero area before changing coordinates, since rounding in that
    // change can make a line appear to have area. Check equal corners directly:
    // a fused multiply-add can give even these a tiny nonzero cross product.
    let coincident = all(a == b) || all(b == c) || all(c == a);
    let area_vector = triangle_area_vector_vec3f(a, b, c);
    if coincident || dot(area_vector, area_vector) < min_normal {
        return miss;
    }

    // View the corners from the ray origin, with the ray along local z.
    let ray = ray_shear(direction);
    let sa = sheared_corner(a, origin, ray);
    let sb = sheared_corner(b, origin, ray);
    let sc = sheared_corner(c, origin, ray);

    // Mixed edge signs put the ray outside the triangle. Otherwise, dividing
    // these values by their sum gives the corner weights.
    let edges = vec3f(
            edge_function(sb.xy, sc.xy),
            edge_function(sc.xy, sa.xy),
            edge_function(sa.xy, sb.xy),
        );
    let determinant = edges.x + edges.y + edges.z;
    let mixed = any(edges < vec3f(0.0)) && any(edges > vec3f(0.0));
    if mixed || abs(determinant) < min_normal {
        return miss;
    }

    // Find the hit location from the corner weights and check its ray
    // parameter against the requested interval.
    let weights = edges / determinant;
    let t = dot(weights, vec3f(sa.z, sb.z, sc.z)) / ray.along;
    if !(t >= t_min && t <= t_max) {
        return miss;
    }
    return TriangleRayHit_vec3f(true, t, weights, determinant > 0.0);
}

// Returns `numerator / denominator` limited to `[0, 1]`.
// Requires a nonnegative denominator. Check the limits before dividing so
// an oversized quotient cannot overflow. With a zero denominator, return
// 0 for a nonpositive numerator and 1 otherwise.
fn clamped_ratio(numerator: f32, denominator: f32) -> f32 {
    if numerator <= 0.0 {
        return 0.0;
    }
    if numerator >= denominator {
        return 1.0;
    }
    return numerator / denominator;
}

/// The result of `triangle_closest_point_vec2f`: corner weights locating
/// the nearest point on the triangle, and its squared distance from the query.
/// @family TriangleClosestPoint
/// @variant type=vec2f
public struct TriangleClosestPoint_vec2f {
    /// Weights in `(a, b, c)` order, locating `weights.x * a + weights.y * b
    /// + weights.z * c`. Each lies in `[0, 1]`; they sum to 1 up to rounding.
    weights: vec3f,

    /// Squared distance from the query to the returned point. Take its square
    /// root to get the distance in the same units as the input coordinates.
    distance_squared: f32,
}

// Finds the nearest point among the triangle's three edges and returns its
// corner weights. Equal computed distances favour `a b`, then `b c`, then
// `c a`. This also handles triangles collapsed to a line or a point.
fn closest_edge_weights_vec2f(p: vec2f, a: vec2f, b: vec2f, c: vec2f) -> vec3f {
    let t_ab = segment_closest_parameter_vec2f(p, a, b);
    let t_bc = segment_closest_parameter_vec2f(p, b, c);
    let t_ca = segment_closest_parameter_vec2f(p, c, a);
    let off_ab = (p - a) - (b - a) * t_ab;
    let off_bc = (p - b) - (c - b) * t_bc;
    let off_ca = (p - c) - (a - c) * t_ca;
    let d_ab = dot(off_ab, off_ab);
    let d_bc = dot(off_bc, off_bc);
    let d_ca = dot(off_ca, off_ca);
    var weights = vec3f(1.0 - t_ab, t_ab, 0.0);
    var best = d_ab;
    if d_bc < best {
        weights = vec3f(0.0, 1.0 - t_bc, t_bc);
        best = d_bc;
    }
    if d_ca < best {
        weights = vec3f(t_ca, 0.0, 1.0 - t_ca);
    }
    return weights;
}

// Returns the given corner weights and the squared distance from `p` to
// the point they describe.
fn weighted_result_vec2f(
    p: vec2f,
    a: vec2f,
    b: vec2f,
    c: vec2f,
    weights: vec3f,
) -> TriangleClosestPoint_vec2f {
    // Subtract `a` first to preserve small distances when the triangle and
    // query are far from the coordinate origin.
    let offset = (p - a) - (b - a) * weights.y - (c - a) * weights.z;
    return TriangleClosestPoint_vec2f(weights, dot(offset, offset));
}

// Returns the nearest point's corner weights and squared distance from `p`.
// Checks corners first, then edges, then the interior. Measuring each region
// from `a` avoids inconsistent rounding that could select the wrong region
// for a distant query.
fn closest_point_vec2f(p: vec2f, a: vec2f, b: vec2f, c: vec2f) -> TriangleClosestPoint_vec2f {
    let ab = b - a;
    let ac = c - a;
    let bc = c - b;

    // Form the cross product at the corner opposite the longest edge to
    // reduce rounding error for thin triangles. In 3D this gives a normal,
    // a vector perpendicular to the triangle; in 2D it gives signed doubled
    // area. Squaring it avoids subtracting nearly equal dot products.
    let ab_ab = dot(ab, ab);
    let ac_ac = dot(ac, ac);
    let bc_bc = dot(bc, bc);

    var normal = cross_vec2f(ab, ac);
    if ab_ab >= ac_ac && ab_ab >= bc_bc {
        normal = cross_vec2f(ac, bc);
    } else if ac_ac >= bc_bc {
        normal = cross_vec2f(ab, bc);
    }

    // If the computed area is too small, find the nearest point on an edge.

    let area_squared = normal * normal;

    if area_squared < min_normal {
        return weighted_result_vec2f(p, a, b, c, closest_edge_weights_vec2f(p, a, b, c));
    }

    // Return corner `a` if it is the nearest point.
    let ap = p - a;
    let d1 = dot(ab, ap);
    let d2 = dot(ac, ap);
    if d1 <= 0.0 && d2 <= 0.0 {
        return weighted_result_vec2f(p, a, b, c, vec3f(1.0, 0.0, 0.0));
    }

    // Measure along `b c` directly to retain accuracy when it is much shorter
    // than the other edges. `to_b` is positive past `b` toward `c`; `to_c` is
    // positive before `c` toward `b`. Both are distances along the edge
    // multiplied by its length.
    let across = dot(bc, ap);
    let to_b = across - dot(bc, ab);
    let to_c = dot(bc, ac) - across;

    // Return `b` or `c` if that corner is the nearest point.
    if d1 >= ab_ab && to_b <= 0.0 {
        return weighted_result_vec2f(p, a, b, c, vec3f(0.0, 1.0, 0.0));
    }
    if d2 >= ac_ac && to_c <= 0.0 {
        return weighted_result_vec2f(p, a, b, c, vec3f(0.0, 0.0, 1.0));
    }

    // Find where a perpendicular from `p` meets the triangle's plane.
    // These are its corner weights multiplied by `area_squared`. A zero or
    // negative weight places it on or outside the edge opposite that corner.

    let vc = normal * cross_vec2f(ab, ap);
    let vb = normal * cross_vec2f(ap, ac);

    let va = area_squared - vb - vc;

    // Check whether the nearest point lies on `a b`, `a c` or `b c`.
    if vc <= 0.0 && d1 >= 0.0 && d1 <= ab_ab {
        let s = clamped_ratio(d1, ab_ab);
        return weighted_result_vec2f(p, a, b, c, vec3f(1.0 - s, s, 0.0));
    }
    if vb <= 0.0 && d2 >= 0.0 && d2 <= ac_ac {
        let s = clamped_ratio(d2, ac_ac);
        return weighted_result_vec2f(p, a, b, c, vec3f(1.0 - s, 0.0, s));
    }
    if va <= 0.0 && to_b >= 0.0 && to_c >= 0.0 {
        let s = clamped_ratio(to_b, to_b + to_c);
        return weighted_result_vec2f(p, a, b, c, vec3f(0.0, 1.0 - s, s));
    }

    // The nearest point is in the interior. Clamp rounding errors below zero
    // and divide by the sum to make the weights add to 1. Use the nearest
    // edge instead if the sum is too small to divide safely.
    let face = max(vec3f(va, vb, vc), vec3f(0.0));
    let total = face.x + face.y + face.z;
    if total < min_normal {
        return weighted_result_vec2f(p, a, b, c, closest_edge_weights_vec2f(p, a, b, c));
    }

    // Measure distance to the plane directly, since thin triangles can have
    // inaccurate weights. In 2D the interior contains `p`, so its distance
    // is zero; in 3D the distance is the perpendicular height above the plane.

    return TriangleClosestPoint_vec2f(face / total, 0.0);
}

/// Returns the closest point on triangle `a`, `b`, `c` to `p`, as corner
/// weights, together with its squared distance from `p`. The triangle includes
/// its edges and interior.
///
/// If `p` is inside the triangle, the closest point is `p` itself, and the
/// distance is zero unless `p` is within rounding of an edge.
///
/// For a triangle with nonzero area, the closest point and its weights are
/// unique. Their accuracy depends on `D`, the distance from `p` to the
/// farthest corner:
///
/// - To get the distance, use `sqrt(distance_squared)`. Its error is at most
///   a few multiples of $`2^{-24} D`$, even for thin triangles.
/// - For a closest point on an edge or corner, the point described by the
///   returned weights is within a few multiples of $`2^{-24} D`$ of the true
///   closest point. For an interior point, this bound grows by
///   $`1 / \sin(\text{smallest angle})`$. A thin triangle's interior weights
///   are therefore much less precise than its distance.
/// - When `p` is far from the triangle compared with the triangle's size,
///   these errors can exceed the triangle's size. The weights can then select
///   any nearby part of it, such as a corner instead of the middle of an edge.
///
/// A triangle counts as having zero area when its computed doubled area,
/// squared, is below $`2^{-126}`$. The doubled area is the length of the cross
/// product of two edges. Corners at the same point always meet this condition.
/// Corners on a straight line do so when the cross product is exact, as for
/// small integer coordinates; rounding can otherwise give a nonzero area.
///
/// For a triangle treated as zero-area, the result comes from the nearest
/// edge, with zero weight for the opposite corner. Equal computed distances
/// favour `a b`, then `b c`, then `c a`. A zero-length edge represents its
/// starting corner, as in `nibe_gpu::geom::segment`.
///
/// Each nonzero coordinate difference between `p`, `a`, `b` and `c` must have
/// magnitude from $`2^{-31}`$ to $`2^{30}`$ (about `4.7e-10` to `1.1e9`).
/// This keeps products of four differences normal and their sums finite.
///
/// @family triangle_closest_point
/// @variant type=vec2f
@must_use
public fn triangle_closest_point_vec2f(
    p: vec2f,
    a: vec2f,
    b: vec2f,
    c: vec2f,
) -> TriangleClosestPoint_vec2f {
    return closest_point_vec2f(p, a, b, c);
}

/// The result of `triangle_closest_point_vec3f`: corner weights locating
/// the nearest point on the triangle, and its squared distance from the query.
/// @family TriangleClosestPoint
/// @variant type=vec3f
public struct TriangleClosestPoint_vec3f {
    /// Weights in `(a, b, c)` order, locating `weights.x * a + weights.y * b
    /// + weights.z * c`. Each lies in `[0, 1]`; they sum to 1 up to rounding.
    weights: vec3f,

    /// Squared distance from the query to the returned point. Take its square
    /// root to get the distance in the same units as the input coordinates.
    distance_squared: f32,
}

// Finds the nearest point among the triangle's three edges and returns its
// corner weights. Equal computed distances favour `a b`, then `b c`, then
// `c a`. This also handles triangles collapsed to a line or a point.
fn closest_edge_weights_vec3f(p: vec3f, a: vec3f, b: vec3f, c: vec3f) -> vec3f {
    let t_ab = segment_closest_parameter_vec3f(p, a, b);
    let t_bc = segment_closest_parameter_vec3f(p, b, c);
    let t_ca = segment_closest_parameter_vec3f(p, c, a);
    let off_ab = (p - a) - (b - a) * t_ab;
    let off_bc = (p - b) - (c - b) * t_bc;
    let off_ca = (p - c) - (a - c) * t_ca;
    let d_ab = dot(off_ab, off_ab);
    let d_bc = dot(off_bc, off_bc);
    let d_ca = dot(off_ca, off_ca);
    var weights = vec3f(1.0 - t_ab, t_ab, 0.0);
    var best = d_ab;
    if d_bc < best {
        weights = vec3f(0.0, 1.0 - t_bc, t_bc);
        best = d_bc;
    }
    if d_ca < best {
        weights = vec3f(t_ca, 0.0, 1.0 - t_ca);
    }
    return weights;
}

// Returns the given corner weights and the squared distance from `p` to
// the point they describe.
fn weighted_result_vec3f(
    p: vec3f,
    a: vec3f,
    b: vec3f,
    c: vec3f,
    weights: vec3f,
) -> TriangleClosestPoint_vec3f {
    // Subtract `a` first to preserve small distances when the triangle and
    // query are far from the coordinate origin.
    let offset = (p - a) - (b - a) * weights.y - (c - a) * weights.z;
    return TriangleClosestPoint_vec3f(weights, dot(offset, offset));
}

// Returns the nearest point's corner weights and squared distance from `p`.
// Checks corners first, then edges, then the interior. Measuring each region
// from `a` avoids inconsistent rounding that could select the wrong region
// for a distant query.
fn closest_point_vec3f(p: vec3f, a: vec3f, b: vec3f, c: vec3f) -> TriangleClosestPoint_vec3f {
    let ab = b - a;
    let ac = c - a;
    let bc = c - b;

    // Form the cross product at the corner opposite the longest edge to
    // reduce rounding error for thin triangles. In 3D this gives a normal,
    // a vector perpendicular to the triangle; in 2D it gives signed doubled
    // area. Squaring it avoids subtracting nearly equal dot products.
    let ab_ab = dot(ab, ab);
    let ac_ac = dot(ac, ac);
    let bc_bc = dot(bc, bc);

    var normal = cross(ab, ac);
    if ab_ab >= ac_ac && ab_ab >= bc_bc {
        normal = cross(ac, bc);
    } else if ac_ac >= bc_bc {
        normal = cross(ab, bc);
    }

    // If the computed area is too small, find the nearest point on an edge.

    let area_squared = dot(normal, normal);

    if area_squared < min_normal {
        return weighted_result_vec3f(p, a, b, c, closest_edge_weights_vec3f(p, a, b, c));
    }

    // Return corner `a` if it is the nearest point.
    let ap = p - a;
    let d1 = dot(ab, ap);
    let d2 = dot(ac, ap);
    if d1 <= 0.0 && d2 <= 0.0 {
        return weighted_result_vec3f(p, a, b, c, vec3f(1.0, 0.0, 0.0));
    }

    // Measure along `b c` directly to retain accuracy when it is much shorter
    // than the other edges. `to_b` is positive past `b` toward `c`; `to_c` is
    // positive before `c` toward `b`. Both are distances along the edge
    // multiplied by its length.
    let across = dot(bc, ap);
    let to_b = across - dot(bc, ab);
    let to_c = dot(bc, ac) - across;

    // Return `b` or `c` if that corner is the nearest point.
    if d1 >= ab_ab && to_b <= 0.0 {
        return weighted_result_vec3f(p, a, b, c, vec3f(0.0, 1.0, 0.0));
    }
    if d2 >= ac_ac && to_c <= 0.0 {
        return weighted_result_vec3f(p, a, b, c, vec3f(0.0, 0.0, 1.0));
    }

    // Find where a perpendicular from `p` meets the triangle's plane.
    // These are its corner weights multiplied by `area_squared`. A zero or
    // negative weight places it on or outside the edge opposite that corner.

    let vc = dot(normal, cross(ab, ap));
    let vb = dot(normal, cross(ap, ac));

    let va = area_squared - vb - vc;

    // Check whether the nearest point lies on `a b`, `a c` or `b c`.
    if vc <= 0.0 && d1 >= 0.0 && d1 <= ab_ab {
        let s = clamped_ratio(d1, ab_ab);
        return weighted_result_vec3f(p, a, b, c, vec3f(1.0 - s, s, 0.0));
    }
    if vb <= 0.0 && d2 >= 0.0 && d2 <= ac_ac {
        let s = clamped_ratio(d2, ac_ac);
        return weighted_result_vec3f(p, a, b, c, vec3f(1.0 - s, 0.0, s));
    }
    if va <= 0.0 && to_b >= 0.0 && to_c >= 0.0 {
        let s = clamped_ratio(to_b, to_b + to_c);
        return weighted_result_vec3f(p, a, b, c, vec3f(0.0, 1.0 - s, s));
    }

    // The nearest point is in the interior. Clamp rounding errors below zero
    // and divide by the sum to make the weights add to 1. Use the nearest
    // edge instead if the sum is too small to divide safely.
    let face = max(vec3f(va, vb, vc), vec3f(0.0));
    let total = face.x + face.y + face.z;
    if total < min_normal {
        return weighted_result_vec3f(p, a, b, c, closest_edge_weights_vec3f(p, a, b, c));
    }

    // Measure distance to the plane directly, since thin triangles can have
    // inaccurate weights. In 2D the interior contains `p`, so its distance
    // is zero; in 3D the distance is the perpendicular height above the plane.

    let height = dot(ap, normal) / sqrt(area_squared);
    return TriangleClosestPoint_vec3f(face / total, height * height);
}

/// Returns the closest point on triangle `a`, `b`, `c` to `p`, as corner
/// weights, together with its squared distance from `p`. The triangle includes
/// its edges and interior.
///
/// Drop a perpendicular from `p` to the triangle's plane. If it lands inside
/// the triangle, that is the closest point.
///
/// For a triangle with nonzero area, the closest point and its weights are
/// unique. Their accuracy depends on `D`, the distance from `p` to the
/// farthest corner:
///
/// - To get the distance, use `sqrt(distance_squared)`. Its error is at most
///   a few multiples of $`2^{-24} D / \sin(\text{largest angle})`$.
///   When the largest angle is not close to 180°, this reduces to a few
///   multiples of $`2^{-24} D`$. This includes needles: long, thin triangles
///   whose largest angle is near 90°. Slivers, with all three corners nearly
///   on a line and a largest angle close to 180°, lose accuracy in the
///   triangle's plane and therefore in the distance to a point above it.
/// - For a closest point on an edge or corner, the point described by the
///   returned weights is within a few multiples of $`2^{-24} D`$ of the true
///   closest point. For an interior point, this bound grows by
///   $`1 / \sin(\text{smallest angle})`$. A thin triangle's interior weights
///   are therefore much less precise than its distance.
/// - When `p` is far from the triangle compared with the triangle's size,
///   these errors can exceed the triangle's size. The weights can then select
///   any nearby part of it, such as a corner instead of the middle of an edge.
///
/// A triangle counts as having zero area when its computed doubled area,
/// squared, is below $`2^{-126}`$. The doubled area is the length of the cross
/// product of two edges. Corners at the same point always meet this condition.
/// Corners on a straight line do so when the cross product is exact, as for
/// small integer coordinates; rounding can otherwise give a nonzero area.
///
/// For a triangle treated as zero-area, the result comes from the nearest
/// edge, with zero weight for the opposite corner. Equal computed distances
/// favour `a b`, then `b c`, then `c a`. A zero-length edge represents its
/// starting corner, as in `nibe_gpu::geom::segment`.
///
/// Each nonzero coordinate difference between `p`, `a`, `b` and `c` must have
/// magnitude from $`2^{-31}`$ to $`2^{30}`$ (about `4.7e-10` to `1.1e9`).
/// This keeps products of four differences normal and their sums finite.
///
/// @family triangle_closest_point
/// @variant type=vec3f
@must_use
public fn triangle_closest_point_vec3f(
    p: vec3f,
    a: vec3f,
    b: vec3f,
    c: vec3f,
) -> TriangleClosestPoint_vec3f {
    return closest_point_vec3f(p, a, b, c);
}
