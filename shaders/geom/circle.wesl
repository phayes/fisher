// Generated from src/shaders/geom/circle.wesl.j2. Do not edit.
//! Circles in 2D and spheres in 3D: test them against points, each other,
//! boxes, and rays.
//!
//! A circle here is the filled shape, given by its `centre` and `radius`. The
//! `vec3` versions work the same way on spheres, but keep the `circle` name.
//! `circle_contains_point` and `circles_overlap` exclude the edge: a point on
//! the edge is not contained, and circles that only touch do not overlap. A
//! circle with radius `0` contains nothing.
//!
//! Every function comes in `i32` and `f32` versions, except as noted:
//!
//! - **`i32` versions** take integer grid coordinates and a `u32` radius, in
//!   the same units. Their results are exact for every input.
//!   `circle_point_side` and `circles_gap_sign` also tell touching apart from
//!   overlap or separation; they are `i32` only, because rounding makes that
//!   distinction unreliable for floats.
//! - **`f32` versions** take an `f32` radius, which must not be negative.
//!   Results near the edge can go either way, and may differ between
//!   invocations. `circle_ray_interval` is `f32` only.
//!
//! **Placing objects without overlap.** When parallel invocations must agree
//! on which objects overlap, use the `i32` versions. All callers making shared
//! placement decisions must use the same grid origin and scale; see
//! `nibe_gpu::geom::predicates` for guidance on converting positions to a
//! grid.
//!
//! A placement algorithm can consider candidates in priority order, keeping
//! each unless it overlaps an earlier candidate already kept. When doing this
//! in parallel rounds, give every pair of different candidates a clear order.
//! Unresolved ties can cause overlapping candidates to both be kept or both be
//! rejected.
//!
//! For example, compare `rank / weight` with `cmp_ratio_u32` from
//! `nibe_gpu::math::integer::order`, giving the smaller ratio priority. Break
//! equal ratios by comparing cell coordinates with `cmp_lexicographic_vec2i`
//! or `cmp_lexicographic_vec3i` from the same module. These
//! compare `x` first, then later coordinates until they find a difference.
//! Cells resolve every tie if each holds at most one candidate. Otherwise,
//! also compare a unique value such as the candidate’s index within its cell.
//!
//! This example assumes at most one candidate per cell. It checks whether
//! `b` has priority over `a` and overlaps it; the caller still tracks which
//! candidates have been kept. A weight of `0` sorts after nonzero weights;
//! two zero weights tie on ratio and are ordered by cell.
//!
//! ```wesl
//! import nibe_gpu::geom::circle::circles_overlap_vec2i;
//! import nibe_gpu::math::integer::order::{cmp_lexicographic_vec2i, cmp_ratio_u32};
//!
//! struct Candidate {
//!     centre: vec2i,
//!     radius: u32,
//!     rank: u32,
//!     weight: u32,
//!     cell: vec2i,
//! }
//!
//! // Returns `-1` when `a` has priority, `1` when `b` has priority, or `0`
//! // when both the ratios and cells match.
//! fn cmp_candidates(a: Candidate, b: Candidate) -> i32 {
//!     let order = cmp_ratio_u32(a.rank, a.weight, b.rank, b.weight);
//!     return select(cmp_lexicographic_vec2i(a.cell, b.cell), order, order != 0i);
//! }
//!
//! // Returns whether `b` would block `a` if `b` is kept.
//! fn blocks(a: Candidate, b: Candidate) -> bool {
//!     let b_first = cmp_candidates(b, a) < 0i;
//!     return b_first && circles_overlap_vec2i(a.centre, a.radius, b.centre, b.radius);
//! }
//! ```

// Provenance: original Nibe code. The integer tests use exact wide
// arithmetic; the ray test is the standard quadratic solution, solved for a
// unit direction to avoid overflow.

import nibe_gpu::geom::box::{Box_vec2f, box_distance_squared_vec2f, box_is_empty_vec2f};

import nibe_gpu::geom::box::{Box_vec2i, box_is_empty_vec2i};

import nibe_gpu::geom::box::{Box_vec3f, box_distance_squared_vec3f, box_is_empty_vec3f};

import nibe_gpu::geom::box::{Box_vec3i, box_is_empty_vec3i};

import nibe_gpu::math::integer::arith::{abs_diff_vec2i, abs_diff_vec3i};
import nibe_gpu::math::integer::wide::{
    add_carry_u32,
    add_i128,
    mul_wide_u32,
    mul_wide_u64,
    sign_i128,
    sub_i128
};

/// Returns whether two circles overlap: whether the distance between
/// `centre_a` and `centre_b` is less than `radius_a + radius_b`. Circles that
/// only touch do not overlap, so two circles of radius `0` never do.
///
/// Requires radii that are not negative. Circles that touch, or nearly touch,
/// may be reported either way.
///
/// @family circles_overlap
/// @variant type=vec2f
@must_use
public fn circles_overlap_vec2f(
    centre_a: vec2f,
    radius_a: f32,
    centre_b: vec2f,
    radius_b: f32,
) -> bool {
    let offset = centre_b - centre_a;
    let reach = radius_a + radius_b;
    return dot(offset, offset) < reach * reach;
}

/// Returns whether `point` is strictly inside the circle with the given
/// `centre` and `radius`. Points on the edge are not contained, and a radius
/// of `0` contains no point, not even the centre.
///
/// Requires a radius that is not negative. Points on or near the edge may be
/// reported either way.
///
/// To check whether two points are closer than a distance `d`, pass one as
/// `centre` with radius `d`.
///
/// @family circle_contains_point
/// @variant type=vec2f
@must_use public fn circle_contains_point_vec2f(centre: vec2f, radius: f32, point: vec2f) -> bool {
    let offset = point - centre;
    return dot(offset, offset) < radius * radius;
}

/// Returns whether the circle with the given `centre` and `radius`
/// overlaps `box`: whether some point of the box, including its boundary, is
/// strictly inside the circle.
///
/// A circle that only touches the box does not overlap it, a radius of `0`
/// overlaps nothing, and an empty box overlaps nothing.
///
/// Requires a radius that is not negative. A circle that touches, or nearly
/// touches, the box may be reported either way.
///
/// @family circle_overlaps_box
/// @variant type=vec2f
@must_use public fn circle_overlaps_box_vec2f(centre: vec2f, radius: f32, box: Box_vec2f) -> bool {
    if box_is_empty_vec2f(box) {
        return false;
    }
    return box_distance_squared_vec2f(box, centre) < radius * radius;
}

/// Returns the smallest box containing the circle with the given `centre`
/// and `radius`: from `centre - radius` to `centre + radius` on every axis.
///
/// Requires a radius that is not negative. The corners are rounded to the
/// nearest `f32`, so a point on the edge may lie just outside the box.
///
/// Pass the corners to `grid_cell_range` or `unbounded_grid_cell_range` in
/// `nibe_gpu::spatial::grid` to find the grid cells the circle touches.
///
/// @family circle_bounds
/// @variant type=vec2f
@must_use public fn circle_bounds_vec2f(centre: vec2f, radius: f32) -> Box_vec2f {
    return Box_vec2f(centre - radius, centre + radius);
}

/// Returns the interval of `t`, as `vec2f(t_enter, t_exit)`, for which the ray
/// `origin + t * direction` is inside the circle with the given `centre`
/// and `radius`, limited to `t_min` to `t_max`.
///
/// The ray hits when `t_enter <= t_exit`. Unlike `circle_contains_point`,
/// this counts the edge as inside, matching `box_ray_interval` in
/// `nibe_gpu::geom::box`:
///
/// - When the ray's point at `t_min` is inside, `t_enter` is `t_min`.
/// - Every miss returns `vec2f(1.0, 0.0)`.
/// - A `direction` with every component below 2^-63 in magnitude counts as
///   zero. It hits, over the whole range, only when `origin` is inside.
/// - `t_enter` and `t_exit` lose accuracy as the ray nears the edge, and as
///   `origin` gets farther from `centre` compared with `radius`. A ray that
///   grazes the edge may hit or miss. As a rough guide, not a guaranteed
///   cutoff, expect unreliable results when `radius` is below about 2^-20
///   times the distance from `origin` to `centre`.
/// - If `t_min` is above `t_max`, the ray misses.
///
/// Requires a radius that is not negative.
///
/// @family circle_ray_interval
/// @variant type=vec2f
@must_use
public fn circle_ray_interval_vec2f(
    centre: vec2f,
    radius: f32,
    origin: vec2f,
    direction: vec2f,
    t_min: f32,
    t_max: f32,
) -> vec2f {
    let miss = vec2f(1.0, 0.0);
    let from_centre = origin - centre;
    let radius2 = radius * radius;
    let c = dot(from_centre, from_centre) - radius2;

    // A zero direction stays at `origin` for every `t`. Treat components
    // below 2^-63 as zero: squaring them can flush to zero, while any larger
    // component keeps the squared length a positive normal number.
    if all(abs(direction) < vec2f(1.0842021724855044e-19)) {
        return select(miss, vec2f(t_min, t_max), c <= 0.0 && t_min <= t_max);
    }

    // Find the offset from the centre to the nearest point on the line. Using
    // the direction as given, not normalized, avoids the rounding error of
    // normalizing, which can exceed a small radius for a distant origin.
    let length2 = dot(direction, direction);
    let along = dot(from_centre, direction);
    let perpendicular = from_centre - (along / length2) * direction;
    let discriminant = radius2 - dot(perpendicular, perpendicular);
    if discriminant < 0.0 {
        return miss;
    }

    // Solve |from_centre + s * unit|^2 = radius^2 for the distance `s` along
    // the unit direction. Take the root that adds magnitudes, `q`, then get
    // the other from the product of the roots, `c`.
    let length_d = sqrt(length2);
    let b = along / length_d;
    let q = -b - select(-1.0, 1.0, b >= 0.0) * sqrt(discriminant);

    // The other root is never larger in magnitude than `q`, so `|c| <= q^2`.
    // Rounding can break that, and dividing could then overflow, so limit
    // the root to `q`'s magnitude instead. When `q^2` is zero, both roots are
    // too small to tell apart from zero.
    let q2 = q * q;
    var other = 0.0;
    if q2 > 0.0 {
        if abs(c) <= q2 {
            other = c / q;
        } else {
            other = sign(c) * q;
        }
    }
    let roots = vec2f(min(q, other), max(q, other)) / length_d;

    let t_enter = max(t_min, roots.x);
    let t_exit = min(t_max, roots.y);
    return select(miss, vec2f(t_enter, t_exit), t_enter <= t_exit);
}

// Returns the squared distance between `a` and `b` as a nonnegative 128-bit
// integer. Each squared coordinate difference is below 2^64, so the sum is
// below 2^66.
fn distance_squared_vec2i(a: vec2i, b: vec2i) -> vec4u {
    let offset = abs_diff_vec2i(a, b);
    var sum = vec4u(mul_wide_u32(offset.x, offset.x), 0u, 0u);
    sum = add_i128(sum, vec4u(mul_wide_u32(offset.y, offset.y), 0u, 0u));
    return sum;
}

/// Returns `-1` when two circles overlap, `0` when they just touch, or `1`
/// when they are separated by a gap.
///
/// The gap is the distance between `centre_a` and `centre_b`, minus
/// `radius_a + radius_b`; only its sign is returned. Use
/// `circles_gap_sign_vec2i(...) <= 0i` to count touching as overlap, or
/// `circles_overlap_vec2i` to exclude it. Two circles of radius `0` at the
/// same centre touch.
///
/// The result is exact for every input, including centres at opposite ends of
/// the `i32` range and radii whose sum exceeds the `u32` range.
///
/// @family circles_gap_sign
/// @variant type=vec2i
@must_use
public fn circles_gap_sign_vec2i(
    centre_a: vec2i,
    radius_a: u32,
    centre_b: vec2i,
    radius_b: u32,
) -> i32 {
    // The radius sum is below 2^33 and its square below 2^66. Squaring keeps
    // the comparison because both sides are nonnegative.
    let reach = add_carry_u32(radius_a, radius_b, 0u);
    let reach2 = mul_wide_u64(reach, reach);
    return sign_i128(sub_i128(distance_squared_vec2i(centre_a, centre_b), reach2));
}

/// Returns `-1` if `point` is strictly inside the circle with the given
/// `centre` and `radius`, `0` if it is on the edge, or `1` if it is outside.
///
/// Use `circle_point_side_vec2i(...) <= 0i` to count the edge as inside,
/// or `circle_contains_point_vec2i` to exclude it. With a radius of `0`,
/// the centre is on the edge and every other point is outside.
///
/// The result is exact for every input.
///
/// @family circle_point_side
/// @variant type=vec2i
@must_use public fn circle_point_side_vec2i(centre: vec2i, radius: u32, point: vec2i) -> i32 {
    return circles_gap_sign_vec2i(centre, radius, point, 0u);
}

/// Returns whether two circles overlap: whether the distance between
/// `centre_a` and `centre_b` is less than `radius_a + radius_b`. Circles that
/// only touch do not overlap, so two circles of radius `0` never do.
///
/// The result is exact for every input. Use `circles_gap_sign_vec2i` to tell
/// touching circles from separated ones.
///
/// @family circles_overlap
/// @variant type=vec2i
@must_use
public fn circles_overlap_vec2i(
    centre_a: vec2i,
    radius_a: u32,
    centre_b: vec2i,
    radius_b: u32,
) -> bool {
    return circles_gap_sign_vec2i(centre_a, radius_a, centre_b, radius_b) < 0i;
}

/// Returns whether `point` is strictly inside the circle with the given
/// `centre` and `radius`. Points on the edge are not contained, and a radius
/// of `0` contains no point, not even the centre.
///
/// The result is exact for every input. Use `circle_point_side_vec2i` to tell
/// points on the edge from points outside.
///
/// To check whether two points are closer than a distance `d`, pass one as
/// `centre` with radius `d`.
///
/// @family circle_contains_point
/// @variant type=vec2i
@must_use public fn circle_contains_point_vec2i(centre: vec2i, radius: u32, point: vec2i) -> bool {
    return circle_point_side_vec2i(centre, radius, point) < 0i;
}

/// Returns whether the circle with the given `centre` and `radius`
/// overlaps `box`: whether some point of the box, including its boundary, is
/// strictly inside the circle.
///
/// A circle that only touches the box does not overlap it, a radius of `0`
/// overlaps nothing, and an empty box overlaps nothing.
///
/// The result is exact for every input.
///
/// @family circle_overlaps_box
/// @variant type=vec2i
@must_use public fn circle_overlaps_box_vec2i(centre: vec2i, radius: u32, box: Box_vec2i) -> bool {
    if box_is_empty_vec2i(box) {
        return false;
    }
    // Compare the squared distance to the nearest point of the box with the
    // squared radius, both exactly.
    let nearest = clamp(centre, box.low, box.high);
    let radius2 = vec4u(mul_wide_u32(radius, radius), 0u, 0u);
    return sign_i128(sub_i128(distance_squared_vec2i(centre, nearest), radius2)) < 0i;
}

/// Returns the smallest box containing the circle with the given `centre`
/// and `radius`: from `centre - radius` to `centre + radius` on every axis.
///
/// Corners beyond the `i32` range are clamped to it, so the box still holds
/// every grid point of the circle.
///
/// @family circle_bounds
/// @variant type=vec2i
@must_use public fn circle_bounds_vec2i(centre: vec2i, radius: u32) -> Box_vec2i {
    // Offset each coordinate by 2^31 so it becomes its distance above the
    // smallest `i32`. Then limit each step so it stays within the `u32` range.
    let sign_bit = vec2u(0x80000000u);
    let biased = bitcast<vec2u>(centre) ^ sign_bit;
    let down = min(vec2u(radius), biased);
    let up = min(vec2u(radius), ~biased);
    let low = bitcast<vec2i>((biased - down) ^ sign_bit);
    let high = bitcast<vec2i>((biased + up) ^ sign_bit);
    return Box_vec2i(low, high);
}

/// Returns whether two spheres overlap: whether the distance between
/// `centre_a` and `centre_b` is less than `radius_a + radius_b`. Circles that
/// only touch do not overlap, so two circles of radius `0` never do.
///
/// Requires radii that are not negative. Circles that touch, or nearly touch,
/// may be reported either way.
///
/// @family circles_overlap
/// @variant type=vec3f
@must_use
public fn circles_overlap_vec3f(
    centre_a: vec3f,
    radius_a: f32,
    centre_b: vec3f,
    radius_b: f32,
) -> bool {
    let offset = centre_b - centre_a;
    let reach = radius_a + radius_b;
    return dot(offset, offset) < reach * reach;
}

/// Returns whether `point` is strictly inside the sphere with the given
/// `centre` and `radius`. Points on the edge are not contained, and a radius
/// of `0` contains no point, not even the centre.
///
/// Requires a radius that is not negative. Points on or near the edge may be
/// reported either way.
///
/// To check whether two points are closer than a distance `d`, pass one as
/// `centre` with radius `d`.
///
/// @family circle_contains_point
/// @variant type=vec3f
@must_use public fn circle_contains_point_vec3f(centre: vec3f, radius: f32, point: vec3f) -> bool {
    let offset = point - centre;
    return dot(offset, offset) < radius * radius;
}

/// Returns whether the sphere with the given `centre` and `radius`
/// overlaps `box`: whether some point of the box, including its boundary, is
/// strictly inside the sphere.
///
/// A circle that only touches the box does not overlap it, a radius of `0`
/// overlaps nothing, and an empty box overlaps nothing.
///
/// Requires a radius that is not negative. A circle that touches, or nearly
/// touches, the box may be reported either way.
///
/// @family circle_overlaps_box
/// @variant type=vec3f
@must_use public fn circle_overlaps_box_vec3f(centre: vec3f, radius: f32, box: Box_vec3f) -> bool {
    if box_is_empty_vec3f(box) {
        return false;
    }
    return box_distance_squared_vec3f(box, centre) < radius * radius;
}

/// Returns the smallest box containing the sphere with the given `centre`
/// and `radius`: from `centre - radius` to `centre + radius` on every axis.
///
/// Requires a radius that is not negative. The corners are rounded to the
/// nearest `f32`, so a point on the edge may lie just outside the box.
///
/// Pass the corners to `grid_cell_range` or `unbounded_grid_cell_range` in
/// `nibe_gpu::spatial::grid` to find the grid cells the sphere touches.
///
/// @family circle_bounds
/// @variant type=vec3f
@must_use public fn circle_bounds_vec3f(centre: vec3f, radius: f32) -> Box_vec3f {
    return Box_vec3f(centre - radius, centre + radius);
}

/// Returns the interval of `t`, as `vec2f(t_enter, t_exit)`, for which the ray
/// `origin + t * direction` is inside the sphere with the given `centre`
/// and `radius`, limited to `t_min` to `t_max`.
///
/// The ray hits when `t_enter <= t_exit`. Unlike `circle_contains_point`,
/// this counts the edge as inside, matching `box_ray_interval` in
/// `nibe_gpu::geom::box`:
///
/// - When the ray's point at `t_min` is inside, `t_enter` is `t_min`.
/// - Every miss returns `vec2f(1.0, 0.0)`.
/// - A `direction` with every component below 2^-63 in magnitude counts as
///   zero. It hits, over the whole range, only when `origin` is inside.
/// - `t_enter` and `t_exit` lose accuracy as the ray nears the edge, and as
///   `origin` gets farther from `centre` compared with `radius`. A ray that
///   grazes the edge may hit or miss. As a rough guide, not a guaranteed
///   cutoff, expect unreliable results when `radius` is below about 2^-20
///   times the distance from `origin` to `centre`.
/// - If `t_min` is above `t_max`, the ray misses.
///
/// Requires a radius that is not negative.
///
/// @family circle_ray_interval
/// @variant type=vec3f
@must_use
public fn circle_ray_interval_vec3f(
    centre: vec3f,
    radius: f32,
    origin: vec3f,
    direction: vec3f,
    t_min: f32,
    t_max: f32,
) -> vec2f {
    let miss = vec2f(1.0, 0.0);
    let from_centre = origin - centre;
    let radius2 = radius * radius;
    let c = dot(from_centre, from_centre) - radius2;

    // A zero direction stays at `origin` for every `t`. Treat components
    // below 2^-63 as zero: squaring them can flush to zero, while any larger
    // component keeps the squared length a positive normal number.
    if all(abs(direction) < vec3f(1.0842021724855044e-19)) {
        return select(miss, vec2f(t_min, t_max), c <= 0.0 && t_min <= t_max);
    }

    // Find the offset from the centre to the nearest point on the line. Using
    // the direction as given, not normalized, avoids the rounding error of
    // normalizing, which can exceed a small radius for a distant origin.
    let length2 = dot(direction, direction);
    let along = dot(from_centre, direction);
    let perpendicular = from_centre - (along / length2) * direction;
    let discriminant = radius2 - dot(perpendicular, perpendicular);
    if discriminant < 0.0 {
        return miss;
    }

    // Solve |from_centre + s * unit|^2 = radius^2 for the distance `s` along
    // the unit direction. Take the root that adds magnitudes, `q`, then get
    // the other from the product of the roots, `c`.
    let length_d = sqrt(length2);
    let b = along / length_d;
    let q = -b - select(-1.0, 1.0, b >= 0.0) * sqrt(discriminant);

    // The other root is never larger in magnitude than `q`, so `|c| <= q^2`.
    // Rounding can break that, and dividing could then overflow, so limit
    // the root to `q`'s magnitude instead. When `q^2` is zero, both roots are
    // too small to tell apart from zero.
    let q2 = q * q;
    var other = 0.0;
    if q2 > 0.0 {
        if abs(c) <= q2 {
            other = c / q;
        } else {
            other = sign(c) * q;
        }
    }
    let roots = vec2f(min(q, other), max(q, other)) / length_d;

    let t_enter = max(t_min, roots.x);
    let t_exit = min(t_max, roots.y);
    return select(miss, vec2f(t_enter, t_exit), t_enter <= t_exit);
}

// Returns the squared distance between `a` and `b` as a nonnegative 128-bit
// integer. Each squared coordinate difference is below 2^64, so the sum is
// below 2^66.
fn distance_squared_vec3i(a: vec3i, b: vec3i) -> vec4u {
    let offset = abs_diff_vec3i(a, b);
    var sum = vec4u(mul_wide_u32(offset.x, offset.x), 0u, 0u);
    sum = add_i128(sum, vec4u(mul_wide_u32(offset.y, offset.y), 0u, 0u));
    sum = add_i128(sum, vec4u(mul_wide_u32(offset.z, offset.z), 0u, 0u));
    return sum;
}

/// Returns `-1` when two spheres overlap, `0` when they just touch, or `1`
/// when they are separated by a gap.
///
/// The gap is the distance between `centre_a` and `centre_b`, minus
/// `radius_a + radius_b`; only its sign is returned. Use
/// `circles_gap_sign_vec3i(...) <= 0i` to count touching as overlap, or
/// `circles_overlap_vec3i` to exclude it. Two circles of radius `0` at the
/// same centre touch.
///
/// The result is exact for every input, including centres at opposite ends of
/// the `i32` range and radii whose sum exceeds the `u32` range.
///
/// @family circles_gap_sign
/// @variant type=vec3i
@must_use
public fn circles_gap_sign_vec3i(
    centre_a: vec3i,
    radius_a: u32,
    centre_b: vec3i,
    radius_b: u32,
) -> i32 {
    // The radius sum is below 2^33 and its square below 2^66. Squaring keeps
    // the comparison because both sides are nonnegative.
    let reach = add_carry_u32(radius_a, radius_b, 0u);
    let reach2 = mul_wide_u64(reach, reach);
    return sign_i128(sub_i128(distance_squared_vec3i(centre_a, centre_b), reach2));
}

/// Returns `-1` if `point` is strictly inside the sphere with the given
/// `centre` and `radius`, `0` if it is on the edge, or `1` if it is outside.
///
/// Use `circle_point_side_vec3i(...) <= 0i` to count the edge as inside,
/// or `circle_contains_point_vec3i` to exclude it. With a radius of `0`,
/// the centre is on the edge and every other point is outside.
///
/// The result is exact for every input.
///
/// @family circle_point_side
/// @variant type=vec3i
@must_use public fn circle_point_side_vec3i(centre: vec3i, radius: u32, point: vec3i) -> i32 {
    return circles_gap_sign_vec3i(centre, radius, point, 0u);
}

/// Returns whether two spheres overlap: whether the distance between
/// `centre_a` and `centre_b` is less than `radius_a + radius_b`. Circles that
/// only touch do not overlap, so two circles of radius `0` never do.
///
/// The result is exact for every input. Use `circles_gap_sign_vec3i` to tell
/// touching circles from separated ones.
///
/// @family circles_overlap
/// @variant type=vec3i
@must_use
public fn circles_overlap_vec3i(
    centre_a: vec3i,
    radius_a: u32,
    centre_b: vec3i,
    radius_b: u32,
) -> bool {
    return circles_gap_sign_vec3i(centre_a, radius_a, centre_b, radius_b) < 0i;
}

/// Returns whether `point` is strictly inside the sphere with the given
/// `centre` and `radius`. Points on the edge are not contained, and a radius
/// of `0` contains no point, not even the centre.
///
/// The result is exact for every input. Use `circle_point_side_vec3i` to tell
/// points on the edge from points outside.
///
/// To check whether two points are closer than a distance `d`, pass one as
/// `centre` with radius `d`.
///
/// @family circle_contains_point
/// @variant type=vec3i
@must_use public fn circle_contains_point_vec3i(centre: vec3i, radius: u32, point: vec3i) -> bool {
    return circle_point_side_vec3i(centre, radius, point) < 0i;
}

/// Returns whether the sphere with the given `centre` and `radius`
/// overlaps `box`: whether some point of the box, including its boundary, is
/// strictly inside the sphere.
///
/// A circle that only touches the box does not overlap it, a radius of `0`
/// overlaps nothing, and an empty box overlaps nothing.
///
/// The result is exact for every input.
///
/// @family circle_overlaps_box
/// @variant type=vec3i
@must_use public fn circle_overlaps_box_vec3i(centre: vec3i, radius: u32, box: Box_vec3i) -> bool {
    if box_is_empty_vec3i(box) {
        return false;
    }
    // Compare the squared distance to the nearest point of the box with the
    // squared radius, both exactly.
    let nearest = clamp(centre, box.low, box.high);
    let radius2 = vec4u(mul_wide_u32(radius, radius), 0u, 0u);
    return sign_i128(sub_i128(distance_squared_vec3i(centre, nearest), radius2)) < 0i;
}

/// Returns the smallest box containing the sphere with the given `centre`
/// and `radius`: from `centre - radius` to `centre + radius` on every axis.
///
/// Corners beyond the `i32` range are clamped to it, so the box still holds
/// every grid point of the sphere.
///
/// @family circle_bounds
/// @variant type=vec3i
@must_use public fn circle_bounds_vec3i(centre: vec3i, radius: u32) -> Box_vec3i {
    // Offset each coordinate by 2^31 so it becomes its distance above the
    // smallest `i32`. Then limit each step so it stays within the `u32` range.
    let sign_bit = vec3u(0x80000000u);
    let biased = bitcast<vec3u>(centre) ^ sign_bit;
    let down = min(vec3u(radius), biased);
    let up = min(vec3u(radius), ~biased);
    let low = bitcast<vec3i>((biased - down) ^ sign_bit);
    let high = bitcast<vec3i>((biased + up) ^ sign_bit);
    return Box_vec3i(low, high);
}
