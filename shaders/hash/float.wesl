// Generated from src/shaders/hash/float.wesl.j2. Do not edit.
//! Convert integer hashes to floating-point values with `hash_to_unit`.
//!
//! The result is at least `0.0` and always below `1.0`, a useful range for
//! pseudo-random positions, small sampling offsets, or probability thresholds.
//! Vector inputs are converted one component at a time.
//!
//! This conversion does not scramble the input. For pseudo-random results,
//! pass a hash, such as one from `fisher::hash::integer`, rather than a raw
//! counter or coordinate. Inputs from `0` through `255` all map to `0.0`.

/// Returns a floating-point value from hash bits, at least `0.0` and strictly
/// below `1.0`. For vectors, converts each component separately.
///
/// Uses the top 24 bits and ignores the low 8 bits. The result is exactly
/// `(bits >> 8) * 2^-24`, with a step of 2^-24 (about `5.96e-8`) between
/// possible values. Every result is an exact whole multiple of that step,
/// with no rounding. The largest result is `0.99999994` (`1 - 2^-24`).
/// Uniformly distributed input bits give equal chances for each of the 2^24
/// possible results.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every bit pattern.
///
/// @family hash_to_unit
/// @variant type=f32
@must_use public fn hash_to_unit_f32(bits: u32) -> f32 {
    // Keeping 24 bits makes the integer-to-float conversion exact. Scaling
    // by 2^-24 is also exact and keeps the result below one.
    return f32(bits >> 8u) * 5.9604644775390625e-8;
}

/// Returns a floating-point value from hash bits, at least `0.0` and strictly
/// below `1.0`. For vectors, converts each component separately.
///
/// Uses the top 24 bits and ignores the low 8 bits. The result is exactly
/// `(bits >> 8) * 2^-24`, with a step of 2^-24 (about `5.96e-8`) between
/// possible values. Every result is an exact whole multiple of that step,
/// with no rounding. The largest result is `0.99999994` (`1 - 2^-24`).
/// Uniformly distributed input bits give equal chances for each of the 2^24
/// possible results.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every bit pattern.
///
/// @family hash_to_unit
/// @variant type=vec2f
@must_use public fn hash_to_unit_vec2f(bits: vec2u) -> vec2f {
    // Keeping 24 bits makes the integer-to-float conversion exact. Scaling
    // by 2^-24 is also exact and keeps the result below one.
    return vec2f(bits >> vec2u(8u)) * 5.9604644775390625e-8;
}

/// Returns a floating-point value from hash bits, at least `0.0` and strictly
/// below `1.0`. For vectors, converts each component separately.
///
/// Uses the top 24 bits and ignores the low 8 bits. The result is exactly
/// `(bits >> 8) * 2^-24`, with a step of 2^-24 (about `5.96e-8`) between
/// possible values. Every result is an exact whole multiple of that step,
/// with no rounding. The largest result is `0.99999994` (`1 - 2^-24`).
/// Uniformly distributed input bits give equal chances for each of the 2^24
/// possible results.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every bit pattern.
///
/// @family hash_to_unit
/// @variant type=vec3f
@must_use public fn hash_to_unit_vec3f(bits: vec3u) -> vec3f {
    // Keeping 24 bits makes the integer-to-float conversion exact. Scaling
    // by 2^-24 is also exact and keeps the result below one.
    return vec3f(bits >> vec3u(8u)) * 5.9604644775390625e-8;
}

/// Returns a floating-point value from hash bits, at least `0.0` and strictly
/// below `1.0`. For vectors, converts each component separately.
///
/// Uses the top 24 bits and ignores the low 8 bits. The result is exactly
/// `(bits >> 8) * 2^-24`, with a step of 2^-24 (about `5.96e-8`) between
/// possible values. Every result is an exact whole multiple of that step,
/// with no rounding. The largest result is `0.99999994` (`1 - 2^-24`).
/// Uniformly distributed input bits give equal chances for each of the 2^24
/// possible results.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every bit pattern.
///
/// @family hash_to_unit
/// @variant type=vec4f
@must_use public fn hash_to_unit_vec4f(bits: vec4u) -> vec4f {
    // Keeping 24 bits makes the integer-to-float conversion exact. Scaling
    // by 2^-24 is also exact and keeps the result below one.
    return vec4f(bits >> vec4u(8u)) * 5.9604644775390625e-8;
}
