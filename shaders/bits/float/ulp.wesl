// Generated from src/shaders/bits/float/ulp.wesl.j2. Do not edit.
//! Move floating-point values up or down in small, exact steps with `ulp_step`.
//!
//! A ULP (unit in the last place) is the gap between neighbouring `f32`
//! values. These steps can widen a rounded bound without requiring a fixed
//! distance; the gaps depend on the size of the value.
//!
//! Stepping treats subnormals, the tiny values between zero and the smallest
//! normal value, as zero. This gives the same numerical result on devices
//! that preserve subnormals and those that replace them with zero, including
//! when fast math is enabled. A zero result may have either sign.

// Provenance: original Nibe code.

/// Returns `value` moved up by `steps` when positive, or down by its absolute
/// count when negative. Zero steps leave a normal value unchanged and turn
/// any subnormal value into zero.
///
/// Steps visit normal `f32` values and zero in numerical order. Subnormals
/// (values smaller in magnitude than `2^-126`) and both signs of zero all
/// count as one value: zero.
///
/// - One step up from zero or any subnormal gives `2^-126`, the smallest
///   positive normal value. One step down gives `-2^-126`.
/// - One step toward zero from either `2^-126` or `-2^-126` gives zero.
/// - Crossing zero counts it once: two steps up from `-2^-126` give `2^-126`.
///
/// The result is always normal or zero, so it cannot be flushed from a
/// subnormal to zero. A zero result may have either sign.
///
/// Each step is exact, including across powers of two where the spacing
/// changes. Near zero, steps follow the rules above rather than visiting
/// subnormal values.
///
/// Accepts every finite `value`, including magnitudes beyond `2^60`.
/// Requires the requested result to stay finite: do not step above the
/// largest finite `f32` (bit pattern `0x7f7fffff`) or below its negation.
///
/// @family ulp_step
/// @variant type=f32
@must_use public fn ulp_step_f32(value: f32, steps: i32) -> f32 {
    // Assign consecutive indices to normal values in numerical order.
    // Zero and all subnormals share index 0; negative values have negative indices.
    let bits = bitcast<u32>(value);
    let negative = (bits >> 31u) == 1u;
    let magnitude = bitcast<i32>(bits & 2147483647u);
    let rank = max(magnitude - 8388607i, 0i);
    let index = select(rank, -rank, negative);

    // Add the step count and rebuild the float's bits. Index 0 produces
    // the positive-zero bit pattern; other valid indices produce normal values.
    let stepped = index + steps;
    let stepped_rank = abs(stepped);
    let stepped_magnitude = select(stepped_rank + 8388607i, 0i, stepped_rank == 0i);
    let sign = select(0u, 2147483648u, stepped < 0i);
    return bitcast<f32>(bitcast<u32>(stepped_magnitude) | sign);
}

/// Returns `value` moved up by `steps` when positive, or down by its absolute
/// count when negative. Zero steps leave a normal value unchanged and turn
/// any subnormal value into zero.
///
/// Moves each component by the matching component of `steps`.
///
/// Steps visit normal `f32` values and zero in numerical order. Subnormals
/// (values smaller in magnitude than `2^-126`) and both signs of zero all
/// count as one value: zero.
///
/// - One step up from zero or any subnormal gives `2^-126`, the smallest
///   positive normal value. One step down gives `-2^-126`.
/// - One step toward zero from either `2^-126` or `-2^-126` gives zero.
/// - Crossing zero counts it once: two steps up from `-2^-126` give `2^-126`.
///
/// The result is always normal or zero, so it cannot be flushed from a
/// subnormal to zero. A zero result may have either sign.
///
/// Each step is exact, including across powers of two where the spacing
/// changes. Near zero, steps follow the rules above rather than visiting
/// subnormal values.
///
/// Accepts every finite `value`, including magnitudes beyond `2^60`.
/// Requires the requested result to stay finite: do not step above the
/// largest finite `f32` (bit pattern `0x7f7fffff`) or below its negation.
///
/// @family ulp_step
/// @variant type=vec2f
@must_use public fn ulp_step_vec2f(value: vec2f, steps: vec2i) -> vec2f {
    // Assign consecutive indices to normal values in numerical order.
    // Zero and all subnormals share index 0; negative values have negative indices.
    let bits = bitcast<vec2u>(value);
    let negative = (bits >> vec2u(31u)) == vec2u(1u);
    let magnitude = bitcast<vec2i>(bits & vec2u(2147483647u));
    let rank = max(magnitude - vec2i(8388607i), vec2i(0i));
    let index = select(rank, -rank, negative);

    // Add the step count and rebuild the float's bits. Index 0 produces
    // the positive-zero bit pattern; other valid indices produce normal values.
    let stepped = index + steps;
    let stepped_rank = abs(stepped);
    let stepped_magnitude = select(
            stepped_rank + vec2i(8388607i),
            vec2i(0i),
            stepped_rank == vec2i(0i),
        );
    let sign = select(vec2u(0u), vec2u(2147483648u), stepped < vec2i(0i));
    return bitcast<vec2f>(bitcast<vec2u>(stepped_magnitude) | sign);
}

/// Returns `value` moved up by `steps` when positive, or down by its absolute
/// count when negative. Zero steps leave a normal value unchanged and turn
/// any subnormal value into zero.
///
/// Moves each component by the matching component of `steps`.
///
/// Steps visit normal `f32` values and zero in numerical order. Subnormals
/// (values smaller in magnitude than `2^-126`) and both signs of zero all
/// count as one value: zero.
///
/// - One step up from zero or any subnormal gives `2^-126`, the smallest
///   positive normal value. One step down gives `-2^-126`.
/// - One step toward zero from either `2^-126` or `-2^-126` gives zero.
/// - Crossing zero counts it once: two steps up from `-2^-126` give `2^-126`.
///
/// The result is always normal or zero, so it cannot be flushed from a
/// subnormal to zero. A zero result may have either sign.
///
/// Each step is exact, including across powers of two where the spacing
/// changes. Near zero, steps follow the rules above rather than visiting
/// subnormal values.
///
/// Accepts every finite `value`, including magnitudes beyond `2^60`.
/// Requires the requested result to stay finite: do not step above the
/// largest finite `f32` (bit pattern `0x7f7fffff`) or below its negation.
///
/// @family ulp_step
/// @variant type=vec3f
@must_use public fn ulp_step_vec3f(value: vec3f, steps: vec3i) -> vec3f {
    // Assign consecutive indices to normal values in numerical order.
    // Zero and all subnormals share index 0; negative values have negative indices.
    let bits = bitcast<vec3u>(value);
    let negative = (bits >> vec3u(31u)) == vec3u(1u);
    let magnitude = bitcast<vec3i>(bits & vec3u(2147483647u));
    let rank = max(magnitude - vec3i(8388607i), vec3i(0i));
    let index = select(rank, -rank, negative);

    // Add the step count and rebuild the float's bits. Index 0 produces
    // the positive-zero bit pattern; other valid indices produce normal values.
    let stepped = index + steps;
    let stepped_rank = abs(stepped);
    let stepped_magnitude = select(
            stepped_rank + vec3i(8388607i),
            vec3i(0i),
            stepped_rank == vec3i(0i),
        );
    let sign = select(vec3u(0u), vec3u(2147483648u), stepped < vec3i(0i));
    return bitcast<vec3f>(bitcast<vec3u>(stepped_magnitude) | sign);
}

/// Returns `value` moved up by `steps` when positive, or down by its absolute
/// count when negative. Zero steps leave a normal value unchanged and turn
/// any subnormal value into zero.
///
/// Moves each component by the matching component of `steps`.
///
/// Steps visit normal `f32` values and zero in numerical order. Subnormals
/// (values smaller in magnitude than `2^-126`) and both signs of zero all
/// count as one value: zero.
///
/// - One step up from zero or any subnormal gives `2^-126`, the smallest
///   positive normal value. One step down gives `-2^-126`.
/// - One step toward zero from either `2^-126` or `-2^-126` gives zero.
/// - Crossing zero counts it once: two steps up from `-2^-126` give `2^-126`.
///
/// The result is always normal or zero, so it cannot be flushed from a
/// subnormal to zero. A zero result may have either sign.
///
/// Each step is exact, including across powers of two where the spacing
/// changes. Near zero, steps follow the rules above rather than visiting
/// subnormal values.
///
/// Accepts every finite `value`, including magnitudes beyond `2^60`.
/// Requires the requested result to stay finite: do not step above the
/// largest finite `f32` (bit pattern `0x7f7fffff`) or below its negation.
///
/// @family ulp_step
/// @variant type=vec4f
@must_use public fn ulp_step_vec4f(value: vec4f, steps: vec4i) -> vec4f {
    // Assign consecutive indices to normal values in numerical order.
    // Zero and all subnormals share index 0; negative values have negative indices.
    let bits = bitcast<vec4u>(value);
    let negative = (bits >> vec4u(31u)) == vec4u(1u);
    let magnitude = bitcast<vec4i>(bits & vec4u(2147483647u));
    let rank = max(magnitude - vec4i(8388607i), vec4i(0i));
    let index = select(rank, -rank, negative);

    // Add the step count and rebuild the float's bits. Index 0 produces
    // the positive-zero bit pattern; other valid indices produce normal values.
    let stepped = index + steps;
    let stepped_rank = abs(stepped);
    let stepped_magnitude = select(
            stepped_rank + vec4i(8388607i),
            vec4i(0i),
            stepped_rank == vec4i(0i),
        );
    let sign = select(vec4u(0u), vec4u(2147483648u), stepped < vec4i(0i));
    return bitcast<vec4f>(bitcast<vec4u>(stepped_magnitude) | sign);
}
