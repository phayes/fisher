// Generated from src/shaders/math/integer/division.wesl.j2. Do not edit.
//! Integer division and remainder: `div_ceil`, `div_floor`, `div_euclid`, and `rem_euclid`.
//!
//! The Euclidean nonnegative remainder is useful for wrapping indices that can go negative.
//! For [Euclidean division](https://en.wikipedia.org/wiki/Euclidean_division), `value = quotient * divisor + remainder`, except for the
//! unrepresentable signed-minimum / `-1` quotient. The identity still holds with
//! wrapping integer arithmetic in that case. Remainder bounds use the mathematical
//! magnitude of `divisor`, which can exceed the signed integer range.
//! For unsigned integers, `/` and `%` already give Euclidean division.

// Returns `value / divisor` for a nonzero `divisor`, the same result as the
// `/` operator, while never dividing a value of 2^31 or more.
//
// Workaround for an Apple Metal shader compiler defect. On Apple Silicon, `/`
// and `%` on `u32` return wrong results when the dividend is a constant the
// compiler can see, from `4294967168` upward, and the divisor is known only
// when the shader runs. For example, `4294967291u / d` with `d == 1u` returns
// `4294967294`. A constant reaches these functions whenever a caller passes a
// literal and the call is inlined. The defect is in Apple's GPU compiler, not
// in wgpu or Naga, and fast math does not affect it. It was observed on an
// Apple M1 Max with macOS 26.5.2 and 26.7.3. Every public unsigned division
// and remainder in Nibe whose dividend may be such a constant goes through
// this function, directly or through `div_floor`.
//
// Halving the dividend keeps the division away from the affected range:
// dividends below 2^31 have given correct results in every probe. Write
// `value = 2m + b`, where `m = value >> 1` and `b` is the low bit, and let
// `m = q1 * divisor + r1` with `r1 < divisor`. Then
// `value = 2 * q1 * divisor + (2 * r1 + b)`, and `2 * r1 + b < 2 * divisor`,
// so the true quotient is `2 * q1` or `2 * q1 + 1`. One comparison of the
// leftover against `divisor` picks between them. `2 * q1 * divisor` is at most
// `value`, so neither the product nor the subtraction overflows. On the
// affected Mac this gave correct results for every constant in the range,
// for scalars and vectors, with divisors up to `4294967295`.
//
// Cost: one extra shift, multiply, subtraction, comparison and select per
// division, on every platform.
//
// TODO: Replace the body with `return value / divisor;` once Apple fixes the
// compiler. To check a macOS release, run
// docs/dev/issues/metal-u32-divmod/nibe_test_probe.test.wesl.j2 as that file
// describes, or `U32DivModRepro.swift` in the same directory; both must pass.
// Then remove the workaround notes from docs/known_issues.md.
fn floor_quotient_u32(value: u32, divisor: u32) -> u32 {
    let even_quotient = ((value >> 1u) / divisor) << 1u;
    let leftover = value - even_quotient * divisor;
    return even_quotient + select(0u, 1u, leftover >= divisor);
}

// Returns `value / divisor` for a nonzero `divisor`, the same result as the
// `/` operator, while never dividing a value of 2^31 or more.
//
// Workaround for an Apple Metal shader compiler defect. On Apple Silicon, `/`
// and `%` on `u32` return wrong results when the dividend is a constant the
// compiler can see, from `4294967168` upward, and the divisor is known only
// when the shader runs. For example, `4294967291u / d` with `d == 1u` returns
// `4294967294`. A constant reaches these functions whenever a caller passes a
// literal and the call is inlined. The defect is in Apple's GPU compiler, not
// in wgpu or Naga, and fast math does not affect it. It was observed on an
// Apple M1 Max with macOS 26.5.2 and 26.7.3. Every public unsigned division
// and remainder in Nibe whose dividend may be such a constant goes through
// this function, directly or through `div_floor`.
//
// Halving the dividend keeps the division away from the affected range:
// dividends below 2^31 have given correct results in every probe. Write
// `value = 2m + b`, where `m = value >> 1` and `b` is the low bit, and let
// `m = q1 * divisor + r1` with `r1 < divisor`. Then
// `value = 2 * q1 * divisor + (2 * r1 + b)`, and `2 * r1 + b < 2 * divisor`,
// so the true quotient is `2 * q1` or `2 * q1 + 1`. One comparison of the
// leftover against `divisor` picks between them. `2 * q1 * divisor` is at most
// `value`, so neither the product nor the subtraction overflows. On the
// affected Mac this gave correct results for every constant in the range,
// for scalars and vectors, with divisors up to `4294967295`.
//
// Cost: one extra shift, multiply, subtraction, comparison and select per
// division, on every platform.
//
// TODO: Replace the body with `return value / divisor;` once Apple fixes the
// compiler. To check a macOS release, run
// docs/dev/issues/metal-u32-divmod/nibe_test_probe.test.wesl.j2 as that file
// describes, or `U32DivModRepro.swift` in the same directory; both must pass.
// Then remove the workaround notes from docs/known_issues.md.
fn floor_quotient_vec2u(value: vec2u, divisor: vec2u) -> vec2u {
    let even_quotient = ((value >> vec2u(1u)) / divisor) << vec2u(1u);
    let leftover = value - even_quotient * divisor;
    return even_quotient + select(vec2u(0u), vec2u(1u), leftover >= divisor);
}

// Returns `value / divisor` for a nonzero `divisor`, the same result as the
// `/` operator, while never dividing a value of 2^31 or more.
//
// Workaround for an Apple Metal shader compiler defect. On Apple Silicon, `/`
// and `%` on `u32` return wrong results when the dividend is a constant the
// compiler can see, from `4294967168` upward, and the divisor is known only
// when the shader runs. For example, `4294967291u / d` with `d == 1u` returns
// `4294967294`. A constant reaches these functions whenever a caller passes a
// literal and the call is inlined. The defect is in Apple's GPU compiler, not
// in wgpu or Naga, and fast math does not affect it. It was observed on an
// Apple M1 Max with macOS 26.5.2 and 26.7.3. Every public unsigned division
// and remainder in Nibe whose dividend may be such a constant goes through
// this function, directly or through `div_floor`.
//
// Halving the dividend keeps the division away from the affected range:
// dividends below 2^31 have given correct results in every probe. Write
// `value = 2m + b`, where `m = value >> 1` and `b` is the low bit, and let
// `m = q1 * divisor + r1` with `r1 < divisor`. Then
// `value = 2 * q1 * divisor + (2 * r1 + b)`, and `2 * r1 + b < 2 * divisor`,
// so the true quotient is `2 * q1` or `2 * q1 + 1`. One comparison of the
// leftover against `divisor` picks between them. `2 * q1 * divisor` is at most
// `value`, so neither the product nor the subtraction overflows. On the
// affected Mac this gave correct results for every constant in the range,
// for scalars and vectors, with divisors up to `4294967295`.
//
// Cost: one extra shift, multiply, subtraction, comparison and select per
// division, on every platform.
//
// TODO: Replace the body with `return value / divisor;` once Apple fixes the
// compiler. To check a macOS release, run
// docs/dev/issues/metal-u32-divmod/nibe_test_probe.test.wesl.j2 as that file
// describes, or `U32DivModRepro.swift` in the same directory; both must pass.
// Then remove the workaround notes from docs/known_issues.md.
fn floor_quotient_vec3u(value: vec3u, divisor: vec3u) -> vec3u {
    let even_quotient = ((value >> vec3u(1u)) / divisor) << vec3u(1u);
    let leftover = value - even_quotient * divisor;
    return even_quotient + select(vec3u(0u), vec3u(1u), leftover >= divisor);
}

// Returns `value / divisor` for a nonzero `divisor`, the same result as the
// `/` operator, while never dividing a value of 2^31 or more.
//
// Workaround for an Apple Metal shader compiler defect. On Apple Silicon, `/`
// and `%` on `u32` return wrong results when the dividend is a constant the
// compiler can see, from `4294967168` upward, and the divisor is known only
// when the shader runs. For example, `4294967291u / d` with `d == 1u` returns
// `4294967294`. A constant reaches these functions whenever a caller passes a
// literal and the call is inlined. The defect is in Apple's GPU compiler, not
// in wgpu or Naga, and fast math does not affect it. It was observed on an
// Apple M1 Max with macOS 26.5.2 and 26.7.3. Every public unsigned division
// and remainder in Nibe whose dividend may be such a constant goes through
// this function, directly or through `div_floor`.
//
// Halving the dividend keeps the division away from the affected range:
// dividends below 2^31 have given correct results in every probe. Write
// `value = 2m + b`, where `m = value >> 1` and `b` is the low bit, and let
// `m = q1 * divisor + r1` with `r1 < divisor`. Then
// `value = 2 * q1 * divisor + (2 * r1 + b)`, and `2 * r1 + b < 2 * divisor`,
// so the true quotient is `2 * q1` or `2 * q1 + 1`. One comparison of the
// leftover against `divisor` picks between them. `2 * q1 * divisor` is at most
// `value`, so neither the product nor the subtraction overflows. On the
// affected Mac this gave correct results for every constant in the range,
// for scalars and vectors, with divisors up to `4294967295`.
//
// Cost: one extra shift, multiply, subtraction, comparison and select per
// division, on every platform.
//
// TODO: Replace the body with `return value / divisor;` once Apple fixes the
// compiler. To check a macOS release, run
// docs/dev/issues/metal-u32-divmod/nibe_test_probe.test.wesl.j2 as that file
// describes, or `U32DivModRepro.swift` in the same directory; both must pass.
// Then remove the workaround notes from docs/known_issues.md.
fn floor_quotient_vec4u(value: vec4u, divisor: vec4u) -> vec4u {
    let even_quotient = ((value >> vec4u(1u)) / divisor) << vec4u(1u);
    let leftover = value - even_quotient * divisor;
    return even_quotient + select(vec4u(0u), vec4u(1u), leftover >= divisor);
}

/// Ceiling division: `value / divisor`, rounded up toward positive infinity,
/// without the overflow of the usual `(value + divisor - 1) / divisor` trick.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// The one quotient that doesn't fit in `i32`, `-2147483648 / -1`, returns
/// `-2147483648`, following WGSL's rule for that division.
///
/// @family div_ceil
/// @variant type=i32
@must_use public fn div_ceil_i32(value: i32, divisor: i32) -> i32 {
    // `/` rounds toward zero, so only a positive, inexact quotient needs one
    // added. The remainder takes the sign of `value`, so that happens when the
    // remainder and divisor have the same sign.
    let remainder = value % divisor;
    let round_up = (remainder != 0i) & ((remainder > 0i) == (divisor > 0i));
    return value / divisor + select(0i, 1i, round_up);
}

/// Ceiling division: `value / divisor`, rounded up toward positive infinity,
/// without the overflow of the usual `(value + divisor - 1) / divisor` trick.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// @family div_ceil
/// @variant type=u32
@must_use public fn div_ceil_u32(value: u32, divisor: u32) -> u32 {
    // `floor_quotient` works around an Apple Metal compiler defect; see there.
    let quotient = floor_quotient_u32(value, divisor);
    return quotient + select(0u, 1u, value - quotient * divisor != 0u);
}

/// Ceiling division: `value / divisor`, rounded up toward positive infinity,
/// without the overflow of the usual `(value + divisor - 1) / divisor` trick.
///
/// Divides each component using the matching component of `divisor`.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// The one quotient that doesn't fit in `i32`, `-2147483648 / -1`, returns
/// `-2147483648`, following WGSL's rule for that division.
///
/// @family div_ceil
/// @variant type=vec2i
@must_use public fn div_ceil_vec2i(value: vec2i, divisor: vec2i) -> vec2i {
    // `/` rounds toward zero, so only a positive, inexact quotient needs one
    // added. The remainder takes the sign of `value`, so that happens when the
    // remainder and divisor have the same sign.
    let remainder = value % divisor;
    let round_up = (remainder != vec2i(0i)) & ((remainder > vec2i(0i)) == (divisor > vec2i(0i)));
    return value / divisor + select(vec2i(0i), vec2i(1i), round_up);
}

/// Ceiling division: `value / divisor`, rounded up toward positive infinity,
/// without the overflow of the usual `(value + divisor - 1) / divisor` trick.
///
/// Divides each component using the matching component of `divisor`.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// @family div_ceil
/// @variant type=vec2u
@must_use public fn div_ceil_vec2u(value: vec2u, divisor: vec2u) -> vec2u {
    // `floor_quotient` works around an Apple Metal compiler defect; see there.
    let quotient = floor_quotient_vec2u(value, divisor);
    return quotient + select(vec2u(0u), vec2u(1u), value - quotient * divisor != vec2u(0u));
}

/// Ceiling division: `value / divisor`, rounded up toward positive infinity,
/// without the overflow of the usual `(value + divisor - 1) / divisor` trick.
///
/// Divides each component using the matching component of `divisor`.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// The one quotient that doesn't fit in `i32`, `-2147483648 / -1`, returns
/// `-2147483648`, following WGSL's rule for that division.
///
/// @family div_ceil
/// @variant type=vec3i
@must_use public fn div_ceil_vec3i(value: vec3i, divisor: vec3i) -> vec3i {
    // `/` rounds toward zero, so only a positive, inexact quotient needs one
    // added. The remainder takes the sign of `value`, so that happens when the
    // remainder and divisor have the same sign.
    let remainder = value % divisor;
    let round_up = (remainder != vec3i(0i)) & ((remainder > vec3i(0i)) == (divisor > vec3i(0i)));
    return value / divisor + select(vec3i(0i), vec3i(1i), round_up);
}

/// Ceiling division: `value / divisor`, rounded up toward positive infinity,
/// without the overflow of the usual `(value + divisor - 1) / divisor` trick.
///
/// Divides each component using the matching component of `divisor`.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// @family div_ceil
/// @variant type=vec3u
@must_use public fn div_ceil_vec3u(value: vec3u, divisor: vec3u) -> vec3u {
    // `floor_quotient` works around an Apple Metal compiler defect; see there.
    let quotient = floor_quotient_vec3u(value, divisor);
    return quotient + select(vec3u(0u), vec3u(1u), value - quotient * divisor != vec3u(0u));
}

/// Ceiling division: `value / divisor`, rounded up toward positive infinity,
/// without the overflow of the usual `(value + divisor - 1) / divisor` trick.
///
/// Divides each component using the matching component of `divisor`.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// The one quotient that doesn't fit in `i32`, `-2147483648 / -1`, returns
/// `-2147483648`, following WGSL's rule for that division.
///
/// @family div_ceil
/// @variant type=vec4i
@must_use public fn div_ceil_vec4i(value: vec4i, divisor: vec4i) -> vec4i {
    // `/` rounds toward zero, so only a positive, inexact quotient needs one
    // added. The remainder takes the sign of `value`, so that happens when the
    // remainder and divisor have the same sign.
    let remainder = value % divisor;
    let round_up = (remainder != vec4i(0i)) & ((remainder > vec4i(0i)) == (divisor > vec4i(0i)));
    return value / divisor + select(vec4i(0i), vec4i(1i), round_up);
}

/// Ceiling division: `value / divisor`, rounded up toward positive infinity,
/// without the overflow of the usual `(value + divisor - 1) / divisor` trick.
///
/// Divides each component using the matching component of `divisor`.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// @family div_ceil
/// @variant type=vec4u
@must_use public fn div_ceil_vec4u(value: vec4u, divisor: vec4u) -> vec4u {
    // `floor_quotient` works around an Apple Metal compiler defect; see there.
    let quotient = floor_quotient_vec4u(value, divisor);
    return quotient + select(vec4u(0u), vec4u(1u), value - quotient * divisor != vec4u(0u));
}

/// Returns `value / divisor` rounded down toward negative infinity.
///
/// Requires every component of `divisor` to be nonzero.
///
/// The unrepresentable quotient `-2147483648 / -1` returns `-2147483648`, following
/// WGSL's signed division rule. All other quotients are representable.
///
/// @family div_floor
/// @variant type=i32
@must_use public fn div_floor_i32(value: i32, divisor: i32) -> i32 {
    // Truncating division needs correction only for a negative, inexact quotient.
    // Compare signs without multiplying or negating either operand.
    let remainder = value % divisor;
    let round_down = (remainder != 0i) & ((remainder < 0i) != (divisor < 0i));
    return value / divisor - select(0i, 1i, round_down);
}

/// Returns `value / divisor` rounded down toward negative infinity.
///
/// Requires every component of `divisor` to be nonzero.
///
/// @family div_floor
/// @variant type=u32
@must_use public fn div_floor_u32(value: u32, divisor: u32) -> u32 {
    // `floor_quotient` works around an Apple Metal compiler defect; see there.
    return floor_quotient_u32(value, divisor);
}

/// Returns `value / divisor` rounded down toward negative infinity.
///
/// Divides each component using the matching component of `divisor`.
///
/// Requires every component of `divisor` to be nonzero.
///
/// The unrepresentable quotient `-2147483648 / -1` returns `-2147483648`, following
/// WGSL's signed division rule. All other quotients are representable.
///
/// @family div_floor
/// @variant type=vec2i
@must_use public fn div_floor_vec2i(value: vec2i, divisor: vec2i) -> vec2i {
    // Truncating division needs correction only for a negative, inexact quotient.
    // Compare signs without multiplying or negating either operand.
    let remainder = value % divisor;
    let round_down = (remainder != vec2i(0i)) & ((remainder < vec2i(0i)) != (divisor < vec2i(0i)));
    return value / divisor - select(vec2i(0i), vec2i(1i), round_down);
}

/// Returns `value / divisor` rounded down toward negative infinity.
///
/// Divides each component using the matching component of `divisor`.
///
/// Requires every component of `divisor` to be nonzero.
///
/// @family div_floor
/// @variant type=vec2u
@must_use public fn div_floor_vec2u(value: vec2u, divisor: vec2u) -> vec2u {
    // `floor_quotient` works around an Apple Metal compiler defect; see there.
    return floor_quotient_vec2u(value, divisor);
}

/// Returns `value / divisor` rounded down toward negative infinity.
///
/// Divides each component using the matching component of `divisor`.
///
/// Requires every component of `divisor` to be nonzero.
///
/// The unrepresentable quotient `-2147483648 / -1` returns `-2147483648`, following
/// WGSL's signed division rule. All other quotients are representable.
///
/// @family div_floor
/// @variant type=vec3i
@must_use public fn div_floor_vec3i(value: vec3i, divisor: vec3i) -> vec3i {
    // Truncating division needs correction only for a negative, inexact quotient.
    // Compare signs without multiplying or negating either operand.
    let remainder = value % divisor;
    let round_down = (remainder != vec3i(0i)) & ((remainder < vec3i(0i)) != (divisor < vec3i(0i)));
    return value / divisor - select(vec3i(0i), vec3i(1i), round_down);
}

/// Returns `value / divisor` rounded down toward negative infinity.
///
/// Divides each component using the matching component of `divisor`.
///
/// Requires every component of `divisor` to be nonzero.
///
/// @family div_floor
/// @variant type=vec3u
@must_use public fn div_floor_vec3u(value: vec3u, divisor: vec3u) -> vec3u {
    // `floor_quotient` works around an Apple Metal compiler defect; see there.
    return floor_quotient_vec3u(value, divisor);
}

/// Returns `value / divisor` rounded down toward negative infinity.
///
/// Divides each component using the matching component of `divisor`.
///
/// Requires every component of `divisor` to be nonzero.
///
/// The unrepresentable quotient `-2147483648 / -1` returns `-2147483648`, following
/// WGSL's signed division rule. All other quotients are representable.
///
/// @family div_floor
/// @variant type=vec4i
@must_use public fn div_floor_vec4i(value: vec4i, divisor: vec4i) -> vec4i {
    // Truncating division needs correction only for a negative, inexact quotient.
    // Compare signs without multiplying or negating either operand.
    let remainder = value % divisor;
    let round_down = (remainder != vec4i(0i)) & ((remainder < vec4i(0i)) != (divisor < vec4i(0i)));
    return value / divisor - select(vec4i(0i), vec4i(1i), round_down);
}

/// Returns `value / divisor` rounded down toward negative infinity.
///
/// Divides each component using the matching component of `divisor`.
///
/// Requires every component of `divisor` to be nonzero.
///
/// @family div_floor
/// @variant type=vec4u
@must_use public fn div_floor_vec4u(value: vec4u, divisor: vec4u) -> vec4u {
    // `floor_quotient` works around an Apple Metal compiler defect; see there.
    return floor_quotient_vec4u(value, divisor);
}

/// Euclidean quotient: `value / divisor`, rounded so that the matching
/// `rem_euclid` is never negative. For a positive divisor this rounds down.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// The one quotient that doesn't fit in `i32`, `-2147483648 / -1`, returns
/// `-2147483648`, following WGSL's rule for that division.
///
/// @family div_euclid
/// @variant type=i32
@must_use public fn div_euclid_i32(value: i32, divisor: i32) -> i32 {
    // `/` rounds toward zero, which leaves a negative remainder when `value` is
    // negative and the division is inexact. Step the quotient one unit away
    // from the divisor's sign to make the remainder positive.
    let quotient = value / divisor;
    return quotient - select(0i, sign(divisor), value % divisor < 0i);
}

/// Euclidean remainder: the part of `value` left after `div_euclid`, always in
/// `0 <= result <` the mathematical magnitude of `divisor`, including a minimum
/// signed divisor.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// @family rem_euclid
/// @variant type=i32
@must_use public fn rem_euclid_i32(value: i32, divisor: i32) -> i32 {
    // Shift a negative `%` result up by `abs(divisor)`. For a divisor of
    // `-2147483648`, `abs()` returns the divisor unchanged, and the wrapping add
    // still gives the right result.
    let remainder = value % divisor;
    return remainder + select(0i, abs(divisor), remainder < 0i);
}

/// Euclidean quotient: `value / divisor`, rounded so that the matching
/// `rem_euclid` is never negative. For a positive divisor this rounds down.
///
/// Divides each component using the matching component of `divisor`.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// The one quotient that doesn't fit in `i32`, `-2147483648 / -1`, returns
/// `-2147483648`, following WGSL's rule for that division.
///
/// @family div_euclid
/// @variant type=vec2i
@must_use public fn div_euclid_vec2i(value: vec2i, divisor: vec2i) -> vec2i {
    // `/` rounds toward zero, which leaves a negative remainder when `value` is
    // negative and the division is inexact. Step the quotient one unit away
    // from the divisor's sign to make the remainder positive.
    let quotient = value / divisor;
    return quotient - select(vec2i(0i), sign(divisor), value % divisor < vec2i(0i));
}

/// Euclidean remainder: the part of `value` left after `div_euclid`, always in
/// `0 <= result <` the mathematical magnitude of `divisor`, including a minimum
/// signed divisor.
///
/// Computes each remainder using the matching component of `divisor`.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// @family rem_euclid
/// @variant type=vec2i
@must_use public fn rem_euclid_vec2i(value: vec2i, divisor: vec2i) -> vec2i {
    // Shift a negative `%` result up by `abs(divisor)`. For a divisor of
    // `-2147483648`, `abs()` returns the divisor unchanged, and the wrapping add
    // still gives the right result.
    let remainder = value % divisor;
    return remainder + select(vec2i(0i), abs(divisor), remainder < vec2i(0i));
}

/// Euclidean quotient: `value / divisor`, rounded so that the matching
/// `rem_euclid` is never negative. For a positive divisor this rounds down.
///
/// Divides each component using the matching component of `divisor`.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// The one quotient that doesn't fit in `i32`, `-2147483648 / -1`, returns
/// `-2147483648`, following WGSL's rule for that division.
///
/// @family div_euclid
/// @variant type=vec3i
@must_use public fn div_euclid_vec3i(value: vec3i, divisor: vec3i) -> vec3i {
    // `/` rounds toward zero, which leaves a negative remainder when `value` is
    // negative and the division is inexact. Step the quotient one unit away
    // from the divisor's sign to make the remainder positive.
    let quotient = value / divisor;
    return quotient - select(vec3i(0i), sign(divisor), value % divisor < vec3i(0i));
}

/// Euclidean remainder: the part of `value` left after `div_euclid`, always in
/// `0 <= result <` the mathematical magnitude of `divisor`, including a minimum
/// signed divisor.
///
/// Computes each remainder using the matching component of `divisor`.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// @family rem_euclid
/// @variant type=vec3i
@must_use public fn rem_euclid_vec3i(value: vec3i, divisor: vec3i) -> vec3i {
    // Shift a negative `%` result up by `abs(divisor)`. For a divisor of
    // `-2147483648`, `abs()` returns the divisor unchanged, and the wrapping add
    // still gives the right result.
    let remainder = value % divisor;
    return remainder + select(vec3i(0i), abs(divisor), remainder < vec3i(0i));
}

/// Euclidean quotient: `value / divisor`, rounded so that the matching
/// `rem_euclid` is never negative. For a positive divisor this rounds down.
///
/// Divides each component using the matching component of `divisor`.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// The one quotient that doesn't fit in `i32`, `-2147483648 / -1`, returns
/// `-2147483648`, following WGSL's rule for that division.
///
/// @family div_euclid
/// @variant type=vec4i
@must_use public fn div_euclid_vec4i(value: vec4i, divisor: vec4i) -> vec4i {
    // `/` rounds toward zero, which leaves a negative remainder when `value` is
    // negative and the division is inexact. Step the quotient one unit away
    // from the divisor's sign to make the remainder positive.
    let quotient = value / divisor;
    return quotient - select(vec4i(0i), sign(divisor), value % divisor < vec4i(0i));
}

/// Euclidean remainder: the part of `value` left after `div_euclid`, always in
/// `0 <= result <` the mathematical magnitude of `divisor`, including a minimum
/// signed divisor.
///
/// Computes each remainder using the matching component of `divisor`.
///
/// Preconditions: every component of `divisor` must be nonzero.
///
/// @family rem_euclid
/// @variant type=vec4i
@must_use public fn rem_euclid_vec4i(value: vec4i, divisor: vec4i) -> vec4i {
    // Shift a negative `%` result up by `abs(divisor)`. For a divisor of
    // `-2147483648`, `abs()` returns the divisor unchanged, and the wrapping add
    // still gives the right result.
    let remainder = value % divisor;
    return remainder + select(vec4i(0i), abs(divisor), remainder < vec4i(0i));
}
