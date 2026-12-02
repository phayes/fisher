// Generated from src/shaders/rand/sample.wesl.j2. Do not edit.
//! Map uniform random numbers in [0, 1) to points on shapes and to choices.
//!
//! - `triangle_weights`, `triangle_point`: a point spread evenly over a triangle.
//! - `disk_point`: a point spread evenly over the unit disk.
//! - `sphere_direction`: a direction spread evenly over the unit sphere.
//! - `stratified`: a value inside one of `count` equal slices of [0, 1), for
//!   evenly spaced values with jitter.
//! - `categorical`: a category chosen by weight, from one draw.
//! - `categorical_conditional`: the first category that accepts its own draw.
//!
//! Each function takes its random inputs as `f32` values, so any source works: a
//! `Pcg32` from `nibe::rand::pcg`, hashes through `nibe::hash::float::hash_to_unit`,
//! or a low-discrepancy sequence from `nibe::rand::sequence`. For evenly spread
//! directions without random inputs, use `fibonacci_sphere_vec3f` in
//! `nibe::rand::sequence`.
//!
//! Directions use `+z` as the polar axis, so they drop straight into a frame from
//! `orthonormal_basis` in `nibe::trans::frame`, which puts its normal on `+z`.
//!
//! To choose among categories:
//!
//! - Use `categorical` when you know each category's relative weight. It needs one
//!   draw.
//! - Use `categorical_conditional` when each category has its own chance of being
//!   taken once the earlier ones were passed over, and its own draw. Each draw can
//!   then come from a different source, such as one shared by neighbours to make
//!   clusters.
//!
//! This example places a point on a triangle with draws from a generator, then
//! nudges it in a random direction chosen by a hash of the index and seed:
//!
//! ```wesl
//! import nibe::hash::float::{hash_to_unit_f32, hash_to_unit_vec2f};
//! import nibe::hash::integer::pcg3d_vec3u;
//! import nibe::rand::pcg::{pcg32_from_seed, pcg32_next_f32};
//! import nibe::rand::sample::{sphere_direction_vec3f, triangle_point_vec3f};
//!
//! fn scatter(index: u32, seed: u32, a: vec3f, b: vec3f, c: vec3f) -> vec3f {
//!     var rng = pcg32_from_seed(vec2u(seed, index));
//!     let u = vec2f(pcg32_next_f32(&rng), pcg32_next_f32(&rng));
//!     let point = triangle_point_vec3f(u, a, b, c);
//!
//!     let bits = pcg3d_vec3u(vec3u(index, seed, 0u));
//!     let direction = sphere_direction_vec3f(hash_to_unit_vec2f(bits.xy));
//!     return point + 0.1 * hash_to_unit_f32(bits.z) * direction;
//! }
//! ```

import nibe::geom::barycentric::{barycentric_interpolate_vec2f, barycentric_interpolate_vec3f};
import nibe::math::consts::pi;

// The largest `f32` below pi, about 3.14159250 (bits `0x40490fda`). Scaling by
// this value keeps angles in [-pi, pi], where WGSL bounds `cos` and `sin` error.
const below_pi: f32 = 3.1415925025939941;

// The largest `f32` below one.
const below_one: f32 = 0.99999994;

/// Returns barycentric weights `(wa, wb, wc)` of a point spread evenly over a
/// triangle, chosen by `u`.
///
/// Pass `u` with both components in [0, 1]. The map is Heitz's
/// [low-distortion map](https://core.ac.uk/download/222881599.pdf), which keeps evenly
/// spread or stratified inputs, such as `r2_vec2f`, evenly spread:
///
/// - When `u.x < u.y`: `wa = u.x / 2` and `wb = u.y - wa`.
/// - Otherwise: `wb = u.y / 2` and `wa = u.x - wb`.
/// - In both cases, `wc = 1 - max(u.x, u.y)`. In exact arithmetic this equals
///   `1 - wa - wb`.
///
/// Results:
///
/// - Each weight is in [0, 1], and the three sum to 1 up to rounding.
/// - The corners of the input square map to `(1, 0)` → `a`, `(0, 1)` → `b`,
///   `(0, 0)` → `c`, and `(1, 1)` → the midpoint of edge `ab`.
/// - Inputs on the diagonal `u.x = u.y` map to the line from `c` to that
///   midpoint.
///
/// To get a point, pass the weights to `barycentric_interpolate` in
/// `nibe::geom::barycentric`, or call `triangle_point`.
///
/// @family triangle_weights
/// @variant type=vec3f
@must_use public fn triangle_weights_vec3f(u: vec2f) -> vec3f {
    // Halve the smaller input and subtract it from the larger. Multiplying by
    // 0.5 is exact, where WGSL lets division round.
    var wa: f32;
    var wb: f32;
    if u.x < u.y {
        wa = u.x * 0.5;
        wb = u.y - wa;
    } else {
        wb = u.y * 0.5;
        wa = u.x - wb;
    }
    // `wa + wb` is the larger input, so this form of `wc` can't round below zero.
    return vec3f(wa, wb, 1.0 - max(u.x, u.y));
}

/// Returns a point spread evenly over the triangle with corners `a`, `b` and `c`,
/// chosen by `u`.
///
/// Uses `triangle_weights_vec3f(u)` as barycentric weights, with the same range
/// for `u` and the same corners. The point lies in the triangle up to rounding.
///
/// Requires corners within the domain of `barycentric_interpolate` in
/// `nibe::geom::barycentric`: the weighted corners and their sum must stay within
/// the finite `f32` range.
///
/// @family triangle_point
/// @variant type=vec2f
@must_use public fn triangle_point_vec2f(u: vec2f, a: vec2f, b: vec2f, c: vec2f) -> vec2f {
    return barycentric_interpolate_vec2f(triangle_weights_vec3f(u), a, b, c);
}

/// Returns a point spread evenly over the triangle with corners `a`, `b` and `c`,
/// chosen by `u`.
///
/// Uses `triangle_weights_vec3f(u)` as barycentric weights, with the same range
/// for `u` and the same corners. The point lies in the triangle up to rounding.
///
/// Requires corners within the domain of `barycentric_interpolate` in
/// `nibe::geom::barycentric`: the weighted corners and their sum must stay within
/// the finite `f32` range.
///
/// @family triangle_point
/// @variant type=vec3f
@must_use public fn triangle_point_vec3f(u: vec2f, a: vec3f, b: vec3f, c: vec3f) -> vec3f {
    return barycentric_interpolate_vec3f(triangle_weights_vec3f(u), a, b, c);
}

/// Returns a point spread evenly over the unit disk, chosen by `u`.
///
/// Pass `u` with both components in [0, 1]. The map is Shirley and Chiu's
/// [concentric map](https://doi.org/10.1080/10867651.1997.10487479): it turns
/// each square ring around `u = (0.5, 0.5)` into a ring of the disk, so evenly
/// spread or stratified inputs, such as `r2_vec2f`, stay evenly spread.
///
/// - `u = (0.5, 0.5)` gives the origin.
/// - The result's length is `max(|2 * u.x - 1|, |2 * u.y - 1|)` up to the
///   error WGSL allows in `cos` and `sin`, so it is at most 1.001.
///
/// @family disk_point
/// @variant type=vec2f
@must_use public fn disk_point_vec2f(u: vec2f) -> vec2f {
    // Centre the square on the origin. The centre has no angle.
    let p = 2.0 * u - 1.0;
    if all(p == vec2f(0.0)) {
        return vec2f(0.0);
    }

    // Use the larger component as the radius. The angle stays within
    // [-pi/4, 3pi/4], inside the range where WGSL bounds `cos` and `sin` error.
    var radius: f32;
    var angle: f32;
    if abs(p.x) > abs(p.y) {
        radius = p.x;
        angle = (pi / 4.0) * (p.y / p.x);
    } else {
        radius = p.y;
        angle = (pi / 2.0) - (pi / 4.0) * (p.x / p.y);
    }
    return radius * vec2f(cos(angle), sin(angle));
}

/// Returns a direction spread evenly over the unit sphere, chosen by `u`.
///
/// Pass `u` with both components in [0, 1].
///
/// - `u.x` sets the height along `z`: `z = 1 - 2 * u.x`, so `u.x = 0` gives the
///   `+z` pole, `(0, 0, 1)`, up to the length error below, and `u.x` near `1`
///   gives directions near `(0, 0, -1)`.
/// - `u.y` sets the angle around `z`, from `-pi` (`u.y = 0`) to `pi`, measured from
///   `+x` toward `+y`. `u.y = 0.5` gives the `+x` side.
/// - The result's length is within 0.001 of 1, the error WGSL allows in `cos` and
///   `sin`.
///
/// @family sphere_direction
/// @variant type=vec3f
@must_use public fn sphere_direction_vec3f(u: vec2f) -> vec3f {
    // The ring radius is sqrt(1 - z^2) written as 2 * sqrt(u * (1 - u)), which
    // avoids cancellation near the poles.
    let z = 1.0 - 2.0 * u.x;
    let ring = 2.0 * sqrt(max(u.x * (1.0 - u.x), 0.0));
    let angle = below_pi * (2.0 * u.y - 1.0);
    return vec3f(ring * cos(angle), ring * sin(angle), z);
}

/// Returns `(index + u) / count`: a value in slice `index` of [0, 1) cut into
/// `count` equal slices, placed within the slice by `u`.
///
/// Requires `0 < count` and `index < count`. Pass `u` in [0, 1): `0.5` gives the
/// slice's centre, and a random `u` jitters the value across the slice.
///
/// - The result is in [0, 1). A value that would round to `1.0` is returned as
///   `0.99999994`.
/// - Rounding can move a result onto the edge of a neighbouring slice.
/// - `index + u` is rounded to an `f32`, whose spacing near `index` is about
///   `index * 2^-23`. From `index = 2^23`, the sum rounds to a whole number, so
///   the result lands on a slice edge.
///
/// To rotate the whole set, add an offset in turns and take `fract`.
///
/// @family stratified
/// @variant type=f32
@must_use public fn stratified_f32(index: u32, count: u32, u: f32) -> f32 {
    return min((f32(index) + u) / f32(count), below_one);
}

/// Returns a category chosen by `u` with chance proportional to its weight:
/// category `k` with chance `weights[k] / sum(weights)`.
///
/// Requires:
///
/// - Every weight either `0.0` or a normal value of at least 2^-126 (about
///   1.18e-38). Smaller weights may be flushed to zero.
/// - At least one positive weight.
/// - A running total of the weights, added in order from `weights[0]`, that
///   stays within the finite `f32` range.
///
/// Pass `u` in [0, 1].
///
/// - Categories split [0, 1) in order: `u` below `weights[0] / sum` gives `0`, and
///   so on. The chances match the weights up to rounding.
/// - `u = 1` gives the last category with a positive weight.
/// - Never returns a category of weight `0.0`, and always returns a category: the
///   result is below the vector's length, even when rounding pushes `u * sum`
///   past the last boundary.
///
/// This is single-draw inversion of the cumulative distribution. To choose with
/// one draw per category, use `categorical_conditional`.
///
/// @family categorical
/// @variant type=vec2f
@must_use public fn categorical_vec2f(u: f32, weights: vec2f) -> u32 {
    // Build the running totals once, in order, and scale the last of them, so the
    // goal never exceeds the totals it is compared with.
    var cumulative: vec2f;
    var total = 0.0;

    total += weights[0];
    cumulative[0] = total;

    total += weights[1];
    cumulative[1] = total;

    let goal = u * total;

    // Return the first positive-weight category whose running total exceeds the
    // goal. A goal at the total (`u = 1`, or `u` near one after rounding) passes
    // every running total, so fall back to the last positive-weight category.
    var last = 0u;

    if weights[0] > 0.0 {
        if goal < cumulative[0] {
            return 0u;
        }
        last = 0u;
    }

    if weights[1] > 0.0 {
        if goal < cumulative[1] {
            return 1u;
        }
        last = 1u;
    }

    return last;
}

/// Returns a category chosen by `u` with chance proportional to its weight:
/// category `k` with chance `weights[k] / sum(weights)`.
///
/// Requires:
///
/// - Every weight either `0.0` or a normal value of at least 2^-126 (about
///   1.18e-38). Smaller weights may be flushed to zero.
/// - At least one positive weight.
/// - A running total of the weights, added in order from `weights[0]`, that
///   stays within the finite `f32` range.
///
/// Pass `u` in [0, 1].
///
/// - Categories split [0, 1) in order: `u` below `weights[0] / sum` gives `0`, and
///   so on. The chances match the weights up to rounding.
/// - `u = 1` gives the last category with a positive weight.
/// - Never returns a category of weight `0.0`, and always returns a category: the
///   result is below the vector's length, even when rounding pushes `u * sum`
///   past the last boundary.
///
/// This is single-draw inversion of the cumulative distribution. To choose with
/// one draw per category, use `categorical_conditional`.
///
/// @family categorical
/// @variant type=vec3f
@must_use public fn categorical_vec3f(u: f32, weights: vec3f) -> u32 {
    // Build the running totals once, in order, and scale the last of them, so the
    // goal never exceeds the totals it is compared with.
    var cumulative: vec3f;
    var total = 0.0;

    total += weights[0];
    cumulative[0] = total;

    total += weights[1];
    cumulative[1] = total;

    total += weights[2];
    cumulative[2] = total;

    let goal = u * total;

    // Return the first positive-weight category whose running total exceeds the
    // goal. A goal at the total (`u = 1`, or `u` near one after rounding) passes
    // every running total, so fall back to the last positive-weight category.
    var last = 0u;

    if weights[0] > 0.0 {
        if goal < cumulative[0] {
            return 0u;
        }
        last = 0u;
    }

    if weights[1] > 0.0 {
        if goal < cumulative[1] {
            return 1u;
        }
        last = 1u;
    }

    if weights[2] > 0.0 {
        if goal < cumulative[2] {
            return 2u;
        }
        last = 2u;
    }

    return last;
}

/// Returns a category chosen by `u` with chance proportional to its weight:
/// category `k` with chance `weights[k] / sum(weights)`.
///
/// Requires:
///
/// - Every weight either `0.0` or a normal value of at least 2^-126 (about
///   1.18e-38). Smaller weights may be flushed to zero.
/// - At least one positive weight.
/// - A running total of the weights, added in order from `weights[0]`, that
///   stays within the finite `f32` range.
///
/// Pass `u` in [0, 1].
///
/// - Categories split [0, 1) in order: `u` below `weights[0] / sum` gives `0`, and
///   so on. The chances match the weights up to rounding.
/// - `u = 1` gives the last category with a positive weight.
/// - Never returns a category of weight `0.0`, and always returns a category: the
///   result is below the vector's length, even when rounding pushes `u * sum`
///   past the last boundary.
///
/// This is single-draw inversion of the cumulative distribution. To choose with
/// one draw per category, use `categorical_conditional`.
///
/// @family categorical
/// @variant type=vec4f
@must_use public fn categorical_vec4f(u: f32, weights: vec4f) -> u32 {
    // Build the running totals once, in order, and scale the last of them, so the
    // goal never exceeds the totals it is compared with.
    var cumulative: vec4f;
    var total = 0.0;

    total += weights[0];
    cumulative[0] = total;

    total += weights[1];
    cumulative[1] = total;

    total += weights[2];
    cumulative[2] = total;

    total += weights[3];
    cumulative[3] = total;

    let goal = u * total;

    // Return the first positive-weight category whose running total exceeds the
    // goal. A goal at the total (`u = 1`, or `u` near one after rounding) passes
    // every running total, so fall back to the last positive-weight category.
    var last = 0u;

    if weights[0] > 0.0 {
        if goal < cumulative[0] {
            return 0u;
        }
        last = 0u;
    }

    if weights[1] > 0.0 {
        if goal < cumulative[1] {
            return 1u;
        }
        last = 1u;
    }

    if weights[2] > 0.0 {
        if goal < cumulative[2] {
            return 2u;
        }
        last = 2u;
    }

    if weights[3] > 0.0 {
        if goal < cumulative[3] {
            return 3u;
        }
        last = 3u;
    }

    return last;
}

/// Returns the first category `k` with `u[k] < conditional[k]`, or the number of
/// categories (the vector's length) if none qualifies.
///
/// `conditional[k]` is the chance of choosing category `k` given that no earlier
/// category was chosen. Requires each component of `conditional` in [0, 1]. Pass
/// each component of `u` in [0, 1), drawn independently.
///
/// - A probability of `0.0` never chooses its category, and `1.0` always does if
///   reached. Set the last probability to `1.0` to always choose a category.
/// - The chance of category `k` is `conditional[k]` times `1 - conditional[j]` for
///   every earlier `j`.
///
/// For more categories, test `u_k < p_k` for each one in a loop, with a fresh draw
/// per category.
///
/// @family categorical_conditional
/// @variant type=vec2f
@must_use public fn categorical_conditional_vec2f(u: vec2f, conditional: vec2f) -> u32 {
    let accepted = u < conditional;

    if accepted[0] {
        return 0u;
    }

    if accepted[1] {
        return 1u;
    }

    return 2u;
}

/// Returns the first category `k` with `u[k] < conditional[k]`, or the number of
/// categories (the vector's length) if none qualifies.
///
/// `conditional[k]` is the chance of choosing category `k` given that no earlier
/// category was chosen. Requires each component of `conditional` in [0, 1]. Pass
/// each component of `u` in [0, 1), drawn independently.
///
/// - A probability of `0.0` never chooses its category, and `1.0` always does if
///   reached. Set the last probability to `1.0` to always choose a category.
/// - The chance of category `k` is `conditional[k]` times `1 - conditional[j]` for
///   every earlier `j`.
///
/// For more categories, test `u_k < p_k` for each one in a loop, with a fresh draw
/// per category.
///
/// @family categorical_conditional
/// @variant type=vec3f
@must_use public fn categorical_conditional_vec3f(u: vec3f, conditional: vec3f) -> u32 {
    let accepted = u < conditional;

    if accepted[0] {
        return 0u;
    }

    if accepted[1] {
        return 1u;
    }

    if accepted[2] {
        return 2u;
    }

    return 3u;
}

/// Returns the first category `k` with `u[k] < conditional[k]`, or the number of
/// categories (the vector's length) if none qualifies.
///
/// `conditional[k]` is the chance of choosing category `k` given that no earlier
/// category was chosen. Requires each component of `conditional` in [0, 1]. Pass
/// each component of `u` in [0, 1), drawn independently.
///
/// - A probability of `0.0` never chooses its category, and `1.0` always does if
///   reached. Set the last probability to `1.0` to always choose a category.
/// - The chance of category `k` is `conditional[k]` times `1 - conditional[j]` for
///   every earlier `j`.
///
/// For more categories, test `u_k < p_k` for each one in a loop, with a fresh draw
/// per category.
///
/// @family categorical_conditional
/// @variant type=vec4f
@must_use public fn categorical_conditional_vec4f(u: vec4f, conditional: vec4f) -> u32 {
    let accepted = u < conditional;

    if accepted[0] {
        return 0u;
    }

    if accepted[1] {
        return 1u;
    }

    if accepted[2] {
        return 2u;
    }

    if accepted[3] {
        return 3u;
    }

    return 4u;
}
