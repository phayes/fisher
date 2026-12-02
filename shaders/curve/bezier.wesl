// Generated from src/shaders/curve/bezier.wesl.j2. Do not edit.
//! Quadratic and cubic [Bézier curves](https://en.wikipedia.org/wiki/B%C3%A9zier_curve): points, derivatives, tangents,
//! subdivision, and a quick length estimate.
//!
//! A curve is a struct of control points, `QuadraticBezier` (three) or
//! `CubicBezier` (four), for `f32` and 2D, 3D, and 4D vectors. The parameter
//! `t` runs from 0 at the first control point to 1 at the last. Derivatives are
//! with respect to `t`.
//!
//! For an accurate length, see `nibe::curve::arc_length`.
//!
//! ```wesl
//! import nibe::curve::bezier::{CubicBezier_vec3f, cubic_bezier_point_vec3f, cubic_bezier_tangent_vec3f};
//!
//! // Moves a point `along` units forward from where `curve` is at `t`.
//! fn ahead(p0: vec3f, p1: vec3f, p2: vec3f, p3: vec3f, t: f32, along: f32) -> vec3f {
//!     let curve = CubicBezier_vec3f(p0, p1, p2, p3);
//!     return cubic_bezier_point_vec3f(curve, t) + along * cubic_bezier_tangent_vec3f(curve, t);
//! }
//! ```

import nibe::math::vector::{
    normalize_or_vec2f,
    normalize_or_vec3f,
    normalize_or_vec4f,
    normalize_or_zero_vec2f,
    normalize_or_zero_vec3f,
    normalize_or_zero_vec4f
};

/// A quadratic Bézier curve: it starts at `p0`, ends at `p2`, and is pulled
/// toward `p1`.
/// @family QuadraticBezier
/// @variant type=f32
public struct QuadraticBezier_f32 {
    /// Start point, at `t` = 0.
    p0: f32,

    /// Control point. The curve leaves `p0` toward it and arrives at `p2` from it.
    p1: f32,

    /// End point, at `t` = 1.
    p2: f32,
}

/// A cubic Bézier curve: it starts at `p0`, ends at `p3`, and is pulled toward
/// `p1` and then `p2`.
/// @family CubicBezier
/// @variant type=f32
public struct CubicBezier_f32 {
    /// Start point, at `t` = 0.
    p0: f32,

    /// First control point. The curve leaves `p0` toward it.
    p1: f32,

    /// Second control point. The curve arrives at `p3` from it.
    p2: f32,

    /// End point, at `t` = 1.
    p3: f32,
}

/// Returns the point of `curve` at parameter `t`.
///
/// For normal components, the result at `t` = 0 is `p0` and at `t` = 1 is
/// `p2`, so curves that share an end point join without a gap. In between,
/// each component is within a few [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) of the largest matching control-point
/// component.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_point
/// @variant type=f32
@must_use public fn quadratic_bezier_point_f32(curve: QuadraticBezier_f32, t: f32) -> f32 {
    let u = 1.0 - t;
    return curve.p0 * (u * u) + curve.p1 * (2.0 * u * t) + curve.p2 * (t * t);
}

/// Returns the point of `curve` at parameter `t`.
///
/// For normal components, the result at `t` = 0 is `p0` and at `t` = 1 is
/// `p3`, so curves that share an end point join without a gap. In between,
/// each component is within a few ULP of the largest matching control-point
/// component.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_point
/// @variant type=f32
@must_use public fn cubic_bezier_point_f32(curve: CubicBezier_f32, t: f32) -> f32 {
    let u = 1.0 - t;
    let uu = u * u;
    let tt = t * t;
    return curve.p0 * (uu * u) + curve.p1 * (3.0 * uu * t) + curve.p2 * (3.0 * u * tt)
        + curve.p3 * (tt * t);
}

/// Returns the derivative of `curve` with respect to `t`: the velocity at `t`.
///
/// At `t` = 0 it is `2 * (p1 - p0)`, and at `t` = 1 it is `2 * (p2 - p1)`.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_derivative
/// @variant type=f32
@must_use public fn quadratic_bezier_derivative_f32(curve: QuadraticBezier_f32, t: f32) -> f32 {
    return 2.0 * ((curve.p1 - curve.p0) * (1.0 - t) + (curve.p2 - curve.p1) * t);
}

/// Returns the derivative of `curve` with respect to `t`: the velocity at `t`.
///
/// At `t` = 0 it is `3 * (p1 - p0)`, and at `t` = 1 it is `3 * (p3 - p2)`.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_derivative
/// @variant type=f32
@must_use public fn cubic_bezier_derivative_f32(curve: CubicBezier_f32, t: f32) -> f32 {
    let u = 1.0 - t;
    let d0 = curve.p1 - curve.p0;
    let d1 = curve.p2 - curve.p1;
    let d2 = curve.p3 - curve.p2;
    return 3.0 * (d0 * (u * u) + d1 * (2.0 * u * t) + d2 * (t * t));
}

/// Returns the second derivative of `curve` with respect to `t`, which is the
/// same at every `t`: `2 * (p0 - 2 * p1 + p2)`.
///
/// Requires control-point components no larger than about 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_second_derivative
/// @variant type=f32
@must_use public fn quadratic_bezier_second_derivative_f32(curve: QuadraticBezier_f32) -> f32 {
    return 2.0 * ((curve.p2 - curve.p1) - (curve.p1 - curve.p0));
}

/// Returns the second derivative of `curve` with respect to `t`: the
/// acceleration at `t`.
///
/// At `t` = 0 it is `6 * (p0 - 2 * p1 + p2)`, and at `t` = 1 it is
/// `6 * (p1 - 2 * p2 + p3)`; in between it changes linearly.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_second_derivative
/// @variant type=f32
@must_use public fn cubic_bezier_second_derivative_f32(curve: CubicBezier_f32, t: f32) -> f32 {
    let a = (curve.p2 - curve.p1) - (curve.p1 - curve.p0);
    let b = (curve.p3 - curve.p2) - (curve.p2 - curve.p1);
    return 6.0 * (a * (1.0 - t) + b * t);
}

/// Returns the two halves of `curve` split at parameter `t`, by [de Casteljau's](https://en.wikipedia.org/wiki/De_Casteljau%27s_algorithm)
/// algorithm: element 0 covers [0, `t`] and element 1 covers [`t`, 1], each
/// reparameterized to run from 0 to 1.
///
/// The halves trace the same points as `curve`, up to rounding. The end point of
/// element 0 and the start point of element 1 are the same value, so the halves
/// join without a gap, and the outer end points are `p0` and `p2` unchanged.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_split
/// @variant type=f32
@must_use
public fn quadratic_bezier_split_f32(
    curve: QuadraticBezier_f32,
    t: f32,
) -> array<QuadraticBezier_f32, 2> {
    let a = mix(curve.p0, curve.p1, t);
    let b = mix(curve.p1, curve.p2, t);
    let middle = mix(a, b, t);
    return array(
            QuadraticBezier_f32(curve.p0, a, middle),
            QuadraticBezier_f32(middle, b, curve.p2),
        );
}

/// Returns the two halves of `curve` split at parameter `t`, by de Casteljau's
/// algorithm: element 0 covers [0, `t`] and element 1 covers [`t`, 1], each
/// reparameterized to run from 0 to 1.
///
/// The halves trace the same points as `curve`, up to rounding. The end point of
/// element 0 and the start point of element 1 are the same value, so the halves
/// join without a gap, and the outer end points are `p0` and `p3` unchanged.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_split
/// @variant type=f32
@must_use
public fn cubic_bezier_split_f32(curve: CubicBezier_f32, t: f32) -> array<CubicBezier_f32, 2> {
    // Each level interpolates between neighbours of the level above.
    let a = mix(curve.p0, curve.p1, t);
    let b = mix(curve.p1, curve.p2, t);
    let c = mix(curve.p2, curve.p3, t);
    let ab = mix(a, b, t);
    let bc = mix(b, c, t);
    let middle = mix(ab, bc, t);
    return array(
            CubicBezier_f32(curve.p0, a, ab, middle),
            CubicBezier_f32(middle, bc, c, curve.p3),
        );
}

/// A quadratic Bézier curve: it starts at `p0`, ends at `p2`, and is pulled
/// toward `p1`.
/// @family QuadraticBezier
/// @variant type=vec2f
public struct QuadraticBezier_vec2f {
    /// Start point, at `t` = 0.
    p0: vec2f,

    /// Control point. The curve leaves `p0` toward it and arrives at `p2` from it.
    p1: vec2f,

    /// End point, at `t` = 1.
    p2: vec2f,
}

/// A cubic Bézier curve: it starts at `p0`, ends at `p3`, and is pulled toward
/// `p1` and then `p2`.
/// @family CubicBezier
/// @variant type=vec2f
public struct CubicBezier_vec2f {
    /// Start point, at `t` = 0.
    p0: vec2f,

    /// First control point. The curve leaves `p0` toward it.
    p1: vec2f,

    /// Second control point. The curve arrives at `p3` from it.
    p2: vec2f,

    /// End point, at `t` = 1.
    p3: vec2f,
}

/// Returns the point of `curve` at parameter `t`.
///
/// For normal components, the result at `t` = 0 is `p0` and at `t` = 1 is
/// `p2`, so curves that share an end point join without a gap. In between,
/// each component is within a few [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) of the largest matching control-point
/// component.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_point
/// @variant type=vec2f
@must_use public fn quadratic_bezier_point_vec2f(curve: QuadraticBezier_vec2f, t: f32) -> vec2f {
    let u = 1.0 - t;
    return curve.p0 * (u * u) + curve.p1 * (2.0 * u * t) + curve.p2 * (t * t);
}

/// Returns the point of `curve` at parameter `t`.
///
/// For normal components, the result at `t` = 0 is `p0` and at `t` = 1 is
/// `p3`, so curves that share an end point join without a gap. In between,
/// each component is within a few ULP of the largest matching control-point
/// component.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_point
/// @variant type=vec2f
@must_use public fn cubic_bezier_point_vec2f(curve: CubicBezier_vec2f, t: f32) -> vec2f {
    let u = 1.0 - t;
    let uu = u * u;
    let tt = t * t;
    return curve.p0 * (uu * u) + curve.p1 * (3.0 * uu * t) + curve.p2 * (3.0 * u * tt)
        + curve.p3 * (tt * t);
}

/// Returns the derivative of `curve` with respect to `t`: the velocity at `t`.
///
/// At `t` = 0 it is `2 * (p1 - p0)`, and at `t` = 1 it is `2 * (p2 - p1)`.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_derivative
/// @variant type=vec2f
@must_use
public fn quadratic_bezier_derivative_vec2f(curve: QuadraticBezier_vec2f, t: f32) -> vec2f {
    return 2.0 * ((curve.p1 - curve.p0) * (1.0 - t) + (curve.p2 - curve.p1) * t);
}

/// Returns the derivative of `curve` with respect to `t`: the velocity at `t`.
///
/// At `t` = 0 it is `3 * (p1 - p0)`, and at `t` = 1 it is `3 * (p3 - p2)`.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_derivative
/// @variant type=vec2f
@must_use public fn cubic_bezier_derivative_vec2f(curve: CubicBezier_vec2f, t: f32) -> vec2f {
    let u = 1.0 - t;
    let d0 = curve.p1 - curve.p0;
    let d1 = curve.p2 - curve.p1;
    let d2 = curve.p3 - curve.p2;
    return 3.0 * (d0 * (u * u) + d1 * (2.0 * u * t) + d2 * (t * t));
}

/// Returns the second derivative of `curve` with respect to `t`, which is the
/// same at every `t`: `2 * (p0 - 2 * p1 + p2)`.
///
/// Requires control-point components no larger than about 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_second_derivative
/// @variant type=vec2f
@must_use
public fn quadratic_bezier_second_derivative_vec2f(curve: QuadraticBezier_vec2f) -> vec2f {
    return 2.0 * ((curve.p2 - curve.p1) - (curve.p1 - curve.p0));
}

/// Returns the second derivative of `curve` with respect to `t`: the
/// acceleration at `t`.
///
/// At `t` = 0 it is `6 * (p0 - 2 * p1 + p2)`, and at `t` = 1 it is
/// `6 * (p1 - 2 * p2 + p3)`; in between it changes linearly.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_second_derivative
/// @variant type=vec2f
@must_use
public fn cubic_bezier_second_derivative_vec2f(curve: CubicBezier_vec2f, t: f32) -> vec2f {
    let a = (curve.p2 - curve.p1) - (curve.p1 - curve.p0);
    let b = (curve.p3 - curve.p2) - (curve.p2 - curve.p1);
    return 6.0 * (a * (1.0 - t) + b * t);
}

/// Returns the two halves of `curve` split at parameter `t`, by [de Casteljau's](https://en.wikipedia.org/wiki/De_Casteljau%27s_algorithm)
/// algorithm: element 0 covers [0, `t`] and element 1 covers [`t`, 1], each
/// reparameterized to run from 0 to 1.
///
/// The halves trace the same points as `curve`, up to rounding. The end point of
/// element 0 and the start point of element 1 are the same value, so the halves
/// join without a gap, and the outer end points are `p0` and `p2` unchanged.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_split
/// @variant type=vec2f
@must_use
public fn quadratic_bezier_split_vec2f(
    curve: QuadraticBezier_vec2f,
    t: f32,
) -> array<QuadraticBezier_vec2f, 2> {
    let a = mix(curve.p0, curve.p1, t);
    let b = mix(curve.p1, curve.p2, t);
    let middle = mix(a, b, t);
    return array(
            QuadraticBezier_vec2f(curve.p0, a, middle),
            QuadraticBezier_vec2f(middle, b, curve.p2),
        );
}

/// Returns the two halves of `curve` split at parameter `t`, by de Casteljau's
/// algorithm: element 0 covers [0, `t`] and element 1 covers [`t`, 1], each
/// reparameterized to run from 0 to 1.
///
/// The halves trace the same points as `curve`, up to rounding. The end point of
/// element 0 and the start point of element 1 are the same value, so the halves
/// join without a gap, and the outer end points are `p0` and `p3` unchanged.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_split
/// @variant type=vec2f
@must_use
public fn cubic_bezier_split_vec2f(
    curve: CubicBezier_vec2f,
    t: f32,
) -> array<CubicBezier_vec2f, 2> {
    // Each level interpolates between neighbours of the level above.
    let a = mix(curve.p0, curve.p1, t);
    let b = mix(curve.p1, curve.p2, t);
    let c = mix(curve.p2, curve.p3, t);
    let ab = mix(a, b, t);
    let bc = mix(b, c, t);
    let middle = mix(ab, bc, t);
    return array(
            CubicBezier_vec2f(curve.p0, a, ab, middle),
            CubicBezier_vec2f(middle, bc, c, curve.p3),
        );
}

/// A quadratic Bézier curve: it starts at `p0`, ends at `p2`, and is pulled
/// toward `p1`.
/// @family QuadraticBezier
/// @variant type=vec3f
public struct QuadraticBezier_vec3f {
    /// Start point, at `t` = 0.
    p0: vec3f,

    /// Control point. The curve leaves `p0` toward it and arrives at `p2` from it.
    p1: vec3f,

    /// End point, at `t` = 1.
    p2: vec3f,
}

/// A cubic Bézier curve: it starts at `p0`, ends at `p3`, and is pulled toward
/// `p1` and then `p2`.
/// @family CubicBezier
/// @variant type=vec3f
public struct CubicBezier_vec3f {
    /// Start point, at `t` = 0.
    p0: vec3f,

    /// First control point. The curve leaves `p0` toward it.
    p1: vec3f,

    /// Second control point. The curve arrives at `p3` from it.
    p2: vec3f,

    /// End point, at `t` = 1.
    p3: vec3f,
}

/// Returns the point of `curve` at parameter `t`.
///
/// For normal components, the result at `t` = 0 is `p0` and at `t` = 1 is
/// `p2`, so curves that share an end point join without a gap. In between,
/// each component is within a few [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) of the largest matching control-point
/// component.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_point
/// @variant type=vec3f
@must_use public fn quadratic_bezier_point_vec3f(curve: QuadraticBezier_vec3f, t: f32) -> vec3f {
    let u = 1.0 - t;
    return curve.p0 * (u * u) + curve.p1 * (2.0 * u * t) + curve.p2 * (t * t);
}

/// Returns the point of `curve` at parameter `t`.
///
/// For normal components, the result at `t` = 0 is `p0` and at `t` = 1 is
/// `p3`, so curves that share an end point join without a gap. In between,
/// each component is within a few ULP of the largest matching control-point
/// component.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_point
/// @variant type=vec3f
@must_use public fn cubic_bezier_point_vec3f(curve: CubicBezier_vec3f, t: f32) -> vec3f {
    let u = 1.0 - t;
    let uu = u * u;
    let tt = t * t;
    return curve.p0 * (uu * u) + curve.p1 * (3.0 * uu * t) + curve.p2 * (3.0 * u * tt)
        + curve.p3 * (tt * t);
}

/// Returns the derivative of `curve` with respect to `t`: the velocity at `t`.
///
/// At `t` = 0 it is `2 * (p1 - p0)`, and at `t` = 1 it is `2 * (p2 - p1)`.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_derivative
/// @variant type=vec3f
@must_use
public fn quadratic_bezier_derivative_vec3f(curve: QuadraticBezier_vec3f, t: f32) -> vec3f {
    return 2.0 * ((curve.p1 - curve.p0) * (1.0 - t) + (curve.p2 - curve.p1) * t);
}

/// Returns the derivative of `curve` with respect to `t`: the velocity at `t`.
///
/// At `t` = 0 it is `3 * (p1 - p0)`, and at `t` = 1 it is `3 * (p3 - p2)`.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_derivative
/// @variant type=vec3f
@must_use public fn cubic_bezier_derivative_vec3f(curve: CubicBezier_vec3f, t: f32) -> vec3f {
    let u = 1.0 - t;
    let d0 = curve.p1 - curve.p0;
    let d1 = curve.p2 - curve.p1;
    let d2 = curve.p3 - curve.p2;
    return 3.0 * (d0 * (u * u) + d1 * (2.0 * u * t) + d2 * (t * t));
}

/// Returns the second derivative of `curve` with respect to `t`, which is the
/// same at every `t`: `2 * (p0 - 2 * p1 + p2)`.
///
/// Requires control-point components no larger than about 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_second_derivative
/// @variant type=vec3f
@must_use
public fn quadratic_bezier_second_derivative_vec3f(curve: QuadraticBezier_vec3f) -> vec3f {
    return 2.0 * ((curve.p2 - curve.p1) - (curve.p1 - curve.p0));
}

/// Returns the second derivative of `curve` with respect to `t`: the
/// acceleration at `t`.
///
/// At `t` = 0 it is `6 * (p0 - 2 * p1 + p2)`, and at `t` = 1 it is
/// `6 * (p1 - 2 * p2 + p3)`; in between it changes linearly.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_second_derivative
/// @variant type=vec3f
@must_use
public fn cubic_bezier_second_derivative_vec3f(curve: CubicBezier_vec3f, t: f32) -> vec3f {
    let a = (curve.p2 - curve.p1) - (curve.p1 - curve.p0);
    let b = (curve.p3 - curve.p2) - (curve.p2 - curve.p1);
    return 6.0 * (a * (1.0 - t) + b * t);
}

/// Returns the two halves of `curve` split at parameter `t`, by [de Casteljau's](https://en.wikipedia.org/wiki/De_Casteljau%27s_algorithm)
/// algorithm: element 0 covers [0, `t`] and element 1 covers [`t`, 1], each
/// reparameterized to run from 0 to 1.
///
/// The halves trace the same points as `curve`, up to rounding. The end point of
/// element 0 and the start point of element 1 are the same value, so the halves
/// join without a gap, and the outer end points are `p0` and `p2` unchanged.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_split
/// @variant type=vec3f
@must_use
public fn quadratic_bezier_split_vec3f(
    curve: QuadraticBezier_vec3f,
    t: f32,
) -> array<QuadraticBezier_vec3f, 2> {
    let a = mix(curve.p0, curve.p1, t);
    let b = mix(curve.p1, curve.p2, t);
    let middle = mix(a, b, t);
    return array(
            QuadraticBezier_vec3f(curve.p0, a, middle),
            QuadraticBezier_vec3f(middle, b, curve.p2),
        );
}

/// Returns the two halves of `curve` split at parameter `t`, by de Casteljau's
/// algorithm: element 0 covers [0, `t`] and element 1 covers [`t`, 1], each
/// reparameterized to run from 0 to 1.
///
/// The halves trace the same points as `curve`, up to rounding. The end point of
/// element 0 and the start point of element 1 are the same value, so the halves
/// join without a gap, and the outer end points are `p0` and `p3` unchanged.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_split
/// @variant type=vec3f
@must_use
public fn cubic_bezier_split_vec3f(
    curve: CubicBezier_vec3f,
    t: f32,
) -> array<CubicBezier_vec3f, 2> {
    // Each level interpolates between neighbours of the level above.
    let a = mix(curve.p0, curve.p1, t);
    let b = mix(curve.p1, curve.p2, t);
    let c = mix(curve.p2, curve.p3, t);
    let ab = mix(a, b, t);
    let bc = mix(b, c, t);
    let middle = mix(ab, bc, t);
    return array(
            CubicBezier_vec3f(curve.p0, a, ab, middle),
            CubicBezier_vec3f(middle, bc, c, curve.p3),
        );
}

/// A quadratic Bézier curve: it starts at `p0`, ends at `p2`, and is pulled
/// toward `p1`.
/// @family QuadraticBezier
/// @variant type=vec4f
public struct QuadraticBezier_vec4f {
    /// Start point, at `t` = 0.
    p0: vec4f,

    /// Control point. The curve leaves `p0` toward it and arrives at `p2` from it.
    p1: vec4f,

    /// End point, at `t` = 1.
    p2: vec4f,
}

/// A cubic Bézier curve: it starts at `p0`, ends at `p3`, and is pulled toward
/// `p1` and then `p2`.
/// @family CubicBezier
/// @variant type=vec4f
public struct CubicBezier_vec4f {
    /// Start point, at `t` = 0.
    p0: vec4f,

    /// First control point. The curve leaves `p0` toward it.
    p1: vec4f,

    /// Second control point. The curve arrives at `p3` from it.
    p2: vec4f,

    /// End point, at `t` = 1.
    p3: vec4f,
}

/// Returns the point of `curve` at parameter `t`.
///
/// For normal components, the result at `t` = 0 is `p0` and at `t` = 1 is
/// `p2`, so curves that share an end point join without a gap. In between,
/// each component is within a few [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) of the largest matching control-point
/// component.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_point
/// @variant type=vec4f
@must_use public fn quadratic_bezier_point_vec4f(curve: QuadraticBezier_vec4f, t: f32) -> vec4f {
    let u = 1.0 - t;
    return curve.p0 * (u * u) + curve.p1 * (2.0 * u * t) + curve.p2 * (t * t);
}

/// Returns the point of `curve` at parameter `t`.
///
/// For normal components, the result at `t` = 0 is `p0` and at `t` = 1 is
/// `p3`, so curves that share an end point join without a gap. In between,
/// each component is within a few ULP of the largest matching control-point
/// component.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_point
/// @variant type=vec4f
@must_use public fn cubic_bezier_point_vec4f(curve: CubicBezier_vec4f, t: f32) -> vec4f {
    let u = 1.0 - t;
    let uu = u * u;
    let tt = t * t;
    return curve.p0 * (uu * u) + curve.p1 * (3.0 * uu * t) + curve.p2 * (3.0 * u * tt)
        + curve.p3 * (tt * t);
}

/// Returns the derivative of `curve` with respect to `t`: the velocity at `t`.
///
/// At `t` = 0 it is `2 * (p1 - p0)`, and at `t` = 1 it is `2 * (p2 - p1)`.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_derivative
/// @variant type=vec4f
@must_use
public fn quadratic_bezier_derivative_vec4f(curve: QuadraticBezier_vec4f, t: f32) -> vec4f {
    return 2.0 * ((curve.p1 - curve.p0) * (1.0 - t) + (curve.p2 - curve.p1) * t);
}

/// Returns the derivative of `curve` with respect to `t`: the velocity at `t`.
///
/// At `t` = 0 it is `3 * (p1 - p0)`, and at `t` = 1 it is `3 * (p3 - p2)`.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_derivative
/// @variant type=vec4f
@must_use public fn cubic_bezier_derivative_vec4f(curve: CubicBezier_vec4f, t: f32) -> vec4f {
    let u = 1.0 - t;
    let d0 = curve.p1 - curve.p0;
    let d1 = curve.p2 - curve.p1;
    let d2 = curve.p3 - curve.p2;
    return 3.0 * (d0 * (u * u) + d1 * (2.0 * u * t) + d2 * (t * t));
}

/// Returns the second derivative of `curve` with respect to `t`, which is the
/// same at every `t`: `2 * (p0 - 2 * p1 + p2)`.
///
/// Requires control-point components no larger than about 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_second_derivative
/// @variant type=vec4f
@must_use
public fn quadratic_bezier_second_derivative_vec4f(curve: QuadraticBezier_vec4f) -> vec4f {
    return 2.0 * ((curve.p2 - curve.p1) - (curve.p1 - curve.p0));
}

/// Returns the second derivative of `curve` with respect to `t`: the
/// acceleration at `t`.
///
/// At `t` = 0 it is `6 * (p0 - 2 * p1 + p2)`, and at `t` = 1 it is
/// `6 * (p1 - 2 * p2 + p3)`; in between it changes linearly.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude so that differences between them stay finite. Outside
/// [0, 1] the polynomial is extrapolated, with no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_second_derivative
/// @variant type=vec4f
@must_use
public fn cubic_bezier_second_derivative_vec4f(curve: CubicBezier_vec4f, t: f32) -> vec4f {
    let a = (curve.p2 - curve.p1) - (curve.p1 - curve.p0);
    let b = (curve.p3 - curve.p2) - (curve.p2 - curve.p1);
    return 6.0 * (a * (1.0 - t) + b * t);
}

/// Returns the two halves of `curve` split at parameter `t`, by [de Casteljau's](https://en.wikipedia.org/wiki/De_Casteljau%27s_algorithm)
/// algorithm: element 0 covers [0, `t`] and element 1 covers [`t`, 1], each
/// reparameterized to run from 0 to 1.
///
/// The halves trace the same points as `curve`, up to rounding. The end point of
/// element 0 and the start point of element 1 are the same value, so the halves
/// join without a gap, and the outer end points are `p0` and `p2` unchanged.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_split
/// @variant type=vec4f
@must_use
public fn quadratic_bezier_split_vec4f(
    curve: QuadraticBezier_vec4f,
    t: f32,
) -> array<QuadraticBezier_vec4f, 2> {
    let a = mix(curve.p0, curve.p1, t);
    let b = mix(curve.p1, curve.p2, t);
    let middle = mix(a, b, t);
    return array(
            QuadraticBezier_vec4f(curve.p0, a, middle),
            QuadraticBezier_vec4f(middle, b, curve.p2),
        );
}

/// Returns the two halves of `curve` split at parameter `t`, by de Casteljau's
/// algorithm: element 0 covers [0, `t`] and element 1 covers [`t`, 1], each
/// reparameterized to run from 0 to 1.
///
/// The halves trace the same points as `curve`, up to rounding. The end point of
/// element 0 and the start point of element 1 are the same value, so the halves
/// join without a gap, and the outer end points are `p0` and `p3` unchanged.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_split
/// @variant type=vec4f
@must_use
public fn cubic_bezier_split_vec4f(
    curve: CubicBezier_vec4f,
    t: f32,
) -> array<CubicBezier_vec4f, 2> {
    // Each level interpolates between neighbours of the level above.
    let a = mix(curve.p0, curve.p1, t);
    let b = mix(curve.p1, curve.p2, t);
    let c = mix(curve.p2, curve.p3, t);
    let ab = mix(a, b, t);
    let bc = mix(b, c, t);
    let middle = mix(ab, bc, t);
    return array(
            CubicBezier_vec4f(curve.p0, a, ab, middle),
            CubicBezier_vec4f(middle, bc, c, curve.p3),
        );
}

/// Returns the unit tangent of `curve` at `t`: the direction of its derivative.
///
/// When the derivative is shorter than 2^-51, about 4.4e-16, as at an end where
/// a control point coincides with the end point, the result is the direction
/// from `p0` to `p2` instead. That is a fallback, not the limit of the
/// tangent. When the chord from `p0` to `p2` is also shorter than about
/// 2^-51, including when they coincide, the result is the zero vector.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e18 in magnitude so that the derivative can be normalized. The result has
/// the accuracy of `normalize_or` in `nibe::math::vector`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_tangent
/// @variant type=vec2f
@must_use public fn quadratic_bezier_tangent_vec2f(curve: QuadraticBezier_vec2f, t: f32) -> vec2f {
    let chord = normalize_or_zero_vec2f(curve.p2 - curve.p0);
    return normalize_or_vec2f(quadratic_bezier_derivative_vec2f(curve, t), chord);
}

/// Returns the unit tangent of `curve` at `t`: the direction of its derivative.
///
/// When the derivative is shorter than 2^-51, about 4.4e-16, as at an end where
/// a control point coincides with the end point, the result is the direction
/// from `p0` to `p3` instead. That is a fallback, not the limit of the
/// tangent. When the chord from `p0` to `p3` is also shorter than about
/// 2^-51, including when they coincide, the result is the zero vector.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e18 in magnitude so that the derivative can be normalized. The result has
/// the accuracy of `normalize_or` in `nibe::math::vector`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_tangent
/// @variant type=vec2f
@must_use public fn cubic_bezier_tangent_vec2f(curve: CubicBezier_vec2f, t: f32) -> vec2f {
    let chord = normalize_or_zero_vec2f(curve.p3 - curve.p0);
    return normalize_or_vec2f(cubic_bezier_derivative_vec2f(curve, t), chord);
}

/// Returns a quick estimate of the length of `curve`: `(2 * chord + polygon) / 3`,
/// where `chord` is the distance from `p0` to `p2` and `polygon` is the length of
/// the path through `p0`, `p1`, and `p2`.
///
/// The estimate is good when the control polygon turns gently. Its error depends
/// on the angle between `p1 - p0` and `p2 - p1`. In a search over control
/// points, including very short legs, the relative error stayed below:
///
/// - 0.2% for angles up to 30°;
/// - 1% for angles up to 60°;
/// - 2% for angles up to 90°;
/// - 4% for angles up to 120°.
///
/// These are measured, not proven, bounds. Sharper turns, where the curve
/// doubles back, can be off by a third. For an
/// accurate length use `quadratic_bezier_arc_length` in `nibe::curve::arc_length`.
///
/// Requires control-point components no larger than about 1e18 in magnitude,
/// so that squared distances stay finite.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_length_estimate
/// @variant type=vec2f
@must_use public fn quadratic_bezier_length_estimate_vec2f(curve: QuadraticBezier_vec2f) -> f32 {
    let chord = distance(curve.p0, curve.p2);
    let polygon = distance(curve.p0, curve.p1) + distance(curve.p1, curve.p2);
    return (2.0 * chord + polygon) / 3.0;
}

/// Returns the unit tangent of `curve` at `t`: the direction of its derivative.
///
/// When the derivative is shorter than 2^-51, about 4.4e-16, as at an end where
/// a control point coincides with the end point, the result is the direction
/// from `p0` to `p2` instead. That is a fallback, not the limit of the
/// tangent. When the chord from `p0` to `p2` is also shorter than about
/// 2^-51, including when they coincide, the result is the zero vector.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e18 in magnitude so that the derivative can be normalized. The result has
/// the accuracy of `normalize_or` in `nibe::math::vector`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_tangent
/// @variant type=vec3f
@must_use public fn quadratic_bezier_tangent_vec3f(curve: QuadraticBezier_vec3f, t: f32) -> vec3f {
    let chord = normalize_or_zero_vec3f(curve.p2 - curve.p0);
    return normalize_or_vec3f(quadratic_bezier_derivative_vec3f(curve, t), chord);
}

/// Returns the unit tangent of `curve` at `t`: the direction of its derivative.
///
/// When the derivative is shorter than 2^-51, about 4.4e-16, as at an end where
/// a control point coincides with the end point, the result is the direction
/// from `p0` to `p3` instead. That is a fallback, not the limit of the
/// tangent. When the chord from `p0` to `p3` is also shorter than about
/// 2^-51, including when they coincide, the result is the zero vector.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e18 in magnitude so that the derivative can be normalized. The result has
/// the accuracy of `normalize_or` in `nibe::math::vector`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_tangent
/// @variant type=vec3f
@must_use public fn cubic_bezier_tangent_vec3f(curve: CubicBezier_vec3f, t: f32) -> vec3f {
    let chord = normalize_or_zero_vec3f(curve.p3 - curve.p0);
    return normalize_or_vec3f(cubic_bezier_derivative_vec3f(curve, t), chord);
}

/// Returns a quick estimate of the length of `curve`: `(2 * chord + polygon) / 3`,
/// where `chord` is the distance from `p0` to `p2` and `polygon` is the length of
/// the path through `p0`, `p1`, and `p2`.
///
/// The estimate is good when the control polygon turns gently. Its error depends
/// on the angle between `p1 - p0` and `p2 - p1`. In a search over control
/// points, including very short legs, the relative error stayed below:
///
/// - 0.2% for angles up to 30°;
/// - 1% for angles up to 60°;
/// - 2% for angles up to 90°;
/// - 4% for angles up to 120°.
///
/// These are measured, not proven, bounds. Sharper turns, where the curve
/// doubles back, can be off by a third. For an
/// accurate length use `quadratic_bezier_arc_length` in `nibe::curve::arc_length`.
///
/// Requires control-point components no larger than about 1e18 in magnitude,
/// so that squared distances stay finite.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_length_estimate
/// @variant type=vec3f
@must_use public fn quadratic_bezier_length_estimate_vec3f(curve: QuadraticBezier_vec3f) -> f32 {
    let chord = distance(curve.p0, curve.p2);
    let polygon = distance(curve.p0, curve.p1) + distance(curve.p1, curve.p2);
    return (2.0 * chord + polygon) / 3.0;
}

/// Returns the unit tangent of `curve` at `t`: the direction of its derivative.
///
/// When the derivative is shorter than 2^-51, about 4.4e-16, as at an end where
/// a control point coincides with the end point, the result is the direction
/// from `p0` to `p2` instead. That is a fallback, not the limit of the
/// tangent. When the chord from `p0` to `p2` is also shorter than about
/// 2^-51, including when they coincide, the result is the zero vector.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e18 in magnitude so that the derivative can be normalized. The result has
/// the accuracy of `normalize_or` in `nibe::math::vector`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_tangent
/// @variant type=vec4f
@must_use public fn quadratic_bezier_tangent_vec4f(curve: QuadraticBezier_vec4f, t: f32) -> vec4f {
    let chord = normalize_or_zero_vec4f(curve.p2 - curve.p0);
    return normalize_or_vec4f(quadratic_bezier_derivative_vec4f(curve, t), chord);
}

/// Returns the unit tangent of `curve` at `t`: the direction of its derivative.
///
/// When the derivative is shorter than 2^-51, about 4.4e-16, as at an end where
/// a control point coincides with the end point, the result is the direction
/// from `p0` to `p3` instead. That is a fallback, not the limit of the
/// tangent. When the chord from `p0` to `p3` is also shorter than about
/// 2^-51, including when they coincide, the result is the zero vector.
///
/// Requires `t` from 0 to 1, and control-point components no larger than about
/// 1e18 in magnitude so that the derivative can be normalized. The result has
/// the accuracy of `normalize_or` in `nibe::math::vector`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_tangent
/// @variant type=vec4f
@must_use public fn cubic_bezier_tangent_vec4f(curve: CubicBezier_vec4f, t: f32) -> vec4f {
    let chord = normalize_or_zero_vec4f(curve.p3 - curve.p0);
    return normalize_or_vec4f(cubic_bezier_derivative_vec4f(curve, t), chord);
}

/// Returns a quick estimate of the length of `curve`: `(2 * chord + polygon) / 3`,
/// where `chord` is the distance from `p0` to `p2` and `polygon` is the length of
/// the path through `p0`, `p1`, and `p2`.
///
/// The estimate is good when the control polygon turns gently. Its error depends
/// on the angle between `p1 - p0` and `p2 - p1`. In a search over control
/// points, including very short legs, the relative error stayed below:
///
/// - 0.2% for angles up to 30°;
/// - 1% for angles up to 60°;
/// - 2% for angles up to 90°;
/// - 4% for angles up to 120°.
///
/// These are measured, not proven, bounds. Sharper turns, where the curve
/// doubles back, can be off by a third. For an
/// accurate length use `quadratic_bezier_arc_length` in `nibe::curve::arc_length`.
///
/// Requires control-point components no larger than about 1e18 in magnitude,
/// so that squared distances stay finite.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_length_estimate
/// @variant type=vec4f
@must_use public fn quadratic_bezier_length_estimate_vec4f(curve: QuadraticBezier_vec4f) -> f32 {
    let chord = distance(curve.p0, curve.p2);
    let polygon = distance(curve.p0, curve.p1) + distance(curve.p1, curve.p2);
    return (2.0 * chord + polygon) / 3.0;
}
