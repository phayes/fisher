// Generated from src/shaders/math/div_euclid.wesl.j2. Do not edit.
// Euclidean division for signed integers: div_euclid and rem_euclid.
//
// rem_euclid is never negative, unlike WGSL's `%`, whose result takes the
// sign of the value. That makes it the right choice for wrapping indices that
// can go negative, such as grid cells, ring buffers or tiled coordinates.
// For every value and nonzero divisor:
//     div_euclid(value, divisor) * divisor + rem_euclid(value, divisor) == value
//     0 <= rem_euclid(value, divisor) < abs(divisor)
// For unsigned integers, `/` and `%` already behave this way.


// Euclidean quotient: value / divisor, rounded so that the matching
// rem_euclid is never negative. For a positive divisor this rounds down.
// Vectors divide each component separately.
// Preconditions: every component of divisor must be nonzero.
// The one quotient that doesn't fit in i32, -2147483648 / -1, returns
// -2147483648, following WGSL's rule for that division.
//
// Type: i32
public fn div_euclid_i32(value: i32, divisor: i32) -> i32 {
    // `/` rounds toward zero, which leaves a negative remainder when value is
    // negative and the division is inexact. Step the quotient one unit away
    // from the divisor's sign to make the remainder positive.
    let quotient = value / divisor;
    return quotient - select(0i, sign(divisor), value % divisor < 0i);
}

// Euclidean remainder: the part of value left after div_euclid, always in
// 0 <= result < abs(divisor). Vectors work on each component separately.
// Preconditions: every component of divisor must be nonzero.
//
// Type: i32
public fn rem_euclid_i32(value: i32, divisor: i32) -> i32 {
    // Shift a negative `%` result up by abs(divisor). For a divisor of
    // -2147483648, abs() returns the divisor unchanged, and the wrapping add
    // still gives the right result.
    let remainder = value % divisor;
    return remainder + select(0i, abs(divisor), remainder < 0i);
}


// Euclidean quotient: value / divisor, rounded so that the matching
// rem_euclid is never negative. For a positive divisor this rounds down.
// Vectors divide each component separately.
// Preconditions: every component of divisor must be nonzero.
// The one quotient that doesn't fit in i32, -2147483648 / -1, returns
// -2147483648, following WGSL's rule for that division.
//
// Type: vec2i
public fn div_euclid_vec2i(value: vec2i, divisor: vec2i) -> vec2i {
    // `/` rounds toward zero, which leaves a negative remainder when value is
    // negative and the division is inexact. Step the quotient one unit away
    // from the divisor's sign to make the remainder positive.
    let quotient = value / divisor;
    return quotient - select(vec2i(0i), sign(divisor), value % divisor < vec2i(0i));
}

// Euclidean remainder: the part of value left after div_euclid, always in
// 0 <= result < abs(divisor). Vectors work on each component separately.
// Preconditions: every component of divisor must be nonzero.
//
// Type: vec2i
public fn rem_euclid_vec2i(value: vec2i, divisor: vec2i) -> vec2i {
    // Shift a negative `%` result up by abs(divisor). For a divisor of
    // -2147483648, abs() returns the divisor unchanged, and the wrapping add
    // still gives the right result.
    let remainder = value % divisor;
    return remainder + select(vec2i(0i), abs(divisor), remainder < vec2i(0i));
}


// Euclidean quotient: value / divisor, rounded so that the matching
// rem_euclid is never negative. For a positive divisor this rounds down.
// Vectors divide each component separately.
// Preconditions: every component of divisor must be nonzero.
// The one quotient that doesn't fit in i32, -2147483648 / -1, returns
// -2147483648, following WGSL's rule for that division.
//
// Type: vec3i
public fn div_euclid_vec3i(value: vec3i, divisor: vec3i) -> vec3i {
    // `/` rounds toward zero, which leaves a negative remainder when value is
    // negative and the division is inexact. Step the quotient one unit away
    // from the divisor's sign to make the remainder positive.
    let quotient = value / divisor;
    return quotient - select(vec3i(0i), sign(divisor), value % divisor < vec3i(0i));
}

// Euclidean remainder: the part of value left after div_euclid, always in
// 0 <= result < abs(divisor). Vectors work on each component separately.
// Preconditions: every component of divisor must be nonzero.
//
// Type: vec3i
public fn rem_euclid_vec3i(value: vec3i, divisor: vec3i) -> vec3i {
    // Shift a negative `%` result up by abs(divisor). For a divisor of
    // -2147483648, abs() returns the divisor unchanged, and the wrapping add
    // still gives the right result.
    let remainder = value % divisor;
    return remainder + select(vec3i(0i), abs(divisor), remainder < vec3i(0i));
}


// Euclidean quotient: value / divisor, rounded so that the matching
// rem_euclid is never negative. For a positive divisor this rounds down.
// Vectors divide each component separately.
// Preconditions: every component of divisor must be nonzero.
// The one quotient that doesn't fit in i32, -2147483648 / -1, returns
// -2147483648, following WGSL's rule for that division.
//
// Type: vec4i
public fn div_euclid_vec4i(value: vec4i, divisor: vec4i) -> vec4i {
    // `/` rounds toward zero, which leaves a negative remainder when value is
    // negative and the division is inexact. Step the quotient one unit away
    // from the divisor's sign to make the remainder positive.
    let quotient = value / divisor;
    return quotient - select(vec4i(0i), sign(divisor), value % divisor < vec4i(0i));
}

// Euclidean remainder: the part of value left after div_euclid, always in
// 0 <= result < abs(divisor). Vectors work on each component separately.
// Preconditions: every component of divisor must be nonzero.
//
// Type: vec4i
public fn rem_euclid_vec4i(value: vec4i, divisor: vec4i) -> vec4i {
    // Shift a negative `%` result up by abs(divisor). For a divisor of
    // -2147483648, abs() returns the divisor unchanged, and the wrapping add
    // still gives the right result.
    let remainder = value % divisor;
    return remainder + select(vec4i(0i), abs(divisor), remainder < vec4i(0i));
}
