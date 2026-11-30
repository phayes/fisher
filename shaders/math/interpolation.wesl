// Generated from src/shaders/math/interpolation.wesl.j2. Do not edit.
//! Linear interpolation helpers that complement WGSL's `mix`.
//!
//! `inverse_lerp` finds where a value lies between two endpoints: it returns `t`
//! such that `mix(a, b, t)` equals `value`. `remap` moves a value from one range to
//! another by applying `inverse_lerp` on the input range and `mix` on the output
//! range. Both accept values outside their ranges and extrapolate linearly,
//! and both accept reversed ranges, where the first endpoint is the larger.
//! Vector variants work component by component with vector endpoints.

/// Returns `(value - a) / (b - a)` component by component: `0` at `a`, `1` at `b`, and a
/// proportional value elsewhere, including outside the range from `a` to `b`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a`, `b`, and `value`, a finite `value - a`, and `|b - a|` from 2^-126
/// to 2^126 inclusive in every component; in particular `a` must differ from `b`.
/// The quotient `(value - a) / (b - a)` must also be finite. NaNs and infinities
/// are outside the supported input domain.
///
/// Follows WGSL `f32` evaluation: both subtractions are correctly rounded and the
/// division is within 2.5 ULP. The results at `a` and `b` are close to, but not
/// guaranteed to equal, `0` and `1`. A subnormal `value - a` may flush to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. Results may have a few ULP of extra error. The compiler may replace
/// division with multiplication by the divisor's reciprocal and combine the
/// result with later arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family inverse_lerp
/// @variant type=f32
@must_use public fn inverse_lerp_f32(a: f32, b: f32, value: f32) -> f32 {
    return (value - a) / (b - a);
}

/// Returns `(value - a) / (b - a)` component by component: `0` at `a`, `1` at `b`, and a
/// proportional value elsewhere, including outside the range from `a` to `b`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a`, `b`, and `value`, a finite `value - a`, and `|b - a|` from 2^-126
/// to 2^126 inclusive in every component; in particular `a` must differ from `b`.
/// The quotient `(value - a) / (b - a)` must also be finite. NaNs and infinities
/// are outside the supported input domain.
///
/// Follows WGSL `f32` evaluation: both subtractions are correctly rounded and the
/// division is within 2.5 ULP. The results at `a` and `b` are close to, but not
/// guaranteed to equal, `0` and `1`. A subnormal `value - a` may flush to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. Results may have a few ULP of extra error. The compiler may replace
/// division with multiplication by the divisor's reciprocal and combine the
/// result with later arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family inverse_lerp
/// @variant type=vec2f
@must_use public fn inverse_lerp_vec2f(a: vec2f, b: vec2f, value: vec2f) -> vec2f {
    return (value - a) / (b - a);
}

/// Returns `(value - a) / (b - a)` component by component: `0` at `a`, `1` at `b`, and a
/// proportional value elsewhere, including outside the range from `a` to `b`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a`, `b`, and `value`, a finite `value - a`, and `|b - a|` from 2^-126
/// to 2^126 inclusive in every component; in particular `a` must differ from `b`.
/// The quotient `(value - a) / (b - a)` must also be finite. NaNs and infinities
/// are outside the supported input domain.
///
/// Follows WGSL `f32` evaluation: both subtractions are correctly rounded and the
/// division is within 2.5 ULP. The results at `a` and `b` are close to, but not
/// guaranteed to equal, `0` and `1`. A subnormal `value - a` may flush to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. Results may have a few ULP of extra error. The compiler may replace
/// division with multiplication by the divisor's reciprocal and combine the
/// result with later arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family inverse_lerp
/// @variant type=vec3f
@must_use public fn inverse_lerp_vec3f(a: vec3f, b: vec3f, value: vec3f) -> vec3f {
    return (value - a) / (b - a);
}

/// Returns `(value - a) / (b - a)` component by component: `0` at `a`, `1` at `b`, and a
/// proportional value elsewhere, including outside the range from `a` to `b`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a`, `b`, and `value`, a finite `value - a`, and `|b - a|` from 2^-126
/// to 2^126 inclusive in every component; in particular `a` must differ from `b`.
/// The quotient `(value - a) / (b - a)` must also be finite. NaNs and infinities
/// are outside the supported input domain.
///
/// Follows WGSL `f32` evaluation: both subtractions are correctly rounded and the
/// division is within 2.5 ULP. The results at `a` and `b` are close to, but not
/// guaranteed to equal, `0` and `1`. A subnormal `value - a` may flush to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. Results may have a few ULP of extra error. The compiler may replace
/// division with multiplication by the divisor's reciprocal and combine the
/// result with later arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family inverse_lerp
/// @variant type=vec4f
@must_use public fn inverse_lerp_vec4f(a: vec4f, b: vec4f, value: vec4f) -> vec4f {
    return (value - a) / (b - a);
}

/// Maps `value` from the range `in_a` to `in_b` onto the range `out_a` to `out_b`,
/// component by component, so `in_a` maps to `out_a` and `in_b` maps to `out_b`.
///
/// Computes `t = inverse_lerp(in_a, in_b, value)`, then returns
/// `mix(out_a, out_b, t)`, mathematically `out_a * (1 - t) + out_b * t`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires the `inverse_lerp` domain for `in_a`, `in_b`, and `value`: finite inputs, a
/// finite `value - in_a`, `|in_b - in_a|` from 2^-126 to 2^126 inclusive, and a
/// finite `t`. Also requires finite `out_a` and `out_b`. WGSL implementations may
/// evaluate `mix` as `out_a * (1 - t) + out_b * t` or as `out_a + (out_b - out_a) * t`,
/// so every intermediate of both forms must be finite: `out_a * (1 - t)`,
/// `out_b * t`, `out_b - out_a`, `(out_b - out_a) * t`, and the result. This limits
/// how far `value` may extrapolate. NaNs and infinities are outside the supported
/// input domain.
///
/// Follows WGSL `f32` evaluation. The error in `t`, a few ULP, is scaled by
/// `|out_b - out_a|`, and `mix` adds rounding of its own, so results near zero can
/// have a large relative error. The results at `in_a` and `in_b` are close to, but
/// not guaranteed to equal, `out_a` and `out_b`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. Results may have a few ULP of extra error. The compiler may replace
/// division with multiplication by the divisor's reciprocal and combine the
/// result with later arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family remap
/// @variant type=f32
@must_use public fn remap_f32(value: f32, in_a: f32, in_b: f32, out_a: f32, out_b: f32) -> f32 {
    return mix(out_a, out_b, inverse_lerp_f32(in_a, in_b, value));
}

/// Maps `value` from the range `in_a` to `in_b` onto the range `out_a` to `out_b`,
/// component by component, so `in_a` maps to `out_a` and `in_b` maps to `out_b`.
///
/// Computes `t = inverse_lerp(in_a, in_b, value)`, then returns
/// `mix(out_a, out_b, t)`, mathematically `out_a * (1 - t) + out_b * t`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires the `inverse_lerp` domain for `in_a`, `in_b`, and `value`: finite inputs, a
/// finite `value - in_a`, `|in_b - in_a|` from 2^-126 to 2^126 inclusive, and a
/// finite `t`. Also requires finite `out_a` and `out_b`. WGSL implementations may
/// evaluate `mix` as `out_a * (1 - t) + out_b * t` or as `out_a + (out_b - out_a) * t`,
/// so every intermediate of both forms must be finite: `out_a * (1 - t)`,
/// `out_b * t`, `out_b - out_a`, `(out_b - out_a) * t`, and the result. This limits
/// how far `value` may extrapolate. NaNs and infinities are outside the supported
/// input domain.
///
/// Follows WGSL `f32` evaluation. The error in `t`, a few ULP, is scaled by
/// `|out_b - out_a|`, and `mix` adds rounding of its own, so results near zero can
/// have a large relative error. The results at `in_a` and `in_b` are close to, but
/// not guaranteed to equal, `out_a` and `out_b`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. Results may have a few ULP of extra error. The compiler may replace
/// division with multiplication by the divisor's reciprocal and combine the
/// result with later arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family remap
/// @variant type=vec2f
@must_use
public fn remap_vec2f(value: vec2f, in_a: vec2f, in_b: vec2f, out_a: vec2f, out_b: vec2f) -> vec2f {
    return mix(out_a, out_b, inverse_lerp_vec2f(in_a, in_b, value));
}

/// Maps `value` from the range `in_a` to `in_b` onto the range `out_a` to `out_b`,
/// component by component, so `in_a` maps to `out_a` and `in_b` maps to `out_b`.
///
/// Computes `t = inverse_lerp(in_a, in_b, value)`, then returns
/// `mix(out_a, out_b, t)`, mathematically `out_a * (1 - t) + out_b * t`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires the `inverse_lerp` domain for `in_a`, `in_b`, and `value`: finite inputs, a
/// finite `value - in_a`, `|in_b - in_a|` from 2^-126 to 2^126 inclusive, and a
/// finite `t`. Also requires finite `out_a` and `out_b`. WGSL implementations may
/// evaluate `mix` as `out_a * (1 - t) + out_b * t` or as `out_a + (out_b - out_a) * t`,
/// so every intermediate of both forms must be finite: `out_a * (1 - t)`,
/// `out_b * t`, `out_b - out_a`, `(out_b - out_a) * t`, and the result. This limits
/// how far `value` may extrapolate. NaNs and infinities are outside the supported
/// input domain.
///
/// Follows WGSL `f32` evaluation. The error in `t`, a few ULP, is scaled by
/// `|out_b - out_a|`, and `mix` adds rounding of its own, so results near zero can
/// have a large relative error. The results at `in_a` and `in_b` are close to, but
/// not guaranteed to equal, `out_a` and `out_b`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. Results may have a few ULP of extra error. The compiler may replace
/// division with multiplication by the divisor's reciprocal and combine the
/// result with later arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family remap
/// @variant type=vec3f
@must_use
public fn remap_vec3f(value: vec3f, in_a: vec3f, in_b: vec3f, out_a: vec3f, out_b: vec3f) -> vec3f {
    return mix(out_a, out_b, inverse_lerp_vec3f(in_a, in_b, value));
}

/// Maps `value` from the range `in_a` to `in_b` onto the range `out_a` to `out_b`,
/// component by component, so `in_a` maps to `out_a` and `in_b` maps to `out_b`.
///
/// Computes `t = inverse_lerp(in_a, in_b, value)`, then returns
/// `mix(out_a, out_b, t)`, mathematically `out_a * (1 - t) + out_b * t`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires the `inverse_lerp` domain for `in_a`, `in_b`, and `value`: finite inputs, a
/// finite `value - in_a`, `|in_b - in_a|` from 2^-126 to 2^126 inclusive, and a
/// finite `t`. Also requires finite `out_a` and `out_b`. WGSL implementations may
/// evaluate `mix` as `out_a * (1 - t) + out_b * t` or as `out_a + (out_b - out_a) * t`,
/// so every intermediate of both forms must be finite: `out_a * (1 - t)`,
/// `out_b * t`, `out_b - out_a`, `(out_b - out_a) * t`, and the result. This limits
/// how far `value` may extrapolate. NaNs and infinities are outside the supported
/// input domain.
///
/// Follows WGSL `f32` evaluation. The error in `t`, a few ULP, is scaled by
/// `|out_b - out_a|`, and `mix` adds rounding of its own, so results near zero can
/// have a large relative error. The results at `in_a` and `in_b` are close to, but
/// not guaranteed to equal, `out_a` and `out_b`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. Results may have a few ULP of extra error. The compiler may replace
/// division with multiplication by the divisor's reciprocal and combine the
/// result with later arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family remap
/// @variant type=vec4f
@must_use
public fn remap_vec4f(value: vec4f, in_a: vec4f, in_b: vec4f, out_a: vec4f, out_b: vec4f) -> vec4f {
    return mix(out_a, out_b, inverse_lerp_vec4f(in_a, in_b, value));
}
