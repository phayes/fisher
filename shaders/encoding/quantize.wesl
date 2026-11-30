// Generated from src/shaders/encoding/quantize.wesl.j2. Do not edit.
//! Store values in [0, 1] or [-1, 1] as small integers, optionally packing several
//! into one `u32`.
//!
//! A normalized integer represents a value in one of these ranges with a whole-number
//! code. Converting a float to a code is called quantization; converting it back is
//! dequantization. Fewer bits save space but leave fewer distinct values to choose
//! from.
//!
//! Unsigned normalized integers (unorm) use `n` bits for codes from `0` to `2^n - 1`,
//! representing [0, 1]. Signed normalized integers (snorm) use codes from
//! `-(2^(n-1) - 1)` to `2^(n-1) - 1`, representing [-1, 1]. Code `0` represents zero, and the
//! largest code represents one.
//!
//! `quantize_unorm` and `quantize_snorm` convert floats to codes; `dequantize_unorm`
//! and `dequantize_snorm` convert codes back to floats. `pack_unorm` and `pack_snorm`
//! also place a vector's codes in one `u32`; `unpack_unorm` and `unpack_snorm` read
//! them back. Each component can have its own bit count, allowing layouts such as
//! 10-10-10-2 or 5-6-5. For four 8-bit or two 16-bit fields, WGSL also provides
//! builtins such as `pack4x8unorm` and `pack2x16snorm`.
//!
//! Unorm supports 1 to 16 bits per code; snorm supports 2 to 16 bits. A one-bit snorm
//! code cannot represent one.
//!
//! Quantization rounds the exact product of the clamped value and the largest code,
//! without floating-point rounding error. Halfway cases round away from zero, as in
//! the Direct3D conversion rules; Vulkan allows either neighbouring code. The
//! resulting codes do not depend on the GPU or its compiler settings.
//!
//! These examples store and recover a roughness value using 8 bits, and an RGBA
//! colour using 10 bits each for red, green and blue and 2 bits for alpha:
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

// Returns the exact integer result of `floor(magnitude * scale + 0.5)`. Each
// component of `magnitude` must be in [0, 1], and each component of `scale` must be
// below 2^16. Zero and subnormal inputs return `0`.
fn round_scaled_f32(magnitude: f32, scale: u32) -> u32 {
    // Split a normal `magnitude` into a 24-bit `significand` and a power-of-two
    // divisor: `magnitude = significand * 2^-shift`, with `shift >= 23`. Capping
    // `shift` at `47` also makes zero and subnormal inputs return zero.
    let bits = bitcast<u32>(magnitude);
    let biased_exponent = (bits >> 23u) & u32(0xFFu);
    let significand = (bits & u32(0x7FFFFFu)) | u32(0x800000u);
    let shift = min(150u - biased_exponent, 47u);

    // Keep bits `16` and above of the up-to-40-bit product `significand * scale`.
    // Splitting the multiplication keeps both partial products below 2^32.
    let low_product = (significand & u32(0xFFFFu)) * scale;
    let high = (significand >> 16u) * scale + (low_product >> 16u);

    // Add `2^(shift - 1)` to round halfway cases up, then divide by `2^shift`. Since
    // `shift >= 23`, the rounding bit is above bit `16`; the discarded low 16 bits
    // cannot change the result.
    let half = 1u << (shift - 17u);
    return (high + half) >> (shift - 16u);
}

// Returns the exact integer result of `floor(magnitude * scale + 0.5)`. Each
// component of `magnitude` must be in [0, 1], and each component of `scale` must be
// below 2^16. Zero and subnormal inputs return `0`.
fn round_scaled_vec2f(magnitude: vec2f, scale: vec2u) -> vec2u {
    // Split a normal `magnitude` into a 24-bit `significand` and a power-of-two
    // divisor: `magnitude = significand * 2^-shift`, with `shift >= 23`. Capping
    // `shift` at `47` also makes zero and subnormal inputs return zero.
    let bits = bitcast<vec2u>(magnitude);
    let biased_exponent = (bits >> vec2u(23u)) & vec2u(0xFFu);
    let significand = (bits & vec2u(0x7FFFFFu)) | vec2u(0x800000u);
    let shift = min(vec2u(150u) - biased_exponent, vec2u(47u));

    // Keep bits `16` and above of the up-to-40-bit product `significand * scale`.
    // Splitting the multiplication keeps both partial products below 2^32.
    let low_product = (significand & vec2u(0xFFFFu)) * scale;
    let high = (significand >> vec2u(16u)) * scale + (low_product >> vec2u(16u));

    // Add `2^(shift - 1)` to round halfway cases up, then divide by `2^shift`. Since
    // `shift >= 23`, the rounding bit is above bit `16`; the discarded low 16 bits
    // cannot change the result.
    let half = vec2u(1u) << (shift - vec2u(17u));
    return (high + half) >> (shift - vec2u(16u));
}

// Returns the exact integer result of `floor(magnitude * scale + 0.5)`. Each
// component of `magnitude` must be in [0, 1], and each component of `scale` must be
// below 2^16. Zero and subnormal inputs return `0`.
fn round_scaled_vec3f(magnitude: vec3f, scale: vec3u) -> vec3u {
    // Split a normal `magnitude` into a 24-bit `significand` and a power-of-two
    // divisor: `magnitude = significand * 2^-shift`, with `shift >= 23`. Capping
    // `shift` at `47` also makes zero and subnormal inputs return zero.
    let bits = bitcast<vec3u>(magnitude);
    let biased_exponent = (bits >> vec3u(23u)) & vec3u(0xFFu);
    let significand = (bits & vec3u(0x7FFFFFu)) | vec3u(0x800000u);
    let shift = min(vec3u(150u) - biased_exponent, vec3u(47u));

    // Keep bits `16` and above of the up-to-40-bit product `significand * scale`.
    // Splitting the multiplication keeps both partial products below 2^32.
    let low_product = (significand & vec3u(0xFFFFu)) * scale;
    let high = (significand >> vec3u(16u)) * scale + (low_product >> vec3u(16u));

    // Add `2^(shift - 1)` to round halfway cases up, then divide by `2^shift`. Since
    // `shift >= 23`, the rounding bit is above bit `16`; the discarded low 16 bits
    // cannot change the result.
    let half = vec3u(1u) << (shift - vec3u(17u));
    return (high + half) >> (shift - vec3u(16u));
}

// Returns the exact integer result of `floor(magnitude * scale + 0.5)`. Each
// component of `magnitude` must be in [0, 1], and each component of `scale` must be
// below 2^16. Zero and subnormal inputs return `0`.
fn round_scaled_vec4f(magnitude: vec4f, scale: vec4u) -> vec4u {
    // Split a normal `magnitude` into a 24-bit `significand` and a power-of-two
    // divisor: `magnitude = significand * 2^-shift`, with `shift >= 23`. Capping
    // `shift` at `47` also makes zero and subnormal inputs return zero.
    let bits = bitcast<vec4u>(magnitude);
    let biased_exponent = (bits >> vec4u(23u)) & vec4u(0xFFu);
    let significand = (bits & vec4u(0x7FFFFFu)) | vec4u(0x800000u);
    let shift = min(vec4u(150u) - biased_exponent, vec4u(47u));

    // Keep bits `16` and above of the up-to-40-bit product `significand * scale`.
    // Splitting the multiplication keeps both partial products below 2^32.
    let low_product = (significand & vec4u(0xFFFFu)) * scale;
    let high = (significand >> vec4u(16u)) * scale + (low_product >> vec4u(16u));

    // Add `2^(shift - 1)` to round halfway cases up, then divide by `2^shift`. Since
    // `shift >= 23`, the rounding bit is above bit `16`; the discarded low 16 bits
    // cannot change the result.
    let half = vec4u(1u) << (shift - vec4u(17u));
    return (high + half) >> (shift - vec4u(16u));
}

/// Returns an unsigned integer code representing `value` in [0, 1]. Clamps `value` to
/// that range, multiplies by `2^bits - 1`, then rounds to the nearest integer.
/// Vectors convert each component using its matching component of `bits`.
///
/// Rounding uses the exact product, without floating-point error. Halfway cases round
/// up: with `bits = 8`, `0.5` gives `128` and `1.0` gives `255`. Values below `0.0`
/// give `0`; values above `1.0` give `2^bits - 1`. Zeros and subnormal values give
/// `0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `1` to `16`, and each component of `value`
/// must be finite. Results for other bit counts are unspecified. NaN and infinity are
/// outside the supported input domain.
///
/// @family quantize_unorm
/// @variant type=f32
@must_use public fn quantize_unorm_f32(value: f32, bits: u32) -> u32 {
    let scale = (1u << bits) - 1u;
    return round_scaled_f32(clamp(value, 0.0, 1.0), scale);
}

/// Returns an unsigned integer code representing `value` in [0, 1]. Clamps `value` to
/// that range, multiplies by `2^bits - 1`, then rounds to the nearest integer.
/// Vectors convert each component using its matching component of `bits`.
///
/// Rounding uses the exact product, without floating-point error. Halfway cases round
/// up: with `bits = 8`, `0.5` gives `128` and `1.0` gives `255`. Values below `0.0`
/// give `0`; values above `1.0` give `2^bits - 1`. Zeros and subnormal values give
/// `0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `1` to `16`, and each component of `value`
/// must be finite. Results for other bit counts are unspecified. NaN and infinity are
/// outside the supported input domain.
///
/// @family quantize_unorm
/// @variant type=vec2f
@must_use public fn quantize_unorm_vec2f(value: vec2f, bits: vec2u) -> vec2u {
    let scale = (vec2u(1u) << bits) - vec2u(1u);
    return round_scaled_vec2f(clamp(value, vec2f(0.0), vec2f(1.0)), scale);
}

/// Returns an unsigned integer code representing `value` in [0, 1]. Clamps `value` to
/// that range, multiplies by `2^bits - 1`, then rounds to the nearest integer.
/// Vectors convert each component using its matching component of `bits`.
///
/// Rounding uses the exact product, without floating-point error. Halfway cases round
/// up: with `bits = 8`, `0.5` gives `128` and `1.0` gives `255`. Values below `0.0`
/// give `0`; values above `1.0` give `2^bits - 1`. Zeros and subnormal values give
/// `0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `1` to `16`, and each component of `value`
/// must be finite. Results for other bit counts are unspecified. NaN and infinity are
/// outside the supported input domain.
///
/// @family quantize_unorm
/// @variant type=vec3f
@must_use public fn quantize_unorm_vec3f(value: vec3f, bits: vec3u) -> vec3u {
    let scale = (vec3u(1u) << bits) - vec3u(1u);
    return round_scaled_vec3f(clamp(value, vec3f(0.0), vec3f(1.0)), scale);
}

/// Returns an unsigned integer code representing `value` in [0, 1]. Clamps `value` to
/// that range, multiplies by `2^bits - 1`, then rounds to the nearest integer.
/// Vectors convert each component using its matching component of `bits`.
///
/// Rounding uses the exact product, without floating-point error. Halfway cases round
/// up: with `bits = 8`, `0.5` gives `128` and `1.0` gives `255`. Values below `0.0`
/// give `0`; values above `1.0` give `2^bits - 1`. Zeros and subnormal values give
/// `0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `1` to `16`, and each component of `value`
/// must be finite. Results for other bit counts are unspecified. NaN and infinity are
/// outside the supported input domain.
///
/// @family quantize_unorm
/// @variant type=vec4f
@must_use public fn quantize_unorm_vec4f(value: vec4f, bits: vec4u) -> vec4u {
    let scale = (vec4u(1u) << bits) - vec4u(1u);
    return round_scaled_vec4f(clamp(value, vec4f(0.0), vec4f(1.0)), scale);
}

/// Returns a signed integer code representing `value` in [-1, 1]. Clamps `value` to
/// that range, multiplies by `2^(bits - 1) - 1`, then rounds to the nearest integer.
/// Vectors convert each component using its matching component of `bits`.
///
/// Rounding uses the exact product, without floating-point error. Halfway cases round
/// away from zero, so `quantize_snorm(-value)` equals `-quantize_snorm(value)`. With
/// `bits = 8`, `0.5` gives `64`, `-0.5` gives `-64`, and `-1.0` gives `-127`. This is
/// the Direct3D snorm conversion rule, with exact rounding. It also meets the
/// Vulkan rule, which fixes the clamping and the codes for `-1.0`, `0.0` and `1.0`
/// but lets halfway cases round either way.
///
/// Values below `-1.0` give `-(2^(bits - 1) - 1)`; values above `1.0` give
/// `2^(bits - 1) - 1`. The most negative `bits`-bit integer, `-2^(bits - 1)`, is never returned.
/// Zeros and subnormal values give `0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `2` to `16`, and each component of `value`
/// must be finite. Results for other bit counts are unspecified. NaN and infinity are
/// outside the supported input domain.
///
/// @family quantize_snorm
/// @variant type=f32
@must_use public fn quantize_snorm_f32(value: f32, bits: u32) -> i32 {
    // Round the absolute value first, then restore its sign so halfway cases round
    // away from zero.
    let scale = (1u << (bits - 1u)) - 1u;
    let clamped = clamp(value, -1.0, 1.0);
    let magnitude = i32(round_scaled_f32(abs(clamped), scale));
    return select(magnitude, -magnitude, clamped < 0.0);
}

/// Returns a signed integer code representing `value` in [-1, 1]. Clamps `value` to
/// that range, multiplies by `2^(bits - 1) - 1`, then rounds to the nearest integer.
/// Vectors convert each component using its matching component of `bits`.
///
/// Rounding uses the exact product, without floating-point error. Halfway cases round
/// away from zero, so `quantize_snorm(-value)` equals `-quantize_snorm(value)`. With
/// `bits = 8`, `0.5` gives `64`, `-0.5` gives `-64`, and `-1.0` gives `-127`. This is
/// the Direct3D snorm conversion rule, with exact rounding. It also meets the
/// Vulkan rule, which fixes the clamping and the codes for `-1.0`, `0.0` and `1.0`
/// but lets halfway cases round either way.
///
/// Values below `-1.0` give `-(2^(bits - 1) - 1)`; values above `1.0` give
/// `2^(bits - 1) - 1`. The most negative `bits`-bit integer, `-2^(bits - 1)`, is never returned.
/// Zeros and subnormal values give `0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `2` to `16`, and each component of `value`
/// must be finite. Results for other bit counts are unspecified. NaN and infinity are
/// outside the supported input domain.
///
/// @family quantize_snorm
/// @variant type=vec2f
@must_use public fn quantize_snorm_vec2f(value: vec2f, bits: vec2u) -> vec2i {
    // Round the absolute value first, then restore its sign so halfway cases round
    // away from zero.
    let scale = (vec2u(1u) << (bits - vec2u(1u))) - vec2u(1u);
    let clamped = clamp(value, -vec2f(1.0), vec2f(1.0));
    let magnitude = vec2i(round_scaled_vec2f(abs(clamped), scale));
    return select(magnitude, -magnitude, clamped < vec2f(0.0));
}

/// Returns a signed integer code representing `value` in [-1, 1]. Clamps `value` to
/// that range, multiplies by `2^(bits - 1) - 1`, then rounds to the nearest integer.
/// Vectors convert each component using its matching component of `bits`.
///
/// Rounding uses the exact product, without floating-point error. Halfway cases round
/// away from zero, so `quantize_snorm(-value)` equals `-quantize_snorm(value)`. With
/// `bits = 8`, `0.5` gives `64`, `-0.5` gives `-64`, and `-1.0` gives `-127`. This is
/// the Direct3D snorm conversion rule, with exact rounding. It also meets the
/// Vulkan rule, which fixes the clamping and the codes for `-1.0`, `0.0` and `1.0`
/// but lets halfway cases round either way.
///
/// Values below `-1.0` give `-(2^(bits - 1) - 1)`; values above `1.0` give
/// `2^(bits - 1) - 1`. The most negative `bits`-bit integer, `-2^(bits - 1)`, is never returned.
/// Zeros and subnormal values give `0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `2` to `16`, and each component of `value`
/// must be finite. Results for other bit counts are unspecified. NaN and infinity are
/// outside the supported input domain.
///
/// @family quantize_snorm
/// @variant type=vec3f
@must_use public fn quantize_snorm_vec3f(value: vec3f, bits: vec3u) -> vec3i {
    // Round the absolute value first, then restore its sign so halfway cases round
    // away from zero.
    let scale = (vec3u(1u) << (bits - vec3u(1u))) - vec3u(1u);
    let clamped = clamp(value, -vec3f(1.0), vec3f(1.0));
    let magnitude = vec3i(round_scaled_vec3f(abs(clamped), scale));
    return select(magnitude, -magnitude, clamped < vec3f(0.0));
}

/// Returns a signed integer code representing `value` in [-1, 1]. Clamps `value` to
/// that range, multiplies by `2^(bits - 1) - 1`, then rounds to the nearest integer.
/// Vectors convert each component using its matching component of `bits`.
///
/// Rounding uses the exact product, without floating-point error. Halfway cases round
/// away from zero, so `quantize_snorm(-value)` equals `-quantize_snorm(value)`. With
/// `bits = 8`, `0.5` gives `64`, `-0.5` gives `-64`, and `-1.0` gives `-127`. This is
/// the Direct3D snorm conversion rule, with exact rounding. It also meets the
/// Vulkan rule, which fixes the clamping and the codes for `-1.0`, `0.0` and `1.0`
/// but lets halfway cases round either way.
///
/// Values below `-1.0` give `-(2^(bits - 1) - 1)`; values above `1.0` give
/// `2^(bits - 1) - 1`. The most negative `bits`-bit integer, `-2^(bits - 1)`, is never returned.
/// Zeros and subnormal values give `0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `2` to `16`, and each component of `value`
/// must be finite. Results for other bit counts are unspecified. NaN and infinity are
/// outside the supported input domain.
///
/// @family quantize_snorm
/// @variant type=vec4f
@must_use public fn quantize_snorm_vec4f(value: vec4f, bits: vec4u) -> vec4i {
    // Round the absolute value first, then restore its sign so halfway cases round
    // away from zero.
    let scale = (vec4u(1u) << (bits - vec4u(1u))) - vec4u(1u);
    let clamped = clamp(value, -vec4f(1.0), vec4f(1.0));
    let magnitude = vec4i(round_scaled_vec4f(abs(clamped), scale));
    return select(magnitude, -magnitude, clamped < vec4f(0.0));
}

/// Returns the floating-point value represented by unsigned normalized `code`:
/// `code / (2^bits - 1)`, clamped to [0, 1]. Vectors convert each component using its
/// matching component of `bits`.
///
/// Code `0` returns exactly `0.0`. The largest code, `2^bits - 1`, and all larger
/// codes return exactly `1.0`.
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the exact
/// quotient, as specified for WGSL `f32` division. ULP measures error in units of
/// floating-point spacing.
/// For codes from `0` to `2^bits - 1`, this accuracy lets `quantize_unorm` recover
/// the original code with the same `bits`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `1` to `16`. Results for other bit counts
/// are unspecified.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact results at zero and at the clamped endpoints are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_unorm
/// @variant type=f32
@must_use public fn dequantize_unorm_f32(code: u32, bits: u32) -> f32 {
    // Select exact results for zero and codes at or above the upper endpoint,
    // so division rounding cannot affect those results.
    let scale = (1u << bits) - 1u;
    let quotient = select(f32(code) / f32(scale), 0.0, code == 0u);
    return select(quotient, 1.0, code >= scale);
}

/// Returns the floating-point value represented by unsigned normalized `code`:
/// `code / (2^bits - 1)`, clamped to [0, 1]. Vectors convert each component using its
/// matching component of `bits`.
///
/// Code `0` returns exactly `0.0`. The largest code, `2^bits - 1`, and all larger
/// codes return exactly `1.0`.
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the exact
/// quotient, as specified for WGSL `f32` division. ULP measures error in units of
/// floating-point spacing.
/// For codes from `0` to `2^bits - 1`, this accuracy lets `quantize_unorm` recover
/// the original code with the same `bits`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `1` to `16`. Results for other bit counts
/// are unspecified.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact results at zero and at the clamped endpoints are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_unorm
/// @variant type=vec2f
@must_use public fn dequantize_unorm_vec2f(code: vec2u, bits: vec2u) -> vec2f {
    // Select exact results for zero and codes at or above the upper endpoint,
    // so division rounding cannot affect those results.
    let scale = (vec2u(1u) << bits) - vec2u(1u);
    let quotient = select(vec2f(code) / vec2f(scale), vec2f(0.0), code == vec2u(0u));
    return select(quotient, vec2f(1.0), code >= scale);
}

/// Returns the floating-point value represented by unsigned normalized `code`:
/// `code / (2^bits - 1)`, clamped to [0, 1]. Vectors convert each component using its
/// matching component of `bits`.
///
/// Code `0` returns exactly `0.0`. The largest code, `2^bits - 1`, and all larger
/// codes return exactly `1.0`.
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the exact
/// quotient, as specified for WGSL `f32` division. ULP measures error in units of
/// floating-point spacing.
/// For codes from `0` to `2^bits - 1`, this accuracy lets `quantize_unorm` recover
/// the original code with the same `bits`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `1` to `16`. Results for other bit counts
/// are unspecified.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact results at zero and at the clamped endpoints are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_unorm
/// @variant type=vec3f
@must_use public fn dequantize_unorm_vec3f(code: vec3u, bits: vec3u) -> vec3f {
    // Select exact results for zero and codes at or above the upper endpoint,
    // so division rounding cannot affect those results.
    let scale = (vec3u(1u) << bits) - vec3u(1u);
    let quotient = select(vec3f(code) / vec3f(scale), vec3f(0.0), code == vec3u(0u));
    return select(quotient, vec3f(1.0), code >= scale);
}

/// Returns the floating-point value represented by unsigned normalized `code`:
/// `code / (2^bits - 1)`, clamped to [0, 1]. Vectors convert each component using its
/// matching component of `bits`.
///
/// Code `0` returns exactly `0.0`. The largest code, `2^bits - 1`, and all larger
/// codes return exactly `1.0`.
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the exact
/// quotient, as specified for WGSL `f32` division. ULP measures error in units of
/// floating-point spacing.
/// For codes from `0` to `2^bits - 1`, this accuracy lets `quantize_unorm` recover
/// the original code with the same `bits`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `1` to `16`. Results for other bit counts
/// are unspecified.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact results at zero and at the clamped endpoints are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_unorm
/// @variant type=vec4f
@must_use public fn dequantize_unorm_vec4f(code: vec4u, bits: vec4u) -> vec4f {
    // Select exact results for zero and codes at or above the upper endpoint,
    // so division rounding cannot affect those results.
    let scale = (vec4u(1u) << bits) - vec4u(1u);
    let quotient = select(vec4f(code) / vec4f(scale), vec4f(0.0), code == vec4u(0u));
    return select(quotient, vec4f(1.0), code >= scale);
}

/// Returns the floating-point value represented by signed normalized `code`:
/// `code / (2^(bits - 1) - 1)`, clamped to [-1, 1]. Vectors convert each component using its
/// matching component of `bits`.
///
/// Code `0` returns exactly `0.0`. The largest code, `2^(bits - 1) - 1`, and all
/// larger codes return exactly `1.0`. Its negation and all smaller codes return
/// exactly `-1.0`. Thus both `-(2^(bits - 1) - 1)` and the most negative `bits`-bit
/// integer, `-2^(bits - 1)`, represent `-1.0`, as in Direct3D and Vulkan.
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the exact
/// quotient, as specified for WGSL `f32` division. ULP measures error in units of
/// floating-point spacing.
/// For codes from `-(2^(bits - 1) - 1)` to `2^(bits - 1) - 1`, this accuracy lets
/// `quantize_snorm` recover the original code with the same `bits`. The extra code
/// `-2^(bits - 1)` instead becomes `-(2^(bits - 1) - 1)`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `2` to `16`. Results for other bit counts
/// are unspecified.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact results at zero and at the clamped endpoints are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_snorm
/// @variant type=f32
@must_use public fn dequantize_snorm_f32(code: i32, bits: u32) -> f32 {
    let scale = i32((1u << (bits - 1u)) - 1u);
    // Select exact results for zero and codes at or beyond either endpoint,
    // so division rounding cannot affect those results.
    let divided = f32(code) / f32(scale);
    let quotient = select(divided, 0.0, code == 0i);
    let upper = select(quotient, 1.0, code >= scale);
    return select(upper, -1.0, code <= -scale);
}

/// Returns the floating-point value represented by signed normalized `code`:
/// `code / (2^(bits - 1) - 1)`, clamped to [-1, 1]. Vectors convert each component using its
/// matching component of `bits`.
///
/// Code `0` returns exactly `0.0`. The largest code, `2^(bits - 1) - 1`, and all
/// larger codes return exactly `1.0`. Its negation and all smaller codes return
/// exactly `-1.0`. Thus both `-(2^(bits - 1) - 1)` and the most negative `bits`-bit
/// integer, `-2^(bits - 1)`, represent `-1.0`, as in Direct3D and Vulkan.
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the exact
/// quotient, as specified for WGSL `f32` division. ULP measures error in units of
/// floating-point spacing.
/// For codes from `-(2^(bits - 1) - 1)` to `2^(bits - 1) - 1`, this accuracy lets
/// `quantize_snorm` recover the original code with the same `bits`. The extra code
/// `-2^(bits - 1)` instead becomes `-(2^(bits - 1) - 1)`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `2` to `16`. Results for other bit counts
/// are unspecified.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact results at zero and at the clamped endpoints are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_snorm
/// @variant type=vec2f
@must_use public fn dequantize_snorm_vec2f(code: vec2i, bits: vec2u) -> vec2f {
    let scale = vec2i((vec2u(1u) << (bits - vec2u(1u))) - vec2u(1u));
    // Select exact results for zero and codes at or beyond either endpoint,
    // so division rounding cannot affect those results.
    let divided = vec2f(code) / vec2f(scale);
    let quotient = select(divided, vec2f(0.0), code == vec2i(0i));
    let upper = select(quotient, vec2f(1.0), code >= scale);
    return select(upper, -vec2f(1.0), code <= -scale);
}

/// Returns the floating-point value represented by signed normalized `code`:
/// `code / (2^(bits - 1) - 1)`, clamped to [-1, 1]. Vectors convert each component using its
/// matching component of `bits`.
///
/// Code `0` returns exactly `0.0`. The largest code, `2^(bits - 1) - 1`, and all
/// larger codes return exactly `1.0`. Its negation and all smaller codes return
/// exactly `-1.0`. Thus both `-(2^(bits - 1) - 1)` and the most negative `bits`-bit
/// integer, `-2^(bits - 1)`, represent `-1.0`, as in Direct3D and Vulkan.
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the exact
/// quotient, as specified for WGSL `f32` division. ULP measures error in units of
/// floating-point spacing.
/// For codes from `-(2^(bits - 1) - 1)` to `2^(bits - 1) - 1`, this accuracy lets
/// `quantize_snorm` recover the original code with the same `bits`. The extra code
/// `-2^(bits - 1)` instead becomes `-(2^(bits - 1) - 1)`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `2` to `16`. Results for other bit counts
/// are unspecified.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact results at zero and at the clamped endpoints are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_snorm
/// @variant type=vec3f
@must_use public fn dequantize_snorm_vec3f(code: vec3i, bits: vec3u) -> vec3f {
    let scale = vec3i((vec3u(1u) << (bits - vec3u(1u))) - vec3u(1u));
    // Select exact results for zero and codes at or beyond either endpoint,
    // so division rounding cannot affect those results.
    let divided = vec3f(code) / vec3f(scale);
    let quotient = select(divided, vec3f(0.0), code == vec3i(0i));
    let upper = select(quotient, vec3f(1.0), code >= scale);
    return select(upper, -vec3f(1.0), code <= -scale);
}

/// Returns the floating-point value represented by signed normalized `code`:
/// `code / (2^(bits - 1) - 1)`, clamped to [-1, 1]. Vectors convert each component using its
/// matching component of `bits`.
///
/// Code `0` returns exactly `0.0`. The largest code, `2^(bits - 1) - 1`, and all
/// larger codes return exactly `1.0`. Its negation and all smaller codes return
/// exactly `-1.0`. Thus both `-(2^(bits - 1) - 1)` and the most negative `bits`-bit
/// integer, `-2^(bits - 1)`, represent `-1.0`, as in Direct3D and Vulkan.
/// Other codes return `code` divided by the largest code, within 2.5 ULP of the exact
/// quotient, as specified for WGSL `f32` division. ULP measures error in units of
/// floating-point spacing.
/// For codes from `-(2^(bits - 1) - 1)` to `2^(bits - 1) - 1`, this accuracy lets
/// `quantize_snorm` recover the original code with the same `bits`. The extra code
/// `-2^(bits - 1)` instead becomes `-(2^(bits - 1) - 1)`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `2` to `16`. Results for other bit counts
/// are unspecified.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact results at zero and at the clamped endpoints are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family dequantize_snorm
/// @variant type=vec4f
@must_use public fn dequantize_snorm_vec4f(code: vec4i, bits: vec4u) -> vec4f {
    let scale = vec4i((vec4u(1u) << (bits - vec4u(1u))) - vec4u(1u));
    // Select exact results for zero and codes at or beyond either endpoint,
    // so division rounding cannot affect those results.
    let divided = vec4f(code) / vec4f(scale);
    let quotient = select(divided, vec4f(0.0), code == vec4i(0i));
    let upper = select(quotient, vec4f(1.0), code >= scale);
    return select(upper, -vec4f(1.0), code <= -scale);
}

/// Returns one `u32` containing unsigned normalized codes for the components of
/// `value`. Each component is converted by `quantize_unorm` using its matching
/// component of `bits`.
///
/// Fields are stored in component order, starting at bit `0`. The first field uses
/// `bits.x` bits; each later field starts immediately above the previous one. Packing
/// sets bits above the last field to zero; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec2u(10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `1` to `16`, and their sum must be at most
/// `32`. Each component of `value` must be finite. Results for other bit counts are
/// unspecified. NaN and infinity are outside the supported input domain.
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

/// Returns one `u32` containing unsigned normalized codes for the components of
/// `value`. Each component is converted by `quantize_unorm` using its matching
/// component of `bits`.
///
/// Fields are stored in component order, starting at bit `0`. The first field uses
/// `bits.x` bits; each later field starts immediately above the previous one. Packing
/// sets bits above the last field to zero; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec3u(10, 10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `1` to `16`, and their sum must be at most
/// `32`. Each component of `value` must be finite. Results for other bit counts are
/// unspecified. NaN and infinity are outside the supported input domain.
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

/// Returns one `u32` containing unsigned normalized codes for the components of
/// `value`. Each component is converted by `quantize_unorm` using its matching
/// component of `bits`.
///
/// Fields are stored in component order, starting at bit `0`. The first field uses
/// `bits.x` bits; each later field starts immediately above the previous one. Packing
/// sets bits above the last field to zero; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec4u(10, 10, 10, 2)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `1` to `16`, and their sum must be at most
/// `32`. Each component of `value` must be finite. Results for other bit counts are
/// unspecified. NaN and infinity are outside the supported input domain.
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

/// Returns one `u32` containing signed normalized codes for the components of
/// `value`. Each component is converted by `quantize_snorm` using its matching
/// component of `bits`. Each field stores its code in two's complement, the binary
/// representation used for signed integers.
///
/// Fields are stored in component order, starting at bit `0`. The first field uses
/// `bits.x` bits; each later field starts immediately above the previous one. Packing
/// sets bits above the last field to zero; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec2u(10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `2` to `16`, and their sum must be at most
/// `32`. Each component of `value` must be finite. Results for other bit counts are
/// unspecified. NaN and infinity are outside the supported input domain.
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

/// Returns one `u32` containing signed normalized codes for the components of
/// `value`. Each component is converted by `quantize_snorm` using its matching
/// component of `bits`. Each field stores its code in two's complement, the binary
/// representation used for signed integers.
///
/// Fields are stored in component order, starting at bit `0`. The first field uses
/// `bits.x` bits; each later field starts immediately above the previous one. Packing
/// sets bits above the last field to zero; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec3u(10, 10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `2` to `16`, and their sum must be at most
/// `32`. Each component of `value` must be finite. Results for other bit counts are
/// unspecified. NaN and infinity are outside the supported input domain.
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

/// Returns one `u32` containing signed normalized codes for the components of
/// `value`. Each component is converted by `quantize_snorm` using its matching
/// component of `bits`. Each field stores its code in two's complement, the binary
/// representation used for signed integers.
///
/// Fields are stored in component order, starting at bit `0`. The first field uses
/// `bits.x` bits; each later field starts immediately above the previous one. Packing
/// sets bits above the last field to zero; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec4u(10, 10, 10, 2)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `2` to `16`, and their sum must be at most
/// `32`. Each component of `value` must be finite. Results for other bit counts are
/// unspecified. NaN and infinity are outside the supported input domain.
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

/// Reads unsigned normalized codes from `packed` and returns their floating-point
/// values. Each field is converted by `dequantize_unorm` using its matching component
/// of `bits`. Use the same `bits` as in `pack_unorm` to read back the stored values.
///
/// Fields are stored in component order, starting at bit `0`. The first field uses
/// `bits.x` bits; each later field starts immediately above the previous one. Packing
/// sets bits above the last field to zero; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec2u(10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `1` to `16`, and their sum must be at most
/// `32`. Results for other bit counts are unspecified.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact results at zero and at the clamped endpoints are unaffected. See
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

/// Reads unsigned normalized codes from `packed` and returns their floating-point
/// values. Each field is converted by `dequantize_unorm` using its matching component
/// of `bits`. Use the same `bits` as in `pack_unorm` to read back the stored values.
///
/// Fields are stored in component order, starting at bit `0`. The first field uses
/// `bits.x` bits; each later field starts immediately above the previous one. Packing
/// sets bits above the last field to zero; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec3u(10, 10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `1` to `16`, and their sum must be at most
/// `32`. Results for other bit counts are unspecified.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact results at zero and at the clamped endpoints are unaffected. See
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

/// Reads unsigned normalized codes from `packed` and returns their floating-point
/// values. Each field is converted by `dequantize_unorm` using its matching component
/// of `bits`. Use the same `bits` as in `pack_unorm` to read back the stored values.
///
/// Fields are stored in component order, starting at bit `0`. The first field uses
/// `bits.x` bits; each later field starts immediately above the previous one. Packing
/// sets bits above the last field to zero; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec4u(10, 10, 10, 2)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `1` to `16`, and their sum must be at most
/// `32`. Results for other bit counts are unspecified.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact results at zero and at the clamped endpoints are unaffected. See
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

/// Reads signed normalized codes in two's complement from `packed` and returns their
/// floating-point values. Each field is converted by `dequantize_snorm` using its
/// matching component of `bits`. Use the same `bits` as in `pack_snorm` to read back
/// the stored values. A field containing `-2^(bits - 1)` returns `-1.0`, although
/// `pack_snorm` never writes that code.
///
/// Fields are stored in component order, starting at bit `0`. The first field uses
/// `bits.x` bits; each later field starts immediately above the previous one. Packing
/// sets bits above the last field to zero; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec2u(10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `2` to `16`, and their sum must be at most
/// `32`. Results for other bit counts are unspecified.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact results at zero and at the clamped endpoints are unaffected. See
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

/// Reads signed normalized codes in two's complement from `packed` and returns their
/// floating-point values. Each field is converted by `dequantize_snorm` using its
/// matching component of `bits`. Use the same `bits` as in `pack_snorm` to read back
/// the stored values. A field containing `-2^(bits - 1)` returns `-1.0`, although
/// `pack_snorm` never writes that code.
///
/// Fields are stored in component order, starting at bit `0`. The first field uses
/// `bits.x` bits; each later field starts immediately above the previous one. Packing
/// sets bits above the last field to zero; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec3u(10, 10, 10)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `2` to `16`, and their sum must be at most
/// `32`. Results for other bit counts are unspecified.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact results at zero and at the clamped endpoints are unaffected. See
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

/// Reads signed normalized codes in two's complement from `packed` and returns their
/// floating-point values. Each field is converted by `dequantize_snorm` using its
/// matching component of `bits`. Use the same `bits` as in `pack_snorm` to read back
/// the stored values. A field containing `-2^(bits - 1)` returns `-1.0`, although
/// `pack_snorm` never writes that code.
///
/// Fields are stored in component order, starting at bit `0`. The first field uses
/// `bits.x` bits; each later field starts immediately above the previous one. Packing
/// sets bits above the last field to zero; unpacking ignores them.
///
/// For example, with `bits` of
/// `vec4u(10, 10, 10, 2)`,
/// `x` occupies bits `0` to `9`, and `y` occupies bits `10` to `19`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Each component of `bits` must be from `2` to `16`, and their sum must be at most
/// `32`. Results for other bit counts are unspecified.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may replace division
/// with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not
/// guaranteed. Exact results at zero and at the clamped endpoints are unaffected. See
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
