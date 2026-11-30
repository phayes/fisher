// Generated from src/shaders/encoding/quantize.wesl.j2. Do not edit.
//! Store values in [0, 1] or [-1, 1] as small integer codes, optionally packed
//! into one `u32`.
//!
//! - `quantize_unorm`: convert floats in [0, 1] to unsigned codes.
//! - `quantize_snorm`: convert floats in [-1, 1] to signed codes.
//! - `dequantize_unorm`: recover floats from unsigned codes.
//! - `dequantize_snorm`: recover floats from signed codes.
//! - `pack_unorm`: pack unsigned normalized values into one `u32`.
//! - `pack_snorm`: pack signed normalized values into one `u32`.
//! - `unpack_unorm`: recover floats from packed unsigned codes.
//! - `unpack_snorm`: recover floats from packed signed codes.
//!
//! Unorm supports `1..=16` bits per code; snorm supports `2..=16`.
//! A one-bit snorm code cannot represent one. Each vector component can have its
//! own width, allowing layouts such as 10-10-10-2 or 5-6-5; fewer bits save space
//! but reduce precision. Packed widths must sum to at most 32 bits.
//!
//! These examples store and recover an 8-bit roughness and a 10-10-10-2 RGBA colour:
//!
//! ```wesl
//! import fisher::encoding::quantize::{
//!     dequantize_unorm_f32, pack_unorm_vec4f, quantize_unorm_f32, unpack_unorm_vec4f,
//! };
//!
//! fn roughness_round_trip(roughness: f32) -> f32 {
//!     // A roughness of 0.3 becomes code 77u and reads back as about 0.30196
//!     // (77 / 255). The limited storage precision changes the value slightly.
//!     let code = quantize_unorm_f32(roughness, 8u);
//!     return dequantize_unorm_f32(code, 8u);
//! }
//!
//! fn colour_round_trip(colour: vec4f) -> vec4f {
//!     // The colour vec4f(1.0, 0.0, 0.5, 1.0) is stored as 0xE00003FFu.
//!     // It reads back as red 1.0, green 0.0, blue about 0.50049
//!     // (512 / 1023), and alpha 1.0.
//!     let fields = vec4u(10u, 10u, 10u, 2u);
//!     let packed = pack_unorm_vec4f(colour, fields);
//!     return unpack_unorm_vec4f(packed, fields);
//! }
//! ```
//!
//! For fixed layouts, use WGSL's `pack4x8unorm`, `pack4x8snorm`, `pack2x16unorm`,
//! or `pack2x16snorm` and their matching unpack builtins.

// Returns the exact integer result of `floor(magnitude * scale + 0.5)`. Each
// component of `magnitude` must be in [0, 1], and each component of `scale` must be
// below 2^16. Zero and subnormal inputs return `0`.
fn round_scaled_f32(magnitude: f32, scale: u32) -> u32 {
    // Extract the `significand` and divisor; cap `shift` to map subnormals to zero.
    let bits = bitcast<u32>(magnitude);
    let biased_exponent = (bits >> 23u) & u32(0xFFu);
    let significand = (bits & u32(0x7FFFFFu)) | u32(0x800000u);
    let shift = min(150u - biased_exponent, 47u);

    // Keep bits `16` and above of `significand * scale` without overflow.
    let low_product = (significand & u32(0xFFFFu)) * scale;
    let high = (significand >> 16u) * scale + (low_product >> 16u);

    // Round ties up; the discarded low bits cannot affect rounding.
    let half = 1u << (shift - 17u);
    return (high + half) >> (shift - 16u);
}

// Returns the exact integer result of `floor(magnitude * scale + 0.5)`. Each
// component of `magnitude` must be in [0, 1], and each component of `scale` must be
// below 2^16. Zero and subnormal inputs return `0`.
fn round_scaled_vec2f(magnitude: vec2f, scale: vec2u) -> vec2u {
    // Extract the `significand` and divisor; cap `shift` to map subnormals to zero.
    let bits = bitcast<vec2u>(magnitude);
    let biased_exponent = (bits >> vec2u(23u)) & vec2u(0xFFu);
    let significand = (bits & vec2u(0x7FFFFFu)) | vec2u(0x800000u);
    let shift = min(vec2u(150u) - biased_exponent, vec2u(47u));

    // Keep bits `16` and above of `significand * scale` without overflow.
    let low_product = (significand & vec2u(0xFFFFu)) * scale;
    let high = (significand >> vec2u(16u)) * scale + (low_product >> vec2u(16u));

    // Round ties up; the discarded low bits cannot affect rounding.
    let half = vec2u(1u) << (shift - vec2u(17u));
    return (high + half) >> (shift - vec2u(16u));
}

// Returns the exact integer result of `floor(magnitude * scale + 0.5)`. Each
// component of `magnitude` must be in [0, 1], and each component of `scale` must be
// below 2^16. Zero and subnormal inputs return `0`.
fn round_scaled_vec3f(magnitude: vec3f, scale: vec3u) -> vec3u {
    // Extract the `significand` and divisor; cap `shift` to map subnormals to zero.
    let bits = bitcast<vec3u>(magnitude);
    let biased_exponent = (bits >> vec3u(23u)) & vec3u(0xFFu);
    let significand = (bits & vec3u(0x7FFFFFu)) | vec3u(0x800000u);
    let shift = min(vec3u(150u) - biased_exponent, vec3u(47u));

    // Keep bits `16` and above of `significand * scale` without overflow.
    let low_product = (significand & vec3u(0xFFFFu)) * scale;
    let high = (significand >> vec3u(16u)) * scale + (low_product >> vec3u(16u));

    // Round ties up; the discarded low bits cannot affect rounding.
    let half = vec3u(1u) << (shift - vec3u(17u));
    return (high + half) >> (shift - vec3u(16u));
}

// Returns the exact integer result of `floor(magnitude * scale + 0.5)`. Each
// component of `magnitude` must be in [0, 1], and each component of `scale` must be
// below 2^16. Zero and subnormal inputs return `0`.
fn round_scaled_vec4f(magnitude: vec4f, scale: vec4u) -> vec4u {
    // Extract the `significand` and divisor; cap `shift` to map subnormals to zero.
    let bits = bitcast<vec4u>(magnitude);
    let biased_exponent = (bits >> vec4u(23u)) & vec4u(0xFFu);
    let significand = (bits & vec4u(0x7FFFFFu)) | vec4u(0x800000u);
    let shift = min(vec4u(150u) - biased_exponent, vec4u(47u));

    // Keep bits `16` and above of `significand * scale` without overflow.
    let low_product = (significand & vec4u(0xFFFFu)) * scale;
    let high = (significand >> vec4u(16u)) * scale + (low_product >> vec4u(16u));

    // Round ties up; the discarded low bits cannot affect rounding.
    let half = vec4u(1u) << (shift - vec4u(17u));
    return (high + half) >> (shift - vec4u(16u));
}

/// Returns the nearest unsigned normalized code for `value` in [0, 1].
///
/// - Each component of `bits` must be in `1..=16`; other counts give unspecified
///   results.
/// - Each component of `value` must be finite; NaN and infinity are outside the
///   supported domain.
///
/// Clamps to [0, 1] and scales by `2^bits - 1`; rounding is exact and does not
/// depend on the GPU or compiler settings. Ties round up: with `bits = 8`, `0.5`
/// gives `128` and `1.0` gives `255`. Values below `0.0`, zeros and subnormals give
/// `0`; values above `1.0` give `2^bits - 1`.
///
/// This follows Direct3D's tie rule. Vulkan allows either neighbour for ties but
/// fixes clamping and the endpoint codes. Vectors use matching components of `bits`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family quantize_unorm
/// @variant type=f32
@must_use public fn quantize_unorm_f32(value: f32, bits: u32) -> u32 {
    let scale = (1u << bits) - 1u;
    return round_scaled_f32(clamp(value, 0.0, 1.0), scale);
}

/// Returns the nearest unsigned normalized code for `value` in [0, 1].
///
/// - Each component of `bits` must be in `1..=16`; other counts give unspecified
///   results.
/// - Each component of `value` must be finite; NaN and infinity are outside the
///   supported domain.
///
/// Clamps to [0, 1] and scales by `2^bits - 1`; rounding is exact and does not
/// depend on the GPU or compiler settings. Ties round up: with `bits = 8`, `0.5`
/// gives `128` and `1.0` gives `255`. Values below `0.0`, zeros and subnormals give
/// `0`; values above `1.0` give `2^bits - 1`.
///
/// This follows Direct3D's tie rule. Vulkan allows either neighbour for ties but
/// fixes clamping and the endpoint codes. Vectors use matching components of `bits`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family quantize_unorm
/// @variant type=vec2f
@must_use public fn quantize_unorm_vec2f(value: vec2f, bits: vec2u) -> vec2u {
    let scale = (vec2u(1u) << bits) - vec2u(1u);
    return round_scaled_vec2f(clamp(value, vec2f(0.0), vec2f(1.0)), scale);
}

/// Returns the nearest unsigned normalized code for `value` in [0, 1].
///
/// - Each component of `bits` must be in `1..=16`; other counts give unspecified
///   results.
/// - Each component of `value` must be finite; NaN and infinity are outside the
///   supported domain.
///
/// Clamps to [0, 1] and scales by `2^bits - 1`; rounding is exact and does not
/// depend on the GPU or compiler settings. Ties round up: with `bits = 8`, `0.5`
/// gives `128` and `1.0` gives `255`. Values below `0.0`, zeros and subnormals give
/// `0`; values above `1.0` give `2^bits - 1`.
///
/// This follows Direct3D's tie rule. Vulkan allows either neighbour for ties but
/// fixes clamping and the endpoint codes. Vectors use matching components of `bits`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family quantize_unorm
/// @variant type=vec3f
@must_use public fn quantize_unorm_vec3f(value: vec3f, bits: vec3u) -> vec3u {
    let scale = (vec3u(1u) << bits) - vec3u(1u);
    return round_scaled_vec3f(clamp(value, vec3f(0.0), vec3f(1.0)), scale);
}

/// Returns the nearest unsigned normalized code for `value` in [0, 1].
///
/// - Each component of `bits` must be in `1..=16`; other counts give unspecified
///   results.
/// - Each component of `value` must be finite; NaN and infinity are outside the
///   supported domain.
///
/// Clamps to [0, 1] and scales by `2^bits - 1`; rounding is exact and does not
/// depend on the GPU or compiler settings. Ties round up: with `bits = 8`, `0.5`
/// gives `128` and `1.0` gives `255`. Values below `0.0`, zeros and subnormals give
/// `0`; values above `1.0` give `2^bits - 1`.
///
/// This follows Direct3D's tie rule. Vulkan allows either neighbour for ties but
/// fixes clamping and the endpoint codes. Vectors use matching components of `bits`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family quantize_unorm
/// @variant type=vec4f
@must_use public fn quantize_unorm_vec4f(value: vec4f, bits: vec4u) -> vec4u {
    let scale = (vec4u(1u) << bits) - vec4u(1u);
    return round_scaled_vec4f(clamp(value, vec4f(0.0), vec4f(1.0)), scale);
}

/// Returns the nearest signed normalized code for `value` in [-1, 1].
///
/// - Each component of `bits` must be in `2..=16`; other counts give unspecified
///   results.
/// - Each component of `value` must be finite; NaN and infinity are outside the
///   supported domain.
///
/// Clamps to [-1, 1] and scales by `2^(bits - 1) - 1`; rounding is exact and does
/// not depend on the GPU or compiler settings. Ties round away from zero, so
/// `quantize_snorm(-value)` equals `-quantize_snorm(value)`. With `bits = 8`, `0.5`
/// gives `64`, `-0.5` gives `-64`, and `-1.0` gives `-127`.
///
/// This follows Direct3D's rule. Vulkan allows either neighbour for ties but fixes
/// clamping and the codes for `-1.0`, `0.0` and `1.0`.
///
/// Values below `-1.0` give `-(2^(bits - 1) - 1)`; values above `1.0` give
/// `2^(bits - 1) - 1`. Never returns `-2^(bits - 1)`. Zeros and subnormals give `0`.
/// Vectors use matching components of `bits`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family quantize_snorm
/// @variant type=f32
@must_use public fn quantize_snorm_f32(value: f32, bits: u32) -> i32 {
    // Round the magnitude, then restore the sign to round ties away from zero.
    let scale = (1u << (bits - 1u)) - 1u;
    let clamped = clamp(value, -1.0, 1.0);
    let magnitude = i32(round_scaled_f32(abs(clamped), scale));
    return select(magnitude, -magnitude, clamped < 0.0);
}

/// Returns the nearest signed normalized code for `value` in [-1, 1].
///
/// - Each component of `bits` must be in `2..=16`; other counts give unspecified
///   results.
/// - Each component of `value` must be finite; NaN and infinity are outside the
///   supported domain.
///
/// Clamps to [-1, 1] and scales by `2^(bits - 1) - 1`; rounding is exact and does
/// not depend on the GPU or compiler settings. Ties round away from zero, so
/// `quantize_snorm(-value)` equals `-quantize_snorm(value)`. With `bits = 8`, `0.5`
/// gives `64`, `-0.5` gives `-64`, and `-1.0` gives `-127`.
///
/// This follows Direct3D's rule. Vulkan allows either neighbour for ties but fixes
/// clamping and the codes for `-1.0`, `0.0` and `1.0`.
///
/// Values below `-1.0` give `-(2^(bits - 1) - 1)`; values above `1.0` give
/// `2^(bits - 1) - 1`. Never returns `-2^(bits - 1)`. Zeros and subnormals give `0`.
/// Vectors use matching components of `bits`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family quantize_snorm
/// @variant type=vec2f
@must_use public fn quantize_snorm_vec2f(value: vec2f, bits: vec2u) -> vec2i {
    // Round the magnitude, then restore the sign to round ties away from zero.
    let scale = (vec2u(1u) << (bits - vec2u(1u))) - vec2u(1u);
    let clamped = clamp(value, -vec2f(1.0), vec2f(1.0));
    let magnitude = vec2i(round_scaled_vec2f(abs(clamped), scale));
    return select(magnitude, -magnitude, clamped < vec2f(0.0));
}

/// Returns the nearest signed normalized code for `value` in [-1, 1].
///
/// - Each component of `bits` must be in `2..=16`; other counts give unspecified
///   results.
/// - Each component of `value` must be finite; NaN and infinity are outside the
///   supported domain.
///
/// Clamps to [-1, 1] and scales by `2^(bits - 1) - 1`; rounding is exact and does
/// not depend on the GPU or compiler settings. Ties round away from zero, so
/// `quantize_snorm(-value)` equals `-quantize_snorm(value)`. With `bits = 8`, `0.5`
/// gives `64`, `-0.5` gives `-64`, and `-1.0` gives `-127`.
///
/// This follows Direct3D's rule. Vulkan allows either neighbour for ties but fixes
/// clamping and the codes for `-1.0`, `0.0` and `1.0`.
///
/// Values below `-1.0` give `-(2^(bits - 1) - 1)`; values above `1.0` give
/// `2^(bits - 1) - 1`. Never returns `-2^(bits - 1)`. Zeros and subnormals give `0`.
/// Vectors use matching components of `bits`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family quantize_snorm
/// @variant type=vec3f
@must_use public fn quantize_snorm_vec3f(value: vec3f, bits: vec3u) -> vec3i {
    // Round the magnitude, then restore the sign to round ties away from zero.
    let scale = (vec3u(1u) << (bits - vec3u(1u))) - vec3u(1u);
    let clamped = clamp(value, -vec3f(1.0), vec3f(1.0));
    let magnitude = vec3i(round_scaled_vec3f(abs(clamped), scale));
    return select(magnitude, -magnitude, clamped < vec3f(0.0));
}

/// Returns the nearest signed normalized code for `value` in [-1, 1].
///
/// - Each component of `bits` must be in `2..=16`; other counts give unspecified
///   results.
/// - Each component of `value` must be finite; NaN and infinity are outside the
///   supported domain.
///
/// Clamps to [-1, 1] and scales by `2^(bits - 1) - 1`; rounding is exact and does
/// not depend on the GPU or compiler settings. Ties round away from zero, so
/// `quantize_snorm(-value)` equals `-quantize_snorm(value)`. With `bits = 8`, `0.5`
/// gives `64`, `-0.5` gives `-64`, and `-1.0` gives `-127`.
///
/// This follows Direct3D's rule. Vulkan allows either neighbour for ties but fixes
/// clamping and the codes for `-1.0`, `0.0` and `1.0`.
///
/// Values below `-1.0` give `-(2^(bits - 1) - 1)`; values above `1.0` give
/// `2^(bits - 1) - 1`. Never returns `-2^(bits - 1)`. Zeros and subnormals give `0`.
/// Vectors use matching components of `bits`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family quantize_snorm
/// @variant type=vec4f
@must_use public fn quantize_snorm_vec4f(value: vec4f, bits: vec4u) -> vec4i {
    // Round the magnitude, then restore the sign to round ties away from zero.
    let scale = (vec4u(1u) << (bits - vec4u(1u))) - vec4u(1u);
    let clamped = clamp(value, -vec4f(1.0), vec4f(1.0));
    let magnitude = vec4i(round_scaled_vec4f(abs(clamped), scale));
    return select(magnitude, -magnitude, clamped < vec4f(0.0));
}

/// Returns the floating-point value `code / (2^bits - 1)`, clamped to [0, 1].
///
/// Each component of `bits` must be in `1..=16`; other counts give unspecified
/// results. Vectors use matching components of `bits`.
///
/// Code `0` returns exactly `0.0`; `2^bits - 1` and larger codes return exactly
/// `1.0`.
///
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the
/// exact quotient under WGSL's `f32` division rules (ULP is floating-point spacing).
///
/// With the same `bits`, `quantize_unorm` recovers every code from `0` to
/// `2^bits - 1`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact zero and clamped endpoint results are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_unorm
/// @variant type=f32
@must_use public fn dequantize_unorm_f32(code: u32, bits: u32) -> f32 {
    // Preserve exact zero and endpoint results despite division rounding.
    let scale = (1u << bits) - 1u;
    let quotient = select(f32(code) / f32(scale), 0.0, code == 0u);
    return select(quotient, 1.0, code >= scale);
}

/// Returns the floating-point value `code / (2^bits - 1)`, clamped to [0, 1].
///
/// Each component of `bits` must be in `1..=16`; other counts give unspecified
/// results. Vectors use matching components of `bits`.
///
/// Code `0` returns exactly `0.0`; `2^bits - 1` and larger codes return exactly
/// `1.0`.
///
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the
/// exact quotient under WGSL's `f32` division rules (ULP is floating-point spacing).
///
/// With the same `bits`, `quantize_unorm` recovers every code from `0` to
/// `2^bits - 1`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact zero and clamped endpoint results are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_unorm
/// @variant type=vec2f
@must_use public fn dequantize_unorm_vec2f(code: vec2u, bits: vec2u) -> vec2f {
    // Preserve exact zero and endpoint results despite division rounding.
    let scale = (vec2u(1u) << bits) - vec2u(1u);
    let quotient = select(vec2f(code) / vec2f(scale), vec2f(0.0), code == vec2u(0u));
    return select(quotient, vec2f(1.0), code >= scale);
}

/// Returns the floating-point value `code / (2^bits - 1)`, clamped to [0, 1].
///
/// Each component of `bits` must be in `1..=16`; other counts give unspecified
/// results. Vectors use matching components of `bits`.
///
/// Code `0` returns exactly `0.0`; `2^bits - 1` and larger codes return exactly
/// `1.0`.
///
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the
/// exact quotient under WGSL's `f32` division rules (ULP is floating-point spacing).
///
/// With the same `bits`, `quantize_unorm` recovers every code from `0` to
/// `2^bits - 1`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact zero and clamped endpoint results are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_unorm
/// @variant type=vec3f
@must_use public fn dequantize_unorm_vec3f(code: vec3u, bits: vec3u) -> vec3f {
    // Preserve exact zero and endpoint results despite division rounding.
    let scale = (vec3u(1u) << bits) - vec3u(1u);
    let quotient = select(vec3f(code) / vec3f(scale), vec3f(0.0), code == vec3u(0u));
    return select(quotient, vec3f(1.0), code >= scale);
}

/// Returns the floating-point value `code / (2^bits - 1)`, clamped to [0, 1].
///
/// Each component of `bits` must be in `1..=16`; other counts give unspecified
/// results. Vectors use matching components of `bits`.
///
/// Code `0` returns exactly `0.0`; `2^bits - 1` and larger codes return exactly
/// `1.0`.
///
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the
/// exact quotient under WGSL's `f32` division rules (ULP is floating-point spacing).
///
/// With the same `bits`, `quantize_unorm` recovers every code from `0` to
/// `2^bits - 1`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact zero and clamped endpoint results are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_unorm
/// @variant type=vec4f
@must_use public fn dequantize_unorm_vec4f(code: vec4u, bits: vec4u) -> vec4f {
    // Preserve exact zero and endpoint results despite division rounding.
    let scale = (vec4u(1u) << bits) - vec4u(1u);
    let quotient = select(vec4f(code) / vec4f(scale), vec4f(0.0), code == vec4u(0u));
    return select(quotient, vec4f(1.0), code >= scale);
}

/// Returns the floating-point value `code / (2^(bits - 1) - 1)`, clamped to [-1, 1].
///
/// Each component of `bits` must be in `2..=16`; other counts give unspecified
/// results. Vectors use matching components of `bits`.
///
/// Code `0` returns exactly `0.0`. The largest code, `2^(bits - 1) - 1`, and larger
/// codes return exactly `1.0`; its negation and smaller codes return exactly
/// `-1.0`. Both `-(2^(bits - 1) - 1)` and `-2^(bits - 1)` therefore mean `-1.0`, as
/// in Direct3D and Vulkan.
///
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the
/// exact quotient under WGSL's `f32` division rules (ULP is floating-point spacing).
///
/// With the same `bits`, `quantize_snorm` recovers every code from
/// `-(2^(bits - 1) - 1)` to `2^(bits - 1) - 1`. The extra code `-2^(bits - 1)`
/// comes back as `-(2^(bits - 1) - 1)`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact zero and clamped endpoint results are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_snorm
/// @variant type=f32
@must_use public fn dequantize_snorm_f32(code: i32, bits: u32) -> f32 {
    let scale = i32((1u << (bits - 1u)) - 1u);
    // Preserve exact zero and endpoint results despite division rounding.
    let divided = f32(code) / f32(scale);
    let quotient = select(divided, 0.0, code == 0i);
    let upper = select(quotient, 1.0, code >= scale);
    return select(upper, -1.0, code <= -scale);
}

/// Returns the floating-point value `code / (2^(bits - 1) - 1)`, clamped to [-1, 1].
///
/// Each component of `bits` must be in `2..=16`; other counts give unspecified
/// results. Vectors use matching components of `bits`.
///
/// Code `0` returns exactly `0.0`. The largest code, `2^(bits - 1) - 1`, and larger
/// codes return exactly `1.0`; its negation and smaller codes return exactly
/// `-1.0`. Both `-(2^(bits - 1) - 1)` and `-2^(bits - 1)` therefore mean `-1.0`, as
/// in Direct3D and Vulkan.
///
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the
/// exact quotient under WGSL's `f32` division rules (ULP is floating-point spacing).
///
/// With the same `bits`, `quantize_snorm` recovers every code from
/// `-(2^(bits - 1) - 1)` to `2^(bits - 1) - 1`. The extra code `-2^(bits - 1)`
/// comes back as `-(2^(bits - 1) - 1)`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact zero and clamped endpoint results are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_snorm
/// @variant type=vec2f
@must_use public fn dequantize_snorm_vec2f(code: vec2i, bits: vec2u) -> vec2f {
    let scale = vec2i((vec2u(1u) << (bits - vec2u(1u))) - vec2u(1u));
    // Preserve exact zero and endpoint results despite division rounding.
    let divided = vec2f(code) / vec2f(scale);
    let quotient = select(divided, vec2f(0.0), code == vec2i(0i));
    let upper = select(quotient, vec2f(1.0), code >= scale);
    return select(upper, -vec2f(1.0), code <= -scale);
}

/// Returns the floating-point value `code / (2^(bits - 1) - 1)`, clamped to [-1, 1].
///
/// Each component of `bits` must be in `2..=16`; other counts give unspecified
/// results. Vectors use matching components of `bits`.
///
/// Code `0` returns exactly `0.0`. The largest code, `2^(bits - 1) - 1`, and larger
/// codes return exactly `1.0`; its negation and smaller codes return exactly
/// `-1.0`. Both `-(2^(bits - 1) - 1)` and `-2^(bits - 1)` therefore mean `-1.0`, as
/// in Direct3D and Vulkan.
///
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the
/// exact quotient under WGSL's `f32` division rules (ULP is floating-point spacing).
///
/// With the same `bits`, `quantize_snorm` recovers every code from
/// `-(2^(bits - 1) - 1)` to `2^(bits - 1) - 1`. The extra code `-2^(bits - 1)`
/// comes back as `-(2^(bits - 1) - 1)`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact zero and clamped endpoint results are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_snorm
/// @variant type=vec3f
@must_use public fn dequantize_snorm_vec3f(code: vec3i, bits: vec3u) -> vec3f {
    let scale = vec3i((vec3u(1u) << (bits - vec3u(1u))) - vec3u(1u));
    // Preserve exact zero and endpoint results despite division rounding.
    let divided = vec3f(code) / vec3f(scale);
    let quotient = select(divided, vec3f(0.0), code == vec3i(0i));
    let upper = select(quotient, vec3f(1.0), code >= scale);
    return select(upper, -vec3f(1.0), code <= -scale);
}

/// Returns the floating-point value `code / (2^(bits - 1) - 1)`, clamped to [-1, 1].
///
/// Each component of `bits` must be in `2..=16`; other counts give unspecified
/// results. Vectors use matching components of `bits`.
///
/// Code `0` returns exactly `0.0`. The largest code, `2^(bits - 1) - 1`, and larger
/// codes return exactly `1.0`; its negation and smaller codes return exactly
/// `-1.0`. Both `-(2^(bits - 1) - 1)` and `-2^(bits - 1)` therefore mean `-1.0`, as
/// in Direct3D and Vulkan.
///
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the
/// exact quotient under WGSL's `f32` division rules (ULP is floating-point spacing).
///
/// With the same `bits`, `quantize_snorm` recovers every code from
/// `-(2^(bits - 1) - 1)` to `2^(bits - 1) - 1`. The extra code `-2^(bits - 1)`
/// comes back as `-(2^(bits - 1) - 1)`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact zero and clamped endpoint results are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_snorm
/// @variant type=vec4f
@must_use public fn dequantize_snorm_vec4f(code: vec4i, bits: vec4u) -> vec4f {
    let scale = vec4i((vec4u(1u) << (bits - vec4u(1u))) - vec4u(1u));
    // Preserve exact zero and endpoint results despite division rounding.
    let divided = vec4f(code) / vec4f(scale);
    let quotient = select(divided, vec4f(0.0), code == vec4i(0i));
    let upper = select(quotient, vec4f(1.0), code >= scale);
    return select(upper, -vec4f(1.0), code <= -scale);
}

/// Returns one `u32` containing unsigned normalized codes for `value`.
///
/// - Each component of `bits` must be in `1..=16`, with a sum at most `32`;
///   other widths give unspecified results.
/// - Each component of `value` must be finite; NaN and infinity are outside the
///   supported domain.
///
/// Each component uses `quantize_unorm` with its matching component of `bits`,
/// including its clamping and exact rounding rules.
///
/// The first component uses the lowest `bits.x` bits, starting at bit `0`; each
/// next field sits directly above the previous one. Packing zeros bits above the
/// last field; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec2u(10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family pack_unorm
/// @variant type=vec2f
@must_use public fn pack_unorm_vec2f(value: vec2f, bits: vec2u) -> u32 {
    let code = quantize_unorm_vec2f(value, bits);
    let offset_x = 0u;
    let offset_y = offset_x + bits.x;
    var packed = 0u;
    packed = insertBits(packed, code.x, offset_x, bits.x);
    packed = insertBits(packed, code.y, offset_y, bits.y);
    return packed;
}

/// Returns one `u32` containing unsigned normalized codes for `value`.
///
/// - Each component of `bits` must be in `1..=16`, with a sum at most `32`;
///   other widths give unspecified results.
/// - Each component of `value` must be finite; NaN and infinity are outside the
///   supported domain.
///
/// Each component uses `quantize_unorm` with its matching component of `bits`,
/// including its clamping and exact rounding rules.
///
/// The first component uses the lowest `bits.x` bits, starting at bit `0`; each
/// next field sits directly above the previous one. Packing zeros bits above the
/// last field; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec3u(10, 10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family pack_unorm
/// @variant type=vec3f
@must_use public fn pack_unorm_vec3f(value: vec3f, bits: vec3u) -> u32 {
    let code = quantize_unorm_vec3f(value, bits);
    let offset_x = 0u;
    let offset_y = offset_x + bits.x;
    let offset_z = offset_y + bits.y;
    var packed = 0u;
    packed = insertBits(packed, code.x, offset_x, bits.x);
    packed = insertBits(packed, code.y, offset_y, bits.y);
    packed = insertBits(packed, code.z, offset_z, bits.z);
    return packed;
}

/// Returns one `u32` containing unsigned normalized codes for `value`.
///
/// - Each component of `bits` must be in `1..=16`, with a sum at most `32`;
///   other widths give unspecified results.
/// - Each component of `value` must be finite; NaN and infinity are outside the
///   supported domain.
///
/// Each component uses `quantize_unorm` with its matching component of `bits`,
/// including its clamping and exact rounding rules.
///
/// The first component uses the lowest `bits.x` bits, starting at bit `0`; each
/// next field sits directly above the previous one. Packing zeros bits above the
/// last field; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec4u(10, 10, 10, 2)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family pack_unorm
/// @variant type=vec4f
@must_use public fn pack_unorm_vec4f(value: vec4f, bits: vec4u) -> u32 {
    let code = quantize_unorm_vec4f(value, bits);
    let offset_x = 0u;
    let offset_y = offset_x + bits.x;
    let offset_z = offset_y + bits.y;
    let offset_w = offset_z + bits.z;
    var packed = 0u;
    packed = insertBits(packed, code.x, offset_x, bits.x);
    packed = insertBits(packed, code.y, offset_y, bits.y);
    packed = insertBits(packed, code.z, offset_z, bits.z);
    packed = insertBits(packed, code.w, offset_w, bits.w);
    return packed;
}

/// Returns one `u32` containing signed normalized codes for `value`.
///
/// - Each component of `bits` must be in `2..=16`, with a sum at most `32`;
///   other widths give unspecified results.
/// - Each component of `value` must be finite; NaN and infinity are outside the
///   supported domain.
///
/// Each component uses `quantize_snorm` with its matching component of `bits`,
/// including its clamping and exact rounding rules.
/// Fields use two's complement.
///
/// The first component uses the lowest `bits.x` bits, starting at bit `0`; each
/// next field sits directly above the previous one. Packing zeros bits above the
/// last field; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec2u(10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family pack_snorm
/// @variant type=vec2f
@must_use public fn pack_snorm_vec2f(value: vec2f, bits: vec2u) -> u32 {
    let code = bitcast<vec2u>(quantize_snorm_vec2f(value, bits));
    let offset_x = 0u;
    let offset_y = offset_x + bits.x;
    var packed = 0u;
    packed = insertBits(packed, code.x, offset_x, bits.x);
    packed = insertBits(packed, code.y, offset_y, bits.y);
    return packed;
}

/// Returns one `u32` containing signed normalized codes for `value`.
///
/// - Each component of `bits` must be in `2..=16`, with a sum at most `32`;
///   other widths give unspecified results.
/// - Each component of `value` must be finite; NaN and infinity are outside the
///   supported domain.
///
/// Each component uses `quantize_snorm` with its matching component of `bits`,
/// including its clamping and exact rounding rules.
/// Fields use two's complement.
///
/// The first component uses the lowest `bits.x` bits, starting at bit `0`; each
/// next field sits directly above the previous one. Packing zeros bits above the
/// last field; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec3u(10, 10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family pack_snorm
/// @variant type=vec3f
@must_use public fn pack_snorm_vec3f(value: vec3f, bits: vec3u) -> u32 {
    let code = bitcast<vec3u>(quantize_snorm_vec3f(value, bits));
    let offset_x = 0u;
    let offset_y = offset_x + bits.x;
    let offset_z = offset_y + bits.y;
    var packed = 0u;
    packed = insertBits(packed, code.x, offset_x, bits.x);
    packed = insertBits(packed, code.y, offset_y, bits.y);
    packed = insertBits(packed, code.z, offset_z, bits.z);
    return packed;
}

/// Returns one `u32` containing signed normalized codes for `value`.
///
/// - Each component of `bits` must be in `2..=16`, with a sum at most `32`;
///   other widths give unspecified results.
/// - Each component of `value` must be finite; NaN and infinity are outside the
///   supported domain.
///
/// Each component uses `quantize_snorm` with its matching component of `bits`,
/// including its clamping and exact rounding rules.
/// Fields use two's complement.
///
/// The first component uses the lowest `bits.x` bits, starting at bit `0`; each
/// next field sits directly above the previous one. Packing zeros bits above the
/// last field; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec4u(10, 10, 10, 2)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family pack_snorm
/// @variant type=vec4f
@must_use public fn pack_snorm_vec4f(value: vec4f, bits: vec4u) -> u32 {
    let code = bitcast<vec4u>(quantize_snorm_vec4f(value, bits));
    let offset_x = 0u;
    let offset_y = offset_x + bits.x;
    let offset_z = offset_y + bits.y;
    let offset_w = offset_z + bits.z;
    var packed = 0u;
    packed = insertBits(packed, code.x, offset_x, bits.x);
    packed = insertBits(packed, code.y, offset_y, bits.y);
    packed = insertBits(packed, code.z, offset_z, bits.z);
    packed = insertBits(packed, code.w, offset_w, bits.w);
    return packed;
}

/// Returns the floating-point values of the unsigned normalized codes in `packed`.
///
/// - Each component of `bits` must be in `1..=16`, with a sum at most `32`;
///   other widths give unspecified results.
/// - Use the same `bits` as in `pack_unorm` to read back the stored values.
///
/// Each field uses `dequantize_unorm` with its matching component of `bits`,
/// including its exact zero and endpoint results and 2.5 ULP bound for other codes.
///
/// The first component uses the lowest `bits.x` bits, starting at bit `0`; each
/// next field sits directly above the previous one. Packing zeros bits above the
/// last field; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec2u(10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact zero and clamped endpoint results are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family unpack_unorm
/// @variant type=vec2f
@must_use public fn unpack_unorm_vec2f(packed: u32, bits: vec2u) -> vec2f {
    let offset_x = 0u;
    let offset_y = offset_x + bits.x;
    let code = vec2u(extractBits(packed, offset_x, bits.x), extractBits(packed, offset_y, bits.y));
    return dequantize_unorm_vec2f(code, bits);
}

/// Returns the floating-point values of the unsigned normalized codes in `packed`.
///
/// - Each component of `bits` must be in `1..=16`, with a sum at most `32`;
///   other widths give unspecified results.
/// - Use the same `bits` as in `pack_unorm` to read back the stored values.
///
/// Each field uses `dequantize_unorm` with its matching component of `bits`,
/// including its exact zero and endpoint results and 2.5 ULP bound for other codes.
///
/// The first component uses the lowest `bits.x` bits, starting at bit `0`; each
/// next field sits directly above the previous one. Packing zeros bits above the
/// last field; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec3u(10, 10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact zero and clamped endpoint results are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family unpack_unorm
/// @variant type=vec3f
@must_use public fn unpack_unorm_vec3f(packed: u32, bits: vec3u) -> vec3f {
    let offset_x = 0u;
    let offset_y = offset_x + bits.x;
    let offset_z = offset_y + bits.y;
    let code = vec3u(
            extractBits(packed, offset_x, bits.x),
            extractBits(packed, offset_y, bits.y),
            extractBits(packed, offset_z, bits.z),
        );
    return dequantize_unorm_vec3f(code, bits);
}

/// Returns the floating-point values of the unsigned normalized codes in `packed`.
///
/// - Each component of `bits` must be in `1..=16`, with a sum at most `32`;
///   other widths give unspecified results.
/// - Use the same `bits` as in `pack_unorm` to read back the stored values.
///
/// Each field uses `dequantize_unorm` with its matching component of `bits`,
/// including its exact zero and endpoint results and 2.5 ULP bound for other codes.
///
/// The first component uses the lowest `bits.x` bits, starting at bit `0`; each
/// next field sits directly above the previous one. Packing zeros bits above the
/// last field; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec4u(10, 10, 10, 2)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact zero and clamped endpoint results are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family unpack_unorm
/// @variant type=vec4f
@must_use public fn unpack_unorm_vec4f(packed: u32, bits: vec4u) -> vec4f {
    let offset_x = 0u;
    let offset_y = offset_x + bits.x;
    let offset_z = offset_y + bits.y;
    let offset_w = offset_z + bits.z;
    let code = vec4u(
            extractBits(packed, offset_x, bits.x),
            extractBits(packed, offset_y, bits.y),
            extractBits(packed, offset_z, bits.z),
            extractBits(packed, offset_w, bits.w),
        );
    return dequantize_unorm_vec4f(code, bits);
}

/// Returns the floating-point values of the signed normalized codes in `packed`.
///
/// - Each component of `bits` must be in `2..=16`, with a sum at most `32`;
///   other widths give unspecified results.
/// - Use the same `bits` as in `pack_snorm` to read back the stored values.
///
/// Each field uses `dequantize_snorm` with its matching component of `bits`,
/// including its exact zero and endpoint results and 2.5 ULP bound for other codes.
/// Fields use two's complement; `-2^(bits - 1)` returns `-1.0`, although
/// `pack_snorm` never writes that code.
///
/// The first component uses the lowest `bits.x` bits, starting at bit `0`; each
/// next field sits directly above the previous one. Packing zeros bits above the
/// last field; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec2u(10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact zero and clamped endpoint results are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family unpack_snorm
/// @variant type=vec2f
@must_use public fn unpack_snorm_vec2f(packed: u32, bits: vec2u) -> vec2f {
    let offset_x = 0u;
    let offset_y = offset_x + bits.x;
    let signed_packed = bitcast<i32>(packed);
    let code = vec2i(
            extractBits(signed_packed, offset_x, bits.x),
            extractBits(signed_packed, offset_y, bits.y),
        );
    return dequantize_snorm_vec2f(code, bits);
}

/// Returns the floating-point values of the signed normalized codes in `packed`.
///
/// - Each component of `bits` must be in `2..=16`, with a sum at most `32`;
///   other widths give unspecified results.
/// - Use the same `bits` as in `pack_snorm` to read back the stored values.
///
/// Each field uses `dequantize_snorm` with its matching component of `bits`,
/// including its exact zero and endpoint results and 2.5 ULP bound for other codes.
/// Fields use two's complement; `-2^(bits - 1)` returns `-1.0`, although
/// `pack_snorm` never writes that code.
///
/// The first component uses the lowest `bits.x` bits, starting at bit `0`; each
/// next field sits directly above the previous one. Packing zeros bits above the
/// last field; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec3u(10, 10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact zero and clamped endpoint results are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family unpack_snorm
/// @variant type=vec3f
@must_use public fn unpack_snorm_vec3f(packed: u32, bits: vec3u) -> vec3f {
    let offset_x = 0u;
    let offset_y = offset_x + bits.x;
    let offset_z = offset_y + bits.y;
    let signed_packed = bitcast<i32>(packed);
    let code = vec3i(
            extractBits(signed_packed, offset_x, bits.x),
            extractBits(signed_packed, offset_y, bits.y),
            extractBits(signed_packed, offset_z, bits.z),
        );
    return dequantize_snorm_vec3f(code, bits);
}

/// Returns the floating-point values of the signed normalized codes in `packed`.
///
/// - Each component of `bits` must be in `2..=16`, with a sum at most `32`;
///   other widths give unspecified results.
/// - Use the same `bits` as in `pack_snorm` to read back the stored values.
///
/// Each field uses `dequantize_snorm` with its matching component of `bits`,
/// including its exact zero and endpoint results and 2.5 ULP bound for other codes.
/// Fields use two's complement; `-2^(bits - 1)` returns `-1.0`, although
/// `pack_snorm` never writes that code.
///
/// The first component uses the lowest `bits.x` bits, starting at bit `0`; each
/// next field sits directly above the previous one. Packing zeros bits above the
/// last field; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec4u(10, 10, 10, 2)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact zero and clamped endpoint results are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family unpack_snorm
/// @variant type=vec4f
@must_use public fn unpack_snorm_vec4f(packed: u32, bits: vec4u) -> vec4f {
    let offset_x = 0u;
    let offset_y = offset_x + bits.x;
    let offset_z = offset_y + bits.y;
    let offset_w = offset_z + bits.z;
    let signed_packed = bitcast<i32>(packed);
    let code = vec4i(
            extractBits(signed_packed, offset_x, bits.x),
            extractBits(signed_packed, offset_y, bits.y),
            extractBits(signed_packed, offset_z, bits.z),
            extractBits(signed_packed, offset_w, bits.w),
        );
    return dequantize_snorm_vec4f(code, bits);
}
