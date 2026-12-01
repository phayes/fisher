// Generated from src/shaders/math/integer/arith.wesl.j2. Do not edit.
//! Overflow-safe integer arithmetic: `midpoint`, `abs_diff`, `unsigned_abs`,
//! `saturating_add`, `saturating_sub`, and `saturating_mul`.
//!
//! WGSL's `+`, `-`, `*`, and `abs` wrap around silently when a result doesn't fit in
//! the integer type, so expressions such as `(a + b) / 2` or `abs(a - b)` give wrong
//! answers near the ends of the range. These functions return the mathematically
//! correct result for every input, or clamp it to the type's range where the
//! function name says so.
//!
//! Functions whose result can exceed the signed range, `abs_diff` and `unsigned_abs`,
//! return the unsigned type of the same shape for signed inputs. Function names
//! carry the input type, so `abs_diff_i32` returns `u32` and `unsigned_abs_vec3i`
//! returns `vec3u`.

import fisher::math::integer::wide::mul_hi_i32;

import fisher::math::integer::wide::mul_hi_u32;

import fisher::math::integer::wide::mul_hi_vec2i;

import fisher::math::integer::wide::mul_hi_vec2u;

import fisher::math::integer::wide::mul_hi_vec3i;

import fisher::math::integer::wide::mul_hi_vec3u;

import fisher::math::integer::wide::mul_hi_vec4i;

import fisher::math::integer::wide::mul_hi_vec4u;

/// Returns the average of `a` and `b`, rounded down toward negative infinity,
/// without overflowing for any inputs. Signed and unsigned types round the same
/// way, so a midpoint of `-1` and `0` is `-1`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// @family midpoint
/// @variant type=i32
@must_use public fn midpoint_i32(a: i32, b: i32) -> i32 {
    // `a + b == 2 * (a & b) + (a ^ b)`: the shared bits count twice and the
    // differing bits once. Halving the second term by a shift rounds toward
    // negative infinity for both types, because `>>` is arithmetic for
    // signed integers. The sum of the two terms always fits.
    return (a & b) + ((a ^ b) >> 1u);
}

/// Returns the average of `a` and `b`, rounded down toward negative infinity,
/// without overflowing for any inputs. Signed and unsigned types round the same
/// way, so a midpoint of `-1` and `0` is `-1`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// @family midpoint
/// @variant type=u32
@must_use public fn midpoint_u32(a: u32, b: u32) -> u32 {
    // `a + b == 2 * (a & b) + (a ^ b)`: the shared bits count twice and the
    // differing bits once. Halving the second term by a shift rounds toward
    // negative infinity for both types, because `>>` is arithmetic for
    // signed integers. The sum of the two terms always fits.
    return (a & b) + ((a ^ b) >> 1u);
}

/// Returns the average of `a` and `b`, rounded down toward negative infinity,
/// without overflowing for any inputs. Signed and unsigned types round the same
/// way, so a midpoint of `-1` and `0` is `-1`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// @family midpoint
/// @variant type=vec2i
@must_use public fn midpoint_vec2i(a: vec2i, b: vec2i) -> vec2i {
    // `a + b == 2 * (a & b) + (a ^ b)`: the shared bits count twice and the
    // differing bits once. Halving the second term by a shift rounds toward
    // negative infinity for both types, because `>>` is arithmetic for
    // signed integers. The sum of the two terms always fits.
    return (a & b) + ((a ^ b) >> vec2u(1u));
}

/// Returns the average of `a` and `b`, rounded down toward negative infinity,
/// without overflowing for any inputs. Signed and unsigned types round the same
/// way, so a midpoint of `-1` and `0` is `-1`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// @family midpoint
/// @variant type=vec2u
@must_use public fn midpoint_vec2u(a: vec2u, b: vec2u) -> vec2u {
    // `a + b == 2 * (a & b) + (a ^ b)`: the shared bits count twice and the
    // differing bits once. Halving the second term by a shift rounds toward
    // negative infinity for both types, because `>>` is arithmetic for
    // signed integers. The sum of the two terms always fits.
    return (a & b) + ((a ^ b) >> vec2u(1u));
}

/// Returns the average of `a` and `b`, rounded down toward negative infinity,
/// without overflowing for any inputs. Signed and unsigned types round the same
/// way, so a midpoint of `-1` and `0` is `-1`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// @family midpoint
/// @variant type=vec3i
@must_use public fn midpoint_vec3i(a: vec3i, b: vec3i) -> vec3i {
    // `a + b == 2 * (a & b) + (a ^ b)`: the shared bits count twice and the
    // differing bits once. Halving the second term by a shift rounds toward
    // negative infinity for both types, because `>>` is arithmetic for
    // signed integers. The sum of the two terms always fits.
    return (a & b) + ((a ^ b) >> vec3u(1u));
}

/// Returns the average of `a` and `b`, rounded down toward negative infinity,
/// without overflowing for any inputs. Signed and unsigned types round the same
/// way, so a midpoint of `-1` and `0` is `-1`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// @family midpoint
/// @variant type=vec3u
@must_use public fn midpoint_vec3u(a: vec3u, b: vec3u) -> vec3u {
    // `a + b == 2 * (a & b) + (a ^ b)`: the shared bits count twice and the
    // differing bits once. Halving the second term by a shift rounds toward
    // negative infinity for both types, because `>>` is arithmetic for
    // signed integers. The sum of the two terms always fits.
    return (a & b) + ((a ^ b) >> vec3u(1u));
}

/// Returns the average of `a` and `b`, rounded down toward negative infinity,
/// without overflowing for any inputs. Signed and unsigned types round the same
/// way, so a midpoint of `-1` and `0` is `-1`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// @family midpoint
/// @variant type=vec4i
@must_use public fn midpoint_vec4i(a: vec4i, b: vec4i) -> vec4i {
    // `a + b == 2 * (a & b) + (a ^ b)`: the shared bits count twice and the
    // differing bits once. Halving the second term by a shift rounds toward
    // negative infinity for both types, because `>>` is arithmetic for
    // signed integers. The sum of the two terms always fits.
    return (a & b) + ((a ^ b) >> vec4u(1u));
}

/// Returns the average of `a` and `b`, rounded down toward negative infinity,
/// without overflowing for any inputs. Signed and unsigned types round the same
/// way, so a midpoint of `-1` and `0` is `-1`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// @family midpoint
/// @variant type=vec4u
@must_use public fn midpoint_vec4u(a: vec4u, b: vec4u) -> vec4u {
    // `a + b == 2 * (a & b) + (a ^ b)`: the shared bits count twice and the
    // differing bits once. Halving the second term by a shift rounds toward
    // negative infinity for both types, because `>>` is arithmetic for
    // signed integers. The sum of the two terms always fits.
    return (a & b) + ((a ^ b) >> vec4u(1u));
}

/// Returns the distance between `a` and `b`, `|a - b|`, without overflow.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Returns `u32`, because the distance can exceed `2147483647`: the distance from
/// `-2147483648` to `2147483647` is `4294967295`.
///
/// @family abs_diff
/// @variant type=i32
@must_use public fn abs_diff_i32(a: i32, b: i32) -> u32 {
    // The true distance lies in `0..=4294967295`, so the wrapping unsigned
    // difference of the two bit patterns is exact.
    return bitcast<u32>(max(a, b)) - bitcast<u32>(min(a, b));
}

/// Returns the distance between `a` and `b`, `|a - b|`, without overflow.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// @family abs_diff
/// @variant type=u32
@must_use public fn abs_diff_u32(a: u32, b: u32) -> u32 {
    return max(a, b) - min(a, b);
}

/// Returns the distance between `a` and `b`, `|a - b|`, without overflow.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Returns `vec2u`, because the distance can exceed `2147483647`: the distance from
/// `-2147483648` to `2147483647` is `4294967295`.
///
/// @family abs_diff
/// @variant type=vec2i
@must_use public fn abs_diff_vec2i(a: vec2i, b: vec2i) -> vec2u {
    // The true distance lies in `0..=4294967295`, so the wrapping unsigned
    // difference of the two bit patterns is exact.
    return bitcast<vec2u>(max(a, b)) - bitcast<vec2u>(min(a, b));
}

/// Returns the distance between `a` and `b`, `|a - b|`, without overflow.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// @family abs_diff
/// @variant type=vec2u
@must_use public fn abs_diff_vec2u(a: vec2u, b: vec2u) -> vec2u {
    return max(a, b) - min(a, b);
}

/// Returns the distance between `a` and `b`, `|a - b|`, without overflow.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Returns `vec3u`, because the distance can exceed `2147483647`: the distance from
/// `-2147483648` to `2147483647` is `4294967295`.
///
/// @family abs_diff
/// @variant type=vec3i
@must_use public fn abs_diff_vec3i(a: vec3i, b: vec3i) -> vec3u {
    // The true distance lies in `0..=4294967295`, so the wrapping unsigned
    // difference of the two bit patterns is exact.
    return bitcast<vec3u>(max(a, b)) - bitcast<vec3u>(min(a, b));
}

/// Returns the distance between `a` and `b`, `|a - b|`, without overflow.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// @family abs_diff
/// @variant type=vec3u
@must_use public fn abs_diff_vec3u(a: vec3u, b: vec3u) -> vec3u {
    return max(a, b) - min(a, b);
}

/// Returns the distance between `a` and `b`, `|a - b|`, without overflow.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Returns `vec4u`, because the distance can exceed `2147483647`: the distance from
/// `-2147483648` to `2147483647` is `4294967295`.
///
/// @family abs_diff
/// @variant type=vec4i
@must_use public fn abs_diff_vec4i(a: vec4i, b: vec4i) -> vec4u {
    // The true distance lies in `0..=4294967295`, so the wrapping unsigned
    // difference of the two bit patterns is exact.
    return bitcast<vec4u>(max(a, b)) - bitcast<vec4u>(min(a, b));
}

/// Returns the distance between `a` and `b`, `|a - b|`, without overflow.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// @family abs_diff
/// @variant type=vec4u
@must_use public fn abs_diff_vec4u(a: vec4u, b: vec4u) -> vec4u {
    return max(a, b) - min(a, b);
}

/// Returns the magnitude of `value`, `|value|`, as the unsigned type of the same shape.
/// Unlike `abs`, it is correct for the most negative value.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Returns `u32`. The magnitude of `-2147483648` is `2147483648`, which
/// doesn't fit in `i32`.
///
/// @family unsigned_abs
/// @variant type=i32
@must_use public fn unsigned_abs_i32(value: i32) -> u32 {
    // Negate in unsigned arithmetic, where the wrap-around of `0 - bits` gives
    // the magnitude of every negative value, including the minimum.
    let bits = bitcast<u32>(value);
    return select(bits, 0u - bits, value < 0i);
}

/// Returns the magnitude of `value`, `|value|`, as the unsigned type of the same shape.
/// Unlike `abs`, it is correct for the most negative value.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Returns `vec2u`. The magnitude of `-2147483648` is `2147483648`, which
/// doesn't fit in `i32`.
///
/// @family unsigned_abs
/// @variant type=vec2i
@must_use public fn unsigned_abs_vec2i(value: vec2i) -> vec2u {
    // Negate in unsigned arithmetic, where the wrap-around of `0 - bits` gives
    // the magnitude of every negative value, including the minimum.
    let bits = bitcast<vec2u>(value);
    return select(bits, vec2u(0u) - bits, value < vec2i(0i));
}

/// Returns the magnitude of `value`, `|value|`, as the unsigned type of the same shape.
/// Unlike `abs`, it is correct for the most negative value.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Returns `vec3u`. The magnitude of `-2147483648` is `2147483648`, which
/// doesn't fit in `i32`.
///
/// @family unsigned_abs
/// @variant type=vec3i
@must_use public fn unsigned_abs_vec3i(value: vec3i) -> vec3u {
    // Negate in unsigned arithmetic, where the wrap-around of `0 - bits` gives
    // the magnitude of every negative value, including the minimum.
    let bits = bitcast<vec3u>(value);
    return select(bits, vec3u(0u) - bits, value < vec3i(0i));
}

/// Returns the magnitude of `value`, `|value|`, as the unsigned type of the same shape.
/// Unlike `abs`, it is correct for the most negative value.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Returns `vec4u`. The magnitude of `-2147483648` is `2147483648`, which
/// doesn't fit in `i32`.
///
/// @family unsigned_abs
/// @variant type=vec4i
@must_use public fn unsigned_abs_vec4i(value: vec4i) -> vec4u {
    // Negate in unsigned arithmetic, where the wrap-around of `0 - bits` gives
    // the magnitude of every negative value, including the minimum.
    let bits = bitcast<vec4u>(value);
    return select(bits, vec4u(0u) - bits, value < vec4i(0i));
}

/// Returns `a + b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Sums above `2147483647` return `2147483647`, and sums
/// below `-2147483648` return `-2147483648`.
///
/// @family saturating_add
/// @variant type=i32
@must_use public fn saturating_add_i32(a: i32, b: i32) -> i32 {
    // Add in unsigned arithmetic so the wrapped sum is well defined.
    let sum = bitcast<i32>(bitcast<u32>(a) + bitcast<u32>(b));

    // The sum overflowed when `a` and `b` share a sign and the wrapped sum has the
    // other sign. It then lies past the end on the side of `a`'s sign.
    let overflowed = ((a ^ sum) & (b ^ sum)) < 0i;
    let limit = select(2147483647i, (-2147483647i - 1i), a < 0i);
    return select(sum, limit, overflowed);
}

/// Returns `a + b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Sums above `4294967295` return `4294967295`.
///
/// @family saturating_add
/// @variant type=u32
@must_use public fn saturating_add_u32(a: u32, b: u32) -> u32 {
    // `~a` is the room left above `a`, so limiting `b` to it stops the sum at the maximum.
    return a + min(b, ~a);
}

/// Returns `a + b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Sums above `2147483647` return `2147483647`, and sums
/// below `-2147483648` return `-2147483648`.
///
/// @family saturating_add
/// @variant type=vec2i
@must_use public fn saturating_add_vec2i(a: vec2i, b: vec2i) -> vec2i {
    // Add in unsigned arithmetic so the wrapped sum is well defined.
    let sum = bitcast<vec2i>(bitcast<vec2u>(a) + bitcast<vec2u>(b));

    // The sum overflowed when `a` and `b` share a sign and the wrapped sum has the
    // other sign. It then lies past the end on the side of `a`'s sign.
    let overflowed = ((a ^ sum) & (b ^ sum)) < vec2i(0i);
    let limit = select(vec2i(2147483647i), vec2i((-2147483647i - 1i)), a < vec2i(0i));
    return select(sum, limit, overflowed);
}

/// Returns `a + b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Sums above `4294967295` return `4294967295`.
///
/// @family saturating_add
/// @variant type=vec2u
@must_use public fn saturating_add_vec2u(a: vec2u, b: vec2u) -> vec2u {
    // `~a` is the room left above `a`, so limiting `b` to it stops the sum at the maximum.
    return a + min(b, ~a);
}

/// Returns `a + b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Sums above `2147483647` return `2147483647`, and sums
/// below `-2147483648` return `-2147483648`.
///
/// @family saturating_add
/// @variant type=vec3i
@must_use public fn saturating_add_vec3i(a: vec3i, b: vec3i) -> vec3i {
    // Add in unsigned arithmetic so the wrapped sum is well defined.
    let sum = bitcast<vec3i>(bitcast<vec3u>(a) + bitcast<vec3u>(b));

    // The sum overflowed when `a` and `b` share a sign and the wrapped sum has the
    // other sign. It then lies past the end on the side of `a`'s sign.
    let overflowed = ((a ^ sum) & (b ^ sum)) < vec3i(0i);
    let limit = select(vec3i(2147483647i), vec3i((-2147483647i - 1i)), a < vec3i(0i));
    return select(sum, limit, overflowed);
}

/// Returns `a + b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Sums above `4294967295` return `4294967295`.
///
/// @family saturating_add
/// @variant type=vec3u
@must_use public fn saturating_add_vec3u(a: vec3u, b: vec3u) -> vec3u {
    // `~a` is the room left above `a`, so limiting `b` to it stops the sum at the maximum.
    return a + min(b, ~a);
}

/// Returns `a + b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Sums above `2147483647` return `2147483647`, and sums
/// below `-2147483648` return `-2147483648`.
///
/// @family saturating_add
/// @variant type=vec4i
@must_use public fn saturating_add_vec4i(a: vec4i, b: vec4i) -> vec4i {
    // Add in unsigned arithmetic so the wrapped sum is well defined.
    let sum = bitcast<vec4i>(bitcast<vec4u>(a) + bitcast<vec4u>(b));

    // The sum overflowed when `a` and `b` share a sign and the wrapped sum has the
    // other sign. It then lies past the end on the side of `a`'s sign.
    let overflowed = ((a ^ sum) & (b ^ sum)) < vec4i(0i);
    let limit = select(vec4i(2147483647i), vec4i((-2147483647i - 1i)), a < vec4i(0i));
    return select(sum, limit, overflowed);
}

/// Returns `a + b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Sums above `4294967295` return `4294967295`.
///
/// @family saturating_add
/// @variant type=vec4u
@must_use public fn saturating_add_vec4u(a: vec4u, b: vec4u) -> vec4u {
    // `~a` is the room left above `a`, so limiting `b` to it stops the sum at the maximum.
    return a + min(b, ~a);
}

/// Returns `a - b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Differences above `2147483647` return `2147483647`, and differences
/// below `-2147483648` return `-2147483648`.
///
/// @family saturating_sub
/// @variant type=i32
@must_use public fn saturating_sub_i32(a: i32, b: i32) -> i32 {
    // Subtract in unsigned arithmetic so the wrapped difference is well defined.
    let difference = bitcast<i32>(bitcast<u32>(a) - bitcast<u32>(b));

    // The difference overflowed when `a` and `b` have different signs and the
    // wrapped difference doesn't have `a`'s sign. It then lies past the end on
    // the side of `a`'s sign.
    let overflowed = ((a ^ b) & (a ^ difference)) < 0i;
    let limit = select(2147483647i, (-2147483647i - 1i), a < 0i);
    return select(difference, limit, overflowed);
}

/// Returns `a - b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Differences below `0` return `0`.
///
/// @family saturating_sub
/// @variant type=u32
@must_use public fn saturating_sub_u32(a: u32, b: u32) -> u32 {
    // Never subtract more than `a`, so the difference stops at zero.
    return a - min(a, b);
}

/// Returns `a - b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Differences above `2147483647` return `2147483647`, and differences
/// below `-2147483648` return `-2147483648`.
///
/// @family saturating_sub
/// @variant type=vec2i
@must_use public fn saturating_sub_vec2i(a: vec2i, b: vec2i) -> vec2i {
    // Subtract in unsigned arithmetic so the wrapped difference is well defined.
    let difference = bitcast<vec2i>(bitcast<vec2u>(a) - bitcast<vec2u>(b));

    // The difference overflowed when `a` and `b` have different signs and the
    // wrapped difference doesn't have `a`'s sign. It then lies past the end on
    // the side of `a`'s sign.
    let overflowed = ((a ^ b) & (a ^ difference)) < vec2i(0i);
    let limit = select(vec2i(2147483647i), vec2i((-2147483647i - 1i)), a < vec2i(0i));
    return select(difference, limit, overflowed);
}

/// Returns `a - b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Differences below `0` return `0`.
///
/// @family saturating_sub
/// @variant type=vec2u
@must_use public fn saturating_sub_vec2u(a: vec2u, b: vec2u) -> vec2u {
    // Never subtract more than `a`, so the difference stops at zero.
    return a - min(a, b);
}

/// Returns `a - b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Differences above `2147483647` return `2147483647`, and differences
/// below `-2147483648` return `-2147483648`.
///
/// @family saturating_sub
/// @variant type=vec3i
@must_use public fn saturating_sub_vec3i(a: vec3i, b: vec3i) -> vec3i {
    // Subtract in unsigned arithmetic so the wrapped difference is well defined.
    let difference = bitcast<vec3i>(bitcast<vec3u>(a) - bitcast<vec3u>(b));

    // The difference overflowed when `a` and `b` have different signs and the
    // wrapped difference doesn't have `a`'s sign. It then lies past the end on
    // the side of `a`'s sign.
    let overflowed = ((a ^ b) & (a ^ difference)) < vec3i(0i);
    let limit = select(vec3i(2147483647i), vec3i((-2147483647i - 1i)), a < vec3i(0i));
    return select(difference, limit, overflowed);
}

/// Returns `a - b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Differences below `0` return `0`.
///
/// @family saturating_sub
/// @variant type=vec3u
@must_use public fn saturating_sub_vec3u(a: vec3u, b: vec3u) -> vec3u {
    // Never subtract more than `a`, so the difference stops at zero.
    return a - min(a, b);
}

/// Returns `a - b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Differences above `2147483647` return `2147483647`, and differences
/// below `-2147483648` return `-2147483648`.
///
/// @family saturating_sub
/// @variant type=vec4i
@must_use public fn saturating_sub_vec4i(a: vec4i, b: vec4i) -> vec4i {
    // Subtract in unsigned arithmetic so the wrapped difference is well defined.
    let difference = bitcast<vec4i>(bitcast<vec4u>(a) - bitcast<vec4u>(b));

    // The difference overflowed when `a` and `b` have different signs and the
    // wrapped difference doesn't have `a`'s sign. It then lies past the end on
    // the side of `a`'s sign.
    let overflowed = ((a ^ b) & (a ^ difference)) < vec4i(0i);
    let limit = select(vec4i(2147483647i), vec4i((-2147483647i - 1i)), a < vec4i(0i));
    return select(difference, limit, overflowed);
}

/// Returns `a - b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Differences below `0` return `0`.
///
/// @family saturating_sub
/// @variant type=vec4u
@must_use public fn saturating_sub_vec4u(a: vec4u, b: vec4u) -> vec4u {
    // Never subtract more than `a`, so the difference stops at zero.
    return a - min(a, b);
}

/// Returns `a * b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Products above `2147483647` return `2147483647`, and products
/// below `-2147483648` return `-2147483648`.
///
/// @family saturating_mul
/// @variant type=i32
@must_use public fn saturating_mul_i32(a: i32, b: i32) -> i32 {
    // Use unsigned multiplication to give the wrapped product a defined value.
    let product = bitcast<i32>(bitcast<u32>(a) * bitcast<u32>(b));

    // The full 64-bit product fits in 32 bits exactly when each bit in its upper
    // half matches the sign bit of its lower half. On overflow, clamp to the
    // maximum if `a` and `b` have the same sign, or the minimum if they differ.
    let overflowed = mul_hi_i32(a, b) != (product >> 31u);
    let limit = select(2147483647i, (-2147483647i - 1i), (a ^ b) < 0i);
    return select(product, limit, overflowed);
}

/// Returns `a * b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Products above `4294967295` return `4294967295`.
///
/// @family saturating_mul
/// @variant type=u32
@must_use public fn saturating_mul_u32(a: u32, b: u32) -> u32 {
    // Overflow occurs exactly when the upper half of the full 64-bit product is nonzero.
    return select(a * b, 4294967295u, mul_hi_u32(a, b) != 0u);
}

/// Returns `a * b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Products above `2147483647` return `2147483647`, and products
/// below `-2147483648` return `-2147483648`.
///
/// @family saturating_mul
/// @variant type=vec2i
@must_use public fn saturating_mul_vec2i(a: vec2i, b: vec2i) -> vec2i {
    // Use unsigned multiplication to give the wrapped product a defined value.
    let product = bitcast<vec2i>(bitcast<vec2u>(a) * bitcast<vec2u>(b));

    // The full 64-bit product fits in 32 bits exactly when each bit in its upper
    // half matches the sign bit of its lower half. On overflow, clamp to the
    // maximum if `a` and `b` have the same sign, or the minimum if they differ.
    let overflowed = mul_hi_vec2i(a, b) != (product >> vec2u(31u));
    let limit = select(vec2i(2147483647i), vec2i((-2147483647i - 1i)), (a ^ b) < vec2i(0i));
    return select(product, limit, overflowed);
}

/// Returns `a * b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Products above `4294967295` return `4294967295`.
///
/// @family saturating_mul
/// @variant type=vec2u
@must_use public fn saturating_mul_vec2u(a: vec2u, b: vec2u) -> vec2u {
    // Overflow occurs exactly when the upper half of the full 64-bit product is nonzero.
    return select(a * b, vec2u(4294967295u), mul_hi_vec2u(a, b) != vec2u(0u));
}

/// Returns `a * b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Products above `2147483647` return `2147483647`, and products
/// below `-2147483648` return `-2147483648`.
///
/// @family saturating_mul
/// @variant type=vec3i
@must_use public fn saturating_mul_vec3i(a: vec3i, b: vec3i) -> vec3i {
    // Use unsigned multiplication to give the wrapped product a defined value.
    let product = bitcast<vec3i>(bitcast<vec3u>(a) * bitcast<vec3u>(b));

    // The full 64-bit product fits in 32 bits exactly when each bit in its upper
    // half matches the sign bit of its lower half. On overflow, clamp to the
    // maximum if `a` and `b` have the same sign, or the minimum if they differ.
    let overflowed = mul_hi_vec3i(a, b) != (product >> vec3u(31u));
    let limit = select(vec3i(2147483647i), vec3i((-2147483647i - 1i)), (a ^ b) < vec3i(0i));
    return select(product, limit, overflowed);
}

/// Returns `a * b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Products above `4294967295` return `4294967295`.
///
/// @family saturating_mul
/// @variant type=vec3u
@must_use public fn saturating_mul_vec3u(a: vec3u, b: vec3u) -> vec3u {
    // Overflow occurs exactly when the upper half of the full 64-bit product is nonzero.
    return select(a * b, vec3u(4294967295u), mul_hi_vec3u(a, b) != vec3u(0u));
}

/// Returns `a * b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Products above `2147483647` return `2147483647`, and products
/// below `-2147483648` return `-2147483648`.
///
/// @family saturating_mul
/// @variant type=vec4i
@must_use public fn saturating_mul_vec4i(a: vec4i, b: vec4i) -> vec4i {
    // Use unsigned multiplication to give the wrapped product a defined value.
    let product = bitcast<vec4i>(bitcast<vec4u>(a) * bitcast<vec4u>(b));

    // The full 64-bit product fits in 32 bits exactly when each bit in its upper
    // half matches the sign bit of its lower half. On overflow, clamp to the
    // maximum if `a` and `b` have the same sign, or the minimum if they differ.
    let overflowed = mul_hi_vec4i(a, b) != (product >> vec4u(31u));
    let limit = select(vec4i(2147483647i), vec4i((-2147483647i - 1i)), (a ^ b) < vec4i(0i));
    return select(product, limit, overflowed);
}

/// Returns `a * b`, clamped to the type's range instead of wrapping around.
/// Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every input value.
///
/// Products above `4294967295` return `4294967295`.
///
/// @family saturating_mul
/// @variant type=vec4u
@must_use public fn saturating_mul_vec4u(a: vec4u, b: vec4u) -> vec4u {
    // Overflow occurs exactly when the upper half of the full 64-bit product is nonzero.
    return select(a * b, vec4u(4294967295u), mul_hi_vec4u(a, b) != vec4u(0u));
}
