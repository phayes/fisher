// Generated from src/shaders/math/integer/division.wesl.j2. Do not edit.
//! Integer division and remainder: `div_ceil`, `div_floor`, `div_euclid`, and `rem_euclid`.
//!
//! The Euclidean nonnegative remainder is useful for wrapping indices that can go negative.
//! For Euclidean division, `value = quotient * divisor + remainder`, except for the
//! unrepresentable signed-minimum / `-1` quotient. The identity still holds with
//! wrapping integer arithmetic in that case. Remainder bounds use the mathematical
//! magnitude of `divisor`, which can exceed the signed integer range.
//! For unsigned integers, `/` and `%` already give Euclidean division.

/// Ceiling division: `value / divisor`, rounded up toward positive infinity,
/// without the overflow of the usual `(value + divisor - 1) / divisor` trick.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of `divisor` must be nonzero.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` division and remainder
/// (the amount left over after division). This function returns a wrong result
/// when `value` is a constant from `4294967168` to `4294967294` and `divisor`
/// is known only when the shader runs. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family div_ceil
/// @variant type=u32
@must_use public fn div_ceil_u32(value: u32, divisor: u32) -> u32 {
    return value / divisor + select(0u, 1u, value % divisor != 0u);
}

/// Ceiling division: `value / divisor`, rounded up toward positive infinity,
/// without the overflow of the usual `(value + divisor - 1) / divisor` trick.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of `divisor` must be nonzero.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` division and remainder
/// (the amount left over after division). This function returns a wrong result
/// when `value` is a constant from `4294967168` to `4294967294` and `divisor`
/// is known only when the shader runs. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family div_ceil
/// @variant type=vec2u
@must_use public fn div_ceil_vec2u(value: vec2u, divisor: vec2u) -> vec2u {
    return value / divisor + select(vec2u(0u), vec2u(1u), value % divisor != vec2u(0u));
}

/// Ceiling division: `value / divisor`, rounded up toward positive infinity,
/// without the overflow of the usual `(value + divisor - 1) / divisor` trick.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of `divisor` must be nonzero.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` division and remainder
/// (the amount left over after division). This function returns a wrong result
/// when `value` is a constant from `4294967168` to `4294967294` and `divisor`
/// is known only when the shader runs. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family div_ceil
/// @variant type=vec3u
@must_use public fn div_ceil_vec3u(value: vec3u, divisor: vec3u) -> vec3u {
    return value / divisor + select(vec3u(0u), vec3u(1u), value % divisor != vec3u(0u));
}

/// Ceiling division: `value / divisor`, rounded up toward positive infinity,
/// without the overflow of the usual `(value + divisor - 1) / divisor` trick.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of `divisor` must be nonzero.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` division and remainder
/// (the amount left over after division). This function returns a wrong result
/// when `value` is a constant from `4294967168` to `4294967294` and `divisor`
/// is known only when the shader runs. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family div_ceil
/// @variant type=vec4u
@must_use public fn div_ceil_vec4u(value: vec4u, divisor: vec4u) -> vec4u {
    return value / divisor + select(vec4u(0u), vec4u(1u), value % divisor != vec4u(0u));
}

/// Returns `value / divisor` rounded down toward negative infinity.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `divisor` to be nonzero.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` division and remainder
/// (the amount left over after division). This function returns a wrong result
/// when `value` is a constant from `4294967168` to `4294967294` and `divisor`
/// is known only when the shader runs. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family div_floor
/// @variant type=u32
@must_use public fn div_floor_u32(value: u32, divisor: u32) -> u32 {
    return value / divisor;
}

/// Returns `value / divisor` rounded down toward negative infinity.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `divisor` to be nonzero.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` division and remainder
/// (the amount left over after division). This function returns a wrong result
/// when `value` is a constant from `4294967168` to `4294967294` and `divisor`
/// is known only when the shader runs. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family div_floor
/// @variant type=vec2u
@must_use public fn div_floor_vec2u(value: vec2u, divisor: vec2u) -> vec2u {
    return value / divisor;
}

/// Returns `value / divisor` rounded down toward negative infinity.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `divisor` to be nonzero.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` division and remainder
/// (the amount left over after division). This function returns a wrong result
/// when `value` is a constant from `4294967168` to `4294967294` and `divisor`
/// is known only when the shader runs. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family div_floor
/// @variant type=vec3u
@must_use public fn div_floor_vec3u(value: vec3u, divisor: vec3u) -> vec3u {
    return value / divisor;
}

/// Returns `value / divisor` rounded down toward negative infinity.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `divisor` to be nonzero.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` division and remainder
/// (the amount left over after division). This function returns a wrong result
/// when `value` is a constant from `4294967168` to `4294967294` and `divisor`
/// is known only when the shader runs. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family div_floor
/// @variant type=vec4u
@must_use public fn div_floor_vec4u(value: vec4u, divisor: vec4u) -> vec4u {
    return value / divisor;
}

/// Euclidean quotient: `value / divisor`, rounded so that the matching
/// `rem_euclid` is never negative. For a positive divisor this rounds down.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// signed divisor. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// signed divisor. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// signed divisor. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// signed divisor. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
