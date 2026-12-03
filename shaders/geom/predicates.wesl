// Generated from src/shaders/geom/predicates.wesl.j2. Do not edit.
//! Orientation, incircle and insphere tests: which side of a line or plane a
//! point lies on, and whether a point lies inside a circle through three others
//! or a sphere through four.
//!
//! These are the decisions behind [Delaunay triangulation](https://en.wikipedia.org/wiki/Delaunay_triangulation), [point location](https://en.wikipedia.org/wiki/Point_location) and
//! [convex hulls](https://en.wikipedia.org/wiki/Convex_hull). A wrong answer there can corrupt a mesh, so the module offers
//! two kinds of function:
//!
//! - **Exact tests on grid coordinates**: `orient2d_grid_i32`,
//!   `incircle_grid_i32`, `orient3d_grid_i32` and `insphere_grid_i32` take
//!   integer coordinates and return `-1`, `0` or `1`. The answer is always
//!   correct, including `0` for exactly [collinear](https://en.wikipedia.org/wiki/Collinearity), [cocircular](https://en.wikipedia.org/wiki/Concyclic_points), [coplanar](https://en.wikipedia.org/wiki/Coplanarity) or
//!   cospherical points.
//! - **Estimates**: `orient2d_estimate`, `incircle_estimate` and
//!   `orient3d_estimate` take `f32` coordinates and return the [determinant](https://en.wikipedia.org/wiki/Determinant)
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

import nibe_gpu::math::integer::wide::{
    add_i128,
    add_i64,
    i64_from_i32,
    mul_wide_i32,
    mul_wide_i64,
    sign_i128,
    sign_i64,
    sub_i64
};
import nibe_gpu::math::integer::wide::{Int192, add_i192, mul_wide_i128_i64, neg_i128, sign_i192};

// Returns `p.x * q.y - p.y * q.x` exactly as a signed 64-bit number. Requires
// components no larger than 2^31 - 1 in magnitude, so the result fits.
fn cross_i64(p: vec2i, q: vec2i) -> vec2u {
    return sub_i64(mul_wide_i32(p.x, q.y), mul_wide_i32(p.y, q.x));
}

// Returns `dot(cross(u, v), w)` exactly as a signed 128-bit number. Requires
// components no larger than 2^31 - 1 in magnitude and a result below 2^127 in
// magnitude.
fn triple_product_i128(u: vec3i, v: vec3i, w: vec3i) -> vec4u {
    // Each cross-product component fits in 64 bits.
    let x_term = mul_wide_i64(cross_i64(u.yz, v.yz), i64_from_i32(w.x));
    let y_term = mul_wide_i64(cross_i64(u.zx, v.zx), i64_from_i32(w.y));
    let z_term = mul_wide_i64(cross_i64(u.xy, v.xy), i64_from_i32(w.z));
    return add_i128(add_i128(x_term, y_term), z_term);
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
/// side that `triangle_area_vector` from `nibe_gpu::geom::triangle` points to.
/// Note that some libraries, including Shewchuk's predicates, use the opposite
/// sign.
///
/// The result is exact. Requires, on each axis, the largest and smallest
/// coordinate among `a`, `b`, `c` and `d` to differ by at most 2^31 - 1.
///
@must_use public fn orient3d_grid_i32(a: vec3i, b: vec3i, c: vec3i, d: vec3i) -> i32 {
    // The determinant is at most 2 * L^3 in magnitude for a span of L grid
    // steps, below 2^94.
    return sign_i128(triple_product_i128(b - a, c - a, d - a));
}

// Returns `lift * minor` as a 192-bit number, where the 64-bit `lift_x` and
// `lift_yz` sum to `lift`. Splitting the lift lets each part fit a signed
// 64-bit number.
fn lifted_term(lift_x: vec2u, lift_yz: vec2u, minor: vec4u) -> Int192 {
    return add_i192(mul_wide_i128_i64(minor, lift_x), mul_wide_i128_i64(minor, lift_yz));
}

/// Returns `1` when `e` lies strictly inside the sphere through `a`, `b`, `c`
/// and `d`, `-1` when it lies strictly outside, and `0` when it lies on the
/// sphere. This holds when `orient3d_grid_i32(a, b, c, d)` is `1`; when it is
/// `-1`, the signs swap.
///
/// Check the orientation of `a`, `b`, `c`, `d` with `orient3d_grid_i32`
/// first:
///
/// - When `a`, `b`, `c`, `d` are coplanar, the result is `0` for `e` in their
///   plane. Otherwise it may be zero or nonzero, and has no inside or outside
///   meaning.
/// - When two of `a`, `b`, `c`, `d` coincide, the result is `0`.
///
/// Five cospherical points give `0`. Breaking that tie is up to the caller.
/// Note that Shewchuk's predicates use the opposite sign for both `orient3d`
/// and `insphere`, so the two conventions agree on inside and outside.
///
/// The result is exact. Requires, on each axis, the largest and smallest
/// coordinate among `a`, `b`, `c`, `d` and `e` to differ by at most 2^31 - 1.
///
@must_use public fn insphere_grid_i32(a: vec3i, b: vec3i, c: vec3i, d: vec3i, e: vec3i) -> i32 {
    // Lift each point, relative to `e`, by its squared distance
    // x^2 + y^2 + z^2. A lift can reach 3 * L^2, above 2^63, so keep it as x^2
    // and y^2 + z^2, each of which fits a signed 64-bit number.
    let ae = a - e;
    let be = b - e;
    let ce = c - e;
    let de = d - e;
    let a_x = mul_wide_i32(ae.x, ae.x);
    let b_x = mul_wide_i32(be.x, be.x);
    let c_x = mul_wide_i32(ce.x, ce.x);
    let d_x = mul_wide_i32(de.x, de.x);
    let a_yz = add_i64(mul_wide_i32(ae.y, ae.y), mul_wide_i32(ae.z, ae.z));
    let b_yz = add_i64(mul_wide_i32(be.y, be.y), mul_wide_i32(be.z, be.z));
    let c_yz = add_i64(mul_wide_i32(ce.y, ce.y), mul_wide_i32(ce.z, ce.z));
    let d_yz = add_i64(mul_wide_i32(de.y, de.y), mul_wide_i32(de.z, de.z));

    // Expand the negated 4x4 determinant along the lift column. Each 3x3 minor
    // is an orientation determinant, at most 2 * L^3 < 2^94 in magnitude, and
    // each lift is at most 3 * L^2, so each term is at most 6 * L^5 < 2^158.
    let a_term = lifted_term(a_x, a_yz, triple_product_i128(be, ce, de));
    let b_term = lifted_term(b_x, b_yz, neg_i128(triple_product_i128(ae, ce, de)));
    let c_term = lifted_term(c_x, c_yz, triple_product_i128(ae, be, de));
    let d_term = lifted_term(d_x, d_yz, neg_i128(triple_product_i128(ae, be, ce)));

    // The full determinant is at most about 2.62 * L^5 in magnitude, below
    // 2^157. It equals the 5x5 determinant with rows (x, y, z, |p|^2, 1).
    // Column operations that leave it unchanged centre x, y and z on the middle
    // of their range, to at most L/2 in magnitude, and turn the lift column into
    // |p - centre|^2 - 3 L^2 / 8, at most 3 L^2 / 8 in magnitude. Hadamard's
    // bound, the product of the column lengths over five rows, is then
    // (sqrt(5) L / 2)^3 * (sqrt(5) * 3 L^2 / 8) * sqrt(5) = 2.62 * L^5. So the
    // wrapping 192-bit sum is exact even if a partial sum wraps.
    return sign_i192(add_i192(add_i192(a_term, b_term), add_i192(c_term, d_term)));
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
/// Requires coordinate differences between the points no larger than 2^40,
/// about 1.1e12, in magnitude, so products of three of them stay finite.
///
/// No error bound is promised, so the sign of a small result can be wrong. Use
/// `orient3d_grid_i32` when the decision must be exact.
///
/// @family orient3d_estimate
/// @variant type=vec3f
@must_use public fn orient3d_estimate_vec3f(a: vec3f, b: vec3f, c: vec3f, d: vec3f) -> f32 {
    return dot(cross(b - a, c - a), d - a);
}
