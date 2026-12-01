// Generated from src/shaders/geom/line.wesl.j2. Do not edit.
//! Infinite lines through two points: where two 2D lines cross, and how far a
//! point is from a line.
//!
//! The line through `a` and `b` is the set of points `a + t * (b - a)` for every
//! real `t`, not only `t` in [0, 1]; `t` is the point's parameter. For segments,
//! which stop at their endpoints, see `fisher::geom::segment`.
//!
//! Two points whose difference has a computed squared length below 2^-126, the
//! smallest normal `f32`, define no line: roughly, points closer than 2^-63,
//! about 1.1e-19. Every function applies this rule before anything else, and
//! documents what it returns. Near that distance, rounding or flushing of
//! subnormals decides.

// The smallest normal `f32`, 2^-126. Squared lengths and cross products below
// it count as zero.
const min_normal = 1.1754943508222875e-38;

// Returns `u.x * v.y - u.y * v.x`.
fn cross_2d(u: vec2f, v: vec2f) -> f32 {
    return u.x * v.y - u.y * v.x;
}

/// Where two 2D lines meet, as returned by `line_intersection_vec2f`.
/// @family LineIntersection
/// @variant type=vec2f
public struct LineIntersection_vec2f {
    /// Whether the lines cross at exactly one point.
    crosses: bool,

    /// Whether the lines are the same line, so every point of one lies on the
    /// other.
    coincident: bool,

    /// Parameter of the crossing point along the first line, through `p0` and
    /// `p1`. Zero when `crosses` is `false`.
    t: f32,

    /// Parameter of the crossing point along the second line, through `q0` and
    /// `q1`. Zero when `crosses` is `false`.
    u: f32,
}

/// Returns where the line through `p0` and `p1` meets the line through `q0`
/// and `q1`.
///
/// - **Crossing**: `crosses` is `true`, and the crossing point is
///   `p0 + t * (p1 - p0)` and `q0 + u * (q1 - q0)`. The parameters can have any
///   value.
/// - **Parallel**: `crosses` and `coincident` are `false`, and `t` and `u` are 0.
/// - **Coincident**: `coincident` is `true`, `crosses` is `false`, and `t` and
///   `u` are 0.
/// - **No line**: when `p0` and `p1`, or `q0` and `q1`, define no line as the
///   module defines it, every field is `false` or 0.
///
/// The lines count as parallel when the computed cross product of their
/// directions is below 2^-126 in magnitude: when the product of the two point
/// spacings and the sine of the angle between the lines is that small. Near
/// that bound, rounding or flushing decides. Parallel lines count as coincident
/// only when the computed cross product of `q0 - p0` with the first direction
/// is exactly zero. Use `orient2d_grid_i32` from `fisher::geom::predicates` for
/// exact decisions on grid coordinates.
///
/// Requires each nonzero coordinate difference between `p0`, `p1`, `q0` and `q1` to be from
/// 2^-63 to 2^62 in magnitude, about 1.1e-19 to 4.6e18, so products of two
/// differences stay normal and their sums stay finite. The parameters must also stay
/// within the finite `f32` range, which nearly parallel lines can exceed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family line_intersection
/// @variant type=vec2f
@must_use
public fn line_intersection_vec2f(
    p0: vec2f,
    p1: vec2f,
    q0: vec2f,
    q1: vec2f,
) -> LineIntersection_vec2f {
    let none = LineIntersection_vec2f(false, false, 0.0, 0.0);
    let r = p1 - p0;
    let s = q1 - q0;
    let w = q0 - p0;

    // Pairs of points that define no line first.
    if dot(r, r) < min_normal || dot(s, s) < min_normal {
        return none;
    }

    // Lines that cross: solve `p0 + t * r = q0 + u * s`.
    let denominator = cross_2d(r, s);
    if abs(denominator) >= min_normal {
        return LineIntersection_vec2f(
                true,
                false,
                cross_2d(w, s) / denominator,
                cross_2d(w, r) / denominator,
            );
    }

    // Parallel lines are the same line when `q0` lies on the first.
    return LineIntersection_vec2f(false, cross_2d(w, r) == 0.0, 0.0, 0.0);
}

/// Returns the signed distance from `p` to the line through `a` and `b`:
/// positive when `p` lies to the left, looking from `a` toward `b`, negative to
/// the right, and zero on the line.
///
/// When `a` and `b` define no line, as the module defines it, returns the
/// distance from `p` to `a`, which is never negative.
///
/// A point whose distance times the length of `b - a` is below 2^-126 may give
/// zero, of either sign. For points very close to the line, rounding can also
/// give the wrong sign; use `orient2d_grid_i32` from `fisher::geom::predicates`
/// when the side must be exact.
///
/// Requires each nonzero coordinate difference between `p`, `a` and `b` to be from
/// 2^-63 to 2^62 in magnitude, about 1.1e-19 to 4.6e18, so products of two
/// differences stay normal and their sums stay finite.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family line_signed_distance
/// @variant type=vec2f
@must_use public fn line_signed_distance_vec2f(p: vec2f, a: vec2f, b: vec2f) -> f32 {
    let ab = b - a;
    let ap = p - a;

    // Two points that define no line first: the distance to `a`.
    let length_squared = dot(ab, ab);
    if length_squared < min_normal {
        return length(ap);
    }
    return cross_2d(ab, ap) / sqrt(length_squared);
}

/// Returns the distance from `p` to the line through `a` and `b`, which is
/// never negative.
///
/// When `a` and `b` define no line, as the module defines it, returns the
/// distance from `p` to `a`.
///
/// When every component of the offset from the line to `p` is below 2^-63 in
/// magnitude, the squares of those components may flush to zero, and so may the
/// result. This covers some distances up to about 1.4 × 2^-63, sqrt(2) times that bound.
///
/// Requires each nonzero coordinate difference between `p`, `a` and `b` to be from
/// 2^-63 to 2^62 in magnitude, about 1.1e-19 to 4.6e18, so products of two
/// differences stay normal and their sums stay finite.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family line_distance
/// @variant type=vec2f
@must_use public fn line_distance_vec2f(p: vec2f, a: vec2f, b: vec2f) -> f32 {
    let ab = b - a;
    let ap = p - a;

    // Two points that define no line first: the distance to `a`.
    let length_squared = dot(ab, ab);
    if length_squared < min_normal {
        return length(ap);
    }

    // The part of `p - a` perpendicular to the line, measured from `a` so it
    // keeps its bits far from the origin.
    let offset = ap - ab * (dot(ap, ab) / length_squared);
    return length(offset);
}

/// Returns the distance from `p` to the line through `a` and `b`, which is
/// never negative.
///
/// When `a` and `b` define no line, as the module defines it, returns the
/// distance from `p` to `a`.
///
/// When every component of the offset from the line to `p` is below 2^-63 in
/// magnitude, the squares of those components may flush to zero, and so may the
/// result. This covers some distances up to about 1.7 × 2^-63, sqrt(3) times that bound.
///
/// Requires each nonzero coordinate difference between `p`, `a` and `b` to be from
/// 2^-63 to 2^62 in magnitude, about 1.1e-19 to 4.6e18, so products of two
/// differences stay normal and their sums stay finite.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic and replace divisions with reciprocal multiplies,
/// changing the last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family line_distance
/// @variant type=vec3f
@must_use public fn line_distance_vec3f(p: vec3f, a: vec3f, b: vec3f) -> f32 {
    let ab = b - a;
    let ap = p - a;

    // Two points that define no line first: the distance to `a`.
    let length_squared = dot(ab, ab);
    if length_squared < min_normal {
        return length(ap);
    }

    // The part of `p - a` perpendicular to the line, measured from `a` so it
    // keeps its bits far from the origin.
    let offset = ap - ab * (dot(ap, ab) / length_squared);
    return length(offset);
}
