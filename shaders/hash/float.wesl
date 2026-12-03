// Generated from src/shaders/hash/float.wesl.j2. Do not edit.
//! Convert integer hashes to [floating-point](https://en.wikipedia.org/wiki/Floating-point_arithmetic) values with `hash_to_unit` and
//! `hash_to_signed_unit`.
//!
//! - `hash_to_unit` returns a value at least `0.0` and always below `1.0`, a
//!   useful range for [pseudo-random](https://en.wikipedia.org/wiki/Pseudorandom_number_generator) positions, small sampling offsets, or
//!   probability thresholds.
//! - `hash_to_signed_unit` returns a value at least `-1.0` and always below
//!   `1.0`, for offsets, jitter or noise values centred on zero.
//!
//! Vector inputs are converted one component at a time.
//!
//! These conversions do not scramble the input. For pseudo-random results,
//! pass a hash, such as one from `nibe_gpu::hash::integer`, rather than a raw
//! counter or coordinate. Both ignore the low 8 bits, so inputs from `0`
//! through `255` all map to `0.0`.

/// Returns a floating-point value from hash bits, at least `0.0` and strictly
/// below `1.0`.
///
/// Uses the top 24 bits and ignores the low 8 bits. The result is exactly
/// `(bits >> 8) * 2^-24`, with a step of 2^-24 (about 5.96e-8) between
/// possible values. Every result is an exact whole multiple of that step,
/// with no rounding. The largest result is `0.99999994` (`1 - 2^-24`).
/// Uniformly distributed input bits give equal chances for each of the 2^24
/// possible results.
///
/// @family hash_to_unit
/// @variant type=f32
@must_use public fn hash_to_unit_f32(bits: u32) -> f32 {
    // Keeping 24 bits makes the integer-to-float conversion exact. Scaling
    // by 2^-24 is also exact and keeps the result below one.
    return f32(bits >> 8u) * 5.9604644775390625e-8;
}

/// Returns a floating-point value from hash bits, at least `0.0` and strictly
/// below `1.0`.
///
/// Works on each component separately.
///
/// Uses the top 24 bits and ignores the low 8 bits. The result is exactly
/// `(bits >> 8) * 2^-24`, with a step of 2^-24 (about 5.96e-8) between
/// possible values. Every result is an exact whole multiple of that step,
/// with no rounding. The largest result is `0.99999994` (`1 - 2^-24`).
/// Uniformly distributed input bits give equal chances for each of the 2^24
/// possible results.
///
/// @family hash_to_unit
/// @variant type=vec2f
@must_use public fn hash_to_unit_vec2f(bits: vec2u) -> vec2f {
    // Keeping 24 bits makes the integer-to-float conversion exact. Scaling
    // by 2^-24 is also exact and keeps the result below one.
    return vec2f(bits >> vec2u(8u)) * 5.9604644775390625e-8;
}

/// Returns a floating-point value from hash bits, at least `0.0` and strictly
/// below `1.0`.
///
/// Works on each component separately.
///
/// Uses the top 24 bits and ignores the low 8 bits. The result is exactly
/// `(bits >> 8) * 2^-24`, with a step of 2^-24 (about 5.96e-8) between
/// possible values. Every result is an exact whole multiple of that step,
/// with no rounding. The largest result is `0.99999994` (`1 - 2^-24`).
/// Uniformly distributed input bits give equal chances for each of the 2^24
/// possible results.
///
/// @family hash_to_unit
/// @variant type=vec3f
@must_use public fn hash_to_unit_vec3f(bits: vec3u) -> vec3f {
    // Keeping 24 bits makes the integer-to-float conversion exact. Scaling
    // by 2^-24 is also exact and keeps the result below one.
    return vec3f(bits >> vec3u(8u)) * 5.9604644775390625e-8;
}

/// Returns a floating-point value from hash bits, at least `0.0` and strictly
/// below `1.0`.
///
/// Works on each component separately.
///
/// Uses the top 24 bits and ignores the low 8 bits. The result is exactly
/// `(bits >> 8) * 2^-24`, with a step of 2^-24 (about 5.96e-8) between
/// possible values. Every result is an exact whole multiple of that step,
/// with no rounding. The largest result is `0.99999994` (`1 - 2^-24`).
/// Uniformly distributed input bits give equal chances for each of the 2^24
/// possible results.
///
/// @family hash_to_unit
/// @variant type=vec4f
@must_use public fn hash_to_unit_vec4f(bits: vec4u) -> vec4f {
    // Keeping 24 bits makes the integer-to-float conversion exact. Scaling
    // by 2^-24 is also exact and keeps the result below one.
    return vec4f(bits >> vec4u(8u)) * 5.9604644775390625e-8;
}

/// Returns a floating-point value from hash bits, at least `-1.0` and strictly
/// below `1.0`.
///
/// Uses the top 24 bits, read as a signed number, and ignores the low 8 bits.
/// The result is exactly `k * 2^-23` for an integer `k` from `-2^23` to
/// `2^23 - 1`, so the smallest result is `-1.0` and the largest is
/// `0.99999988` (`1 - 2^-23`). Every result is exact, with no rounding.
/// Uniformly distributed input bits give equal chances for each of the 2^24
/// possible results, so the mean is `-2^-24` rather than exactly zero.
///
/// @family hash_to_signed_unit
/// @variant type=f32
@must_use public fn hash_to_signed_unit_f32(bits: u32) -> f32 {
    // An arithmetic shift keeps the sign of the top bit. The 24-bit signed
    // value converts exactly, and scaling by 2^-23 is exact.
    return f32(bitcast<i32>(bits) >> 8u) * 1.1920928955078125e-7;
}

/// Returns a floating-point value from hash bits, at least `-1.0` and strictly
/// below `1.0`.
///
/// Works on each component separately.
///
/// Uses the top 24 bits, read as a signed number, and ignores the low 8 bits.
/// The result is exactly `k * 2^-23` for an integer `k` from `-2^23` to
/// `2^23 - 1`, so the smallest result is `-1.0` and the largest is
/// `0.99999988` (`1 - 2^-23`). Every result is exact, with no rounding.
/// Uniformly distributed input bits give equal chances for each of the 2^24
/// possible results, so the mean is `-2^-24` rather than exactly zero.
///
/// @family hash_to_signed_unit
/// @variant type=vec2f
@must_use public fn hash_to_signed_unit_vec2f(bits: vec2u) -> vec2f {
    // An arithmetic shift keeps the sign of the top bit. The 24-bit signed
    // value converts exactly, and scaling by 2^-23 is exact.
    return vec2f(bitcast<vec2i>(bits) >> vec2u(8u)) * 1.1920928955078125e-7;
}

/// Returns a floating-point value from hash bits, at least `-1.0` and strictly
/// below `1.0`.
///
/// Works on each component separately.
///
/// Uses the top 24 bits, read as a signed number, and ignores the low 8 bits.
/// The result is exactly `k * 2^-23` for an integer `k` from `-2^23` to
/// `2^23 - 1`, so the smallest result is `-1.0` and the largest is
/// `0.99999988` (`1 - 2^-23`). Every result is exact, with no rounding.
/// Uniformly distributed input bits give equal chances for each of the 2^24
/// possible results, so the mean is `-2^-24` rather than exactly zero.
///
/// @family hash_to_signed_unit
/// @variant type=vec3f
@must_use public fn hash_to_signed_unit_vec3f(bits: vec3u) -> vec3f {
    // An arithmetic shift keeps the sign of the top bit. The 24-bit signed
    // value converts exactly, and scaling by 2^-23 is exact.
    return vec3f(bitcast<vec3i>(bits) >> vec3u(8u)) * 1.1920928955078125e-7;
}

/// Returns a floating-point value from hash bits, at least `-1.0` and strictly
/// below `1.0`.
///
/// Works on each component separately.
///
/// Uses the top 24 bits, read as a signed number, and ignores the low 8 bits.
/// The result is exactly `k * 2^-23` for an integer `k` from `-2^23` to
/// `2^23 - 1`, so the smallest result is `-1.0` and the largest is
/// `0.99999988` (`1 - 2^-23`). Every result is exact, with no rounding.
/// Uniformly distributed input bits give equal chances for each of the 2^24
/// possible results, so the mean is `-2^-24` rather than exactly zero.
///
/// @family hash_to_signed_unit
/// @variant type=vec4f
@must_use public fn hash_to_signed_unit_vec4f(bits: vec4u) -> vec4f {
    // An arithmetic shift keeps the sign of the top bit. The 24-bit signed
    // value converts exactly, and scaling by 2^-23 is exact.
    return vec4f(bitcast<vec4i>(bits) >> vec4u(8u)) * 1.1920928955078125e-7;
}
