// Generated from src/shaders/colour/transfer.wesl.j2. Do not edit.
//! Convert between stored sRGB colours and linear-light colours for calculations.
//!
//! Linear-light values measure light intensity: doubling a value doubles the
//! light. Use them for lighting and blending. sRGB encoding gives dark colours
//! more storage precision and is commonly used for images and display output.
//!
//! Use `srgb_decode` before working with sRGB colours and `srgb_encode` to
//! convert the result back. These functions use the standard sRGB curves
//! (IEC 61966-2-1). Negative inputs follow the same curves with a negative
//! result, as extended sRGB (IEC 61966-2-2) and CSS Color 4 define. This lets
//! colours outside the usual display range retain their sign.
//!
//! An `-srgb` texture format decodes colour automatically when sampled, and an
//! `-srgb` render target encodes it when written. Use these functions when that
//! conversion is not automatic. Convert only RGB channels; leave alpha linear.
//!
//! This example halves a pixel's light intensity and preserves its alpha.
//! Both textures store sRGB colours in `rgba8unorm`, a format with no automatic
//! sRGB conversion.
//!
//! ```wesl
//! import nibe_gpu::colour::transfer::{srgb_decode_vec3f, srgb_encode_vec3f};
//!
//! @group(0) @binding(0) var source: texture_2d<f32>;
//! @group(0) @binding(1) var target: texture_storage_2d<rgba8unorm, write>;
//!
//! // Work in linear light, then convert back to the stored colour format.
//! fn darken(pixel: vec2u) {
//!     let stored = textureLoad(source, pixel, 0);
//!     let linear = srgb_decode_vec3f(stored.rgb) * 0.5;
//!     textureStore(target, pixel, vec4f(srgb_encode_vec3f(linear), stored.a));
//! }
//! ```

/// Returns the sRGB encoding of the linear-light `value` for storage or display.
///
/// For nonnegative inputs, the curve has two parts:
///
/// - At or below `0.0031308`, returns $`12.92 \cdot value`$.
/// - Above `0.0031308`, returns $`1.055 \cdot value^{1/2.4} - 0.055`$.
///   Values above `1` remain above `1` after conversion.
///
/// Negative inputs mirror the positive curve: convert the magnitude, then
/// negate the result. This follows extended sRGB (IEC 61966-2-2). Use
/// `srgb_decode` to convert back to linear light.
/// The result is not limited to [0, 1]. Apply `saturate` to the input first
/// if you need an encoded value in that range.
///
/// The absolute error from the exact curve is at most `1e-5` for inputs in
/// [-1, 1]. Outside that range, the relative error is at most `1e-4`. The
/// standard curve itself has a small discontinuity: its two parts differ by
/// about `3e-8` where they join.
///
/// @family srgb_encode
/// @variant type=f32
@must_use public fn srgb_encode_f32(value: f32) -> f32 {
    // Apply the positive curve to the magnitude; restore the input sign below.
    let magnitude = abs(value);

    // `select` evaluates both choices. Keep the unused power calculation
    // away from zero even when the linear part supplies the result.
    let curve = 1.055 * pow(max(magnitude, 0.0031308), 0.41666666) - 0.055;
    let encoded = select(curve, 12.92 * magnitude, magnitude <= 0.0031308);
    return sign(value) * encoded;
}

/// Returns the sRGB encoding of the linear-light `value` for storage or display.
///
/// Applies the conversion separately to red, green, and blue.
///
/// For nonnegative inputs, the curve has two parts:
///
/// - At or below `0.0031308`, returns $`12.92 \cdot value`$.
/// - Above `0.0031308`, returns $`1.055 \cdot value^{1/2.4} - 0.055`$.
///   Values above `1` remain above `1` after conversion.
///
/// Negative inputs mirror the positive curve: convert the magnitude, then
/// negate the result. This follows extended sRGB (IEC 61966-2-2). Use
/// `srgb_decode` to convert back to linear light.
/// The result is not limited to [0, 1]. Apply `saturate` to the input first
/// if you need an encoded value in that range.
///
/// The absolute error from the exact curve is at most `1e-5` for inputs in
/// [-1, 1]. Outside that range, the relative error is at most `1e-4`. The
/// standard curve itself has a small discontinuity: its two parts differ by
/// about `3e-8` where they join.
///
/// @family srgb_encode
/// @variant type=vec3f
@must_use public fn srgb_encode_vec3f(value: vec3f) -> vec3f {
    // Apply the positive curve to the magnitude; restore the input sign below.
    let magnitude = abs(value);

    // `select` evaluates both choices. Keep the unused power calculation
    // away from zero even when the linear part supplies the result.
    let curve = 1.055 * pow(max(magnitude, vec3f(0.0031308)), vec3f(0.41666666)) - 0.055;
    let encoded = select(curve, 12.92 * magnitude, magnitude <= vec3f(0.0031308));
    return sign(value) * encoded;
}

/// Returns the linear-light value of the sRGB-encoded `value`, ready for
/// lighting or blending.
///
/// For nonnegative inputs, the curve has two parts:
///
/// - At or below `0.04045`, returns $`value / 12.92`$.
/// - Above `0.04045`, returns $`((value + 0.055) / 1.055)^{2.4}`$.
///   Values above `1` remain above `1` after conversion.
///
/// Negative inputs mirror the positive curve: convert the magnitude, then
/// negate the result. This follows extended sRGB (IEC 61966-2-2). Use
/// `srgb_encode` to convert back to sRGB. The result is not limited to [0, 1].
///
/// Keep the input magnitude at or below `1e16`. Above about `1.2e16`, the
/// decoded value is too large for `f32` and overflows.
///
/// The relative error from the exact curve is at most `1e-5` for inputs in
/// [-1, 1], and at most `1e-4` for other supported inputs.
///
/// @family srgb_decode
/// @variant type=f32
@must_use public fn srgb_decode_f32(value: f32) -> f32 {
    // Apply the positive curve to the magnitude; restore the input sign below.
    let magnitude = abs(value);

    // `select` evaluates both choices. Keep the unused power calculation
    // away from zero even when the linear part supplies the result. Use
    // multiplication by precomputed reciprocals to reduce division error.
    let base = max(magnitude, 0.04045) * (1.0 / 1.055) + (0.055 / 1.055);
    let curve = pow(base, 2.4);
    let decoded = select(curve, magnitude * (1.0 / 12.92), magnitude <= 0.04045);
    return sign(value) * decoded;
}

/// Returns the linear-light value of the sRGB-encoded `value`, ready for
/// lighting or blending.
///
/// Applies the conversion separately to red, green, and blue.
///
/// For nonnegative inputs, the curve has two parts:
///
/// - At or below `0.04045`, returns $`value / 12.92`$.
/// - Above `0.04045`, returns $`((value + 0.055) / 1.055)^{2.4}`$.
///   Values above `1` remain above `1` after conversion.
///
/// Negative inputs mirror the positive curve: convert the magnitude, then
/// negate the result. This follows extended sRGB (IEC 61966-2-2). Use
/// `srgb_encode` to convert back to sRGB. The result is not limited to [0, 1].
///
/// Keep the input magnitude at or below `1e16`. Above about `1.2e16`, the
/// decoded value is too large for `f32` and overflows.
///
/// The relative error from the exact curve is at most `1e-5` for inputs in
/// [-1, 1], and at most `1e-4` for other supported inputs.
///
/// @family srgb_decode
/// @variant type=vec3f
@must_use public fn srgb_decode_vec3f(value: vec3f) -> vec3f {
    // Apply the positive curve to the magnitude; restore the input sign below.
    let magnitude = abs(value);

    // `select` evaluates both choices. Keep the unused power calculation
    // away from zero even when the linear part supplies the result. Use
    // multiplication by precomputed reciprocals to reduce division error.
    let base = max(magnitude, vec3f(0.04045)) * (1.0 / 1.055) + (0.055 / 1.055);
    let curve = pow(base, vec3f(2.4));
    let decoded = select(curve, magnitude * (1.0 / 12.92), magnitude <= vec3f(0.04045));
    return sign(value) * decoded;
}
