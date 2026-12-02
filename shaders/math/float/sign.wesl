// Generated from src/shaders/math/float/sign.wesl.j2. Do not edit.
//! Floating-point sign manipulation.
//!
//! `copysign` combines the magnitude of one value with the sign of another,
//! reading and writing the [IEEE-754](https://en.wikipedia.org/wiki/IEEE_754) [sign bit](https://en.wikipedia.org/wiki/Sign_bit) directly. Unlike a comparison
//! such as `sign_from < 0.0`, it reads the sign of a [zero](https://en.wikipedia.org/wiki/Signed_zero) too, but WGSL may
//! not keep the sign of a zero.

/// Returns `magnitude` with its sign bit replaced by the sign bit of `sign_from`.
///
/// The result is `|magnitude|` when `sign_from` is positive or positive zero, and
/// `-|magnitude|` when `sign_from` is negative or negative zero. A zero magnitude
/// gives a zero of `sign_from`'s sign. For normal and zero magnitudes, all other
/// bits of `magnitude` are kept exactly. WGSL may not keep the sign of a zero,
/// in an input or in the result.
///
/// [Subnormal](https://en.wikipedia.org/wiki/Subnormal_number) inputs are accepted, but WGSL may flush subnormals to zero: a
/// subnormal input may already be zero when passed, and a subnormal result may
/// itself be returned as zero.
///
/// @family copysign
/// @variant type=f32
@must_use public fn copysign_f32(magnitude: f32, sign_from: f32) -> f32 {
    let magnitude_bits = bitcast<u32>(magnitude) & u32(0x7fffffffu);
    let sign_bits = bitcast<u32>(sign_from) & u32(0x80000000u);
    return bitcast<f32>(magnitude_bits | sign_bits);
}

/// Returns `magnitude` with its sign bit replaced by the sign bit of `sign_from`.
///
/// Copies the sign to each component using the matching component of `sign_from`.
///
/// The result is `|magnitude|` when `sign_from` is positive or positive zero, and
/// `-|magnitude|` when `sign_from` is negative or negative zero. A zero magnitude
/// gives a zero of `sign_from`'s sign. For normal and zero magnitudes, all other
/// bits of `magnitude` are kept exactly. WGSL may not keep the sign of a zero,
/// in an input or in the result.
///
/// [Subnormal](https://en.wikipedia.org/wiki/Subnormal_number) inputs are accepted, but WGSL may flush subnormals to zero: a
/// subnormal input may already be zero when passed, and a subnormal result may
/// itself be returned as zero.
///
/// @family copysign
/// @variant type=vec2f
@must_use public fn copysign_vec2f(magnitude: vec2f, sign_from: vec2f) -> vec2f {
    let magnitude_bits = bitcast<vec2u>(magnitude) & vec2u(0x7fffffffu);
    let sign_bits = bitcast<vec2u>(sign_from) & vec2u(0x80000000u);
    return bitcast<vec2f>(magnitude_bits | sign_bits);
}

/// Returns `magnitude` with its sign bit replaced by the sign bit of `sign_from`.
///
/// Copies the sign to each component using the matching component of `sign_from`.
///
/// The result is `|magnitude|` when `sign_from` is positive or positive zero, and
/// `-|magnitude|` when `sign_from` is negative or negative zero. A zero magnitude
/// gives a zero of `sign_from`'s sign. For normal and zero magnitudes, all other
/// bits of `magnitude` are kept exactly. WGSL may not keep the sign of a zero,
/// in an input or in the result.
///
/// [Subnormal](https://en.wikipedia.org/wiki/Subnormal_number) inputs are accepted, but WGSL may flush subnormals to zero: a
/// subnormal input may already be zero when passed, and a subnormal result may
/// itself be returned as zero.
///
/// @family copysign
/// @variant type=vec3f
@must_use public fn copysign_vec3f(magnitude: vec3f, sign_from: vec3f) -> vec3f {
    let magnitude_bits = bitcast<vec3u>(magnitude) & vec3u(0x7fffffffu);
    let sign_bits = bitcast<vec3u>(sign_from) & vec3u(0x80000000u);
    return bitcast<vec3f>(magnitude_bits | sign_bits);
}

/// Returns `magnitude` with its sign bit replaced by the sign bit of `sign_from`.
///
/// Copies the sign to each component using the matching component of `sign_from`.
///
/// The result is `|magnitude|` when `sign_from` is positive or positive zero, and
/// `-|magnitude|` when `sign_from` is negative or negative zero. A zero magnitude
/// gives a zero of `sign_from`'s sign. For normal and zero magnitudes, all other
/// bits of `magnitude` are kept exactly. WGSL may not keep the sign of a zero,
/// in an input or in the result.
///
/// [Subnormal](https://en.wikipedia.org/wiki/Subnormal_number) inputs are accepted, but WGSL may flush subnormals to zero: a
/// subnormal input may already be zero when passed, and a subnormal result may
/// itself be returned as zero.
///
/// @family copysign
/// @variant type=vec4f
@must_use public fn copysign_vec4f(magnitude: vec4f, sign_from: vec4f) -> vec4f {
    let magnitude_bits = bitcast<vec4u>(magnitude) & vec4u(0x7fffffffu);
    let sign_bits = bitcast<vec4u>(sign_from) & vec4u(0x80000000u);
    return bitcast<vec4f>(magnitude_bits | sign_bits);
}
