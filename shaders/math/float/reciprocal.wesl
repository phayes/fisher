// Generated from src/shaders/math/float/reciprocal.wesl.j2. Do not edit.
//! Reciprocals and division with a fallback for zero or very small divisors.
//!
//! `recip_or` computes `1 / value`, and `div_or` computes
//! `numerator / denominator`. Both use your chosen fallback when the divisor's
//! magnitude is below 2^-126 (about 1.18e-38). The `recip_or_zero` and
//! `div_or_zero` versions use zero as the fallback.
//! These functions support `f32` scalars and vectors, handling each vector
//! component independently.

// Smallest divisor magnitude accepted for division: 2^-126, the smallest
// normal `f32`. Smaller magnitudes use the fallback instead.
const min_divisor = 1.1754943508222875e-38;

/// Returns `1 / value`, using `fallback` wherever `value` is too small.
/// For vectors, each result uses the corresponding input components.
///
/// `fallback` is the finite value to return instead of dividing; it is not
/// divided or rescaled.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `value` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// When division is used, the reciprocal's magnitude is at most 2^126
/// (about 8.5e37), so it cannot overflow.
///
/// For divisor magnitudes in [2^-126, 2^126], WGSL division allows an error
/// of up to 2.5 ULP. ULP means "unit in the last place", a measure of the
/// spacing between representable floating-point values. Above 2^126, WGSL
/// provides no accuracy bound; the reciprocal is subnormal and may become zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family recip_or
/// @variant type=f32
@must_use public fn recip_or_f32(value: f32, fallback: f32) -> f32 {
    return div_or_f32(1.0, value, fallback);
}

/// Returns `1 / value`, using `fallback` wherever `value` is too small.
/// For vectors, each result uses the corresponding input components.
///
/// `fallback` is the finite value to return instead of dividing; it is not
/// divided or rescaled.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `value` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// When division is used, the reciprocal's magnitude is at most 2^126
/// (about 8.5e37), so it cannot overflow.
///
/// For divisor magnitudes in [2^-126, 2^126], WGSL division allows an error
/// of up to 2.5 ULP. ULP means "unit in the last place", a measure of the
/// spacing between representable floating-point values. Above 2^126, WGSL
/// provides no accuracy bound; the reciprocal is subnormal and may become zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family recip_or
/// @variant type=vec2f
@must_use public fn recip_or_vec2f(value: vec2f, fallback: vec2f) -> vec2f {
    return div_or_vec2f(vec2f(1.0), value, fallback);
}

/// Returns `1 / value`, using `fallback` wherever `value` is too small.
/// For vectors, each result uses the corresponding input components.
///
/// `fallback` is the finite value to return instead of dividing; it is not
/// divided or rescaled.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `value` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// When division is used, the reciprocal's magnitude is at most 2^126
/// (about 8.5e37), so it cannot overflow.
///
/// For divisor magnitudes in [2^-126, 2^126], WGSL division allows an error
/// of up to 2.5 ULP. ULP means "unit in the last place", a measure of the
/// spacing between representable floating-point values. Above 2^126, WGSL
/// provides no accuracy bound; the reciprocal is subnormal and may become zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family recip_or
/// @variant type=vec3f
@must_use public fn recip_or_vec3f(value: vec3f, fallback: vec3f) -> vec3f {
    return div_or_vec3f(vec3f(1.0), value, fallback);
}

/// Returns `1 / value`, using `fallback` wherever `value` is too small.
/// For vectors, each result uses the corresponding input components.
///
/// `fallback` is the finite value to return instead of dividing; it is not
/// divided or rescaled.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `value` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// When division is used, the reciprocal's magnitude is at most 2^126
/// (about 8.5e37), so it cannot overflow.
///
/// For divisor magnitudes in [2^-126, 2^126], WGSL division allows an error
/// of up to 2.5 ULP. ULP means "unit in the last place", a measure of the
/// spacing between representable floating-point values. Above 2^126, WGSL
/// provides no accuracy bound; the reciprocal is subnormal and may become zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family recip_or
/// @variant type=vec4f
@must_use public fn recip_or_vec4f(value: vec4f, fallback: vec4f) -> vec4f {
    return div_or_vec4f(vec4f(1.0), value, fallback);
}

/// Returns `1 / value`, using zero wherever `value` is too small.
/// For vectors, each component is handled independently.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `value` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// When division is used, the reciprocal's magnitude is at most 2^126
/// (about 8.5e37), so it cannot overflow.
///
/// For divisor magnitudes in [2^-126, 2^126], WGSL division allows an error
/// of up to 2.5 ULP. ULP means "unit in the last place", a measure of the
/// spacing between representable floating-point values. Above 2^126, WGSL
/// provides no accuracy bound; the reciprocal is subnormal and may become zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family recip_or_zero
/// @variant type=f32
@must_use public fn recip_or_zero_f32(value: f32) -> f32 {
    return div_or_f32(1.0, value, 0.0);
}

/// Returns `1 / value`, using zero wherever `value` is too small.
/// For vectors, each component is handled independently.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `value` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// When division is used, the reciprocal's magnitude is at most 2^126
/// (about 8.5e37), so it cannot overflow.
///
/// For divisor magnitudes in [2^-126, 2^126], WGSL division allows an error
/// of up to 2.5 ULP. ULP means "unit in the last place", a measure of the
/// spacing between representable floating-point values. Above 2^126, WGSL
/// provides no accuracy bound; the reciprocal is subnormal and may become zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family recip_or_zero
/// @variant type=vec2f
@must_use public fn recip_or_zero_vec2f(value: vec2f) -> vec2f {
    return div_or_vec2f(vec2f(1.0), value, vec2f(0.0));
}

/// Returns `1 / value`, using zero wherever `value` is too small.
/// For vectors, each component is handled independently.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `value` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// When division is used, the reciprocal's magnitude is at most 2^126
/// (about 8.5e37), so it cannot overflow.
///
/// For divisor magnitudes in [2^-126, 2^126], WGSL division allows an error
/// of up to 2.5 ULP. ULP means "unit in the last place", a measure of the
/// spacing between representable floating-point values. Above 2^126, WGSL
/// provides no accuracy bound; the reciprocal is subnormal and may become zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family recip_or_zero
/// @variant type=vec3f
@must_use public fn recip_or_zero_vec3f(value: vec3f) -> vec3f {
    return div_or_vec3f(vec3f(1.0), value, vec3f(0.0));
}

/// Returns `1 / value`, using zero wherever `value` is too small.
/// For vectors, each component is handled independently.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `value` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// When division is used, the reciprocal's magnitude is at most 2^126
/// (about 8.5e37), so it cannot overflow.
///
/// For divisor magnitudes in [2^-126, 2^126], WGSL division allows an error
/// of up to 2.5 ULP. ULP means "unit in the last place", a measure of the
/// spacing between representable floating-point values. Above 2^126, WGSL
/// provides no accuracy bound; the reciprocal is subnormal and may become zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family recip_or_zero
/// @variant type=vec4f
@must_use public fn recip_or_zero_vec4f(value: vec4f) -> vec4f {
    return div_or_vec4f(vec4f(1.0), value, vec4f(0.0));
}

/// Returns `numerator / denominator`, using `fallback` wherever the
/// denominator is too small. For vectors, each result uses the corresponding
/// input components.
///
/// `fallback` is the finite value to return instead of dividing; it is not
/// divided or rescaled.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `denominator` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// Wherever division is used, you must keep the quotient within the finite
/// `f32` range (up to about 3.4e38 in magnitude). Quotient overflow is not
/// checked and does not trigger the fallback. For example, `1e30 / 1e-30`
/// overflows even though its denominator passes the check.
///
/// A very small `numerator` may be treated as zero before division. This can
/// happen for subnormal values: nonzero values with magnitude below 2^-126.
/// Even when the exact quotient is much larger, the result may therefore be
/// zero. For example, 2^-127 / 2^-126 is exactly `0.5` but may return zero.
///
/// WGSL division allows an error of up to 2.5 ULP only when `numerator` is
/// zero or normal (magnitude at least 2^-126) and the divisor's magnitude is
/// in [2^-126, 2^126]. ULP means "unit in the last place" and measures the
/// spacing between representable floating-point values. For divisor magnitudes
/// above 2^126, WGSL gives no accuracy bound. A nonzero quotient with magnitude
/// below 2^-126 is subnormal and may be returned as zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family div_or
/// @variant type=f32
@must_use public fn div_or_f32(numerator: f32, denominator: f32, fallback: f32) -> f32 {
    let usable = abs(denominator) >= f32(min_divisor);
    // The division is evaluated even for components that use the fallback.
    // Replace their divisors with one to avoid dividing by zero or subnormals.
    let safe_denominator = select(1.0, denominator, usable);
    return select(fallback, numerator / safe_denominator, usable);
}

/// Returns `numerator / denominator`, using `fallback` wherever the
/// denominator is too small. For vectors, each result uses the corresponding
/// input components.
///
/// `fallback` is the finite value to return instead of dividing; it is not
/// divided or rescaled.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `denominator` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// Wherever division is used, you must keep the quotient within the finite
/// `f32` range (up to about 3.4e38 in magnitude). Quotient overflow is not
/// checked and does not trigger the fallback. For example, `1e30 / 1e-30`
/// overflows even though its denominator passes the check.
///
/// A very small `numerator` may be treated as zero before division. This can
/// happen for subnormal values: nonzero values with magnitude below 2^-126.
/// Even when the exact quotient is much larger, the result may therefore be
/// zero. For example, 2^-127 / 2^-126 is exactly `0.5` but may return zero.
///
/// WGSL division allows an error of up to 2.5 ULP only when `numerator` is
/// zero or normal (magnitude at least 2^-126) and the divisor's magnitude is
/// in [2^-126, 2^126]. ULP means "unit in the last place" and measures the
/// spacing between representable floating-point values. For divisor magnitudes
/// above 2^126, WGSL gives no accuracy bound. A nonzero quotient with magnitude
/// below 2^-126 is subnormal and may be returned as zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family div_or
/// @variant type=vec2f
@must_use public fn div_or_vec2f(numerator: vec2f, denominator: vec2f, fallback: vec2f) -> vec2f {
    let usable = abs(denominator) >= vec2f(min_divisor);
    // The division is evaluated even for components that use the fallback.
    // Replace their divisors with one to avoid dividing by zero or subnormals.
    let safe_denominator = select(vec2f(1.0), denominator, usable);
    return select(fallback, numerator / safe_denominator, usable);
}

/// Returns `numerator / denominator`, using `fallback` wherever the
/// denominator is too small. For vectors, each result uses the corresponding
/// input components.
///
/// `fallback` is the finite value to return instead of dividing; it is not
/// divided or rescaled.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `denominator` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// Wherever division is used, you must keep the quotient within the finite
/// `f32` range (up to about 3.4e38 in magnitude). Quotient overflow is not
/// checked and does not trigger the fallback. For example, `1e30 / 1e-30`
/// overflows even though its denominator passes the check.
///
/// A very small `numerator` may be treated as zero before division. This can
/// happen for subnormal values: nonzero values with magnitude below 2^-126.
/// Even when the exact quotient is much larger, the result may therefore be
/// zero. For example, 2^-127 / 2^-126 is exactly `0.5` but may return zero.
///
/// WGSL division allows an error of up to 2.5 ULP only when `numerator` is
/// zero or normal (magnitude at least 2^-126) and the divisor's magnitude is
/// in [2^-126, 2^126]. ULP means "unit in the last place" and measures the
/// spacing between representable floating-point values. For divisor magnitudes
/// above 2^126, WGSL gives no accuracy bound. A nonzero quotient with magnitude
/// below 2^-126 is subnormal and may be returned as zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family div_or
/// @variant type=vec3f
@must_use public fn div_or_vec3f(numerator: vec3f, denominator: vec3f, fallback: vec3f) -> vec3f {
    let usable = abs(denominator) >= vec3f(min_divisor);
    // The division is evaluated even for components that use the fallback.
    // Replace their divisors with one to avoid dividing by zero or subnormals.
    let safe_denominator = select(vec3f(1.0), denominator, usable);
    return select(fallback, numerator / safe_denominator, usable);
}

/// Returns `numerator / denominator`, using `fallback` wherever the
/// denominator is too small. For vectors, each result uses the corresponding
/// input components.
///
/// `fallback` is the finite value to return instead of dividing; it is not
/// divided or rescaled.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `denominator` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// Wherever division is used, you must keep the quotient within the finite
/// `f32` range (up to about 3.4e38 in magnitude). Quotient overflow is not
/// checked and does not trigger the fallback. For example, `1e30 / 1e-30`
/// overflows even though its denominator passes the check.
///
/// A very small `numerator` may be treated as zero before division. This can
/// happen for subnormal values: nonzero values with magnitude below 2^-126.
/// Even when the exact quotient is much larger, the result may therefore be
/// zero. For example, 2^-127 / 2^-126 is exactly `0.5` but may return zero.
///
/// WGSL division allows an error of up to 2.5 ULP only when `numerator` is
/// zero or normal (magnitude at least 2^-126) and the divisor's magnitude is
/// in [2^-126, 2^126]. ULP means "unit in the last place" and measures the
/// spacing between representable floating-point values. For divisor magnitudes
/// above 2^126, WGSL gives no accuracy bound. A nonzero quotient with magnitude
/// below 2^-126 is subnormal and may be returned as zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family div_or
/// @variant type=vec4f
@must_use public fn div_or_vec4f(numerator: vec4f, denominator: vec4f, fallback: vec4f) -> vec4f {
    let usable = abs(denominator) >= vec4f(min_divisor);
    // The division is evaluated even for components that use the fallback.
    // Replace their divisors with one to avoid dividing by zero or subnormals.
    let safe_denominator = select(vec4f(1.0), denominator, usable);
    return select(fallback, numerator / safe_denominator, usable);
}

/// Returns `numerator / denominator`, using zero wherever the denominator
/// is too small. For vectors, each component is handled independently.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `denominator` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// Wherever division is used, you must keep the quotient within the finite
/// `f32` range (up to about 3.4e38 in magnitude). Quotient overflow is not
/// checked and does not trigger the fallback. For example, `1e30 / 1e-30`
/// overflows even though its denominator passes the check.
///
/// A very small `numerator` may be treated as zero before division. This can
/// happen for subnormal values: nonzero values with magnitude below 2^-126.
/// Even when the exact quotient is much larger, the result may therefore be
/// zero. For example, 2^-127 / 2^-126 is exactly `0.5` but may return zero.
///
/// WGSL division allows an error of up to 2.5 ULP only when `numerator` is
/// zero or normal (magnitude at least 2^-126) and the divisor's magnitude is
/// in [2^-126, 2^126]. ULP means "unit in the last place" and measures the
/// spacing between representable floating-point values. For divisor magnitudes
/// above 2^126, WGSL gives no accuracy bound. A nonzero quotient with magnitude
/// below 2^-126 is subnormal and may be returned as zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family div_or_zero
/// @variant type=f32
@must_use public fn div_or_zero_f32(numerator: f32, denominator: f32) -> f32 {
    return div_or_f32(numerator, denominator, 0.0);
}

/// Returns `numerator / denominator`, using zero wherever the denominator
/// is too small. For vectors, each component is handled independently.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `denominator` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// Wherever division is used, you must keep the quotient within the finite
/// `f32` range (up to about 3.4e38 in magnitude). Quotient overflow is not
/// checked and does not trigger the fallback. For example, `1e30 / 1e-30`
/// overflows even though its denominator passes the check.
///
/// A very small `numerator` may be treated as zero before division. This can
/// happen for subnormal values: nonzero values with magnitude below 2^-126.
/// Even when the exact quotient is much larger, the result may therefore be
/// zero. For example, 2^-127 / 2^-126 is exactly `0.5` but may return zero.
///
/// WGSL division allows an error of up to 2.5 ULP only when `numerator` is
/// zero or normal (magnitude at least 2^-126) and the divisor's magnitude is
/// in [2^-126, 2^126]. ULP means "unit in the last place" and measures the
/// spacing between representable floating-point values. For divisor magnitudes
/// above 2^126, WGSL gives no accuracy bound. A nonzero quotient with magnitude
/// below 2^-126 is subnormal and may be returned as zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family div_or_zero
/// @variant type=vec2f
@must_use public fn div_or_zero_vec2f(numerator: vec2f, denominator: vec2f) -> vec2f {
    return div_or_vec2f(numerator, denominator, vec2f(0.0));
}

/// Returns `numerator / denominator`, using zero wherever the denominator
/// is too small. For vectors, each component is handled independently.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `denominator` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// Wherever division is used, you must keep the quotient within the finite
/// `f32` range (up to about 3.4e38 in magnitude). Quotient overflow is not
/// checked and does not trigger the fallback. For example, `1e30 / 1e-30`
/// overflows even though its denominator passes the check.
///
/// A very small `numerator` may be treated as zero before division. This can
/// happen for subnormal values: nonzero values with magnitude below 2^-126.
/// Even when the exact quotient is much larger, the result may therefore be
/// zero. For example, 2^-127 / 2^-126 is exactly `0.5` but may return zero.
///
/// WGSL division allows an error of up to 2.5 ULP only when `numerator` is
/// zero or normal (magnitude at least 2^-126) and the divisor's magnitude is
/// in [2^-126, 2^126]. ULP means "unit in the last place" and measures the
/// spacing between representable floating-point values. For divisor magnitudes
/// above 2^126, WGSL gives no accuracy bound. A nonzero quotient with magnitude
/// below 2^-126 is subnormal and may be returned as zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family div_or_zero
/// @variant type=vec3f
@must_use public fn div_or_zero_vec3f(numerator: vec3f, denominator: vec3f) -> vec3f {
    return div_or_vec3f(numerator, denominator, vec3f(0.0));
}

/// Returns `numerator / denominator`, using zero wherever the denominator
/// is too small. For vectors, each component is handled independently.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// A `denominator` magnitude below 2^-126 (about 1.18e-38, the smallest normal
/// `f32`) uses the fallback. This includes zero of either sign and all
/// subnormals: nonzero values smaller in magnitude than the smallest normal
/// `f32`. A magnitude of exactly 2^-126 is divided by. For vectors, this check
/// applies to each component independently, so a result can contain both
/// computed values and fallback values.
///
/// All inputs must be finite; NaN and infinity are outside the supported
/// domain. Subnormal results may be returned as zero. The sign of any zero
/// result is unspecified.
///
/// Wherever division is used, you must keep the quotient within the finite
/// `f32` range (up to about 3.4e38 in magnitude). Quotient overflow is not
/// checked and does not trigger the fallback. For example, `1e30 / 1e-30`
/// overflows even though its denominator passes the check.
///
/// A very small `numerator` may be treated as zero before division. This can
/// happen for subnormal values: nonzero values with magnitude below 2^-126.
/// Even when the exact quotient is much larger, the result may therefore be
/// zero. For example, 2^-127 / 2^-126 is exactly `0.5` but may return zero.
///
/// WGSL division allows an error of up to 2.5 ULP only when `numerator` is
/// zero or normal (magnitude at least 2^-126) and the divisor's magnitude is
/// in [2^-126, 2^126]. ULP means "unit in the last place" and measures the
/// spacing between representable floating-point values. For divisor magnitudes
/// above 2^126, WGSL gives no accuracy bound. A nonzero quotient with magnitude
/// below 2^-126 is subnormal and may be returned as zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The 2.5 ULP accuracy bound is not guaranteed: the compiler may
/// replace division with multiplication by the divisor's reciprocal. The
/// choice between dividing and using the fallback is not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family div_or_zero
/// @variant type=vec4f
@must_use public fn div_or_zero_vec4f(numerator: vec4f, denominator: vec4f) -> vec4f {
    return div_or_vec4f(numerator, denominator, vec4f(0.0));
}
