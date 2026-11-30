// Generated from src/shaders/bits/float/classify.wesl.j2. Do not edit.
//! Classification of `f32` values by their IEEE-754 bit pattern.
//!
//! `is_nan_bits`, `is_inf_bits`, `is_finite_bits`, and `is_subnormal_bits` report
//! whether an `f32` encoding is a NaN, an infinity, a finite value, or a
//! subnormal. They inspect the sign, exponent, and mantissa bits with integer
//! operations instead of comparing floats, because WGSL lets implementations
//! assume that float values are finite and fold tests such as `x != x` away.
//!
//! Each family accepts either `f32` values (`f32`, `vec2f`, `vec3f`, `vec4f`) or the raw
//! 32-bit encodings as unsigned integers (`u32`, `vec2u`, `vec3u`, `vec4u`). Use the
//! unsigned forms for data that is already stored as bits, such as a buffer
//! declared as `array<u32>`; they give an exact answer for every bit pattern.
//! The `f32` forms classify whatever bits `bitcast` returns for the value.
//!
//! These functions classify encodings only. WGSL does not guarantee that float
//! arithmetic produces a NaN or an infinity, that a non-finite value keeps its
//! bits through arithmetic, or that subnormals are not flushed to zero.

/// Returns `true` when the encoding is a NaN.
///
/// A NaN encoding has every exponent bit set and a nonzero mantissa. Either
/// sign matches, and quiet and signalling NaNs both match.
///
/// Classifies the bits that `bitcast<u32>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may assume `value` is never a NaN or an infinity
/// before this function receives it. To classify stored bit patterns exactly,
/// use the `u32` variant. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_nan_bits
/// @variant type=f32
@must_use public fn is_nan_bits_f32(value: f32) -> bool {
    return is_nan_bits_u32(bitcast<u32>(value));
}

/// Returns a mask that is `true` in each component whose encoding is a NaN.
///
/// A NaN encoding has every exponent bit set and a nonzero mantissa. Either
/// sign matches, and quiet and signalling NaNs both match.
///
/// Classifies the bits that `bitcast<vec2u>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may assume `value` is never a NaN or an infinity
/// before this function receives it. To classify stored bit patterns exactly,
/// use the `vec2u` variant. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_nan_bits
/// @variant type=vec2f
@must_use public fn is_nan_bits_vec2f(value: vec2f) -> vec2<bool> {
    return is_nan_bits_vec2u(bitcast<vec2u>(value));
}

/// Returns a mask that is `true` in each component whose encoding is a NaN.
///
/// A NaN encoding has every exponent bit set and a nonzero mantissa. Either
/// sign matches, and quiet and signalling NaNs both match.
///
/// Classifies the bits that `bitcast<vec3u>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may assume `value` is never a NaN or an infinity
/// before this function receives it. To classify stored bit patterns exactly,
/// use the `vec3u` variant. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_nan_bits
/// @variant type=vec3f
@must_use public fn is_nan_bits_vec3f(value: vec3f) -> vec3<bool> {
    return is_nan_bits_vec3u(bitcast<vec3u>(value));
}

/// Returns a mask that is `true` in each component whose encoding is a NaN.
///
/// A NaN encoding has every exponent bit set and a nonzero mantissa. Either
/// sign matches, and quiet and signalling NaNs both match.
///
/// Classifies the bits that `bitcast<vec4u>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may assume `value` is never a NaN or an infinity
/// before this function receives it. To classify stored bit patterns exactly,
/// use the `vec4u` variant. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_nan_bits
/// @variant type=vec4f
@must_use public fn is_nan_bits_vec4f(value: vec4f) -> vec4<bool> {
    return is_nan_bits_vec4u(bitcast<vec4u>(value));
}

/// Returns `true` when the encoding is a NaN.
///
/// A NaN encoding has every exponent bit set and a nonzero mantissa. Either
/// sign matches, and quiet and signalling NaNs both match.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_nan_bits
/// @variant type=u32
@must_use public fn is_nan_bits_u32(bits: u32) -> bool {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & 0x7fffffffu;

    return magnitude > 0x7f800000u;
}

/// Returns a mask that is `true` in each component whose encoding is a NaN.
///
/// A NaN encoding has every exponent bit set and a nonzero mantissa. Either
/// sign matches, and quiet and signalling NaNs both match.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_nan_bits
/// @variant type=vec2u
@must_use public fn is_nan_bits_vec2u(bits: vec2u) -> vec2<bool> {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & vec2u(0x7fffffffu);

    return magnitude > vec2u(0x7f800000u);
}

/// Returns a mask that is `true` in each component whose encoding is a NaN.
///
/// A NaN encoding has every exponent bit set and a nonzero mantissa. Either
/// sign matches, and quiet and signalling NaNs both match.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_nan_bits
/// @variant type=vec3u
@must_use public fn is_nan_bits_vec3u(bits: vec3u) -> vec3<bool> {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & vec3u(0x7fffffffu);

    return magnitude > vec3u(0x7f800000u);
}

/// Returns a mask that is `true` in each component whose encoding is a NaN.
///
/// A NaN encoding has every exponent bit set and a nonzero mantissa. Either
/// sign matches, and quiet and signalling NaNs both match.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_nan_bits
/// @variant type=vec4u
@must_use public fn is_nan_bits_vec4u(bits: vec4u) -> vec4<bool> {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & vec4u(0x7fffffffu);

    return magnitude > vec4u(0x7f800000u);
}

/// Returns `true` when the encoding is an infinity.
///
/// An infinity encoding has every exponent bit set and a zero mantissa.
/// Positive and negative infinity both match.
///
/// Classifies the bits that `bitcast<u32>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may assume `value` is never a NaN or an infinity
/// before this function receives it. To classify stored bit patterns exactly,
/// use the `u32` variant. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_inf_bits
/// @variant type=f32
@must_use public fn is_inf_bits_f32(value: f32) -> bool {
    return is_inf_bits_u32(bitcast<u32>(value));
}

/// Returns a mask that is `true` in each component whose encoding is an infinity.
///
/// An infinity encoding has every exponent bit set and a zero mantissa.
/// Positive and negative infinity both match.
///
/// Classifies the bits that `bitcast<vec2u>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may assume `value` is never a NaN or an infinity
/// before this function receives it. To classify stored bit patterns exactly,
/// use the `vec2u` variant. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_inf_bits
/// @variant type=vec2f
@must_use public fn is_inf_bits_vec2f(value: vec2f) -> vec2<bool> {
    return is_inf_bits_vec2u(bitcast<vec2u>(value));
}

/// Returns a mask that is `true` in each component whose encoding is an infinity.
///
/// An infinity encoding has every exponent bit set and a zero mantissa.
/// Positive and negative infinity both match.
///
/// Classifies the bits that `bitcast<vec3u>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may assume `value` is never a NaN or an infinity
/// before this function receives it. To classify stored bit patterns exactly,
/// use the `vec3u` variant. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_inf_bits
/// @variant type=vec3f
@must_use public fn is_inf_bits_vec3f(value: vec3f) -> vec3<bool> {
    return is_inf_bits_vec3u(bitcast<vec3u>(value));
}

/// Returns a mask that is `true` in each component whose encoding is an infinity.
///
/// An infinity encoding has every exponent bit set and a zero mantissa.
/// Positive and negative infinity both match.
///
/// Classifies the bits that `bitcast<vec4u>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may assume `value` is never a NaN or an infinity
/// before this function receives it. To classify stored bit patterns exactly,
/// use the `vec4u` variant. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_inf_bits
/// @variant type=vec4f
@must_use public fn is_inf_bits_vec4f(value: vec4f) -> vec4<bool> {
    return is_inf_bits_vec4u(bitcast<vec4u>(value));
}

/// Returns `true` when the encoding is an infinity.
///
/// An infinity encoding has every exponent bit set and a zero mantissa.
/// Positive and negative infinity both match.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_inf_bits
/// @variant type=u32
@must_use public fn is_inf_bits_u32(bits: u32) -> bool {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & 0x7fffffffu;

    return magnitude == 0x7f800000u;
}

/// Returns a mask that is `true` in each component whose encoding is an infinity.
///
/// An infinity encoding has every exponent bit set and a zero mantissa.
/// Positive and negative infinity both match.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_inf_bits
/// @variant type=vec2u
@must_use public fn is_inf_bits_vec2u(bits: vec2u) -> vec2<bool> {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & vec2u(0x7fffffffu);

    return magnitude == vec2u(0x7f800000u);
}

/// Returns a mask that is `true` in each component whose encoding is an infinity.
///
/// An infinity encoding has every exponent bit set and a zero mantissa.
/// Positive and negative infinity both match.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_inf_bits
/// @variant type=vec3u
@must_use public fn is_inf_bits_vec3u(bits: vec3u) -> vec3<bool> {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & vec3u(0x7fffffffu);

    return magnitude == vec3u(0x7f800000u);
}

/// Returns a mask that is `true` in each component whose encoding is an infinity.
///
/// An infinity encoding has every exponent bit set and a zero mantissa.
/// Positive and negative infinity both match.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_inf_bits
/// @variant type=vec4u
@must_use public fn is_inf_bits_vec4u(bits: vec4u) -> vec4<bool> {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & vec4u(0x7fffffffu);

    return magnitude == vec4u(0x7f800000u);
}

/// Returns `true` when the encoding is finite.
///
/// A finite encoding has at least one exponent bit clear: zero, subnormal, or
/// normal, with either sign. NaNs and infinities do not match.
///
/// Classifies the bits that `bitcast<u32>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may assume `value` is never a NaN or an infinity
/// before this function receives it. To classify stored bit patterns exactly,
/// use the `u32` variant. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_finite_bits
/// @variant type=f32
@must_use public fn is_finite_bits_f32(value: f32) -> bool {
    return is_finite_bits_u32(bitcast<u32>(value));
}

/// Returns a mask that is `true` in each component whose encoding is finite.
///
/// A finite encoding has at least one exponent bit clear: zero, subnormal, or
/// normal, with either sign. NaNs and infinities do not match.
///
/// Classifies the bits that `bitcast<vec2u>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may assume `value` is never a NaN or an infinity
/// before this function receives it. To classify stored bit patterns exactly,
/// use the `vec2u` variant. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_finite_bits
/// @variant type=vec2f
@must_use public fn is_finite_bits_vec2f(value: vec2f) -> vec2<bool> {
    return is_finite_bits_vec2u(bitcast<vec2u>(value));
}

/// Returns a mask that is `true` in each component whose encoding is finite.
///
/// A finite encoding has at least one exponent bit clear: zero, subnormal, or
/// normal, with either sign. NaNs and infinities do not match.
///
/// Classifies the bits that `bitcast<vec3u>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may assume `value` is never a NaN or an infinity
/// before this function receives it. To classify stored bit patterns exactly,
/// use the `vec3u` variant. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_finite_bits
/// @variant type=vec3f
@must_use public fn is_finite_bits_vec3f(value: vec3f) -> vec3<bool> {
    return is_finite_bits_vec3u(bitcast<vec3u>(value));
}

/// Returns a mask that is `true` in each component whose encoding is finite.
///
/// A finite encoding has at least one exponent bit clear: zero, subnormal, or
/// normal, with either sign. NaNs and infinities do not match.
///
/// Classifies the bits that `bitcast<vec4u>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may assume `value` is never a NaN or an infinity
/// before this function receives it. To classify stored bit patterns exactly,
/// use the `vec4u` variant. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_finite_bits
/// @variant type=vec4f
@must_use public fn is_finite_bits_vec4f(value: vec4f) -> vec4<bool> {
    return is_finite_bits_vec4u(bitcast<vec4u>(value));
}

/// Returns `true` when the encoding is finite.
///
/// A finite encoding has at least one exponent bit clear: zero, subnormal, or
/// normal, with either sign. NaNs and infinities do not match.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_finite_bits
/// @variant type=u32
@must_use public fn is_finite_bits_u32(bits: u32) -> bool {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & 0x7fffffffu;

    return magnitude < 0x7f800000u;
}

/// Returns a mask that is `true` in each component whose encoding is finite.
///
/// A finite encoding has at least one exponent bit clear: zero, subnormal, or
/// normal, with either sign. NaNs and infinities do not match.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_finite_bits
/// @variant type=vec2u
@must_use public fn is_finite_bits_vec2u(bits: vec2u) -> vec2<bool> {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & vec2u(0x7fffffffu);

    return magnitude < vec2u(0x7f800000u);
}

/// Returns a mask that is `true` in each component whose encoding is finite.
///
/// A finite encoding has at least one exponent bit clear: zero, subnormal, or
/// normal, with either sign. NaNs and infinities do not match.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_finite_bits
/// @variant type=vec3u
@must_use public fn is_finite_bits_vec3u(bits: vec3u) -> vec3<bool> {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & vec3u(0x7fffffffu);

    return magnitude < vec3u(0x7f800000u);
}

/// Returns a mask that is `true` in each component whose encoding is finite.
///
/// A finite encoding has at least one exponent bit clear: zero, subnormal, or
/// normal, with either sign. NaNs and infinities do not match.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_finite_bits
/// @variant type=vec4u
@must_use public fn is_finite_bits_vec4u(bits: vec4u) -> vec4<bool> {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & vec4u(0x7fffffffu);

    return magnitude < vec4u(0x7f800000u);
}

/// Returns `true` when the encoding is subnormal.
///
/// A subnormal encoding has every exponent bit clear and a nonzero mantissa,
/// with either sign. Zero is not subnormal.
///
/// Classifies the bits that `bitcast<u32>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_subnormal_bits
/// @variant type=f32
@must_use public fn is_subnormal_bits_f32(value: f32) -> bool {
    return is_subnormal_bits_u32(bitcast<u32>(value));
}

/// Returns a mask that is `true` in each component whose encoding is subnormal.
///
/// A subnormal encoding has every exponent bit clear and a nonzero mantissa,
/// with either sign. Zero is not subnormal.
///
/// Classifies the bits that `bitcast<vec2u>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_subnormal_bits
/// @variant type=vec2f
@must_use public fn is_subnormal_bits_vec2f(value: vec2f) -> vec2<bool> {
    return is_subnormal_bits_vec2u(bitcast<vec2u>(value));
}

/// Returns a mask that is `true` in each component whose encoding is subnormal.
///
/// A subnormal encoding has every exponent bit clear and a nonzero mantissa,
/// with either sign. Zero is not subnormal.
///
/// Classifies the bits that `bitcast<vec3u>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_subnormal_bits
/// @variant type=vec3f
@must_use public fn is_subnormal_bits_vec3f(value: vec3f) -> vec3<bool> {
    return is_subnormal_bits_vec3u(bitcast<vec3u>(value));
}

/// Returns a mask that is `true` in each component whose encoding is subnormal.
///
/// A subnormal encoding has every exponent bit clear and a nonzero mantissa,
/// with either sign. Zero is not subnormal.
///
/// Classifies the bits that `bitcast<vec4u>` returns for `value`. The
/// result reflects `value` as the implementation holds it at the call: WGSL does
/// not guarantee that arithmetic produces NaNs or infinities, or that
/// subnormals survive arithmetic without being flushed to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_subnormal_bits
/// @variant type=vec4f
@must_use public fn is_subnormal_bits_vec4f(value: vec4f) -> vec4<bool> {
    return is_subnormal_bits_vec4u(bitcast<vec4u>(value));
}

/// Returns `true` when the encoding is subnormal.
///
/// A subnormal encoding has every exponent bit clear and a nonzero mantissa,
/// with either sign. Zero is not subnormal.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_subnormal_bits
/// @variant type=u32
@must_use public fn is_subnormal_bits_u32(bits: u32) -> bool {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & 0x7fffffffu;

    // Subtracting one wraps zero to the maximum, so only subnormal magnitudes
    // fall below the largest subnormal encoding.
    return magnitude - 1u < 0x007fffffu;
}

/// Returns a mask that is `true` in each component whose encoding is subnormal.
///
/// A subnormal encoding has every exponent bit clear and a nonzero mantissa,
/// with either sign. Zero is not subnormal.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_subnormal_bits
/// @variant type=vec2u
@must_use public fn is_subnormal_bits_vec2u(bits: vec2u) -> vec2<bool> {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & vec2u(0x7fffffffu);

    // Subtracting one wraps zero to the maximum, so only subnormal magnitudes
    // fall below the largest subnormal encoding.
    return magnitude - vec2u(1u) < vec2u(0x007fffffu);
}

/// Returns a mask that is `true` in each component whose encoding is subnormal.
///
/// A subnormal encoding has every exponent bit clear and a nonzero mantissa,
/// with either sign. Zero is not subnormal.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_subnormal_bits
/// @variant type=vec3u
@must_use public fn is_subnormal_bits_vec3u(bits: vec3u) -> vec3<bool> {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & vec3u(0x7fffffffu);

    // Subtracting one wraps zero to the maximum, so only subnormal magnitudes
    // fall below the largest subnormal encoding.
    return magnitude - vec3u(1u) < vec3u(0x007fffffu);
}

/// Returns a mask that is `true` in each component whose encoding is subnormal.
///
/// A subnormal encoding has every exponent bit clear and a nonzero mantissa,
/// with either sign. Zero is not subnormal.
///
/// Interprets `bits` as IEEE-754 binary32 encodings: sign in bit `31`, exponent in
/// bits `30` to `23`, and mantissa in bits `22` to `0`. Exact for every bit pattern.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Uses only integer operations.
///
/// @family is_subnormal_bits
/// @variant type=vec4u
@must_use public fn is_subnormal_bits_vec4u(bits: vec4u) -> vec4<bool> {
    // Clearing the sign bit leaves the magnitude, which orders encodings by
    // class: finite below the exponent mask, infinity equal, NaNs above.
    let magnitude = bits & vec4u(0x7fffffffu);

    // Subtracting one wraps zero to the maximum, so only subnormal magnitudes
    // fall below the largest subnormal encoding.
    return magnitude - vec4u(1u) < vec4u(0x007fffffu);
}
