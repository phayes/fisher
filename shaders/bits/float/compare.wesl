// Generated from src/shaders/bits/float/compare.wesl.j2. Do not edit.
//! Comparison of `f32` values stored as their [IEEE-754](https://en.wikipedia.org/wiki/IEEE_754) bit patterns.
//!
//! `same_value_bits` tells whether two `f32` encodings hold the same value, using
//! integer operations only. Use it on bits loaded from storage, such as a buffer
//! declared as `array<u32>`, when the answer must not depend on how a device
//! treats [subnormals](https://en.wikipedia.org/wiki/Subnormal_number) or the [sign of zero](https://en.wikipedia.org/wiki/Signed_zero). For `f32` values already in registers,
//! use `==`.

/// Returns `true` when `a` and `b` encode the same `f32` value.
///
/// Two encodings match when their bits are identical, or when both are zeros:
/// `0x00000000` (`+0.0`) matches `0x80000000` (`-0.0`). Every other pair is unequal.
///
/// Exact for every bit pattern, and differs from float `==` in two ways:
///
/// - Subnormals are compared by their bits, never flushed to zero. A subnormal
///   does not match a zero, or a subnormal with different bits.
/// - A NaN encoding matches an identical NaN encoding, where float `==` would
///   return `false`. NaNs with different bits do not match.
///
/// Infinities match only an infinity of the same sign, as with float `==`.
///
/// Uses only integer operations.
///
/// @family same_value_bits
/// @variant type=u32
@must_use public fn same_value_bits_u32(a: u32, b: u32) -> bool {
    // Both are zeros when neither has a bit set outside the sign bit.
    let both_zero = ((a | b) & 0x7fffffffu) == 0u;
    return (a == b) | both_zero;
}

/// Returns a mask that is `true` in each component where `a` and `b` encode the same `f32` value.
///
/// Pass the mask to `all` to test whether two whole vectors, such as positions,
/// are equal.
///
/// Two encodings match when their bits are identical, or when both are zeros:
/// `0x00000000` (`+0.0`) matches `0x80000000` (`-0.0`). Every other pair is unequal.
///
/// Exact for every bit pattern, and differs from float `==` in two ways:
///
/// - Subnormals are compared by their bits, never flushed to zero. A subnormal
///   does not match a zero, or a subnormal with different bits.
/// - A NaN encoding matches an identical NaN encoding, where float `==` would
///   return `false`. NaNs with different bits do not match.
///
/// Infinities match only an infinity of the same sign, as with float `==`.
///
/// Uses only integer operations.
///
/// @family same_value_bits
/// @variant type=vec2u
@must_use public fn same_value_bits_vec2u(a: vec2u, b: vec2u) -> vec2<bool> {
    // Both are zeros when neither has a bit set outside the sign bit.
    let both_zero = ((a | b) & vec2u(0x7fffffffu)) == vec2u(0u);
    return (a == b) | both_zero;
}

/// Returns a mask that is `true` in each component where `a` and `b` encode the same `f32` value.
///
/// Pass the mask to `all` to test whether two whole vectors, such as positions,
/// are equal.
///
/// Two encodings match when their bits are identical, or when both are zeros:
/// `0x00000000` (`+0.0`) matches `0x80000000` (`-0.0`). Every other pair is unequal.
///
/// Exact for every bit pattern, and differs from float `==` in two ways:
///
/// - Subnormals are compared by their bits, never flushed to zero. A subnormal
///   does not match a zero, or a subnormal with different bits.
/// - A NaN encoding matches an identical NaN encoding, where float `==` would
///   return `false`. NaNs with different bits do not match.
///
/// Infinities match only an infinity of the same sign, as with float `==`.
///
/// Uses only integer operations.
///
/// @family same_value_bits
/// @variant type=vec3u
@must_use public fn same_value_bits_vec3u(a: vec3u, b: vec3u) -> vec3<bool> {
    // Both are zeros when neither has a bit set outside the sign bit.
    let both_zero = ((a | b) & vec3u(0x7fffffffu)) == vec3u(0u);
    return (a == b) | both_zero;
}

/// Returns a mask that is `true` in each component where `a` and `b` encode the same `f32` value.
///
/// Pass the mask to `all` to test whether two whole vectors, such as positions,
/// are equal.
///
/// Two encodings match when their bits are identical, or when both are zeros:
/// `0x00000000` (`+0.0`) matches `0x80000000` (`-0.0`). Every other pair is unequal.
///
/// Exact for every bit pattern, and differs from float `==` in two ways:
///
/// - Subnormals are compared by their bits, never flushed to zero. A subnormal
///   does not match a zero, or a subnormal with different bits.
/// - A NaN encoding matches an identical NaN encoding, where float `==` would
///   return `false`. NaNs with different bits do not match.
///
/// Infinities match only an infinity of the same sign, as with float `==`.
///
/// Uses only integer operations.
///
/// @family same_value_bits
/// @variant type=vec4u
@must_use public fn same_value_bits_vec4u(a: vec4u, b: vec4u) -> vec4<bool> {
    // Both are zeros when neither has a bit set outside the sign bit.
    let both_zero = ((a | b) & vec4u(0x7fffffffu)) == vec4u(0u);
    return (a == b) | both_zero;
}
