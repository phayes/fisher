// Generated from src/shaders/geom/segment.wesl.j2. Do not edit.
//! Line segments: the closest point to a point, the closest points between two
//! segments, and where two 2D segments intersect.
//!
//! A segment from `a` to `b` is the set of points `a + t * (b - a)` for `t` in
//! [0, 1]; `t` is the point's parameter. A zero-length segment, with `a` equal
//! to `b`, is the single point `a`, with parameter 0.
//!
//! The `f32` functions treat a segment whose computed squared length is below
//! 2^-126, the smallest normal `f32`, as zero-length. NaNs and infinities are
//! outside their supported input domain.
//!
//! `segments_intersect_grid_i32` decides exactly whether two segments on
//! integer grid coordinates meet; see `fisher::geom::predicates` for the grid
//! contract.

import fisher::geom::predicates::orient2d_grid_i32;
import fisher::math::float::reciprocal::div_or_zero_f32;

// The smallest normal `f32`, 2^-126. Squared lengths and cross products below
// it count as zero.
const min_normal = 1.1754943508222875e-38;

// Returns `u.x * v.y - u.y * v.x`.
fn cross_2d(u: vec2f, v: vec2f) -> f32 {
    return u.x * v.y - u.y * v.x;
}

/// Returns the parameter, in [0, 1], of the point on the segment from `a` to
/// `b` closest to `p`: the projection of `p` onto the segment's line, clamped
/// to the segment.
///
/// Returns 0 for a zero-length segment.
///
/// Requires coordinate differences between the points below about 1.3e19 in
/// magnitude, so their squares and products stay finite. Parameters before
/// clamping must also stay within the finite `f32` range, which a nearly
/// zero-length or nearly parallel segment far from the other input can exceed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_closest_parameter
/// @variant type=vec2f
@must_use public fn segment_closest_parameter_vec2f(p: vec2f, a: vec2f, b: vec2f) -> f32 {
    let ab = b - a;
    return clamp(div_or_zero_f32(dot(p - a, ab), dot(ab, ab)), 0.0, 1.0);
}

/// Returns the point on the segment from `a` to `b` closest to `p`.
///
/// Returns `a` for a zero-length segment.
///
/// Requires coordinate differences between the points below about 1.3e19 in
/// magnitude, so their squares and products stay finite. Parameters before
/// clamping must also stay within the finite `f32` range, which a nearly
/// zero-length or nearly parallel segment far from the other input can exceed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. See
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
/// segment without a square root.
///
/// Requires coordinate differences between the points below about 1.3e19 in
/// magnitude, so their squares and products stay finite. Parameters before
/// clamping must also stay within the finite `f32` range, which a nearly
/// zero-length or nearly parallel segment far from the other input can exceed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_distance_squared
/// @variant type=vec2f
@must_use public fn segment_distance_squared_vec2f(p: vec2f, a: vec2f, b: vec2f) -> f32 {
    let offset = p - segment_closest_point_vec2f(p, a, b);
    return dot(offset, offset);
}

/// Returns the distance from `p` to the closest point on the segment from `a`
/// to `b`.
///
/// Requires coordinate differences between the points below about 1.3e19 in
/// magnitude, so their squares and products stay finite. Parameters before
/// clamping must also stay within the finite `f32` range, which a nearly
/// zero-length or nearly parallel segment far from the other input can exceed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_distance
/// @variant type=vec2f
@must_use public fn segment_distance_vec2f(p: vec2f, a: vec2f, b: vec2f) -> f32 {
    return sqrt(segment_distance_squared_vec2f(p, a, b));
}

/// Returns the parameters `vec2f(s, t)` of the closest points between the
/// segment from `p0` to `p1` and the segment from `q0` to `q1`: the points are
/// `p0 + s * (p1 - p0)` and `q0 + t * (q1 - q0)`, with `s` and `t` in [0, 1].
///
/// When several pairs are equally close, as for parallel segments that
/// overlap, returns one of them. A zero-length segment gets parameter 0, and
/// the other parameter is that of the closest point to it.
///
/// Crossing segments give the parameters of their intersection, up to
/// rounding. Use `segment_intersection_vec2f` to test whether they cross.
///
/// Requires coordinate differences between the points below about 1.3e19 in
/// magnitude, so their squares and products stay finite. Parameters before
/// clamping must also stay within the finite `f32` range, which a nearly
/// zero-length or nearly parallel segment far from the other input can exceed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_closest_parameters
/// @variant type=vec2f
@must_use
public fn segment_closest_parameters_vec2f(p0: vec2f, p1: vec2f, q0: vec2f, q1: vec2f) -> vec2f {
    // Ericson, Real-Time Collision Detection, section 5.1.9.
    let d1 = p1 - p0;
    let d2 = q1 - q0;
    let r = p0 - q0;
    let p_length = dot(d1, d1);
    let q_length = dot(d2, d2);
    let p_point = p_length < min_normal;
    let q_point = q_length < min_normal;

    // Both segments are points.
    if p_point && q_point {
        return vec2f(0.0);
    }

    // The first segment is a point: project it onto the second.
    let f = dot(d2, r);
    if p_point {
        return vec2f(0.0, clamp(f / q_length, 0.0, 1.0));
    }

    // The second segment is a point: project it onto the first.
    let c = dot(d1, r);
    if q_point {
        return vec2f(clamp(-c / p_length, 0.0, 1.0), 0.0);
    }

    // Closest points of the two lines, with `s = 0` for parallel lines, then
    // clamped to the segments.
    let b = dot(d1, d2);
    let denominator = p_length * q_length - b * b;
    var s = clamp(div_or_zero_f32(b * f - c * q_length, denominator), 0.0, 1.0);
    var t = (b * s + f) / q_length;
    if t < 0.0 {
        t = 0.0;
        s = clamp(-c / p_length, 0.0, 1.0);
    } else if t > 1.0 {
        t = 1.0;
        s = clamp((b - c) / p_length, 0.0, 1.0);
    }
    return vec2f(s, t);
}

/// Returns the parameter, in [0, 1], of the point on the segment from `a` to
/// `b` closest to `p`: the projection of `p` onto the segment's line, clamped
/// to the segment.
///
/// Returns 0 for a zero-length segment.
///
/// Requires coordinate differences between the points below about 1.3e19 in
/// magnitude, so their squares and products stay finite. Parameters before
/// clamping must also stay within the finite `f32` range, which a nearly
/// zero-length or nearly parallel segment far from the other input can exceed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_closest_parameter
/// @variant type=vec3f
@must_use public fn segment_closest_parameter_vec3f(p: vec3f, a: vec3f, b: vec3f) -> f32 {
    let ab = b - a;
    return clamp(div_or_zero_f32(dot(p - a, ab), dot(ab, ab)), 0.0, 1.0);
}

/// Returns the point on the segment from `a` to `b` closest to `p`.
///
/// Returns `a` for a zero-length segment.
///
/// Requires coordinate differences between the points below about 1.3e19 in
/// magnitude, so their squares and products stay finite. Parameters before
/// clamping must also stay within the finite `f32` range, which a nearly
/// zero-length or nearly parallel segment far from the other input can exceed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. See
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
/// segment without a square root.
///
/// Requires coordinate differences between the points below about 1.3e19 in
/// magnitude, so their squares and products stay finite. Parameters before
/// clamping must also stay within the finite `f32` range, which a nearly
/// zero-length or nearly parallel segment far from the other input can exceed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_distance_squared
/// @variant type=vec3f
@must_use public fn segment_distance_squared_vec3f(p: vec3f, a: vec3f, b: vec3f) -> f32 {
    let offset = p - segment_closest_point_vec3f(p, a, b);
    return dot(offset, offset);
}

/// Returns the distance from `p` to the closest point on the segment from `a`
/// to `b`.
///
/// Requires coordinate differences between the points below about 1.3e19 in
/// magnitude, so their squares and products stay finite. Parameters before
/// clamping must also stay within the finite `f32` range, which a nearly
/// zero-length or nearly parallel segment far from the other input can exceed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_distance
/// @variant type=vec3f
@must_use public fn segment_distance_vec3f(p: vec3f, a: vec3f, b: vec3f) -> f32 {
    return sqrt(segment_distance_squared_vec3f(p, a, b));
}

/// Returns the parameters `vec2f(s, t)` of the closest points between the
/// segment from `p0` to `p1` and the segment from `q0` to `q1`: the points are
/// `p0 + s * (p1 - p0)` and `q0 + t * (q1 - q0)`, with `s` and `t` in [0, 1].
///
/// When several pairs are equally close, as for parallel segments that
/// overlap, returns one of them. A zero-length segment gets parameter 0, and
/// the other parameter is that of the closest point to it.
///
/// Requires coordinate differences between the points below about 1.3e19 in
/// magnitude, so their squares and products stay finite. Parameters before
/// clamping must also stay within the finite `f32` range, which a nearly
/// zero-length or nearly parallel segment far from the other input can exceed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family segment_closest_parameters
/// @variant type=vec3f
@must_use
public fn segment_closest_parameters_vec3f(p0: vec3f, p1: vec3f, q0: vec3f, q1: vec3f) -> vec2f {
    // Ericson, Real-Time Collision Detection, section 5.1.9.
    let d1 = p1 - p0;
    let d2 = q1 - q0;
    let r = p0 - q0;
    let p_length = dot(d1, d1);
    let q_length = dot(d2, d2);
    let p_point = p_length < min_normal;
    let q_point = q_length < min_normal;

    // Both segments are points.
    if p_point && q_point {
        return vec2f(0.0);
    }

    // The first segment is a point: project it onto the second.
    let f = dot(d2, r);
    if p_point {
        return vec2f(0.0, clamp(f / q_length, 0.0, 1.0));
    }

    // The second segment is a point: project it onto the first.
    let c = dot(d1, r);
    if q_point {
        return vec2f(clamp(-c / p_length, 0.0, 1.0), 0.0);
    }

    // Closest points of the two lines, with `s = 0` for parallel lines, then
    // clamped to the segments.
    let b = dot(d1, d2);
    let denominator = p_length * q_length - b * b;
    var s = clamp(div_or_zero_f32(b * f - c * q_length, denominator), 0.0, 1.0);
    var t = (b * s + f) / q_length;
    if t < 0.0 {
        t = 0.0;
        s = clamp(-c / p_length, 0.0, 1.0);
    } else if t > 1.0 {
        t = 1.0;
        s = clamp((b - c) / p_length, 0.0, 1.0);
    }
    return vec2f(s, t);
}

/// Where two 2D segments meet, as returned by `segment_intersection_vec2f`.
/// @family SegmentIntersection
/// @variant type=vec2f
public struct SegmentIntersection_vec2f {
    /// Whether the segments share at least one point.
    hit: bool,

    /// Parameter of the shared point along the first segment, from `p0` to `p1`.
    /// See `segment_intersection_vec2f` for its value when `hit` is `false`.
    t: f32,

    /// Parameter of the shared point along the second segment, from `q0` to `q1`.
    /// See `segment_intersection_vec2f` for its value when `hit` is `false`.
    u: f32,
}

/// Returns where the segment from `p0` to `p1` meets the segment from `q0` to
/// `q1`.
///
/// - **Crossing or touching**, including at an endpoint: `hit` is `true`, and
///   `t` and `u` are the parameters of the shared point, each in [0, 1].
/// - **Collinear and overlapping**: the segments share a piece. `hit` is
///   `true`, and `t` and `u` give the shared point closest to `p0`.
/// - **Missing, on lines that cross**: `hit` is `false`, and `t` and `u` are the
///   parameters of the lines' crossing, at least one outside [0, 1].
/// - **Parallel and missing**: `hit` is `false`, and `t` and `u` are 0.
///
/// A zero-length segment is a point, which hits when it lies on the other
/// segment.
///
/// Segments count as parallel when the computed cross product of their
/// directions is below 2^-126 in magnitude, and parallel segments count as
/// collinear only when the computed cross products of the offset between them
/// with both directions are exactly zero. Rounding can change the result for
/// nearly parallel segments and for crossings within a few ULP of an endpoint.
/// Use `segments_intersect_grid_i32` when the decision must be exact.
///
/// Requires coordinate differences between the points below about 1.3e19 in
/// magnitude, so their squares and products stay finite. Parameters before
/// clamping must also stay within the finite `f32` range, which a nearly
/// zero-length or nearly parallel segment far from the other input can exceed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies.
/// This changes the last bits of inexact parameters and can change `hit` for
/// nearly parallel segments and crossings near an endpoint. See
/// [known issues](../known_issues.md#fast-math-on-metal).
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
    let r = p1 - p0;
    let s = q1 - q0;
    let w = q0 - p0;

    // Lines that cross: solve `p0 + t * r = q0 + u * s`.
    let denominator = cross_2d(r, s);
    if abs(denominator) >= min_normal {
        let t = cross_2d(w, s) / denominator;
        let u = cross_2d(w, r) / denominator;
        let hit = t >= 0.0 && t <= 1.0 && u >= 0.0 && u <= 1.0;
        return SegmentIntersection_vec2f(hit, t, u);
    }

    // Parallel lines meet only when they are the same line.
    let miss = SegmentIntersection_vec2f(false, 0.0, 0.0);
    if cross_2d(w, r) != 0.0 || cross_2d(w, s) != 0.0 {
        return miss;
    }

    // Collinear: clip the second segment's parameter range along the first.
    let r_length = dot(r, r);
    let s_length = dot(s, s);
    if r_length >= min_normal {
        let t0 = dot(w, r) / r_length;
        let t1 = dot(w + s, r) / r_length;
        let low = max(min(t0, t1), 0.0);
        let high = min(max(t0, t1), 1.0);
        if low > high {
            return miss;
        }
        let point = p0 + low * r;
        let u = clamp(div_or_zero_f32(dot(point - q0, s), s_length), 0.0, 1.0);
        return SegmentIntersection_vec2f(true, low, u);
    }

    // The first segment is a point on the second segment's line.
    if s_length >= min_normal {
        let u = dot(-w, s) / s_length;
        if u < 0.0 || u > 1.0 {
            return miss;
        }
        return SegmentIntersection_vec2f(true, 0.0, u);
    }

    // Both segments are points.
    return SegmentIntersection_vec2f(all(w == vec2f(0.0)), 0.0, 0.0);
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
