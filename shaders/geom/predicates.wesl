// Generated from src/shaders/geom/predicates.wesl.j2. Do not edit.
//! Orientation and incircle tests: which side of a line or plane a point lies
//! on, and whether a point lies inside a circle through three others.
//!
//! These are the decisions behind Delaunay triangulation, point location and
//! convex hulls. A wrong answer there can corrupt a mesh, so the module offers
//! two kinds of function:
//!
//! - **Exact tests on grid coordinates**: `orient2d_grid_i32`,
//!   `incircle_grid_i32` and `orient3d_grid_i32` take integer coordinates and
//!   return `-1`, `0` or `1`. The answer is always correct, including `0` for
//!   exactly collinear, cocircular or coplanar points.
//! - **Estimates**: `orient2d_estimate`, `incircle_estimate` and
//!   `orient3d_estimate` take `f32` coordinates and return the determinant
//!   itself. Their sign can be wrong when the points are close to degenerate.
//!   WGSL lets the compiler reorder and fuse floating-point arithmetic and flush
//!   tiny values to zero, so no error bound is promised. Use them where an
//!   occasional wrong answer is harmless, or call the exact test when an
//!   estimate is small.
//!
//! Orientation follows the usual convention, with x to the right and y up:
//! `a`, `b`, `c` are counter-clockwise when they turn left.
//!
//! **Grid coordinates.** To use the exact tests, convert positions to integers
//! on a grid shared by everything that must agree:
//!
//! - Use a power-of-two grid spacing, so the conversion is exact.
//! - Use one global phase: every position snaps to the same set of grid points.
//! - When positions are stored relative to chunk origins, place every origin on
//!   a whole grid step. A point shared by two chunks then has coordinates that
//!   differ by a whole number of steps, and every test gives the same answer in
//!   either chunk.
//!
//! The exact tests require that, on each axis, the largest and smallest
//! coordinate among their arguments differ by at most 2^31 - 1 grid steps.
//! Every coordinate difference then fits in an `i32`. Points that span more
//! give unspecified results.
//!
//! The estimates require finite inputs; NaNs and infinities are outside their
//! supported domain.

import fisher::math::integer::wide::{
    add_i128,
    add_i64,
    i64_from_i32,
    mul_wide_i32,
    mul_wide_i64,
    sign_i128,
    sign_i64,
    sub_i64
};

// Returns `p.x * q.y - p.y * q.x` exactly as a signed 64-bit number. Requires
// components no larger than 2^31 - 1 in magnitude, so the result fits.
fn cross_i64(p: vec2i, q: vec2i) -> vec2u {
    return sub_i64(mul_wide_i32(p.x, q.y), mul_wide_i32(p.y, q.x));
}

/// Returns `1` when `a`, `b`, `c` are counter-clockwise, `-1` when they are
/// clockwise, and `0` when they are collinear, including when two or more
/// coincide.
///
/// Equivalently, the sign says whether `c` lies left of (`1`), right of (`-1`)
/// or on (`0`) the line from `a` through `b`.
///
/// The result is exact. Requires, on each axis, the largest and smallest
/// coordinate among `a`, `b` and `c` to differ by at most 2^31 - 1.
///
@must_use public fn orient2d_grid_i32(a: vec2i, b: vec2i, c: vec2i) -> i32 {
    // Each product is below 2^62 in magnitude, so the difference fits in 64 bits.
    return sign_i64(cross_i64(b - a, c - a));
}

/// Returns `1` when `d` lies strictly inside the circle through `a`, `b` and
/// `c`, `-1` when it lies strictly outside, and `0` when it lies on the
/// circle. This holds when `a`, `b`, `c` are counter-clockwise; when they are
/// clockwise, the signs swap.
///
/// Check the orientation of `a`, `b`, `c` with `orient2d_grid_i32` first:
///
/// - When `a`, `b`, `c` are collinear and distinct, the result is `0` for `d`
///   on their line. Otherwise it is nonzero but is not an inside or outside
///   answer.
/// - When two of `a`, `b`, `c` coincide, the result is `0`.
///
/// Four cocircular points give `0`. Breaking that tie, for example to choose
/// between the two diagonals of a cocircular quadrilateral, is up to the
/// caller.
///
/// The result is exact. Requires, on each axis, the largest and smallest
/// coordinate among `a`, `b`, `c` and `d` to differ by at most 2^31 - 1.
///
@must_use public fn incircle_grid_i32(a: vec2i, b: vec2i, c: vec2i, d: vec2i) -> i32 {
    // Lift each point, relative to `d`, onto the paraboloid z = x^2 + y^2. The
    // lifts are below 2^63 and fit a signed 64-bit number.
    let ad = a - d;
    let bd = b - d;
    let cd = c - d;
    let a_lift = add_i64(mul_wide_i32(ad.x, ad.x), mul_wide_i32(ad.y, ad.y));
    let b_lift = add_i64(mul_wide_i32(bd.x, bd.x), mul_wide_i32(bd.y, bd.y));
    let c_lift = add_i64(mul_wide_i32(cd.x, cd.x), mul_wide_i32(cd.y, cd.y));

    // Expand the 3x3 determinant along the lift column. Each product is below
    // 2^126 in magnitude.
    //
    // The full determinant is at most L^4 in magnitude for a span of L grid
    // steps, below 2^124. It equals the 4x4 determinant with rows
    // (x, y, x^2 + y^2, 1). Column operations that leave it unchanged centre x
    // and y on the middle of their range, to at most L/2 in magnitude, and turn
    // the lift column into (x - cx)^2 + (y - cy)^2 - L^2/4, at most L^2/4 in
    // magnitude. Hadamard's bound, the product of the column lengths, is then
    // L * L * (L^2 / 2) * 2 = L^4. So the wrapping 128-bit sum is exact even if
    // a partial sum wraps.
    let a_term = mul_wide_i64(a_lift, cross_i64(bd, cd));
    let b_term = mul_wide_i64(b_lift, cross_i64(cd, ad));
    let c_term = mul_wide_i64(c_lift, cross_i64(ad, bd));
    return sign_i128(add_i128(add_i128(a_term, b_term), c_term));
}

/// Returns `1` when `d` lies on the side of the plane through `a`, `b` and `c`
/// from which `a`, `b`, `c` appear counter-clockwise, `-1` when it lies on the
/// other side, and `0` when the four points are coplanar, including when `a`,
/// `b` and `c` are collinear.
///
/// This is the sign of `dot(cross(b - a, c - a), d - a)`: `1` when `d` is on the
/// side that `triangle_area_vector` from `fisher::geom::triangle` points to.
/// Note that some libraries, including Shewchuk's predicates, use the opposite
/// sign.
///
/// The result is exact. Requires, on each axis, the largest and smallest
/// coordinate among `a`, `b`, `c` and `d` to differ by at most 2^31 - 1.
///
@must_use public fn orient3d_grid_i32(a: vec3i, b: vec3i, c: vec3i, d: vec3i) -> i32 {
    // Each cross-product component fits in 64 bits, and the determinant is at
    // most 2 * L^3 in magnitude for a span of L grid steps, below 2^94.
    let u = b - a;
    let v = c - a;
    let w = d - a;
    let normal_x = cross_i64(u.yz, v.yz);
    let normal_y = cross_i64(u.zx, v.zx);
    let normal_z = cross_i64(u.xy, v.xy);
    let x_term = mul_wide_i64(normal_x, i64_from_i32(w.x));
    let y_term = mul_wide_i64(normal_y, i64_from_i32(w.y));
    let z_term = mul_wide_i64(normal_z, i64_from_i32(w.z));
    return sign_i128(add_i128(add_i128(x_term, y_term), z_term));
}

/// Returns an estimate of `cross(b - a, c - a)`, twice the signed area of the
/// triangle `a`, `b`, `c`: positive when they are counter-clockwise, negative
/// when they are clockwise, and near zero when they are nearly collinear.
///
/// No error bound is promised, so the sign of a small result can be wrong. Use
/// `orient2d_grid_i32` when the decision must be exact.
///
/// @family orient2d_estimate
/// @variant type=vec2f
@must_use public fn orient2d_estimate_vec2f(a: vec2f, b: vec2f, c: vec2f) -> f32 {
    let u = b - a;
    let v = c - a;
    return u.x * v.y - u.y * v.x;
}

/// Returns an estimate of the incircle determinant: positive when `d` lies
/// inside the circle through the counter-clockwise `a`, `b` and `c`, negative
/// outside, and near zero near the circle. The signs swap when `a`, `b`, `c`
/// are clockwise.
///
/// The magnitude grows with the fourth power of the distances between the
/// points; it is not a distance. Requires distances whose fourth power stays
/// within the `f32` range, below about 1e9.
///
/// No error bound is promised, so the sign of a small result can be wrong. Use
/// `incircle_grid_i32` when the decision must be exact.
///
/// @family incircle_estimate
/// @variant type=vec2f
@must_use public fn incircle_estimate_vec2f(a: vec2f, b: vec2f, c: vec2f, d: vec2f) -> f32 {
    let ad = a - d;
    let bd = b - d;
    let cd = c - d;
    let a_term = dot(ad, ad) * (bd.x * cd.y - bd.y * cd.x);
    let b_term = dot(bd, bd) * (cd.x * ad.y - cd.y * ad.x);
    let c_term = dot(cd, cd) * (ad.x * bd.y - ad.y * bd.x);
    return a_term + b_term + c_term;
}

/// Returns an estimate of `dot(cross(b - a, c - a), d - a)`, six times the
/// signed volume of the tetrahedron `a`, `b`, `c`, `d`: positive when `d` lies
/// on the side of the plane through `a`, `b` and `c` from which they appear
/// counter-clockwise, negative on the other side, and near zero near the plane.
///
/// No error bound is promised, so the sign of a small result can be wrong. Use
/// `orient3d_grid_i32` when the decision must be exact.
///
/// @family orient3d_estimate
/// @variant type=vec3f
@must_use public fn orient3d_estimate_vec3f(a: vec3f, b: vec3f, c: vec3f, d: vec3f) -> f32 {
    return dot(cross(b - a, c - a), d - a);
}
