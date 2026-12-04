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
//! by `nibe_gpu::spatial::grid`. Every test on integer boxes is exact. The distance and ray functions are for
//! `f32` boxes only.
//!
//! `box_contains_point` and `box_overlaps` count the boundary as part of the
//! box. `box_point_side` tells points inside, on the boundary, and outside
//! apart. To test a circle or sphere against a box, use `circle_overlaps_box`
//! from `nibe_gpu::geom::circle`.

// Provenance: original Nibe code. The ray test is the standard slab method.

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
