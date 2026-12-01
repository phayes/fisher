// Generated from src/shaders/geom/segment.wesl.j2. Do not edit.
//! Line segments: the closest point to a point, the closest points between two
//! segments, and where two 2D segments intersect.
//!
//! A segment from `a` to `b` is the set of points `a + t * (b - a)` for `t` in
//! [0, 1]; `t` is the point's parameter. A zero-length segment, with `a` equal
//! to `b`, is the single point `a`, with parameter 0.
//!
//! The `f32` functions work at the scale of their input: they give the same
//! parameters when every input is multiplied by the same power of two. Each
//! function finds the largest coordinate difference among its inputs, its
//! **scale**, and:
//!
//! - treats a segment shorter than about 2^-63 times the scale as zero-length,
//!   before anything else;
//! - may treat coordinate differences below about 2^-126 times the scale as
//!   zero.
//!
//! The `f32` functions require coordinate differences between their inputs
//! within the finite `f32` range. NaNs and infinities are outside their
//! supported input domain.
//!
//! `segments_intersect_grid_i32` decides exactly whether two segments on
//! integer grid coordinates meet; see `fisher::geom::predicates` for the grid
//! contract.

import fisher::geom::predicates::orient2d_grid_i32;

// The smallest normal `f32`, 2^-126. Scaled squared lengths and determinants
// below it count as zero.
const min_normal = 1.1754943508222875e-38;

// Returns `u.x * v.y - u.y * v.x`.
fn cross_2d(u: vec2f, v: vec2f) -> f32 {
    return u.x * v.y - u.y * v.x;
}

// Returns powers of two `vec2f(scale, 1 / scale)` for a finite, nonnegative
// `largest`. Scaling puts `largest` in [1, 2) when it lies in [2^-126, 2^127),
// in [2, 4) when it is larger, and below 1 when it is smaller. Both factors are
// normal, so multiplying by them is exact for normal results.
fn scale_pair(largest: f32) -> vec2f {
    let exponent = (bitcast<u32>(largest) >> 23u) & 0xFFu;
    let scale_exponent = clamp(254u - exponent, 1u, 253u);
    return vec2f(bitcast<f32>(scale_exponent << 23u), bitcast<f32>((254u - scale_exponent) << 23u));
}

// Returns `numerator / denominator` clamped to [0, 1], without forming a
// quotient outside that range. Requires a positive `denominator`.
fn clamped_ratio(numerator: f32, denominator: f32) -> f32 {
    if numerator <= 0.0 {
        return 0.0;
    }
    if numerator >= denominator {
        return 1.0;
    }
    return numerator / denominator;
}

// Returns the closest parameter on a segment with direction `ab` to a point at
// offset `ap` from its start, both already scaled.
fn scaled_closest_parameter_vec2f(ap: vec2f, ab: vec2f) -> f32 {
    let length_squared = dot(ab, ab);
    if length_squared < min_normal {
        return 0.0;
    }
    return clamped_ratio(dot(ap, ab), length_squared);
}

// Returns `vec2f(scale, 1 / scale)` for the offset `ap` and direction `ab`.
fn point_scale_vec2f(ap: vec2f, ab: vec2f) -> vec2f {
    let magnitudes = max(abs(ap), abs(ab));
    return scale_pair(max(magnitudes.x, magnitudes.y));
}

/// Returns the parameter, in [0, 1], of the point on the segment from `a` to
/// `b` closest to `p`: the projection of `p` onto the segment's line, clamped
/// to the segment.
///
/// Returns 0 for a zero-length segment, as the module defines it. The scale is
/// the largest component of `p - a` and `b - a`.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. Reordering can also undo the
/// scaling, so inputs far from 1 in magnitude can overflow or underflow. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_closest_parameter
/// @variant type=vec2f
@must_use public fn segment_closest_parameter_vec2f(p: vec2f, a: vec2f, b: vec2f) -> f32 {
    let ap = p - a;
    let ab = b - a;
    let scale = point_scale_vec2f(ap, ab).x;
    return scaled_closest_parameter_vec2f(ap * scale, ab * scale);
}

/// Returns the point on the segment from `a` to `b` closest to `p`.
///
/// Returns `a` for a zero-length segment, as the module defines it. The scale
/// is the largest component of `p - a` and `b - a`.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. Reordering can also undo the
/// scaling, so inputs far from 1 in magnitude can overflow or underflow. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_closest_point
/// @variant type=vec2f
@must_use public fn segment_closest_point_vec2f(p: vec2f, a: vec2f, b: vec2f) -> vec2f {
    return a + (b - a) * segment_closest_parameter_vec2f(p, a, b);
}

/// Returns the squared distance from `p` to the closest point on the segment
/// from `a` to `b`.
///
/// Compare it with a squared tolerance to test whether `p` is near the
/// segment without a square root. The scale is the largest component of
/// `p - a` and `b - a`.
///
/// The result must stay within the finite `f32` range. A result below about
/// 2^-126 may be returned as zero.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. Reordering can also undo the
/// scaling, so inputs far from 1 in magnitude can overflow or underflow. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_distance_squared
/// @variant type=vec2f
@must_use public fn segment_distance_squared_vec2f(p: vec2f, a: vec2f, b: vec2f) -> f32 {
    // Measure at unit scale, then undo the scaling twice.
    let factors = point_scale_vec2f(p - a, b - a);
    let ap = (p - a) * factors.x;
    let ab = (b - a) * factors.x;
    let offset = ap - ab * scaled_closest_parameter_vec2f(ap, ab);
    return dot(offset, offset) * factors.y * factors.y;
}

/// Returns the distance from `p` to the closest point on the segment from `a`
/// to `b`.
///
/// The scale is the largest component of `p - a` and `b - a`. A result below
/// about 2^-126 may be returned as zero.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. Reordering can also undo the
/// scaling, so inputs far from 1 in magnitude can overflow or underflow. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_distance
/// @variant type=vec2f
@must_use public fn segment_distance_vec2f(p: vec2f, a: vec2f, b: vec2f) -> f32 {
    let factors = point_scale_vec2f(p - a, b - a);
    let ap = (p - a) * factors.x;
    let ab = (b - a) * factors.x;
    let offset = ap - ab * scaled_closest_parameter_vec2f(ap, ab);
    return sqrt(dot(offset, offset)) * factors.y;
}

/// Returns the parameters `vec2f(s, t)` of the closest points between the
/// segment from `p0` to `p1` and the segment from `q0` to `q1`: the points are
/// `p0 + s * (p1 - p0)` and `q0 + t * (q1 - q0)`, with `s` and `t` in [0, 1].
///
/// A zero-length segment, as the module defines it, gets parameter 0, and the
/// other parameter is that of the closest point to it. When several pairs are
/// equally close, as for parallel segments that overlap, returns one of them.
/// Segments count as parallel when the product of their lengths and the sine
/// of the angle between them is below about 2^-63 times the square of the
/// scale. The scale is the largest component of `p1 - p0`, `q1 - q0` and
/// `p0 - q0`.
///
/// Crossing segments give the parameters of their intersection, up to
/// rounding. Use `segment_intersection_vec2f` to test whether they cross.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. Reordering can also undo the
/// scaling, so inputs far from 1 in magnitude can overflow or underflow. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_closest_parameters
/// @variant type=vec2f
@must_use
public fn segment_closest_parameters_vec2f(p0: vec2f, p1: vec2f, q0: vec2f, q1: vec2f) -> vec2f {
    // Ericson, Real-Time Collision Detection, section 5.1.9, on inputs scaled
    // near 1, with every clamped quotient formed only inside [0, 1].
    let magnitudes = max(max(abs(p1 - p0), abs(q1 - q0)), abs(p0 - q0));
    let scale = scale_pair(max(magnitudes.x, magnitudes.y)).x;
    let d1 = (p1 - p0) * scale;
    let d2 = (q1 - q0) * scale;
    let r = (p0 - q0) * scale;
    let p_length = dot(d1, d1);
    let q_length = dot(d2, d2);

    // Zero-length segments first: a point against a point or a segment.
    if p_length < min_normal && q_length < min_normal {
        return vec2f(0.0);
    }
    if p_length < min_normal {
        return vec2f(0.0, clamped_ratio(dot(d2, r), q_length));
    }
    if q_length < min_normal {
        return vec2f(clamped_ratio(-dot(d1, r), p_length), 0.0);
    }

    // Closest points of the two lines, with `s = 0` for parallel lines, then
    // clamped to the segments. The denominator is never negative.
    let b = dot(d1, d2);
    let c = dot(d1, r);
    let f = dot(d2, r);
    let denominator = p_length * q_length - b * b;
    var s = 0.0;
    if denominator >= min_normal {
        s = clamped_ratio(b * f - c * q_length, denominator);
    }
    let t_numerator = b * s + f;
    if t_numerator < 0.0 {
        return vec2f(clamped_ratio(-c, p_length), 0.0);
    }
    if t_numerator > q_length {
        return vec2f(clamped_ratio(b - c, p_length), 1.0);
    }
    return vec2f(s, t_numerator / q_length);
}

// Returns the closest parameter on a segment with direction `ab` to a point at
// offset `ap` from its start, both already scaled.
fn scaled_closest_parameter_vec3f(ap: vec3f, ab: vec3f) -> f32 {
    let length_squared = dot(ab, ab);
    if length_squared < min_normal {
        return 0.0;
    }
    return clamped_ratio(dot(ap, ab), length_squared);
}

// Returns `vec2f(scale, 1 / scale)` for the offset `ap` and direction `ab`.
fn point_scale_vec3f(ap: vec3f, ab: vec3f) -> vec2f {
    let magnitudes = max(abs(ap), abs(ab));
    return scale_pair(max(max(magnitudes.x, magnitudes.y), magnitudes.z));
}

/// Returns the parameter, in [0, 1], of the point on the segment from `a` to
/// `b` closest to `p`: the projection of `p` onto the segment's line, clamped
/// to the segment.
///
/// Returns 0 for a zero-length segment, as the module defines it. The scale is
/// the largest component of `p - a` and `b - a`.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. Reordering can also undo the
/// scaling, so inputs far from 1 in magnitude can overflow or underflow. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_closest_parameter
/// @variant type=vec3f
@must_use public fn segment_closest_parameter_vec3f(p: vec3f, a: vec3f, b: vec3f) -> f32 {
    let ap = p - a;
    let ab = b - a;
    let scale = point_scale_vec3f(ap, ab).x;
    return scaled_closest_parameter_vec3f(ap * scale, ab * scale);
}

/// Returns the point on the segment from `a` to `b` closest to `p`.
///
/// Returns `a` for a zero-length segment, as the module defines it. The scale
/// is the largest component of `p - a` and `b - a`.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. Reordering can also undo the
/// scaling, so inputs far from 1 in magnitude can overflow or underflow. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_closest_point
/// @variant type=vec3f
@must_use public fn segment_closest_point_vec3f(p: vec3f, a: vec3f, b: vec3f) -> vec3f {
    return a + (b - a) * segment_closest_parameter_vec3f(p, a, b);
}

/// Returns the squared distance from `p` to the closest point on the segment
/// from `a` to `b`.
///
/// Compare it with a squared tolerance to test whether `p` is near the
/// segment without a square root. The scale is the largest component of
/// `p - a` and `b - a`.
///
/// The result must stay within the finite `f32` range. A result below about
/// 2^-126 may be returned as zero.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. Reordering can also undo the
/// scaling, so inputs far from 1 in magnitude can overflow or underflow. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_distance_squared
/// @variant type=vec3f
@must_use public fn segment_distance_squared_vec3f(p: vec3f, a: vec3f, b: vec3f) -> f32 {
    // Measure at unit scale, then undo the scaling twice.
    let factors = point_scale_vec3f(p - a, b - a);
    let ap = (p - a) * factors.x;
    let ab = (b - a) * factors.x;
    let offset = ap - ab * scaled_closest_parameter_vec3f(ap, ab);
    return dot(offset, offset) * factors.y * factors.y;
}

/// Returns the distance from `p` to the closest point on the segment from `a`
/// to `b`.
///
/// The scale is the largest component of `p - a` and `b - a`. A result below
/// about 2^-126 may be returned as zero.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. Reordering can also undo the
/// scaling, so inputs far from 1 in magnitude can overflow or underflow. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_distance
/// @variant type=vec3f
@must_use public fn segment_distance_vec3f(p: vec3f, a: vec3f, b: vec3f) -> f32 {
    let factors = point_scale_vec3f(p - a, b - a);
    let ap = (p - a) * factors.x;
    let ab = (b - a) * factors.x;
    let offset = ap - ab * scaled_closest_parameter_vec3f(ap, ab);
    return sqrt(dot(offset, offset)) * factors.y;
}

/// Returns the parameters `vec2f(s, t)` of the closest points between the
/// segment from `p0` to `p1` and the segment from `q0` to `q1`: the points are
/// `p0 + s * (p1 - p0)` and `q0 + t * (q1 - q0)`, with `s` and `t` in [0, 1].
///
/// A zero-length segment, as the module defines it, gets parameter 0, and the
/// other parameter is that of the closest point to it. When several pairs are
/// equally close, as for parallel segments that overlap, returns one of them.
/// Segments count as parallel when the product of their lengths and the sine
/// of the angle between them is below about 2^-63 times the square of the
/// scale. The scale is the largest component of `p1 - p0`, `q1 - q0` and
/// `p0 - q0`.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. Reordering can also undo the
/// scaling, so inputs far from 1 in magnitude can overflow or underflow. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_closest_parameters
/// @variant type=vec3f
@must_use
public fn segment_closest_parameters_vec3f(p0: vec3f, p1: vec3f, q0: vec3f, q1: vec3f) -> vec2f {
    // Ericson, Real-Time Collision Detection, section 5.1.9, on inputs scaled
    // near 1, with every clamped quotient formed only inside [0, 1].
    let magnitudes = max(max(abs(p1 - p0), abs(q1 - q0)), abs(p0 - q0));
    let scale = scale_pair(max(max(magnitudes.x, magnitudes.y), magnitudes.z)).x;
    let d1 = (p1 - p0) * scale;
    let d2 = (q1 - q0) * scale;
    let r = (p0 - q0) * scale;
    let p_length = dot(d1, d1);
    let q_length = dot(d2, d2);

    // Zero-length segments first: a point against a point or a segment.
    if p_length < min_normal && q_length < min_normal {
        return vec2f(0.0);
    }
    if p_length < min_normal {
        return vec2f(0.0, clamped_ratio(dot(d2, r), q_length));
    }
    if q_length < min_normal {
        return vec2f(clamped_ratio(-dot(d1, r), p_length), 0.0);
    }

    // Closest points of the two lines, with `s = 0` for parallel lines, then
    // clamped to the segments. The denominator is never negative.
    let b = dot(d1, d2);
    let c = dot(d1, r);
    let f = dot(d2, r);
    let denominator = p_length * q_length - b * b;
    var s = 0.0;
    if denominator >= min_normal {
        s = clamped_ratio(b * f - c * q_length, denominator);
    }
    let t_numerator = b * s + f;
    if t_numerator < 0.0 {
        return vec2f(clamped_ratio(-c, p_length), 0.0);
    }
    if t_numerator > q_length {
        return vec2f(clamped_ratio(b - c, p_length), 1.0);
    }
    return vec2f(s, t_numerator / q_length);
}

/// Where two 2D segments meet, as returned by `segment_intersection_vec2f`.
/// @family SegmentIntersection
/// @variant type=vec2f
public struct SegmentIntersection_vec2f {
    /// Whether the segments share at least one point.
    hit: bool,

    /// Parameter of the shared point along the first segment, from `p0` to `p1`.
    /// Zero when `hit` is `false`.
    t: f32,

    /// Parameter of the shared point along the second segment, from `q0` to `q1`.
    /// Zero when `hit` is `false`.
    u: f32,
}

/// Returns where the segment from `p0` to `p1` meets the segment from `q0` to
/// `q1`.
///
/// - **Crossing or touching**, including at an endpoint: `hit` is `true`, and
///   `t` and `u` are the parameters of the shared point, each in [0, 1].
/// - **Collinear and overlapping**: the segments share a piece. `hit` is
///   `true`, and `t` and `u` give the shared point closest to `p0`.
/// - **Missing**: `hit` is `false`, and `t` and `u` are 0.
///
/// A zero-length segment, as the module defines it, is the point at its start,
/// which hits when it lies on the other segment. The scale is the largest
/// component of `p1 - p0`, `q1 - q0` and `q0 - p0`.
///
/// Segments count as parallel when the product of their lengths and the sine
/// of the angle between them is below about 2^-126 times the square of the
/// scale. Parallel segments, and a point against a segment, count as collinear
/// only when the computed cross products that measure their offset are exactly
/// zero. Rounding can change the result for nearly parallel segments and for
/// crossings within a few ULP of an endpoint. Use `segments_intersect_grid_i32`
/// when the decision must be exact.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies.
/// This changes the last bits of the parameters and can change `hit` for
/// nearly parallel segments and crossings near an endpoint. Reordering can
/// also undo the scaling, so inputs far from 1 in magnitude can overflow or
/// underflow. See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_intersection
/// @variant type=vec2f
@must_use
public fn segment_intersection_vec2f(
    p0: vec2f,
    p1: vec2f,
    q0: vec2f,
    q1: vec2f,
) -> SegmentIntersection_vec2f {
    let miss = SegmentIntersection_vec2f(false, 0.0, 0.0);
    let magnitudes = max(max(abs(p1 - p0), abs(q1 - q0)), abs(q0 - p0));
    let scale = scale_pair(max(magnitudes.x, magnitudes.y)).x;
    let r = (p1 - p0) * scale;
    let s = (q1 - q0) * scale;
    let w = (q0 - p0) * scale;
    let r_length = dot(r, r);
    let s_length = dot(s, s);

    // Zero-length segments first. Two points meet only when they are equal.
    if r_length < min_normal && s_length < min_normal {
        return SegmentIntersection_vec2f(all(q0 == p0), 0.0, 0.0);
    }

    // `p0` alone, against the second segment.
    if r_length < min_normal {
        let u_numerator = -dot(w, s);
        if cross_2d(w, s) != 0.0 || u_numerator < 0.0 || u_numerator > s_length {
            return miss;
        }
        return SegmentIntersection_vec2f(true, 0.0, u_numerator / s_length);
    }

    // `q0` alone, against the first segment.
    if s_length < min_normal {
        let t_numerator = dot(w, r);
        if cross_2d(w, r) != 0.0 || t_numerator < 0.0 || t_numerator > r_length {
            return miss;
        }
        return SegmentIntersection_vec2f(true, t_numerator / r_length, 0.0);
    }

    // Lines that cross: solve `p0 + t * r = q0 + u * s`, comparing numerators
    // with the denominator so no quotient leaves [0, 1].
    let denominator = cross_2d(r, s);
    if abs(denominator) >= min_normal {
        let flip = sign(denominator);
        let t_numerator = cross_2d(w, s) * flip;
        let u_numerator = cross_2d(w, r) * flip;
        let size = abs(denominator);
        if t_numerator < 0.0 || t_numerator > size || u_numerator < 0.0 || u_numerator > size {
            return miss;
        }
        return SegmentIntersection_vec2f(
                true,
                min(t_numerator / size, 1.0),
                min(u_numerator / size, 1.0),
            );
    }

    // Parallel lines meet only when they are the same line.
    if cross_2d(w, r) != 0.0 || cross_2d(w, s) != 0.0 {
        return miss;
    }

    // Collinear: clip the second segment's range along the first, measured in
    // units of `r_length`.
    let start = dot(w, r);
    let end = dot(w + s, r);
    let low = max(min(start, end), 0.0);
    let high = min(max(start, end), r_length);
    if low > high {
        return miss;
    }
    let t = low / r_length;
    let u = clamped_ratio(dot(r * t - w, s), s_length);
    return SegmentIntersection_vec2f(true, t, u);
}

// Returns whether `p`, known to be collinear with `a` and `b`, lies between
// them on each axis.
fn in_span_i32(p: vec2i, a: vec2i, b: vec2i) -> bool {
    return all(p >= min(a, b)) && all(p <= max(a, b));
}

/// Returns `true` when the segment from `p0` to `p1` and the segment from `q0`
/// to `q1` share at least one point: when they cross, when an endpoint of one
/// lies on the other, or when they are collinear and overlap.
///
/// A zero-length segment is a point, which hits when it lies on the other
/// segment.
///
/// The result is exact. Requires, on each axis, the largest and smallest
/// coordinate among the four points to differ by at most 2^31 - 1.
///
@must_use
public fn segments_intersect_grid_i32(p0: vec2i, p1: vec2i, q0: vec2i, q1: vec2i) -> bool {
    // Which side of each segment's line the other segment's endpoints lie on.
    let q0_side = orient2d_grid_i32(p0, p1, q0);
    let q1_side = orient2d_grid_i32(p0, p1, q1);
    let p0_side = orient2d_grid_i32(q0, q1, p0);
    let p1_side = orient2d_grid_i32(q0, q1, p1);

    // Proper crossing: each segment has endpoints strictly on both sides of
    // the other's line.
    if q0_side * q1_side < 0i && p0_side * p1_side < 0i {
        return true;
    }

    // Touching or collinear: an endpoint on the other segment's line, within
    // its extent.
    return (q0_side == 0i && in_span_i32(q0, p0, p1)) || (q1_side == 0i && in_span_i32(q1, p0, p1))
        || (p0_side == 0i && in_span_i32(p0, q0, q1)) || (p1_side == 0i && in_span_i32(p1, q0, q1));
}
