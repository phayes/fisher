// Generated from src/shaders/geom/circumcircle.wesl.j2. Do not edit.
//! The circumcircle of a triangle: the circle through its three corners.
//!
//! Delaunay refinement inserts circumcentres to split poorly shaped
//! triangles, and the circumradius measures a triangle's size for that
//! purpose. The functions take 2D or 3D corners; in 3D the circle lies in the
//! triangle's plane.
//!
//! Collinear corners have no circumcircle. A triangle whose computed doubled
//! area is below 2^-63, about 1.1e-19, counts as degenerate, and the functions
//! use the smallest circle that contains the corners instead: its centre is
//! the midpoint of a longest edge, and its radius is half that edge's length.
//! This includes coincident corners. Every function applies this rule before
//! anything else. Near that area, rounding or flushing of subnormals decides
//! which way a triangle counts.
//!
//! NaNs and infinities are outside the supported input domain of every
//! function.

// 2^-63. A computed doubled area below it counts as zero.
const min_doubled_area = 1.0842021724855044e-19;

// Returns the computed doubled area of the triangle with edge vectors `ab`
// and `ac`.
fn doubled_area_vec2f(ab: vec2f, ac: vec2f) -> f32 {
    return abs(ab.x * ac.y - ab.y * ac.x);
}

// Returns the midpoint of a longest edge of a degenerate triangle, measured
// from corner `a`, given the edge vectors `ab` and `ac`.
fn fallback_offset_vec2f(ab: vec2f, ac: vec2f) -> vec2f {
    let ab_squared = dot(ab, ab);
    let ac_squared = dot(ac, ac);
    let bc = ac - ab;
    let bc_squared = dot(bc, bc);
    if ab_squared >= ac_squared && ab_squared >= bc_squared {
        return 0.5 * ab;
    }
    if ac_squared >= bc_squared {
        return 0.5 * ac;
    }
    return 0.5 * (ab + ac);
}

/// Returns the centre of the circle through the corners `a`, `b` and `c`.
///
/// Returns the midpoint of a longest edge for a degenerate triangle, as the
/// module defines it.
///
/// Requires coordinate differences between the corners no larger than
/// 2^40, about 1.1e12, in magnitude, so products of three differences stay
/// finite. Nonzero differences below 2^-42 can make those products
/// subnormal, and they may flush to zero. The centre must also lie
/// within the finite `f32` range; a nearly degenerate triangle puts it far
/// away.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. For nearly degenerate triangles
/// it can also decide whether the fallback circle is used. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family circumcentre
/// @variant type=vec2f
@must_use public fn circumcentre_vec2f(a: vec2f, b: vec2f, c: vec2f) -> vec2f {
    let ab = b - a;
    let ac = c - a;

    // Degenerate triangles first.
    if doubled_area_vec2f(ab, ac) < min_doubled_area {
        return a + fallback_offset_vec2f(ab, ac);
    }

    // The centre's offset from `a`.
    let ab_squared = dot(ab, ab);
    let ac_squared = dot(ac, ac);

    let numerator = vec2f(
            ac.y * ab_squared - ab.y * ac_squared,
            ab.x * ac_squared - ac.x * ab_squared,
        );
    return a + numerator / (2.0 * (ab.x * ac.y - ab.y * ac.x));
}

/// Returns the radius of the circle through the corners `a`, `b` and `c`.
///
/// Returns half the length of a longest edge for a degenerate triangle, as the
/// module defines it.
///
/// Requires coordinate differences between the corners no larger than
/// 2^40, about 1.1e12, in magnitude, so products of three differences stay
/// finite. Nonzero differences below 2^-42 can make those products
/// subnormal, and they may flush to zero. The radius must also lie
/// within the finite `f32` range; a nearly degenerate triangle makes it very
/// large.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. For nearly degenerate triangles
/// it can also decide whether the fallback circle is used. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family circumradius
/// @variant type=vec2f
@must_use public fn circumradius_vec2f(a: vec2f, b: vec2f, c: vec2f) -> f32 {
    let ab = b - a;
    let ac = c - a;
    let bc = c - b;
    let doubled_area = doubled_area_vec2f(ab, ac);

    // Degenerate triangles first: half the longest edge.
    if doubled_area < min_doubled_area {
        return 0.5 * sqrt(max(dot(ab, ab), max(dot(ac, ac), dot(bc, bc))));
    }

    // The product of the edge lengths over twice the doubled area.
    return length(ab) * length(bc) * length(ac) / (2.0 * doubled_area);
}

// Returns the computed doubled area of the triangle with edge vectors `ab`
// and `ac`.
fn doubled_area_vec3f(ab: vec3f, ac: vec3f) -> f32 {
    return length(cross(ab, ac));
}

// Returns the midpoint of a longest edge of a degenerate triangle, measured
// from corner `a`, given the edge vectors `ab` and `ac`.
fn fallback_offset_vec3f(ab: vec3f, ac: vec3f) -> vec3f {
    let ab_squared = dot(ab, ab);
    let ac_squared = dot(ac, ac);
    let bc = ac - ab;
    let bc_squared = dot(bc, bc);
    if ab_squared >= ac_squared && ab_squared >= bc_squared {
        return 0.5 * ab;
    }
    if ac_squared >= bc_squared {
        return 0.5 * ac;
    }
    return 0.5 * (ab + ac);
}

/// Returns the centre of the circle through the corners `a`, `b` and `c`.
///
/// Returns the midpoint of a longest edge for a degenerate triangle, as the
/// module defines it.
///
/// Requires coordinate differences between the corners no larger than
/// 2^24, about 1.7e7, in magnitude, so products of five differences stay
/// finite. Nonzero differences below 2^-25 can make those products
/// subnormal, and they may flush to zero. The centre must also lie
/// within the finite `f32` range; a nearly degenerate triangle puts it far
/// away.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. For nearly degenerate triangles
/// it can also decide whether the fallback circle is used. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family circumcentre
/// @variant type=vec3f
@must_use public fn circumcentre_vec3f(a: vec3f, b: vec3f, c: vec3f) -> vec3f {
    let ab = b - a;
    let ac = c - a;

    // Degenerate triangles first.
    if doubled_area_vec3f(ab, ac) < min_doubled_area {
        return a + fallback_offset_vec3f(ab, ac);
    }

    // The centre's offset from `a`.
    let ab_squared = dot(ab, ab);
    let ac_squared = dot(ac, ac);

    let normal = cross(ab, ac);
    let numerator = ac_squared * cross(normal, ab) + ab_squared * cross(ac, normal);
    return a + numerator / (2.0 * dot(normal, normal));
}

/// Returns the radius of the circle through the corners `a`, `b` and `c`.
///
/// Returns half the length of a longest edge for a degenerate triangle, as the
/// module defines it.
///
/// Requires coordinate differences between the corners no larger than
/// 2^30, about 1.1e9, in magnitude, so products of four differences stay
/// finite. Nonzero differences below 2^-31 can make those products
/// subnormal, and they may flush to zero. The radius must also lie
/// within the finite `f32` range; a nearly degenerate triangle makes it very
/// large.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. For nearly degenerate triangles
/// it can also decide whether the fallback circle is used. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family circumradius
/// @variant type=vec3f
@must_use public fn circumradius_vec3f(a: vec3f, b: vec3f, c: vec3f) -> f32 {
    let ab = b - a;
    let ac = c - a;
    let bc = c - b;
    let doubled_area = doubled_area_vec3f(ab, ac);

    // Degenerate triangles first: half the longest edge.
    if doubled_area < min_doubled_area {
        return 0.5 * sqrt(max(dot(ab, ab), max(dot(ac, ac), dot(bc, bc))));
    }

    // The product of the edge lengths over twice the doubled area.
    return length(ab) * length(bc) * length(ac) / (2.0 * doubled_area);
}
