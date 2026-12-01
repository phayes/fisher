// Generated from src/shaders/math/interpolation.wesl.j2. Do not edit.
//! Interpolation helpers that complement WGSL's `mix` and `smoothstep`.
//!
//! - `inverse_lerp` finds where a value lies between two endpoints: it returns
//!   `t` such that `mix(a, b, t)` equals `value`.
//! - `remap` moves a value from one range to another by applying
//!   `inverse_lerp` on the input range and `mix` on the output range.
//! - `bilinear` blends four corner values over a unit square.
//! - `fade_cubic` and `fade_quintic` are the smooth ramps used by noise and
//!   easing, with their first and second derivatives.
//! - `smootherstep` is a clamped `fade_quintic` between two edges, smoother
//!   than WGSL's `smoothstep` at the edges.
//!
//! `inverse_lerp`, `remap` and `bilinear` accept values outside their ranges
//! and extrapolate linearly. `inverse_lerp`, `remap` and `smootherstep` accept
//! reversed ranges, where the first endpoint is the larger. Vector variants
//! work component by component with vector endpoints.

/// Returns `(value - a) / (b - a)`: `0` at `a`, `1` at `b`, and a proportional
/// value elsewhere, including outside the range from `a` to `b`.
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

/// Returns `(value - a) / (b - a)`: `0` at `a`, `1` at `b`, and a proportional
/// value elsewhere, including outside the range from `a` to `b`.
///
/// Works on each component separately.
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

/// Returns `(value - a) / (b - a)`: `0` at `a`, `1` at `b`, and a proportional
/// value elsewhere, including outside the range from `a` to `b`.
///
/// Works on each component separately.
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

/// Returns `(value - a) / (b - a)`: `0` at `a`, `1` at `b`, and a proportional
/// value elsewhere, including outside the range from `a` to `b`.
///
/// Works on each component separately.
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
/// so `in_a` maps to `out_a` and `in_b` maps to `out_b`.
///
/// Computes `t = inverse_lerp(in_a, in_b, value)`, then returns
/// `mix(out_a, out_b, t)`, mathematically `out_a * (1 - t) + out_b * t`.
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
/// so `in_a` maps to `out_a` and `in_b` maps to `out_b`.
///
/// Works on each component separately.
///
/// Computes `t = inverse_lerp(in_a, in_b, value)`, then returns
/// `mix(out_a, out_b, t)`, mathematically `out_a * (1 - t) + out_b * t`.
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
/// so `in_a` maps to `out_a` and `in_b` maps to `out_b`.
///
/// Works on each component separately.
///
/// Computes `t = inverse_lerp(in_a, in_b, value)`, then returns
/// `mix(out_a, out_b, t)`, mathematically `out_a * (1 - t) + out_b * t`.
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
/// so `in_a` maps to `out_a` and `in_b` maps to `out_b`.
///
/// Works on each component separately.
///
/// Computes `t = inverse_lerp(in_a, in_b, value)`, then returns
/// `mix(out_a, out_b, t)`, mathematically `out_a * (1 - t) + out_b * t`.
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

/// Returns the bilinear blend of four corner values at `t` in the unit square.
///
/// The corners sit at `c00` = (0, 0), `c10` = (1, 0), `c01` = (0, 1) and
/// `c11` = (1, 1). `t.x` blends along the first axis, from `c00` to `c10` and
/// from `c01` to `c11`; `t.y` then blends between those two results.
///
/// `t` outside [0, 1] extrapolates linearly along each axis.
///
/// Requires finite corners and `t`. WGSL implementations may evaluate `mix` as
/// `a * (1 - s) + b * s` or as `a + (b - a) * s`, so every intermediate of both
/// forms must be finite. This limits how far `t` may extrapolate.
///
/// Follows WGSL `f32` evaluation of `mix`. The results at the corners are close
/// to, but not guaranteed to equal, the corner values: when corners differ
/// greatly in magnitude, `a + (b - a) * s` can lose the smaller one.
///
/// @family bilinear
/// @variant type=f32
@must_use public fn bilinear_f32(c00: f32, c10: f32, c01: f32, c11: f32, t: vec2f) -> f32 {
    return mix(mix(c00, c10, t.x), mix(c01, c11, t.x), t.y);
}

/// Returns the bilinear blend of four corner values at `t` in the unit square.
///
/// The corners sit at `c00` = (0, 0), `c10` = (1, 0), `c01` = (0, 1) and
/// `c11` = (1, 1). `t.x` blends along the first axis, from `c00` to `c10` and
/// from `c01` to `c11`; `t.y` then blends between those two results.
///
/// Each component blends the matching components of the corners, with the same
/// `t` for every component.
///
/// `t` outside [0, 1] extrapolates linearly along each axis.
///
/// Requires finite corners and `t`. WGSL implementations may evaluate `mix` as
/// `a * (1 - s) + b * s` or as `a + (b - a) * s`, so every intermediate of both
/// forms must be finite. This limits how far `t` may extrapolate.
///
/// Follows WGSL `f32` evaluation of `mix`. The results at the corners are close
/// to, but not guaranteed to equal, the corner values: when corners differ
/// greatly in magnitude, `a + (b - a) * s` can lose the smaller one.
///
/// @family bilinear
/// @variant type=vec2f
@must_use
public fn bilinear_vec2f(c00: vec2f, c10: vec2f, c01: vec2f, c11: vec2f, t: vec2f) -> vec2f {
    return mix(mix(c00, c10, t.x), mix(c01, c11, t.x), t.y);
}

/// Returns the bilinear blend of four corner values at `t` in the unit square.
///
/// The corners sit at `c00` = (0, 0), `c10` = (1, 0), `c01` = (0, 1) and
/// `c11` = (1, 1). `t.x` blends along the first axis, from `c00` to `c10` and
/// from `c01` to `c11`; `t.y` then blends between those two results.
///
/// Each component blends the matching components of the corners, with the same
/// `t` for every component.
///
/// `t` outside [0, 1] extrapolates linearly along each axis.
///
/// Requires finite corners and `t`. WGSL implementations may evaluate `mix` as
/// `a * (1 - s) + b * s` or as `a + (b - a) * s`, so every intermediate of both
/// forms must be finite. This limits how far `t` may extrapolate.
///
/// Follows WGSL `f32` evaluation of `mix`. The results at the corners are close
/// to, but not guaranteed to equal, the corner values: when corners differ
/// greatly in magnitude, `a + (b - a) * s` can lose the smaller one.
///
/// @family bilinear
/// @variant type=vec3f
@must_use
public fn bilinear_vec3f(c00: vec3f, c10: vec3f, c01: vec3f, c11: vec3f, t: vec2f) -> vec3f {
    return mix(mix(c00, c10, t.x), mix(c01, c11, t.x), t.y);
}

/// Returns the bilinear blend of four corner values at `t` in the unit square.
///
/// The corners sit at `c00` = (0, 0), `c10` = (1, 0), `c01` = (0, 1) and
/// `c11` = (1, 1). `t.x` blends along the first axis, from `c00` to `c10` and
/// from `c01` to `c11`; `t.y` then blends between those two results.
///
/// Each component blends the matching components of the corners, with the same
/// `t` for every component.
///
/// `t` outside [0, 1] extrapolates linearly along each axis.
///
/// Requires finite corners and `t`. WGSL implementations may evaluate `mix` as
/// `a * (1 - s) + b * s` or as `a + (b - a) * s`, so every intermediate of both
/// forms must be finite. This limits how far `t` may extrapolate.
///
/// Follows WGSL `f32` evaluation of `mix`. The results at the corners are close
/// to, but not guaranteed to equal, the corner values: when corners differ
/// greatly in magnitude, `a + (b - a) * s` can lose the smaller one.
///
/// @family bilinear
/// @variant type=vec4f
@must_use
public fn bilinear_vec4f(c00: vec4f, c10: vec4f, c01: vec4f, c11: vec4f, t: vec2f) -> vec4f {
    return mix(mix(c00, c10, t.x), mix(c01, c11, t.x), t.y);
}

/// Returns the cubic fade `3t^2 - 2t^3` of `t`: `0` at `0`, `1` at `1`, with
/// zero slope at both ends.
///
/// For a clamped version between two edges, use WGSL's `smoothstep`.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_cubic
/// @variant type=f32
@must_use public fn fade_cubic_f32(t: f32) -> f32 {
    return t * t * (3.0 - 2.0 * t);
}

/// Returns the first derivative of `fade_cubic` at `t`: `6t(1 - t)`.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_cubic_derivative
/// @variant type=f32
@must_use public fn fade_cubic_derivative_f32(t: f32) -> f32 {
    return 6.0 * t * (1.0 - t);
}

/// Returns the second derivative of `fade_cubic` at `t`: `6 - 12t`.
/// It is `6` at `0` and `-6` at `1`, so `fade_cubic` is not smooth to the second
/// derivative where it joins constant values.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_cubic_second_derivative
/// @variant type=f32
@must_use public fn fade_cubic_second_derivative_f32(t: f32) -> f32 {
    return 6.0 - 12.0 * t;
}

/// Returns the quintic fade `6t^5 - 15t^4 + 10t^3` of `t`: `0` at `0`, `1` at
/// `1`, with zero first and second derivatives at both ends.
///
/// For a clamped version between two edges, use `smootherstep`.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_quintic
/// @variant type=f32
@must_use public fn fade_quintic_f32(t: f32) -> f32 {
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

/// Returns the first derivative of `fade_quintic` at `t`: `30t^2(t - 1)^2`.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_quintic_derivative
/// @variant type=f32
@must_use public fn fade_quintic_derivative_f32(t: f32) -> f32 {
    return 30.0 * t * t * (t * (t - 2.0) + 1.0);
}

/// Returns the second derivative of `fade_quintic` at `t`:
/// `60t(t - 1)(2t - 1)`. It is `0` at `0` and at `1`.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_quintic_second_derivative
/// @variant type=f32
@must_use public fn fade_quintic_second_derivative_f32(t: f32) -> f32 {
    return 60.0 * t * (t * (2.0 * t - 3.0) + 1.0);
}

/// Returns the cubic fade `3t^2 - 2t^3` of `t`: `0` at `0`, `1` at `1`, with
/// zero slope at both ends.
///
/// Works on each component separately.
///
/// For a clamped version between two edges, use WGSL's `smoothstep`.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_cubic
/// @variant type=vec2f
@must_use public fn fade_cubic_vec2f(t: vec2f) -> vec2f {
    return t * t * (3.0 - 2.0 * t);
}

/// Returns the first derivative of `fade_cubic` at `t`: `6t(1 - t)`.
///
/// Works on each component separately.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_cubic_derivative
/// @variant type=vec2f
@must_use public fn fade_cubic_derivative_vec2f(t: vec2f) -> vec2f {
    return 6.0 * t * (1.0 - t);
}

/// Returns the second derivative of `fade_cubic` at `t`: `6 - 12t`.
/// It is `6` at `0` and `-6` at `1`, so `fade_cubic` is not smooth to the second
/// derivative where it joins constant values.
///
/// Works on each component separately.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_cubic_second_derivative
/// @variant type=vec2f
@must_use public fn fade_cubic_second_derivative_vec2f(t: vec2f) -> vec2f {
    return 6.0 - 12.0 * t;
}

/// Returns the quintic fade `6t^5 - 15t^4 + 10t^3` of `t`: `0` at `0`, `1` at
/// `1`, with zero first and second derivatives at both ends.
///
/// Works on each component separately.
///
/// For a clamped version between two edges, use `smootherstep`.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_quintic
/// @variant type=vec2f
@must_use public fn fade_quintic_vec2f(t: vec2f) -> vec2f {
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

/// Returns the first derivative of `fade_quintic` at `t`: `30t^2(t - 1)^2`.
///
/// Works on each component separately.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_quintic_derivative
/// @variant type=vec2f
@must_use public fn fade_quintic_derivative_vec2f(t: vec2f) -> vec2f {
    return 30.0 * t * t * (t * (t - 2.0) + 1.0);
}

/// Returns the second derivative of `fade_quintic` at `t`:
/// `60t(t - 1)(2t - 1)`. It is `0` at `0` and at `1`.
///
/// Works on each component separately.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_quintic_second_derivative
/// @variant type=vec2f
@must_use public fn fade_quintic_second_derivative_vec2f(t: vec2f) -> vec2f {
    return 60.0 * t * (t * (2.0 * t - 3.0) + 1.0);
}

/// Returns the cubic fade `3t^2 - 2t^3` of `t`: `0` at `0`, `1` at `1`, with
/// zero slope at both ends.
///
/// Works on each component separately.
///
/// For a clamped version between two edges, use WGSL's `smoothstep`.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_cubic
/// @variant type=vec3f
@must_use public fn fade_cubic_vec3f(t: vec3f) -> vec3f {
    return t * t * (3.0 - 2.0 * t);
}

/// Returns the first derivative of `fade_cubic` at `t`: `6t(1 - t)`.
///
/// Works on each component separately.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_cubic_derivative
/// @variant type=vec3f
@must_use public fn fade_cubic_derivative_vec3f(t: vec3f) -> vec3f {
    return 6.0 * t * (1.0 - t);
}

/// Returns the second derivative of `fade_cubic` at `t`: `6 - 12t`.
/// It is `6` at `0` and `-6` at `1`, so `fade_cubic` is not smooth to the second
/// derivative where it joins constant values.
///
/// Works on each component separately.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_cubic_second_derivative
/// @variant type=vec3f
@must_use public fn fade_cubic_second_derivative_vec3f(t: vec3f) -> vec3f {
    return 6.0 - 12.0 * t;
}

/// Returns the quintic fade `6t^5 - 15t^4 + 10t^3` of `t`: `0` at `0`, `1` at
/// `1`, with zero first and second derivatives at both ends.
///
/// Works on each component separately.
///
/// For a clamped version between two edges, use `smootherstep`.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_quintic
/// @variant type=vec3f
@must_use public fn fade_quintic_vec3f(t: vec3f) -> vec3f {
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

/// Returns the first derivative of `fade_quintic` at `t`: `30t^2(t - 1)^2`.
///
/// Works on each component separately.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_quintic_derivative
/// @variant type=vec3f
@must_use public fn fade_quintic_derivative_vec3f(t: vec3f) -> vec3f {
    return 30.0 * t * t * (t * (t - 2.0) + 1.0);
}

/// Returns the second derivative of `fade_quintic` at `t`:
/// `60t(t - 1)(2t - 1)`. It is `0` at `0` and at `1`.
///
/// Works on each component separately.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_quintic_second_derivative
/// @variant type=vec3f
@must_use public fn fade_quintic_second_derivative_vec3f(t: vec3f) -> vec3f {
    return 60.0 * t * (t * (2.0 * t - 3.0) + 1.0);
}

/// Returns the cubic fade `3t^2 - 2t^3` of `t`: `0` at `0`, `1` at `1`, with
/// zero slope at both ends.
///
/// Works on each component separately.
///
/// For a clamped version between two edges, use WGSL's `smoothstep`.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_cubic
/// @variant type=vec4f
@must_use public fn fade_cubic_vec4f(t: vec4f) -> vec4f {
    return t * t * (3.0 - 2.0 * t);
}

/// Returns the first derivative of `fade_cubic` at `t`: `6t(1 - t)`.
///
/// Works on each component separately.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_cubic_derivative
/// @variant type=vec4f
@must_use public fn fade_cubic_derivative_vec4f(t: vec4f) -> vec4f {
    return 6.0 * t * (1.0 - t);
}

/// Returns the second derivative of `fade_cubic` at `t`: `6 - 12t`.
/// It is `6` at `0` and `-6` at `1`, so `fade_cubic` is not smooth to the second
/// derivative where it joins constant values.
///
/// Works on each component separately.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_cubic_second_derivative
/// @variant type=vec4f
@must_use public fn fade_cubic_second_derivative_vec4f(t: vec4f) -> vec4f {
    return 6.0 - 12.0 * t;
}

/// Returns the quintic fade `6t^5 - 15t^4 + 10t^3` of `t`: `0` at `0`, `1` at
/// `1`, with zero first and second derivatives at both ends.
///
/// Works on each component separately.
///
/// For a clamped version between two edges, use `smootherstep`.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_quintic
/// @variant type=vec4f
@must_use public fn fade_quintic_vec4f(t: vec4f) -> vec4f {
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

/// Returns the first derivative of `fade_quintic` at `t`: `30t^2(t - 1)^2`.
///
/// Works on each component separately.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_quintic_derivative
/// @variant type=vec4f
@must_use public fn fade_quintic_derivative_vec4f(t: vec4f) -> vec4f {
    return 30.0 * t * t * (t * (t - 2.0) + 1.0);
}

/// Returns the second derivative of `fade_quintic` at `t`:
/// `60t(t - 1)(2t - 1)`. It is `0` at `0` and at `1`.
///
/// Works on each component separately.
///
/// Does not clamp: outside [0, 1] the polynomial continues. Requires
/// `|t| <= 2^24`, so that every intermediate stays finite.
///
/// Results at `t = 0` and `t = 1` are exact. Elsewhere, expect a few ULP of
/// rounding error relative to the polynomial's largest term.
///
/// Values below 2^-126 in magnitude may be flushed to zero. For `t` very close
/// to `0`, a power of `t` can fall below that, so the result may be `0`; for
/// example, `fade_quintic(2^-43)` may return `0` because `t * t * t` is below
/// 2^-126.
///
/// @family fade_quintic_second_derivative
/// @variant type=vec4f
@must_use public fn fade_quintic_second_derivative_vec4f(t: vec4f) -> vec4f {
    return 60.0 * t * (t * (2.0 * t - 3.0) + 1.0);
}

/// Returns a smooth step from `0` at `edge0` to `1` at `edge1`, following
/// `fade_quintic`. Values at or beyond either edge give exactly `0` or `1`.
///
/// Like WGSL's `smoothstep`, but its first and second derivatives are zero at
/// both edges, so it joins the constant regions more smoothly.
///
/// `edge0` may be larger than `edge1`; the result still runs from `0` at
/// `edge0` to `1` at `edge1`.
///
/// Requires the `inverse_lerp` domain for `edge0`, `edge1` and `x`: finite
/// inputs, a finite `x - edge0`, and `|edge1 - edge0|` from 2^-126 to 2^126
/// inclusive in every component, so the edges must differ. The quotient
/// `(x - edge0) / (edge1 - edge0)` must also be finite.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. Results may have a few ULP of extra error. The compiler may replace
/// division with multiplication by the divisor's reciprocal and combine the
/// result with later arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family smootherstep
/// @variant type=f32
@must_use public fn smootherstep_f32(edge0: f32, edge1: f32, x: f32) -> f32 {
    let t = clamp(inverse_lerp_f32(edge0, edge1, x), 0.0, 1.0);
    return fade_quintic_f32(t);
}

/// Returns a smooth step from `0` at `edge0` to `1` at `edge1`, following
/// `fade_quintic`. Values at or beyond either edge give exactly `0` or `1`.
///
/// Works on each component separately.
///
/// Like WGSL's `smoothstep`, but its first and second derivatives are zero at
/// both edges, so it joins the constant regions more smoothly.
///
/// `edge0` may be larger than `edge1`; the result still runs from `0` at
/// `edge0` to `1` at `edge1`.
///
/// Requires the `inverse_lerp` domain for `edge0`, `edge1` and `x`: finite
/// inputs, a finite `x - edge0`, and `|edge1 - edge0|` from 2^-126 to 2^126
/// inclusive in every component, so the edges must differ. The quotient
/// `(x - edge0) / (edge1 - edge0)` must also be finite.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. Results may have a few ULP of extra error. The compiler may replace
/// division with multiplication by the divisor's reciprocal and combine the
/// result with later arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family smootherstep
/// @variant type=vec2f
@must_use public fn smootherstep_vec2f(edge0: vec2f, edge1: vec2f, x: vec2f) -> vec2f {
    let t = clamp(inverse_lerp_vec2f(edge0, edge1, x), vec2f(0.0), vec2f(1.0));
    return fade_quintic_vec2f(t);
}

/// Returns a smooth step from `0` at `edge0` to `1` at `edge1`, following
/// `fade_quintic`. Values at or beyond either edge give exactly `0` or `1`.
///
/// Works on each component separately.
///
/// Like WGSL's `smoothstep`, but its first and second derivatives are zero at
/// both edges, so it joins the constant regions more smoothly.
///
/// `edge0` may be larger than `edge1`; the result still runs from `0` at
/// `edge0` to `1` at `edge1`.
///
/// Requires the `inverse_lerp` domain for `edge0`, `edge1` and `x`: finite
/// inputs, a finite `x - edge0`, and `|edge1 - edge0|` from 2^-126 to 2^126
/// inclusive in every component, so the edges must differ. The quotient
/// `(x - edge0) / (edge1 - edge0)` must also be finite.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. Results may have a few ULP of extra error. The compiler may replace
/// division with multiplication by the divisor's reciprocal and combine the
/// result with later arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family smootherstep
/// @variant type=vec3f
@must_use public fn smootherstep_vec3f(edge0: vec3f, edge1: vec3f, x: vec3f) -> vec3f {
    let t = clamp(inverse_lerp_vec3f(edge0, edge1, x), vec3f(0.0), vec3f(1.0));
    return fade_quintic_vec3f(t);
}

/// Returns a smooth step from `0` at `edge0` to `1` at `edge1`, following
/// `fade_quintic`. Values at or beyond either edge give exactly `0` or `1`.
///
/// Works on each component separately.
///
/// Like WGSL's `smoothstep`, but its first and second derivatives are zero at
/// both edges, so it joins the constant regions more smoothly.
///
/// `edge0` may be larger than `edge1`; the result still runs from `0` at
/// `edge0` to `1` at `edge1`.
///
/// Requires the `inverse_lerp` domain for `edge0`, `edge1` and `x`: finite
/// inputs, a finite `x - edge0`, and `|edge1 - edge0|` from 2^-126 to 2^126
/// inclusive in every component, so the edges must differ. The quotient
/// `(x - edge0) / (edge1 - edge0)` must also be finite.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. Results may have a few ULP of extra error. The compiler may replace
/// division with multiplication by the divisor's reciprocal and combine the
/// result with later arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family smootherstep
/// @variant type=vec4f
@must_use public fn smootherstep_vec4f(edge0: vec4f, edge1: vec4f, x: vec4f) -> vec4f {
    let t = clamp(inverse_lerp_vec4f(edge0, edge1, x), vec4f(0.0), vec4f(1.0));
    return fade_quintic_vec4f(t);
}
