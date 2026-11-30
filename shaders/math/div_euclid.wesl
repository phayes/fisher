// Generated from src/shaders/math/div_euclid.wesl.j2. Do not edit.
//! Euclidean division for signed integers: div_euclid and rem_euclid.
//!
//! The nonnegative remainder is useful for wrapping indices that can go negative.
//! Mathematically, value = quotient * divisor + remainder, except for the
//! unrepresentable signed-minimum / -1 quotient. The identity still holds with
//! wrapping integer arithmetic in that case. Remainder bounds use the mathematical
//! magnitude of divisor, which can exceed the signed integer range.
//! For unsigned integers, `/` and `%` already give Euclidean division.


/// Euclidean quotient: value / divisor, rounded so that the matching
/// rem_euclid is never negative. For a positive divisor this rounds down.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// The one quotient that doesn't fit in i32, -2147483648 / -1, returns
/// -2147483648, following WGSL's rule for that division.
///
/// @family div_euclid
/// @variant type=i32
@must_use
public fn div_euclid_i32(value: i32, divisor: i32) -> i32 {
    // `/` rounds toward zero, which leaves a negative remainder when value is
    // negative and the division is inexact. Step the quotient one unit away
    // from the divisor's sign to make the remainder positive.
    let quotient = value / divisor;
    return quotient - select(0i, sign(divisor), value % divisor < 0i);
}

/// Euclidean remainder: the part of value left after div_euclid, always in
/// 0 <= result < the mathematical magnitude of divisor, including a minimum
/// signed divisor. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// @family rem_euclid
/// @variant type=i32
@must_use
public fn rem_euclid_i32(value: i32, divisor: i32) -> i32 {
    // Shift a negative `%` result up by abs(divisor). For a divisor of
    // -2147483648, abs() returns the divisor unchanged, and the wrapping add
    // still gives the right result.
    let remainder = value % divisor;
    return remainder + select(0i, abs(divisor), remainder < 0i);
}


/// Euclidean quotient: value / divisor, rounded so that the matching
/// rem_euclid is never negative. For a positive divisor this rounds down.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// The one quotient that doesn't fit in i32, -2147483648 / -1, returns
/// -2147483648, following WGSL's rule for that division.
///
/// @family div_euclid
/// @variant type=vec2i
@must_use
public fn div_euclid_vec2i(value: vec2i, divisor: vec2i) -> vec2i {
    // `/` rounds toward zero, which leaves a negative remainder when value is
    // negative and the division is inexact. Step the quotient one unit away
    // from the divisor's sign to make the remainder positive.
    let quotient = value / divisor;
    return quotient - select(vec2i(0i), sign(divisor), value % divisor < vec2i(0i));
}

/// Euclidean remainder: the part of value left after div_euclid, always in
/// 0 <= result < the mathematical magnitude of divisor, including a minimum
/// signed divisor. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// @family rem_euclid
/// @variant type=vec2i
@must_use
public fn rem_euclid_vec2i(value: vec2i, divisor: vec2i) -> vec2i {
    // Shift a negative `%` result up by abs(divisor). For a divisor of
    // -2147483648, abs() returns the divisor unchanged, and the wrapping add
    // still gives the right result.
    let remainder = value % divisor;
    return remainder + select(vec2i(0i), abs(divisor), remainder < vec2i(0i));
}


/// Euclidean quotient: value / divisor, rounded so that the matching
/// rem_euclid is never negative. For a positive divisor this rounds down.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// The one quotient that doesn't fit in i32, -2147483648 / -1, returns
/// -2147483648, following WGSL's rule for that division.
///
/// @family div_euclid
/// @variant type=vec3i
@must_use
public fn div_euclid_vec3i(value: vec3i, divisor: vec3i) -> vec3i {
    // `/` rounds toward zero, which leaves a negative remainder when value is
    // negative and the division is inexact. Step the quotient one unit away
    // from the divisor's sign to make the remainder positive.
    let quotient = value / divisor;
    return quotient - select(vec3i(0i), sign(divisor), value % divisor < vec3i(0i));
}

/// Euclidean remainder: the part of value left after div_euclid, always in
/// 0 <= result < the mathematical magnitude of divisor, including a minimum
/// signed divisor. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// @family rem_euclid
/// @variant type=vec3i
@must_use
public fn rem_euclid_vec3i(value: vec3i, divisor: vec3i) -> vec3i {
    // Shift a negative `%` result up by abs(divisor). For a divisor of
    // -2147483648, abs() returns the divisor unchanged, and the wrapping add
    // still gives the right result.
    let remainder = value % divisor;
    return remainder + select(vec3i(0i), abs(divisor), remainder < vec3i(0i));
}


/// Euclidean quotient: value / divisor, rounded so that the matching
/// rem_euclid is never negative. For a positive divisor this rounds down.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// The one quotient that doesn't fit in i32, -2147483648 / -1, returns
/// -2147483648, following WGSL's rule for that division.
///
/// @family div_euclid
/// @variant type=vec4i
@must_use
public fn div_euclid_vec4i(value: vec4i, divisor: vec4i) -> vec4i {
    // `/` rounds toward zero, which leaves a negative remainder when value is
    // negative and the division is inexact. Step the quotient one unit away
    // from the divisor's sign to make the remainder positive.
    let quotient = value / divisor;
    return quotient - select(vec4i(0i), sign(divisor), value % divisor < vec4i(0i));
}

/// Euclidean remainder: the part of value left after div_euclid, always in
/// 0 <= result < the mathematical magnitude of divisor, including a minimum
/// signed divisor. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// @family rem_euclid
/// @variant type=vec4i
@must_use
public fn rem_euclid_vec4i(value: vec4i, divisor: vec4i) -> vec4i {
    // Shift a negative `%` result up by abs(divisor). For a divisor of
    // -2147483648, abs() returns the divisor unchanged, and the wrapping add
    // still gives the right result.
    let remainder = value % divisor;
    return remainder + select(vec4i(0i), abs(divisor), remainder < vec4i(0i));
}
