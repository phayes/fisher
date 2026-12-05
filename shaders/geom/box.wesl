// Generated from src/shaders/geom/box.wesl.j2. Do not edit.
//! Boxes in 2D and 3D, also known as [axis-aligned bounding boxes](https://en.wikipedia.org/wiki/Minimum_bounding_box#Axis-aligned_minimum_bounding_box) (AABBs):
//! build them, combine them, and test points, other boxes, and [rays](https://en.wikipedia.org/wiki/Ray_casting)
//! against them. Every box here is axis-aligned: its sides follow the
//! coordinate axes.
//!
//! A box holds the corners `low` and `high` and covers every point with
//! `low <= point <= high` in every component, including its boundary. Build
//! one by starting from `box_empty` and adding points with `box_expand` or
//! boxes with `box_union`:
//!
//! ```wesl
//! import nibe_gpu::geom::box::{box_empty_vec3f, box_expand_vec3f, box_ray_interval_vec3f};
//!
//! var bounds = box_empty_vec3f();
//! bounds = box_expand_vec3f(bounds, a);
//! bounds = box_expand_vec3f(bounds, b);
//!
//! // The part of the ray, from t = 0 to t = 100, that lies inside the box.
//! let span = box_ray_interval_vec3f(bounds, origin, direction, 0.0, 100.0);
//! let hit = span.x <= span.y;
//! ```
//!
//! A box is empty when `low` is above `high` on any axis. Start with
//! `box_empty` when no points have been added yet; expanding or combining it
//! works just like expanding or combining any other box.
//!
//! Boxes come in `f32`, `i32` and `u32` versions. Integer boxes describe
//! blocks of grid cells, including both end cells, such as the ranges returned
//! by `nibe_gpu::spatial::grid`. Every test on integer boxes is exact. The
//! functions for finding centres, measuring half-sizes, adding padding,
//! transforming boxes, measuring distances and testing rays require `f32` boxes.
//!
//! `box_contains_point` and `box_overlaps` count the boundary as part of the
//! box. `box_point_side` tells points inside, on the boundary, and outside
//! apart. To check whether a circle overlaps a box, use `circle_overlaps_box`
//! from `nibe_gpu::geom::circle`. For a sphere, use `sphere_overlaps_box`
//! from `nibe_gpu::geom::sphere`.

// Provenance: original Nibe code. The ray test is the standard slab method.
import nibe_gpu::bits::float::ulp::{ulp_step_vec2f, ulp_step_vec3f};

/// An axis-aligned box covering every point from `low` to `high`, inclusive.
/// The box is empty when `low` is above `high` in any component.
/// @family Box
/// @variant type=vec2f
public struct Box_vec2f {
    /// The corner with the smallest coordinates.
    low: vec2f,

    /// The corner with the largest coordinates.
    high: vec2f,
}

/// Returns an empty box to use as the starting point for building bounds.
/// Expanding it by a point gives a box containing only that point; uniting it
/// with another box gives that box unchanged.
///
/// Every component of `low` is the largest finite `f32`; every component of
/// `high` is the most negative finite `f32`.
///
/// @family box_empty
/// @variant type=vec2f
@must_use public fn box_empty_vec2f() -> Box_vec2f {
    return Box_vec2f(vec2f(bitcast<f32>(0x7f7fffffu)), vec2f(-bitcast<f32>(0x7f7fffffu)));
}

/// Returns the box containing only `point`.
///
/// @family box_from_point
/// @variant type=vec2f
@must_use public fn box_from_point_vec2f(point: vec2f) -> Box_vec2f {
    return Box_vec2f(point, point);
}

/// Returns the smallest box containing `box` and `point`. Expanding any empty
/// box gives the box containing only `point`.
///
/// @family box_expand
/// @variant type=vec2f
@must_use public fn box_expand_vec2f(box: Box_vec2f, point: vec2f) -> Box_vec2f {
    let empty = box_is_empty_vec2f(box);
    let low = select(min(box.low, point), point, empty);
    let high = select(max(box.high, point), point, empty);
    return Box_vec2f(low, high);
}

/// Returns the smallest box containing both `a` and `b`. Any empty box adds
/// nothing, and uniting two empty boxes gives an empty box.
///
/// @family box_union
/// @variant type=vec2f
@must_use public fn box_union_vec2f(a: Box_vec2f, b: Box_vec2f) -> Box_vec2f {
    let both = Box_vec2f(min(a.low, b.low), max(a.high, b.high));
    if box_is_empty_vec2f(a) {
        return b;
    }
    if box_is_empty_vec2f(b) {
        return a;
    }
    return both;
}

/// Returns whether `box` is empty: `low` is above `high` in some component.
///
/// @family box_is_empty
/// @variant type=vec2f
@must_use public fn box_is_empty_vec2f(box: Box_vec2f) -> bool {
    return any(box.low > box.high);
}

/// Returns whether `point` lies inside `box` or on its boundary. Returns
/// `false` for every point when the box is empty.
///
/// Use `box_point_side_vec2f` to tell a point on the boundary from one
/// strictly inside.
///
/// @family box_contains_point
/// @variant type=vec2f
@must_use public fn box_contains_point_vec2f(box: Box_vec2f, point: vec2f) -> bool {
    return all(box.low <= point) && all(point <= box.high);
}

/// Returns `-1` if `point` is strictly inside `box`, `0` if it is on the
/// boundary, or `1` if it is outside.
///
/// The result is exact: coordinates are compared directly, without
/// rounding.
///
/// An empty box gives `1` for every point. A box that is flat on some axis,
/// such as a box holding a single point, has no strict interior: every point
/// it contains gives `0`.
///
/// Use `box_point_side_vec2f(...) < 0i` to accept only points strictly
/// inside the box, excluding its boundary.
///
/// @family box_point_side
/// @variant type=vec2f
@must_use public fn box_point_side_vec2f(box: Box_vec2f, point: vec2f) -> i32 {
    let covered = box_contains_point_vec2f(box, point);
    let inside = all(box.low < point) && all(point < box.high);
    return select(1i, select(0i, -1i, inside), covered);
}

/// Returns whether boxes `a` and `b` share at least one point. Boxes that only
/// touch on their boundaries overlap. An empty box overlaps nothing.
///
/// @family box_overlaps
/// @variant type=vec2f
@must_use public fn box_overlaps_vec2f(a: Box_vec2f, b: Box_vec2f) -> bool {
    let touching = all(a.low <= b.high) && all(b.low <= a.high);
    return touching && !box_is_empty_vec2f(a) && !box_is_empty_vec2f(b);
}

/// Returns the box containing only the region shared by `a` and `b`.
/// Use it to limit a search box to the bounds of a scene, for example.
///
/// If the boxes share nothing or either is empty, the result is empty,
/// just as `box_overlaps_vec2f(a, b)` returns `false`.
///
/// Boxes that only touch return their shared boundary as a non-empty box.
/// To check for overlap with positive size along every axis, use
/// `all(max(a.low, b.low) < min(a.high, b.high))` instead.
///
/// @family box_intersection
/// @variant type=vec2f
@must_use public fn box_intersection_vec2f(a: Box_vec2f, b: Box_vec2f) -> Box_vec2f {
    // If either input has `low > high` on an axis, these bounds keep
    // that axis empty.
    return Box_vec2f(max(a.low, b.low), min(a.high, b.high));
}

/// Returns the midpoint between the `low` and `high` corners of `box`.
///
/// The coordinates are rounded to `f32` precision.
///
/// Requires a non-empty box.
///
/// @family box_centre
/// @variant type=vec2f
@must_use public fn box_centre_vec2f(box: Box_vec2f) -> vec2f {
    return (box.low + box.high) * 0.5;
}

/// Returns the distance from the centre of `box` to each side along each
/// axis, also called its half-extents.
///
/// Rounding to `f32` means that rebuilding the box with
/// `box_from_centre_half_extents_vec2f` may not preserve its corners.
/// To keep every original point inside, use `box_pad_vec2f` on the
/// rebuilt box with a margin large enough to cover the rounding error.
///
/// Requires a non-empty box.
///
/// @family box_half_extents
/// @variant type=vec2f
@must_use public fn box_half_extents_vec2f(box: Box_vec2f) -> vec2f {
    return (box.high - box.low) * 0.5;
}

/// Returns a box centred at `centre`, with `half_extents` giving the
/// distance to each side along each axis. Its corners are
/// `centre - half_extents` and `centre + half_extents`.
///
/// A zero half-extent makes the box flat along that axis, but not empty.
/// Use `box_empty_vec2f` for a box containing no points.
///
/// The corners are rounded to `f32` precision.
///
/// Requires every component of `half_extents` to be nonnegative.
///
/// @family box_from_centre_half_extents
/// @variant type=vec2f
@must_use
public fn box_from_centre_half_extents_vec2f(centre: vec2f, half_extents: vec2f) -> Box_vec2f {
    return Box_vec2f(centre - half_extents, centre + half_extents);
}

/// Returns a box with corners `low - margin` and `high + margin`, moving
/// both sides on each axis by that axis's component of `margin`.
///
/// Positive margins expand the box. Negative margins shrink it and can make
/// it empty. An empty input stays empty for any margin.
///
/// The corner coordinates are rounded to `f32` precision, so a very small
/// margin may leave a coordinate unchanged.
///
/// @family box_pad
/// @variant type=vec2f
@must_use public fn box_pad_vec2f(box: Box_vec2f, margin: vec2f) -> Box_vec2f {
    if box_is_empty_vec2f(box) {
        return box;
    }
    return Box_vec2f(box.low - margin, box.high + margin);
}

/// Returns `box` expanded outward by `ulps` floating-point steps on every
/// side. Use this to include points that rounding may have left just outside
/// a computed box.
///
/// A ULP (unit in the last place) is the gap between neighbouring `f32`
/// values. Each coordinate of `low` steps down and each coordinate of `high`
/// steps up, following `ulp_step_vec2f` in `nibe_gpu::bits::float::ulp`.
/// The distance of each step depends on the coordinate's magnitude and can
/// change as it crosses a power of two.
///
/// Steps visit only normal values and zero; subnormals count as zero.
/// For positive `ulps`, a side at zero moves outward to at least `2^-126`
/// in magnitude. Padded coordinates are normal or zero, giving the same
/// numerical bounds on devices that replace subnormals with zero.
///
/// `ulps` of `0` returns `box` unchanged, except that subnormal coordinates
/// become zero. An empty input is returned unchanged for any `ulps`.
///
/// Choose `ulps` to cover the rounding error in the calculation that produced
/// the box; this function does not estimate that error. Use `box_pad_vec2f`
/// to expand by a distance instead.
///
/// A ULP count only covers error that is small relative to the coordinate
/// itself. When the terms that produced a coordinate nearly cancel, as in
/// `box_transform_vec2f` with a large translation, the error scales
/// with those terms and can far exceed a few ULPs of the result. Pad by a
/// distance with `box_pad_vec2f` in that case.
///
/// Requires every padded coordinate to remain finite: no side may move
/// beyond the largest finite `f32` in either direction.
///
/// @family box_pad_ulp
/// @variant type=vec2f
@must_use public fn box_pad_ulp_vec2f(box: Box_vec2f, ulps: u32) -> Box_vec2f {
    if box_is_empty_vec2f(box) {
        return box;
    }
    let steps = vec2i(i32(ulps));
    return Box_vec2f(ulp_step_vec2f(box.low, -steps), ulp_step_vec2f(box.high, steps));
}

/// Returns the bounds of `box` after applying `linear * point + translation`
/// to its points. The result stays aligned with the coordinate axes, even
/// when the transformed box is tilted.
///
/// `linear` rotates, scales or shears (slants) the box; `translation` then
/// moves it. To bound a rotated box, pass
/// `box_from_centre_half_extents_vec2f(vec2f(0.0), half_extents)`, its
/// rotation matrix as `linear`, and its centre as `translation`.
///
/// An empty input returns an empty box.
///
/// The bounds are exact when every entry of `linear` is `0`, `1` or `-1`,
/// each row has at most one nonzero entry, and adding `translation` is exact.
/// This includes leaving the box unchanged, moving it, and swapping or
/// mirroring axes, provided the translation introduces no rounding.
///
/// Otherwise, the bounds are the smallest enclosing box apart from rounding
/// error. Rounding can leave some transformed points just outside the result.
/// To include them all, use `box_pad_vec2f` with a margin large enough
/// to cover that error.
///
/// @family box_transform
/// @variant type=vec2f
@must_use
public fn box_transform_vec2f(box: Box_vec2f, linear: mat2x2f, translation: vec2f) -> Box_vec2f {
    // Use zero corners to avoid calculations with an empty box's extreme
    // bounds. Return an empty box after the calculations.
    let empty = box_is_empty_vec2f(box);
    let low = select(box.low, vec2f(0.0), empty);
    let high = select(box.high, vec2f(0.0), empty);

    // For each input axis, multiply both endpoints by its matrix column.
    // Add the smaller product on each output axis to the lower bound, and
    // the larger to the upper bound.
    var new_low = translation;
    var new_high = translation;
    let from_low_x = linear[0] * low.x;
    let from_high_x = linear[0] * high.x;
    new_low += min(from_low_x, from_high_x);
    new_high += max(from_low_x, from_high_x);
    let from_low_y = linear[1] * low.y;
    let from_high_y = linear[1] * high.y;
    new_low += min(from_low_y, from_high_y);
    new_high += max(from_low_y, from_high_y);

    if empty {
        return box_empty_vec2f();
    }
    return Box_vec2f(new_low, new_high);
}

/// Returns the squared distance from `point` to the nearest point of `box`:
/// zero for a point inside it.
///
/// The result is accurate to a few [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place).
///
/// Requires a non-empty box.
///
/// @family box_distance_squared
/// @variant type=vec2f
@must_use public fn box_distance_squared_vec2f(box: Box_vec2f, point: vec2f) -> f32 {
    let gap = max(max(box.low - point, point - box.high), vec2f(0.0));
    return dot(gap, gap);
}

/// Returns the interval of `t`, as `vec2f(t_enter, t_exit)`, for which the ray
/// `origin + t * direction` is inside `box`, limited to `t_min` to `t_max`.
///
/// The ray hits the box when `t_enter <= t_exit`:
///
/// - When the ray's point at `t_min` is inside the box, `t_enter` is `t_min`.
/// - Every miss, including against an empty box, returns `vec2f(1.0, 0.0)`.
/// - A zero direction component makes the ray parallel to that axis: it misses
///   unless `origin` lies within the box on it.
/// - `t_enter` and `t_exit` are accurate to a few ULP, so a ray that grazes an
///   edge or corner may hit or miss.
/// - If `t_min` is above `t_max`, the ray misses.
///
/// @family box_ray_interval
/// @variant type=vec2f
@must_use
public fn box_ray_interval_vec2f(
    box: Box_vec2f,
    origin: vec2f,
    direction: vec2f,
    t_min: f32,
    t_max: f32,
) -> vec2f {
    // Use a box at the origin when `box` is empty, so its corners can't
    // overflow; the result is a miss either way.
    let empty = box_is_empty_vec2f(box);
    let low = select(box.low, origin, empty);
    let high = select(box.high, origin, empty);

    // Divide by one on axes the ray runs parallel to; those axes only limit
    // the ray through the inside test below.
    let parallel = abs(direction) < vec2f(5.421011e-20);
    let divisor = select(direction, vec2f(1.0), parallel);
    let t_low = (low - origin) / divisor;
    let t_high = (high - origin) / divisor;
    let near = select(min(t_low, t_high), vec2f(t_min), parallel);
    let far = select(max(t_low, t_high), vec2f(t_max), parallel);

    // The ray is inside the box where it is inside every slab.
    let t_enter = max(t_min, max(near.x, near.y));
    let t_exit = min(t_max, min(far.x, far.y));
    let outside_parallel = any(parallel & ((origin < low) | (origin > high)));
    let hit = t_enter <= t_exit && !empty && !outside_parallel;
    return select(vec2f(1.0, 0.0), vec2f(t_enter, t_exit), hit);
}

/// An axis-aligned box covering every point from `low` to `high`, inclusive.
/// The box is empty when `low` is above `high` in any component.
/// @family Box
/// @variant type=vec2i
public struct Box_vec2i {
    /// The corner with the smallest coordinates.
    low: vec2i,

    /// The corner with the largest coordinates.
    high: vec2i,
}

/// Returns an empty box to use as the starting point for building bounds.
/// Expanding it by a point gives a box containing only that point; uniting it
/// with another box gives that box unchanged.
///
/// Every component of `low` is the largest `i32`; every component
/// of `high` is the smallest.
///
/// @family box_empty
/// @variant type=vec2i
@must_use public fn box_empty_vec2i() -> Box_vec2i {
    return Box_vec2i(vec2i(2147483647i), vec2i((-2147483647i - 1i)));
}

/// Returns the box containing only `point`.
///
/// @family box_from_point
/// @variant type=vec2i
@must_use public fn box_from_point_vec2i(point: vec2i) -> Box_vec2i {
    return Box_vec2i(point, point);
}

/// Returns the smallest box containing `box` and `point`. Expanding any empty
/// box gives the box containing only `point`.
///
/// @family box_expand
/// @variant type=vec2i
@must_use public fn box_expand_vec2i(box: Box_vec2i, point: vec2i) -> Box_vec2i {
    let empty = box_is_empty_vec2i(box);
    let low = select(min(box.low, point), point, empty);
    let high = select(max(box.high, point), point, empty);
    return Box_vec2i(low, high);
}

/// Returns the smallest box containing both `a` and `b`. Any empty box adds
/// nothing, and uniting two empty boxes gives an empty box.
///
/// @family box_union
/// @variant type=vec2i
@must_use public fn box_union_vec2i(a: Box_vec2i, b: Box_vec2i) -> Box_vec2i {
    let both = Box_vec2i(min(a.low, b.low), max(a.high, b.high));
    if box_is_empty_vec2i(a) {
        return b;
    }
    if box_is_empty_vec2i(b) {
        return a;
    }
    return both;
}

/// Returns whether `box` is empty: `low` is above `high` in some component.
///
/// @family box_is_empty
/// @variant type=vec2i
@must_use public fn box_is_empty_vec2i(box: Box_vec2i) -> bool {
    return any(box.low > box.high);
}

/// Returns whether `point` lies inside `box` or on its boundary. Returns
/// `false` for every point when the box is empty.
///
/// Use `box_point_side_vec2i` to tell a point on the boundary from one
/// strictly inside.
///
/// @family box_contains_point
/// @variant type=vec2i
@must_use public fn box_contains_point_vec2i(box: Box_vec2i, point: vec2i) -> bool {
    return all(box.low <= point) && all(point <= box.high);
}

/// Returns `-1` if `point` is strictly inside `box`, `0` if it is on the
/// boundary, or `1` if it is outside.
///
/// The result is exact.
///
/// An empty box gives `1` for every point. A box that is flat on some axis,
/// such as a box holding a single point, has no strict interior: every point
/// it contains gives `0`.
///
/// Use `box_point_side_vec2i(...) < 0i` to accept only points strictly
/// inside the box, excluding its boundary.
///
/// @family box_point_side
/// @variant type=vec2i
@must_use public fn box_point_side_vec2i(box: Box_vec2i, point: vec2i) -> i32 {
    let covered = box_contains_point_vec2i(box, point);
    let inside = all(box.low < point) && all(point < box.high);
    return select(1i, select(0i, -1i, inside), covered);
}

/// Returns whether boxes `a` and `b` share at least one point. Boxes that only
/// touch on their boundaries overlap. An empty box overlaps nothing.
///
/// @family box_overlaps
/// @variant type=vec2i
@must_use public fn box_overlaps_vec2i(a: Box_vec2i, b: Box_vec2i) -> bool {
    let touching = all(a.low <= b.high) && all(b.low <= a.high);
    return touching && !box_is_empty_vec2i(a) && !box_is_empty_vec2i(b);
}

/// Returns the box containing only the region shared by `a` and `b`.
/// Use it to limit a search box to the bounds of a scene, for example.
///
/// If the boxes share nothing or either is empty, the result is empty,
/// just as `box_overlaps_vec2i(a, b)` returns `false`.
///
/// The result includes the cells at both corners. If the boxes share only
/// one layer of cells, the result is one cell thick along that axis.
///
/// @family box_intersection
/// @variant type=vec2i
@must_use public fn box_intersection_vec2i(a: Box_vec2i, b: Box_vec2i) -> Box_vec2i {
    // If either input has `low > high` on an axis, these bounds keep
    // that axis empty.
    return Box_vec2i(max(a.low, b.low), min(a.high, b.high));
}

/// An axis-aligned box covering every point from `low` to `high`, inclusive.
/// The box is empty when `low` is above `high` in any component.
/// @family Box
/// @variant type=vec2u
public struct Box_vec2u {
    /// The corner with the smallest coordinates.
    low: vec2u,

    /// The corner with the largest coordinates.
    high: vec2u,
}

/// Returns an empty box to use as the starting point for building bounds.
/// Expanding it by a point gives a box containing only that point; uniting it
/// with another box gives that box unchanged.
///
/// Every component of `low` is the largest `u32`; every component
/// of `high` is the smallest.
///
/// @family box_empty
/// @variant type=vec2u
@must_use public fn box_empty_vec2u() -> Box_vec2u {
    return Box_vec2u(vec2u(4294967295u), vec2u(0u));
}

/// Returns the box containing only `point`.
///
/// @family box_from_point
/// @variant type=vec2u
@must_use public fn box_from_point_vec2u(point: vec2u) -> Box_vec2u {
    return Box_vec2u(point, point);
}

/// Returns the smallest box containing `box` and `point`. Expanding any empty
/// box gives the box containing only `point`.
///
/// @family box_expand
/// @variant type=vec2u
@must_use public fn box_expand_vec2u(box: Box_vec2u, point: vec2u) -> Box_vec2u {
    let empty = box_is_empty_vec2u(box);
    let low = select(min(box.low, point), point, empty);
    let high = select(max(box.high, point), point, empty);
    return Box_vec2u(low, high);
}

/// Returns the smallest box containing both `a` and `b`. Any empty box adds
/// nothing, and uniting two empty boxes gives an empty box.
///
/// @family box_union
/// @variant type=vec2u
@must_use public fn box_union_vec2u(a: Box_vec2u, b: Box_vec2u) -> Box_vec2u {
    let both = Box_vec2u(min(a.low, b.low), max(a.high, b.high));
    if box_is_empty_vec2u(a) {
        return b;
    }
    if box_is_empty_vec2u(b) {
        return a;
    }
    return both;
}

/// Returns whether `box` is empty: `low` is above `high` in some component.
///
/// @family box_is_empty
/// @variant type=vec2u
@must_use public fn box_is_empty_vec2u(box: Box_vec2u) -> bool {
    return any(box.low > box.high);
}

/// Returns whether `point` lies inside `box` or on its boundary. Returns
/// `false` for every point when the box is empty.
///
/// Use `box_point_side_vec2u` to tell a point on the boundary from one
/// strictly inside.
///
/// @family box_contains_point
/// @variant type=vec2u
@must_use public fn box_contains_point_vec2u(box: Box_vec2u, point: vec2u) -> bool {
    return all(box.low <= point) && all(point <= box.high);
}

/// Returns `-1` if `point` is strictly inside `box`, `0` if it is on the
/// boundary, or `1` if it is outside.
///
/// The result is exact.
///
/// An empty box gives `1` for every point. A box that is flat on some axis,
/// such as a box holding a single point, has no strict interior: every point
/// it contains gives `0`.
///
/// Use `box_point_side_vec2u(...) < 0i` to accept only points strictly
/// inside the box, excluding its boundary.
///
/// @family box_point_side
/// @variant type=vec2u
@must_use public fn box_point_side_vec2u(box: Box_vec2u, point: vec2u) -> i32 {
    let covered = box_contains_point_vec2u(box, point);
    let inside = all(box.low < point) && all(point < box.high);
    return select(1i, select(0i, -1i, inside), covered);
}

/// Returns whether boxes `a` and `b` share at least one point. Boxes that only
/// touch on their boundaries overlap. An empty box overlaps nothing.
///
/// @family box_overlaps
/// @variant type=vec2u
@must_use public fn box_overlaps_vec2u(a: Box_vec2u, b: Box_vec2u) -> bool {
    let touching = all(a.low <= b.high) && all(b.low <= a.high);
    return touching && !box_is_empty_vec2u(a) && !box_is_empty_vec2u(b);
}

/// Returns the box containing only the region shared by `a` and `b`.
/// Use it to limit a search box to the bounds of a scene, for example.
///
/// If the boxes share nothing or either is empty, the result is empty,
/// just as `box_overlaps_vec2u(a, b)` returns `false`.
///
/// The result includes the cells at both corners. If the boxes share only
/// one layer of cells, the result is one cell thick along that axis.
///
/// @family box_intersection
/// @variant type=vec2u
@must_use public fn box_intersection_vec2u(a: Box_vec2u, b: Box_vec2u) -> Box_vec2u {
    // If either input has `low > high` on an axis, these bounds keep
    // that axis empty.
    return Box_vec2u(max(a.low, b.low), min(a.high, b.high));
}

/// An axis-aligned box covering every point from `low` to `high`, inclusive.
/// The box is empty when `low` is above `high` in any component.
/// @family Box
/// @variant type=vec3f
public struct Box_vec3f {
    /// The corner with the smallest coordinates.
    low: vec3f,

    /// The corner with the largest coordinates.
    high: vec3f,
}

/// Returns an empty box to use as the starting point for building bounds.
/// Expanding it by a point gives a box containing only that point; uniting it
/// with another box gives that box unchanged.
///
/// Every component of `low` is the largest finite `f32`; every component of
/// `high` is the most negative finite `f32`.
///
/// @family box_empty
/// @variant type=vec3f
@must_use public fn box_empty_vec3f() -> Box_vec3f {
    return Box_vec3f(vec3f(bitcast<f32>(0x7f7fffffu)), vec3f(-bitcast<f32>(0x7f7fffffu)));
}

/// Returns the box containing only `point`.
///
/// @family box_from_point
/// @variant type=vec3f
@must_use public fn box_from_point_vec3f(point: vec3f) -> Box_vec3f {
    return Box_vec3f(point, point);
}

/// Returns the smallest box containing `box` and `point`. Expanding any empty
/// box gives the box containing only `point`.
///
/// @family box_expand
/// @variant type=vec3f
@must_use public fn box_expand_vec3f(box: Box_vec3f, point: vec3f) -> Box_vec3f {
    let empty = box_is_empty_vec3f(box);
    let low = select(min(box.low, point), point, empty);
    let high = select(max(box.high, point), point, empty);
    return Box_vec3f(low, high);
}

/// Returns the smallest box containing both `a` and `b`. Any empty box adds
/// nothing, and uniting two empty boxes gives an empty box.
///
/// @family box_union
/// @variant type=vec3f
@must_use public fn box_union_vec3f(a: Box_vec3f, b: Box_vec3f) -> Box_vec3f {
    let both = Box_vec3f(min(a.low, b.low), max(a.high, b.high));
    if box_is_empty_vec3f(a) {
        return b;
    }
    if box_is_empty_vec3f(b) {
        return a;
    }
    return both;
}

/// Returns whether `box` is empty: `low` is above `high` in some component.
///
/// @family box_is_empty
/// @variant type=vec3f
@must_use public fn box_is_empty_vec3f(box: Box_vec3f) -> bool {
    return any(box.low > box.high);
}

/// Returns whether `point` lies inside `box` or on its boundary. Returns
/// `false` for every point when the box is empty.
///
/// Use `box_point_side_vec3f` to tell a point on the boundary from one
/// strictly inside.
///
/// @family box_contains_point
/// @variant type=vec3f
@must_use public fn box_contains_point_vec3f(box: Box_vec3f, point: vec3f) -> bool {
    return all(box.low <= point) && all(point <= box.high);
}

/// Returns `-1` if `point` is strictly inside `box`, `0` if it is on the
/// boundary, or `1` if it is outside.
///
/// The result is exact: coordinates are compared directly, without
/// rounding.
///
/// An empty box gives `1` for every point. A box that is flat on some axis,
/// such as a box holding a single point, has no strict interior: every point
/// it contains gives `0`.
///
/// Use `box_point_side_vec3f(...) < 0i` to accept only points strictly
/// inside the box, excluding its boundary.
///
/// @family box_point_side
/// @variant type=vec3f
@must_use public fn box_point_side_vec3f(box: Box_vec3f, point: vec3f) -> i32 {
    let covered = box_contains_point_vec3f(box, point);
    let inside = all(box.low < point) && all(point < box.high);
    return select(1i, select(0i, -1i, inside), covered);
}

/// Returns whether boxes `a` and `b` share at least one point. Boxes that only
/// touch on their boundaries overlap. An empty box overlaps nothing.
///
/// @family box_overlaps
/// @variant type=vec3f
@must_use public fn box_overlaps_vec3f(a: Box_vec3f, b: Box_vec3f) -> bool {
    let touching = all(a.low <= b.high) && all(b.low <= a.high);
    return touching && !box_is_empty_vec3f(a) && !box_is_empty_vec3f(b);
}

/// Returns the box containing only the region shared by `a` and `b`.
/// Use it to limit a search box to the bounds of a scene, for example.
///
/// If the boxes share nothing or either is empty, the result is empty,
/// just as `box_overlaps_vec3f(a, b)` returns `false`.
///
/// Boxes that only touch return their shared boundary as a non-empty box.
/// To check for overlap with positive size along every axis, use
/// `all(max(a.low, b.low) < min(a.high, b.high))` instead.
///
/// @family box_intersection
/// @variant type=vec3f
@must_use public fn box_intersection_vec3f(a: Box_vec3f, b: Box_vec3f) -> Box_vec3f {
    // If either input has `low > high` on an axis, these bounds keep
    // that axis empty.
    return Box_vec3f(max(a.low, b.low), min(a.high, b.high));
}

/// Returns the midpoint between the `low` and `high` corners of `box`.
///
/// The coordinates are rounded to `f32` precision.
///
/// Requires a non-empty box.
///
/// @family box_centre
/// @variant type=vec3f
@must_use public fn box_centre_vec3f(box: Box_vec3f) -> vec3f {
    return (box.low + box.high) * 0.5;
}

/// Returns the distance from the centre of `box` to each side along each
/// axis, also called its half-extents.
///
/// Rounding to `f32` means that rebuilding the box with
/// `box_from_centre_half_extents_vec3f` may not preserve its corners.
/// To keep every original point inside, use `box_pad_vec3f` on the
/// rebuilt box with a margin large enough to cover the rounding error.
///
/// Requires a non-empty box.
///
/// @family box_half_extents
/// @variant type=vec3f
@must_use public fn box_half_extents_vec3f(box: Box_vec3f) -> vec3f {
    return (box.high - box.low) * 0.5;
}

/// Returns a box centred at `centre`, with `half_extents` giving the
/// distance to each side along each axis. Its corners are
/// `centre - half_extents` and `centre + half_extents`.
///
/// A zero half-extent makes the box flat along that axis, but not empty.
/// Use `box_empty_vec3f` for a box containing no points.
///
/// The corners are rounded to `f32` precision.
///
/// Requires every component of `half_extents` to be nonnegative.
///
/// @family box_from_centre_half_extents
/// @variant type=vec3f
@must_use
public fn box_from_centre_half_extents_vec3f(centre: vec3f, half_extents: vec3f) -> Box_vec3f {
    return Box_vec3f(centre - half_extents, centre + half_extents);
}

/// Returns a box with corners `low - margin` and `high + margin`, moving
/// both sides on each axis by that axis's component of `margin`.
///
/// Positive margins expand the box. Negative margins shrink it and can make
/// it empty. An empty input stays empty for any margin.
///
/// The corner coordinates are rounded to `f32` precision, so a very small
/// margin may leave a coordinate unchanged.
///
/// @family box_pad
/// @variant type=vec3f
@must_use public fn box_pad_vec3f(box: Box_vec3f, margin: vec3f) -> Box_vec3f {
    if box_is_empty_vec3f(box) {
        return box;
    }
    return Box_vec3f(box.low - margin, box.high + margin);
}

/// Returns `box` expanded outward by `ulps` floating-point steps on every
/// side. Use this to include points that rounding may have left just outside
/// a computed box.
///
/// A ULP (unit in the last place) is the gap between neighbouring `f32`
/// values. Each coordinate of `low` steps down and each coordinate of `high`
/// steps up, following `ulp_step_vec3f` in `nibe_gpu::bits::float::ulp`.
/// The distance of each step depends on the coordinate's magnitude and can
/// change as it crosses a power of two.
///
/// Steps visit only normal values and zero; subnormals count as zero.
/// For positive `ulps`, a side at zero moves outward to at least `2^-126`
/// in magnitude. Padded coordinates are normal or zero, giving the same
/// numerical bounds on devices that replace subnormals with zero.
///
/// `ulps` of `0` returns `box` unchanged, except that subnormal coordinates
/// become zero. An empty input is returned unchanged for any `ulps`.
///
/// Choose `ulps` to cover the rounding error in the calculation that produced
/// the box; this function does not estimate that error. Use `box_pad_vec3f`
/// to expand by a distance instead.
///
/// A ULP count only covers error that is small relative to the coordinate
/// itself. When the terms that produced a coordinate nearly cancel, as in
/// `box_transform_vec3f` with a large translation, the error scales
/// with those terms and can far exceed a few ULPs of the result. Pad by a
/// distance with `box_pad_vec3f` in that case.
///
/// Requires every padded coordinate to remain finite: no side may move
/// beyond the largest finite `f32` in either direction.
///
/// @family box_pad_ulp
/// @variant type=vec3f
@must_use public fn box_pad_ulp_vec3f(box: Box_vec3f, ulps: u32) -> Box_vec3f {
    if box_is_empty_vec3f(box) {
        return box;
    }
    let steps = vec3i(i32(ulps));
    return Box_vec3f(ulp_step_vec3f(box.low, -steps), ulp_step_vec3f(box.high, steps));
}

/// Returns the bounds of `box` after applying `linear * point + translation`
/// to its points. The result stays aligned with the coordinate axes, even
/// when the transformed box is tilted.
///
/// `linear` rotates, scales or shears (slants) the box; `translation` then
/// moves it. To bound a rotated box, pass
/// `box_from_centre_half_extents_vec3f(vec3f(0.0), half_extents)`, its
/// rotation matrix as `linear`, and its centre as `translation`.
///
/// An empty input returns an empty box.
///
/// The bounds are exact when every entry of `linear` is `0`, `1` or `-1`,
/// each row has at most one nonzero entry, and adding `translation` is exact.
/// This includes leaving the box unchanged, moving it, and swapping or
/// mirroring axes, provided the translation introduces no rounding.
///
/// Otherwise, the bounds are the smallest enclosing box apart from rounding
/// error. Rounding can leave some transformed points just outside the result.
/// To include them all, use `box_pad_vec3f` with a margin large enough
/// to cover that error.
///
/// @family box_transform
/// @variant type=vec3f
@must_use
public fn box_transform_vec3f(box: Box_vec3f, linear: mat3x3f, translation: vec3f) -> Box_vec3f {
    // Use zero corners to avoid calculations with an empty box's extreme
    // bounds. Return an empty box after the calculations.
    let empty = box_is_empty_vec3f(box);
    let low = select(box.low, vec3f(0.0), empty);
    let high = select(box.high, vec3f(0.0), empty);

    // For each input axis, multiply both endpoints by its matrix column.
    // Add the smaller product on each output axis to the lower bound, and
    // the larger to the upper bound.
    var new_low = translation;
    var new_high = translation;
    let from_low_x = linear[0] * low.x;
    let from_high_x = linear[0] * high.x;
    new_low += min(from_low_x, from_high_x);
    new_high += max(from_low_x, from_high_x);
    let from_low_y = linear[1] * low.y;
    let from_high_y = linear[1] * high.y;
    new_low += min(from_low_y, from_high_y);
    new_high += max(from_low_y, from_high_y);
    let from_low_z = linear[2] * low.z;
    let from_high_z = linear[2] * high.z;
    new_low += min(from_low_z, from_high_z);
    new_high += max(from_low_z, from_high_z);

    if empty {
        return box_empty_vec3f();
    }
    return Box_vec3f(new_low, new_high);
}

/// Returns the squared distance from `point` to the nearest point of `box`:
/// zero for a point inside it.
///
/// The result is accurate to a few [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place).
///
/// Requires a non-empty box.
///
/// @family box_distance_squared
/// @variant type=vec3f
@must_use public fn box_distance_squared_vec3f(box: Box_vec3f, point: vec3f) -> f32 {
    let gap = max(max(box.low - point, point - box.high), vec3f(0.0));
    return dot(gap, gap);
}

/// Returns the interval of `t`, as `vec2f(t_enter, t_exit)`, for which the ray
/// `origin + t * direction` is inside `box`, limited to `t_min` to `t_max`.
///
/// The ray hits the box when `t_enter <= t_exit`:
///
/// - When the ray's point at `t_min` is inside the box, `t_enter` is `t_min`.
/// - Every miss, including against an empty box, returns `vec2f(1.0, 0.0)`.
/// - A zero direction component makes the ray parallel to that axis: it misses
///   unless `origin` lies within the box on it.
/// - `t_enter` and `t_exit` are accurate to a few ULP, so a ray that grazes an
///   edge or corner may hit or miss.
/// - If `t_min` is above `t_max`, the ray misses.
///
/// @family box_ray_interval
/// @variant type=vec3f
@must_use
public fn box_ray_interval_vec3f(
    box: Box_vec3f,
    origin: vec3f,
    direction: vec3f,
    t_min: f32,
    t_max: f32,
) -> vec2f {
    // Use a box at the origin when `box` is empty, so its corners can't
    // overflow; the result is a miss either way.
    let empty = box_is_empty_vec3f(box);
    let low = select(box.low, origin, empty);
    let high = select(box.high, origin, empty);

    // Divide by one on axes the ray runs parallel to; those axes only limit
    // the ray through the inside test below.
    let parallel = abs(direction) < vec3f(5.421011e-20);
    let divisor = select(direction, vec3f(1.0), parallel);
    let t_low = (low - origin) / divisor;
    let t_high = (high - origin) / divisor;
    let near = select(min(t_low, t_high), vec3f(t_min), parallel);
    let far = select(max(t_low, t_high), vec3f(t_max), parallel);

    // The ray is inside the box where it is inside every slab.
    let t_enter = max(t_min, max(max(near.x, near.y), near.z));
    let t_exit = min(t_max, min(min(far.x, far.y), far.z));
    let outside_parallel = any(parallel & ((origin < low) | (origin > high)));
    let hit = t_enter <= t_exit && !empty && !outside_parallel;
    return select(vec2f(1.0, 0.0), vec2f(t_enter, t_exit), hit);
}

/// An axis-aligned box covering every point from `low` to `high`, inclusive.
/// The box is empty when `low` is above `high` in any component.
/// @family Box
/// @variant type=vec3i
public struct Box_vec3i {
    /// The corner with the smallest coordinates.
    low: vec3i,

    /// The corner with the largest coordinates.
    high: vec3i,
}

/// Returns an empty box to use as the starting point for building bounds.
/// Expanding it by a point gives a box containing only that point; uniting it
/// with another box gives that box unchanged.
///
/// Every component of `low` is the largest `i32`; every component
/// of `high` is the smallest.
///
/// @family box_empty
/// @variant type=vec3i
@must_use public fn box_empty_vec3i() -> Box_vec3i {
    return Box_vec3i(vec3i(2147483647i), vec3i((-2147483647i - 1i)));
}

/// Returns the box containing only `point`.
///
/// @family box_from_point
/// @variant type=vec3i
@must_use public fn box_from_point_vec3i(point: vec3i) -> Box_vec3i {
    return Box_vec3i(point, point);
}

/// Returns the smallest box containing `box` and `point`. Expanding any empty
/// box gives the box containing only `point`.
///
/// @family box_expand
/// @variant type=vec3i
@must_use public fn box_expand_vec3i(box: Box_vec3i, point: vec3i) -> Box_vec3i {
    let empty = box_is_empty_vec3i(box);
    let low = select(min(box.low, point), point, empty);
    let high = select(max(box.high, point), point, empty);
    return Box_vec3i(low, high);
}

/// Returns the smallest box containing both `a` and `b`. Any empty box adds
/// nothing, and uniting two empty boxes gives an empty box.
///
/// @family box_union
/// @variant type=vec3i
@must_use public fn box_union_vec3i(a: Box_vec3i, b: Box_vec3i) -> Box_vec3i {
    let both = Box_vec3i(min(a.low, b.low), max(a.high, b.high));
    if box_is_empty_vec3i(a) {
        return b;
    }
    if box_is_empty_vec3i(b) {
        return a;
    }
    return both;
}

/// Returns whether `box` is empty: `low` is above `high` in some component.
///
/// @family box_is_empty
/// @variant type=vec3i
@must_use public fn box_is_empty_vec3i(box: Box_vec3i) -> bool {
    return any(box.low > box.high);
}

/// Returns whether `point` lies inside `box` or on its boundary. Returns
/// `false` for every point when the box is empty.
///
/// Use `box_point_side_vec3i` to tell a point on the boundary from one
/// strictly inside.
///
/// @family box_contains_point
/// @variant type=vec3i
@must_use public fn box_contains_point_vec3i(box: Box_vec3i, point: vec3i) -> bool {
    return all(box.low <= point) && all(point <= box.high);
}

/// Returns `-1` if `point` is strictly inside `box`, `0` if it is on the
/// boundary, or `1` if it is outside.
///
/// The result is exact.
///
/// An empty box gives `1` for every point. A box that is flat on some axis,
/// such as a box holding a single point, has no strict interior: every point
/// it contains gives `0`.
///
/// Use `box_point_side_vec3i(...) < 0i` to accept only points strictly
/// inside the box, excluding its boundary.
///
/// @family box_point_side
/// @variant type=vec3i
@must_use public fn box_point_side_vec3i(box: Box_vec3i, point: vec3i) -> i32 {
    let covered = box_contains_point_vec3i(box, point);
    let inside = all(box.low < point) && all(point < box.high);
    return select(1i, select(0i, -1i, inside), covered);
}

/// Returns whether boxes `a` and `b` share at least one point. Boxes that only
/// touch on their boundaries overlap. An empty box overlaps nothing.
///
/// @family box_overlaps
/// @variant type=vec3i
@must_use public fn box_overlaps_vec3i(a: Box_vec3i, b: Box_vec3i) -> bool {
    let touching = all(a.low <= b.high) && all(b.low <= a.high);
    return touching && !box_is_empty_vec3i(a) && !box_is_empty_vec3i(b);
}

/// Returns the box containing only the region shared by `a` and `b`.
/// Use it to limit a search box to the bounds of a scene, for example.
///
/// If the boxes share nothing or either is empty, the result is empty,
/// just as `box_overlaps_vec3i(a, b)` returns `false`.
///
/// The result includes the cells at both corners. If the boxes share only
/// one layer of cells, the result is one cell thick along that axis.
///
/// @family box_intersection
/// @variant type=vec3i
@must_use public fn box_intersection_vec3i(a: Box_vec3i, b: Box_vec3i) -> Box_vec3i {
    // If either input has `low > high` on an axis, these bounds keep
    // that axis empty.
    return Box_vec3i(max(a.low, b.low), min(a.high, b.high));
}

/// An axis-aligned box covering every point from `low` to `high`, inclusive.
/// The box is empty when `low` is above `high` in any component.
/// @family Box
/// @variant type=vec3u
public struct Box_vec3u {
    /// The corner with the smallest coordinates.
    low: vec3u,

    /// The corner with the largest coordinates.
    high: vec3u,
}

/// Returns an empty box to use as the starting point for building bounds.
/// Expanding it by a point gives a box containing only that point; uniting it
/// with another box gives that box unchanged.
///
/// Every component of `low` is the largest `u32`; every component
/// of `high` is the smallest.
///
/// @family box_empty
/// @variant type=vec3u
@must_use public fn box_empty_vec3u() -> Box_vec3u {
    return Box_vec3u(vec3u(4294967295u), vec3u(0u));
}

/// Returns the box containing only `point`.
///
/// @family box_from_point
/// @variant type=vec3u
@must_use public fn box_from_point_vec3u(point: vec3u) -> Box_vec3u {
    return Box_vec3u(point, point);
}

/// Returns the smallest box containing `box` and `point`. Expanding any empty
/// box gives the box containing only `point`.
///
/// @family box_expand
/// @variant type=vec3u
@must_use public fn box_expand_vec3u(box: Box_vec3u, point: vec3u) -> Box_vec3u {
    let empty = box_is_empty_vec3u(box);
    let low = select(min(box.low, point), point, empty);
    let high = select(max(box.high, point), point, empty);
    return Box_vec3u(low, high);
}

/// Returns the smallest box containing both `a` and `b`. Any empty box adds
/// nothing, and uniting two empty boxes gives an empty box.
///
/// @family box_union
/// @variant type=vec3u
@must_use public fn box_union_vec3u(a: Box_vec3u, b: Box_vec3u) -> Box_vec3u {
    let both = Box_vec3u(min(a.low, b.low), max(a.high, b.high));
    if box_is_empty_vec3u(a) {
        return b;
    }
    if box_is_empty_vec3u(b) {
        return a;
    }
    return both;
}

/// Returns whether `box` is empty: `low` is above `high` in some component.
///
/// @family box_is_empty
/// @variant type=vec3u
@must_use public fn box_is_empty_vec3u(box: Box_vec3u) -> bool {
    return any(box.low > box.high);
}

/// Returns whether `point` lies inside `box` or on its boundary. Returns
/// `false` for every point when the box is empty.
///
/// Use `box_point_side_vec3u` to tell a point on the boundary from one
/// strictly inside.
///
/// @family box_contains_point
/// @variant type=vec3u
@must_use public fn box_contains_point_vec3u(box: Box_vec3u, point: vec3u) -> bool {
    return all(box.low <= point) && all(point <= box.high);
}

/// Returns `-1` if `point` is strictly inside `box`, `0` if it is on the
/// boundary, or `1` if it is outside.
///
/// The result is exact.
///
/// An empty box gives `1` for every point. A box that is flat on some axis,
/// such as a box holding a single point, has no strict interior: every point
/// it contains gives `0`.
///
/// Use `box_point_side_vec3u(...) < 0i` to accept only points strictly
/// inside the box, excluding its boundary.
///
/// @family box_point_side
/// @variant type=vec3u
@must_use public fn box_point_side_vec3u(box: Box_vec3u, point: vec3u) -> i32 {
    let covered = box_contains_point_vec3u(box, point);
    let inside = all(box.low < point) && all(point < box.high);
    return select(1i, select(0i, -1i, inside), covered);
}

/// Returns whether boxes `a` and `b` share at least one point. Boxes that only
/// touch on their boundaries overlap. An empty box overlaps nothing.
///
/// @family box_overlaps
/// @variant type=vec3u
@must_use public fn box_overlaps_vec3u(a: Box_vec3u, b: Box_vec3u) -> bool {
    let touching = all(a.low <= b.high) && all(b.low <= a.high);
    return touching && !box_is_empty_vec3u(a) && !box_is_empty_vec3u(b);
}

/// Returns the box containing only the region shared by `a` and `b`.
/// Use it to limit a search box to the bounds of a scene, for example.
///
/// If the boxes share nothing or either is empty, the result is empty,
/// just as `box_overlaps_vec3u(a, b)` returns `false`.
///
/// The result includes the cells at both corners. If the boxes share only
/// one layer of cells, the result is one cell thick along that axis.
///
/// @family box_intersection
/// @variant type=vec3u
@must_use public fn box_intersection_vec3u(a: Box_vec3u, b: Box_vec3u) -> Box_vec3u {
    // If either input has `low > high` on an axis, these bounds keep
    // that axis empty.
    return Box_vec3u(max(a.low, b.low), min(a.high, b.high));
}
