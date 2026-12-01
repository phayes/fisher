// Generated from src/shaders/geom/circumcircle.wesl.j2. Do not edit.
//! The circumcircle of a triangle: the circle through its three corners.
//!
//! Delaunay refinement inserts circumcentres to split poorly shaped
//! triangles, and the circumradius measures a triangle's size for that
//! purpose. The functions take 2D or 3D corners; in 3D the circle lies in the
//! triangle's plane.
//!
//! Collinear corners have no circumcircle. For a triangle whose doubled area is
//! below about 2^-63 times the square of its longest edge-vector component,
//! the functions use the smallest circle that contains the corners instead: its
//! centre is the midpoint of a longest edge, and its radius is half that
//! edge's length. This includes coincident corners.
//!
//! The functions work at the scale of their input: the result moves with the
//! triangle when every corner is multiplied by the same power of two. They
//! require coordinate differences between the corners within the finite `f32`
//! range. NaNs and infinities are outside their supported input domain.

// 2^-63. A scaled doubled area below it counts as zero.
const min_doubled_area = 1.0842021724855044e-19;

// Returns powers of two `vec2f(scale, 1 / scale)` for a finite, nonnegative
// `largest`. Scaling puts `largest` in [1, 2) when it lies in [2^-126, 2^127),
// in [2, 4) when it is larger, and below 1 when it is smaller. Both factors are
// normal, so multiplying by them is exact for normal results.
fn scale_pair(largest: f32) -> vec2f {
    let exponent = (bitcast<u32>(largest) >> 23u) & 0xFFu;
    let scale_exponent = clamp(254u - exponent, 1u, 253u);
    return vec2f(bitcast<f32>(scale_exponent << 23u), bitcast<f32>((254u - scale_exponent) << 23u));
}

// Returns the circumcentre's offset from corner `a`, given the scaled edge
// vectors `ab` and `ac`. Falls back to the midpoint of a longest edge when the
// doubled area is below 2^-63.
fn centre_offset_vec2f(ab: vec2f, ac: vec2f) -> vec2f {
    let ab_squared = dot(ab, ab);
    let ac_squared = dot(ac, ac);

    let doubled_area = ab.x * ac.y - ab.y * ac.x;
    if abs(doubled_area) >= min_doubled_area {
        let numerator = vec2f(
                ac.y * ab_squared - ab.y * ac_squared,
                ab.x * ac_squared - ac.x * ab_squared,
            );
        return numerator / (2.0 * doubled_area);
    }

    // Degenerate: the midpoint of a longest edge, measured from `a`.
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

// Returns `vec2f(scale, 1 / scale)` for the edge vectors `ab` and `ac`.
fn corner_scale_vec2f(ab: vec2f, ac: vec2f) -> vec2f {
    let magnitudes = max(abs(ab), abs(ac));
    return scale_pair(max(magnitudes.x, magnitudes.y));
}

/// Returns the centre of the circle through the corners `a`, `b` and `c`.
///
/// Returns the midpoint of a longest edge for a degenerate triangle, as the
/// module defines it. The centre must lie within the finite `f32` range; a
/// nearly degenerate triangle puts it far away.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. Reordering can also undo the
/// scaling, so inputs far from 1 in magnitude can overflow or underflow. For
/// nearly degenerate triangles it can also decide whether the fallback circle
/// is used. See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family circumcentre
/// @variant type=vec2f
@must_use public fn circumcentre_vec2f(a: vec2f, b: vec2f, c: vec2f) -> vec2f {
    let factors = corner_scale_vec2f(b - a, c - a);
    let offset = centre_offset_vec2f((b - a) * factors.x, (c - a) * factors.x);
    return a + offset * factors.y;
}

/// Returns the radius of the circle through the corners `a`, `b` and `c`.
///
/// Returns half the length of a longest edge for a degenerate triangle, as the
/// module defines it. The radius must lie within the finite `f32` range; a
/// nearly degenerate triangle makes it very large. A radius below about
/// 2^-126 may be returned as zero.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. Reordering can also undo the
/// scaling, so inputs far from 1 in magnitude can overflow or underflow. For
/// nearly degenerate triangles it can also decide whether the fallback circle
/// is used. See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family circumradius
/// @variant type=vec2f
@must_use public fn circumradius_vec2f(a: vec2f, b: vec2f, c: vec2f) -> f32 {
    // The distance from the centre to the farthest corner: equal for all three
    // corners of a proper triangle, and half the longest edge for the fallback.
    let factors = corner_scale_vec2f(b - a, c - a);
    let ab = (b - a) * factors.x;
    let ac = (c - a) * factors.x;
    let offset = centre_offset_vec2f(ab, ac);
    let to_b = offset - ab;
    let to_c = offset - ac;
    let farthest = max(dot(offset, offset), max(dot(to_b, to_b), dot(to_c, to_c)));
    return sqrt(farthest) * factors.y;
}

// Returns the circumcentre's offset from corner `a`, given the scaled edge
// vectors `ab` and `ac`. Falls back to the midpoint of a longest edge when the
// doubled area is below 2^-63.
fn centre_offset_vec3f(ab: vec3f, ac: vec3f) -> vec3f {
    let ab_squared = dot(ab, ab);
    let ac_squared = dot(ac, ac);

    let normal = cross(ab, ac);
    let normal_squared = dot(normal, normal);
    if normal_squared >= min_doubled_area * min_doubled_area {
        let numerator = ac_squared * cross(normal, ab) + ab_squared * cross(ac, normal);
        return numerator / (2.0 * normal_squared);
    }

    // Degenerate: the midpoint of a longest edge, measured from `a`.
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

// Returns `vec2f(scale, 1 / scale)` for the edge vectors `ab` and `ac`.
fn corner_scale_vec3f(ab: vec3f, ac: vec3f) -> vec2f {
    let magnitudes = max(abs(ab), abs(ac));
    return scale_pair(max(max(magnitudes.x, magnitudes.y), magnitudes.z));
}

/// Returns the centre of the circle through the corners `a`, `b` and `c`.
///
/// Returns the midpoint of a longest edge for a degenerate triangle, as the
/// module defines it. The centre must lie within the finite `f32` range; a
/// nearly degenerate triangle puts it far away.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. Reordering can also undo the
/// scaling, so inputs far from 1 in magnitude can overflow or underflow. For
/// nearly degenerate triangles it can also decide whether the fallback circle
/// is used. See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family circumcentre
/// @variant type=vec3f
@must_use public fn circumcentre_vec3f(a: vec3f, b: vec3f, c: vec3f) -> vec3f {
    let factors = corner_scale_vec3f(b - a, c - a);
    let offset = centre_offset_vec3f((b - a) * factors.x, (c - a) * factors.x);
    return a + offset * factors.y;
}

/// Returns the radius of the circle through the corners `a`, `b` and `c`.
///
/// Returns half the length of a longest edge for a degenerate triangle, as the
/// module defines it. The radius must lie within the finite `f32` range; a
/// nearly degenerate triangle makes it very large. A radius below about
/// 2^-126 may be returned as zero.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. Reordering can also undo the
/// scaling, so inputs far from 1 in magnitude can overflow or underflow. For
/// nearly degenerate triangles it can also decide whether the fallback circle
/// is used. See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family circumradius
/// @variant type=vec3f
@must_use public fn circumradius_vec3f(a: vec3f, b: vec3f, c: vec3f) -> f32 {
    // The distance from the centre to the farthest corner: equal for all three
    // corners of a proper triangle, and half the longest edge for the fallback.
    let factors = corner_scale_vec3f(b - a, c - a);
    let ab = (b - a) * factors.x;
    let ac = (c - a) * factors.x;
    let offset = centre_offset_vec3f(ab, ac);
    let to_b = offset - ab;
    let to_c = offset - ac;
    let farthest = max(dot(offset, offset), max(dot(to_b, to_b), dot(to_c, to_c)));
    return sqrt(farthest) * factors.y;
}
