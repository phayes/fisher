// Generated from src/shaders/geom/aabb.wesl.j2. Do not edit.
//! Axis-aligned bounding boxes in 2D and 3D: build them, combine them, and
//! test points, other boxes, and rays against them.
//!
//! A box holds the corners `low` and `high` and covers every point with
//! `low <= point <= high` in every component, including its boundary. Build
//! one by starting from `aabb_empty` and adding points with `aabb_expand` or
//! boxes with `aabb_union`:
//!
//! ```wesl
//! import fisher::geom::aabb::{aabb_empty_vec3f, aabb_expand_vec3f, aabb_ray_interval_vec3f};
//!
//! var bounds = aabb_empty_vec3f();
//! bounds = aabb_expand_vec3f(bounds, a);
//! bounds = aabb_expand_vec3f(bounds, b);
//!
//! // The part of the ray, from t = 0 to t = 100, that lies inside the box.
//! let span = aabb_ray_interval_vec3f(bounds, origin, direction, 0.0, 100.0);
//! let hit = span.x <= span.y;
//! ```
//!
//! An empty box has `low` above `high`. `aabb_empty` uses the largest finite
//! `f32` magnitudes, so building and combining boxes needs no special cases.
//!
//! NaNs and infinities are outside the supported input domain of every function.

// Provenance: original Fisher code. The ray test is the standard slab method.

/// An axis-aligned box covering every point from `low` to `high`, inclusive.
/// The box is empty when `low` is above `high` in any component.
/// @family Aabb
/// @variant type=vec2f
public struct Aabb_vec2f {
    /// The corner with the smallest coordinates.
    low: vec2f,

    /// The corner with the largest coordinates.
    high: vec2f,
}

/// Returns an empty box: expanding it by a point or uniting it with a box
/// gives exactly that point or box.
///
/// Its `low` is the largest finite `f32` and its `high` the most negative.
///
/// @family aabb_empty
/// @variant type=vec2f
@must_use public fn aabb_empty_vec2f() -> Aabb_vec2f {
    // Built from its bits: `wesl` reprints the literal `3.4028235e38` in a form
    // that Tint rejects as out of range.
    let largest = bitcast<f32>(0x7f7fffffu);
    return Aabb_vec2f(vec2f(largest), vec2f(-largest));
}

/// Returns the box containing only `point`.
///
/// @family aabb_from_point
/// @variant type=vec2f
@must_use public fn aabb_from_point_vec2f(point: vec2f) -> Aabb_vec2f {
    return Aabb_vec2f(point, point);
}

/// Returns the smallest box containing `box` and `point`. Expanding any empty
/// box gives the box containing only `point`.
///
/// @family aabb_expand
/// @variant type=vec2f
@must_use public fn aabb_expand_vec2f(box: Aabb_vec2f, point: vec2f) -> Aabb_vec2f {
    let empty = aabb_is_empty_vec2f(box);
    let low = select(min(box.low, point), point, empty);
    let high = select(max(box.high, point), point, empty);
    return Aabb_vec2f(low, high);
}

/// Returns the smallest box containing both `a` and `b`. Any empty box adds
/// nothing, and uniting two empty boxes gives an empty box.
///
/// @family aabb_union
/// @variant type=vec2f
@must_use public fn aabb_union_vec2f(a: Aabb_vec2f, b: Aabb_vec2f) -> Aabb_vec2f {
    let both = Aabb_vec2f(min(a.low, b.low), max(a.high, b.high));
    if aabb_is_empty_vec2f(a) {
        return b;
    }
    if aabb_is_empty_vec2f(b) {
        return a;
    }
    return both;
}

/// Returns whether `box` is empty: `low` is above `high` in some component.
///
/// @family aabb_is_empty
/// @variant type=vec2f
@must_use public fn aabb_is_empty_vec2f(box: Aabb_vec2f) -> bool {
    return any(box.low > box.high);
}

/// Returns whether `point` is in `box`, including on its boundary. An empty
/// box contains no points.
///
/// @family aabb_contains_point
/// @variant type=vec2f
@must_use public fn aabb_contains_point_vec2f(box: Aabb_vec2f, point: vec2f) -> bool {
    return all(box.low <= point) && all(point <= box.high);
}

/// Returns whether boxes `a` and `b` share at least one point. Boxes that only
/// touch on their boundaries overlap. An empty box overlaps nothing.
///
/// @family aabb_overlaps
/// @variant type=vec2f
@must_use public fn aabb_overlaps_vec2f(a: Aabb_vec2f, b: Aabb_vec2f) -> bool {
    let touching = all(a.low <= b.high) && all(b.low <= a.high);
    return touching && !aabb_is_empty_vec2f(a) && !aabb_is_empty_vec2f(b);
}

/// Returns the squared distance from `point` to the nearest point of `box`:
/// zero for a point inside it.
///
/// The result is accurate to a few ULP. It can be zero for a point outside the
/// box by less than about 2^-63, where squares underflow; use
/// `aabb_contains_point` to test containment exactly.
///
/// Requires a non-empty box, and every `box.low - point`, `point - box.high`,
/// and the result to be finite.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder the sum
/// of squares, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family aabb_distance_squared
/// @variant type=vec2f
@must_use public fn aabb_distance_squared_vec2f(box: Aabb_vec2f, point: vec2f) -> f32 {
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
/// - A direction component below 2^-64 in magnitude counts as zero: the ray is
///   parallel to that axis and misses unless `origin` lies within the box on it.
/// - `t_enter` and `t_exit` are accurate to a few ULP, so a ray that grazes an
///   edge or corner may hit or miss.
/// - Values below 2^-126 in magnitude may be flushed to zero. A face closer to
///   `origin` than 2^-126 along its axis may be treated as passing through
///   `origin`, and a face's `t` below 2^-126 in magnitude may be treated as
///   `0`. Either can turn a hit into a miss, or a miss into a hit, when
///   `t_min` or `t_max` is that close to the face's `t`.
///
/// Requires:
///
/// - Direction components at most 2^126 in magnitude.
/// - For a non-empty box, every component of `box.low - origin` and
///   `box.high - origin` at most 2^62 in magnitude.
/// - Finite `t_min` and `t_max`. If `t_min` is above `t_max`, the ray misses.
///
/// Known issue: on Metal through wgpu, fast math may compute the divisions as
/// reciprocal multiplies, changing the last bits of `t_enter` and `t_exit`.
/// See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family aabb_ray_interval
/// @variant type=vec2f
@must_use
public fn aabb_ray_interval_vec2f(
    box: Aabb_vec2f,
    origin: vec2f,
    direction: vec2f,
    t_min: f32,
    t_max: f32,
) -> vec2f {
    // Use a box at the origin when `box` is empty, so its corners can't
    // overflow; the result is a miss either way.
    let empty = aabb_is_empty_vec2f(box);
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
/// @family Aabb
/// @variant type=vec3f
public struct Aabb_vec3f {
    /// The corner with the smallest coordinates.
    low: vec3f,

    /// The corner with the largest coordinates.
    high: vec3f,
}

/// Returns an empty box: expanding it by a point or uniting it with a box
/// gives exactly that point or box.
///
/// Its `low` is the largest finite `f32` and its `high` the most negative.
///
/// @family aabb_empty
/// @variant type=vec3f
@must_use public fn aabb_empty_vec3f() -> Aabb_vec3f {
    // Built from its bits: `wesl` reprints the literal `3.4028235e38` in a form
    // that Tint rejects as out of range.
    let largest = bitcast<f32>(0x7f7fffffu);
    return Aabb_vec3f(vec3f(largest), vec3f(-largest));
}

/// Returns the box containing only `point`.
///
/// @family aabb_from_point
/// @variant type=vec3f
@must_use public fn aabb_from_point_vec3f(point: vec3f) -> Aabb_vec3f {
    return Aabb_vec3f(point, point);
}

/// Returns the smallest box containing `box` and `point`. Expanding any empty
/// box gives the box containing only `point`.
///
/// @family aabb_expand
/// @variant type=vec3f
@must_use public fn aabb_expand_vec3f(box: Aabb_vec3f, point: vec3f) -> Aabb_vec3f {
    let empty = aabb_is_empty_vec3f(box);
    let low = select(min(box.low, point), point, empty);
    let high = select(max(box.high, point), point, empty);
    return Aabb_vec3f(low, high);
}

/// Returns the smallest box containing both `a` and `b`. Any empty box adds
/// nothing, and uniting two empty boxes gives an empty box.
///
/// @family aabb_union
/// @variant type=vec3f
@must_use public fn aabb_union_vec3f(a: Aabb_vec3f, b: Aabb_vec3f) -> Aabb_vec3f {
    let both = Aabb_vec3f(min(a.low, b.low), max(a.high, b.high));
    if aabb_is_empty_vec3f(a) {
        return b;
    }
    if aabb_is_empty_vec3f(b) {
        return a;
    }
    return both;
}

/// Returns whether `box` is empty: `low` is above `high` in some component.
///
/// @family aabb_is_empty
/// @variant type=vec3f
@must_use public fn aabb_is_empty_vec3f(box: Aabb_vec3f) -> bool {
    return any(box.low > box.high);
}

/// Returns whether `point` is in `box`, including on its boundary. An empty
/// box contains no points.
///
/// @family aabb_contains_point
/// @variant type=vec3f
@must_use public fn aabb_contains_point_vec3f(box: Aabb_vec3f, point: vec3f) -> bool {
    return all(box.low <= point) && all(point <= box.high);
}

/// Returns whether boxes `a` and `b` share at least one point. Boxes that only
/// touch on their boundaries overlap. An empty box overlaps nothing.
///
/// @family aabb_overlaps
/// @variant type=vec3f
@must_use public fn aabb_overlaps_vec3f(a: Aabb_vec3f, b: Aabb_vec3f) -> bool {
    let touching = all(a.low <= b.high) && all(b.low <= a.high);
    return touching && !aabb_is_empty_vec3f(a) && !aabb_is_empty_vec3f(b);
}

/// Returns the squared distance from `point` to the nearest point of `box`:
/// zero for a point inside it.
///
/// The result is accurate to a few ULP. It can be zero for a point outside the
/// box by less than about 2^-63, where squares underflow; use
/// `aabb_contains_point` to test containment exactly.
///
/// Requires a non-empty box, and every `box.low - point`, `point - box.high`,
/// and the result to be finite.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder the sum
/// of squares, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family aabb_distance_squared
/// @variant type=vec3f
@must_use public fn aabb_distance_squared_vec3f(box: Aabb_vec3f, point: vec3f) -> f32 {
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
/// - A direction component below 2^-64 in magnitude counts as zero: the ray is
///   parallel to that axis and misses unless `origin` lies within the box on it.
/// - `t_enter` and `t_exit` are accurate to a few ULP, so a ray that grazes an
///   edge or corner may hit or miss.
/// - Values below 2^-126 in magnitude may be flushed to zero. A face closer to
///   `origin` than 2^-126 along its axis may be treated as passing through
///   `origin`, and a face's `t` below 2^-126 in magnitude may be treated as
///   `0`. Either can turn a hit into a miss, or a miss into a hit, when
///   `t_min` or `t_max` is that close to the face's `t`.
///
/// Requires:
///
/// - Direction components at most 2^126 in magnitude.
/// - For a non-empty box, every component of `box.low - origin` and
///   `box.high - origin` at most 2^62 in magnitude.
/// - Finite `t_min` and `t_max`. If `t_min` is above `t_max`, the ray misses.
///
/// Known issue: on Metal through wgpu, fast math may compute the divisions as
/// reciprocal multiplies, changing the last bits of `t_enter` and `t_exit`.
/// See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family aabb_ray_interval
/// @variant type=vec3f
@must_use
public fn aabb_ray_interval_vec3f(
    box: Aabb_vec3f,
    origin: vec3f,
    direction: vec3f,
    t_min: f32,
    t_max: f32,
) -> vec2f {
    // Use a box at the origin when `box` is empty, so its corners can't
    // overflow; the result is a miss either way.
    let empty = aabb_is_empty_vec3f(box);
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
