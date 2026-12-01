// Generated from src/shaders/geom/barycentric.wesl.j2. Do not edit.
//! Barycentric coordinates: where a point lies relative to a triangle's
//! corners, and values interpolated across the triangle.
//!
//! The barycentric coordinates of `p` in the triangle `a`, `b`, `c` are three
//! weights `(wa, wb, wc)` that sum to 1, with `p = wa * a + wb * b + wc * c`.
//! All three are in [0, 1] exactly when `p` lies in the triangle. The same
//! weights interpolate any value given at the corners, such as a height, a
//! colour or a normal:
//!
//! ```wesl
//! import fisher::geom::barycentric::{barycentric_interpolate_vec3f, barycentric_vec2f};
//!
//! let weights = barycentric_vec2f(p, a, b, c);
//! let colour = barycentric_interpolate_vec3f(weights, colour_a, colour_b, colour_c);
//! ```
//!
//! For terrain stored as a triangle mesh over the ground plane,
//! `triangle_height` and `triangle_gradient` give the height and slope of the
//! plane through the three corners.
//!
//! A zero-area triangle has no barycentric coordinates. The functions return
//! the documented fallback when the computed area is below about 2^-126, the
//! smallest normal `f32`. Nearly degenerate triangles give very large weights,
//! which must stay within the finite `f32` range.
//!
//! NaNs and infinities are outside the supported input domain of every
//! function.

import fisher::math::float::reciprocal::{div_or_zero_f32, div_or_zero_vec2f, div_or_zero_vec3f};

// The smallest normal `f32`, 2^-126. Doubled areas below it count as zero.
const min_normal = 1.1754943508222875e-38;

// Returns `u.x * v.y - u.y * v.x`, twice the signed area spanned by `u` and `v`.
fn cross_2d(u: vec2f, v: vec2f) -> f32 {
    return u.x * v.y - u.y * v.x;
}

// Returns twice the signed areas of the triangles `p b c`, `a p c` and
// `a b p`, measured from `p`. Their sum is twice the area of `a b c`.
fn edge_areas(p: vec2f, a: vec2f, b: vec2f, c: vec2f) -> vec3f {
    let pa = a - p;
    let pb = b - p;
    let pc = c - p;
    return vec3f(cross_2d(pb, pc), cross_2d(pc, pa), cross_2d(pa, pb));
}

/// Returns the barycentric coordinates `(wa, wb, wc)` of `p` in the triangle
/// `a`, `b`, `c`, for either corner order.
///
/// `p` may lie outside the triangle; one or two weights are then negative.
/// Returns the zero vector when twice the triangle's computed area is below
/// 2^-126 in magnitude, which covers zero-area triangles.
///
/// The weights sum to 1 up to rounding.
///
/// Requires coordinate differences between the points no larger than 2^62,
/// about 4.6e18, in magnitude, so products of two differences and their sums
/// stay finite. Nonzero differences below 2^-63 can make those products
/// subnormal, and they may flush to zero. The weights must also stay within the finite
/// `f32` range, which a point far from a nearly degenerate triangle can exceed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family barycentric
/// @variant type=vec2f
@must_use public fn barycentric_vec2f(p: vec2f, a: vec2f, b: vec2f, c: vec2f) -> vec3f {
    let area = cross_2d(b - a, c - a);
    return div_or_zero_vec3f(edge_areas(p, a, b, c), vec3f(area));
}

/// Returns the barycentric coordinates `(wa, wb, wc)` of the point in the plane
/// of the triangle `a`, `b`, `c` that is closest to `p`.
///
/// When `p` lies in the triangle's plane, the weights reproduce `p`. The
/// weights may be negative when that point lies outside the triangle. Returns
/// the zero vector for a zero-area triangle: when the computed squared area,
/// scaled by 4, is below 2^-126.
///
/// Requires coordinate differences between the points no larger than 2^30,
/// about 1.1e9, in magnitude, so products of four differences stay finite.
/// Nonzero differences below 2^-31 can make those products subnormal, and they
/// may flush to zero. The weights must also stay within the finite `f32`
/// range, which a point far from a nearly degenerate triangle can exceed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family barycentric
/// @variant type=vec3f
@must_use public fn barycentric_vec3f(p: vec3f, a: vec3f, b: vec3f, c: vec3f) -> vec3f {
    // Solve the 2x2 normal equations for the weights of `b` and `c`.
    let ab = b - a;
    let ac = c - a;
    let ap = p - a;
    let ab_ab = dot(ab, ab);
    let ab_ac = dot(ab, ac);
    let ac_ac = dot(ac, ac);
    let ap_ab = dot(ap, ab);
    let ap_ac = dot(ap, ac);
    let denominator = ab_ab * ac_ac - ab_ac * ab_ac;
    let usable = abs(denominator) >= min_normal;
    let wb = div_or_zero_f32(ac_ac * ap_ab - ab_ac * ap_ac, denominator);
    let wc = div_or_zero_f32(ab_ab * ap_ac - ab_ac * ap_ab, denominator);
    return select(vec3f(0.0), vec3f(1.0 - wb - wc, wb, wc), usable);
}

/// Returns `true` when `p` lies inside the triangle `a`, `b`, `c` or on its
/// boundary, for either corner order.
///
/// Returns `false` for every `p` when twice the triangle's computed area is
/// below 2^-126 in magnitude, which covers zero-area triangles. A point on an
/// edge shared by two triangles is inside both; for a tie rule that puts each
/// point in exactly one triangle, use `orient2d_grid_i32` from
/// `fisher::geom::predicates` on grid coordinates.
///
/// Rounding can change the result for points within a few ULP of an edge.
///
/// Requires coordinate differences between the points no larger than 2^62,
/// about 4.6e18, in magnitude, so products of two differences and their sums
/// stay finite. Nonzero differences below 2^-63 can make those products
/// subnormal, and they may flush to zero.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic. This can change the result for points very close to
/// an edge. See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family point_in_triangle
/// @variant type=vec2f
@must_use public fn point_in_triangle_vec2f(p: vec2f, a: vec2f, b: vec2f, c: vec2f) -> bool {
    // The triangle's own area decides degeneracy and orientation. Inside means
    // no edge area has the opposite sign.
    let area = cross_2d(b - a, c - a);
    let oriented = edge_areas(p, a, b, c) * sign(area);
    return abs(area) >= min_normal && all(oriented >= vec3f(0.0));
}

/// Returns `wa * a + wb * b + wc * c`, the value at barycentric coordinates
/// `weights = (wa, wb, wc)` of a quantity that takes the values `a`, `b` and
/// `c` at the triangle's corners.
///
/// Requires results and intermediate products within the finite `f32` range.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family barycentric_interpolate
/// @variant type=f32
@must_use public fn barycentric_interpolate_f32(weights: vec3f, a: f32, b: f32, c: f32) -> f32 {
    return a * weights.x + b * weights.y + c * weights.z;
}

/// Returns `wa * a + wb * b + wc * c`, the value at barycentric coordinates
/// `weights = (wa, wb, wc)` of a quantity that takes the values `a`, `b` and
/// `c` at the triangle's corners.
///
/// Works on each component separately.
///
/// Requires results and intermediate products within the finite `f32` range.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family barycentric_interpolate
/// @variant type=vec2f
@must_use
public fn barycentric_interpolate_vec2f(weights: vec3f, a: vec2f, b: vec2f, c: vec2f) -> vec2f {
    return a * weights.x + b * weights.y + c * weights.z;
}

/// Returns `wa * a + wb * b + wc * c`, the value at barycentric coordinates
/// `weights = (wa, wb, wc)` of a quantity that takes the values `a`, `b` and
/// `c` at the triangle's corners.
///
/// Works on each component separately.
///
/// Requires results and intermediate products within the finite `f32` range.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family barycentric_interpolate
/// @variant type=vec3f
@must_use
public fn barycentric_interpolate_vec3f(weights: vec3f, a: vec3f, b: vec3f, c: vec3f) -> vec3f {
    return a * weights.x + b * weights.y + c * weights.z;
}

/// Returns `wa * a + wb * b + wc * c`, the value at barycentric coordinates
/// `weights = (wa, wb, wc)` of a quantity that takes the values `a`, `b` and
/// `c` at the triangle's corners.
///
/// Works on each component separately.
///
/// Requires results and intermediate products within the finite `f32` range.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family barycentric_interpolate
/// @variant type=vec4f
@must_use
public fn barycentric_interpolate_vec4f(weights: vec3f, a: vec4f, b: vec4f, c: vec4f) -> vec4f {
    return a * weights.x + b * weights.y + c * weights.z;
}

/// Returns the height at `p` of the plane through the points `a`, `b` and `c`
/// with heights `heights.x`, `heights.y` and `heights.z`.
///
/// `p` may lie outside the triangle; the plane extends beyond it. A flat
/// triangle stays flat: when all three heights equal the same normal `f32` or
/// zero, the result is that height. Returns `heights.x` when the triangle has
/// zero area, as `barycentric_vec2f` defines it.
///
/// Requires coordinate differences between the points no larger than 2^62,
/// about 4.6e18, in magnitude, so products of two differences and their sums
/// stay finite. Nonzero differences below 2^-63 can make those products
/// subnormal, and they may flush to zero. The barycentric weights of `p`, and height
/// differences times those weights, must also stay within the finite `f32`
/// range.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_height
/// @variant type=vec2f
@must_use
public fn triangle_height_vec2f(p: vec2f, a: vec2f, b: vec2f, c: vec2f, heights: vec3f) -> f32 {
    // Interpolate differences from `heights.x`, so equal heights stay exact.
    let weights = barycentric_vec2f(p, a, b, c);
    return heights.x + dot(weights.yz, heights.yz - heights.x);
}

/// Returns the gradient of the plane through the points `a`, `b` and `c` with
/// heights `heights.x`, `heights.y` and `heights.z`: the change in height per
/// unit step along x and along y.
///
/// The gradient points uphill, and its length is the slope. Returns the zero
/// vector when twice the triangle's computed area is below 2^-126 in
/// magnitude, which covers zero-area triangles.
///
/// Requires coordinate differences between the points no larger than 2^62,
/// about 4.6e18, in magnitude, so products of two differences and their sums
/// stay finite. Nonzero differences below 2^-63 can make those products
/// subnormal, and they may flush to zero. Height differences times coordinate
/// differences, and the result, must also stay finite.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family triangle_gradient
/// @variant type=vec2f
@must_use public fn triangle_gradient_vec2f(a: vec2f, b: vec2f, c: vec2f, heights: vec3f) -> vec2f {
    // The gradient of the weight of `b` is perp(a - c) / area and that of `c` is
    // perp(b - a) / area, where perp(v) = (-v.y, v.x).
    let ca = a - c;
    let ab = b - a;
    let rise = heights.yz - heights.x;
    let scaled = rise.x * vec2f(-ca.y, ca.x) + rise.y * vec2f(-ab.y, ab.x);
    return div_or_zero_vec2f(scaled, vec2f(cross_2d(ab, c - a)));
}
