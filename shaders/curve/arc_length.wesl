// Generated from src/shaders/curve/arc_length.wesl.j2. Do not edit.
//! [Arc length](https://en.wikipedia.org/wiki/Arc_length) of Bézier curves by fixed 8-point [Gauss–Legendre quadrature](https://en.wikipedia.org/wiki/Gauss%E2%80%93Legendre_quadrature).
//!
//! Each function integrates the curve's speed, the length of its derivative,
//! from parameter `t0` to `t1`, at eight fixed points, with no loops or
//! branches. The result is accurate for curves whose speed changes smoothly.
//! Speed that varies sharply, near a [cusp](https://en.wikipedia.org/wiki/Cusp_%28singularity%29) or a tight turn, needs more points:
//! split the parameter range and add the lengths of the pieces.
//!
//! To convert [Hermite](https://en.wikipedia.org/wiki/Cubic_Hermite_spline) and [Catmull–Rom](https://en.wikipedia.org/wiki/Cubic_Hermite_spline#Catmull%E2%80%93Rom_spline) segments to cubic Bézier curves, see
//! `nibe::curve::hermite`.

import nibe::curve::bezier::{
    CubicBezier_vec2f,
    CubicBezier_vec3f,
    CubicBezier_vec4f,
    QuadraticBezier_vec2f,
    QuadraticBezier_vec3f,
    QuadraticBezier_vec4f,
    cubic_bezier_derivative_vec2f,
    cubic_bezier_derivative_vec3f,
    cubic_bezier_derivative_vec4f,
    quadratic_bezier_derivative_vec2f,
    quadratic_bezier_derivative_vec3f,
    quadratic_bezier_derivative_vec4f
};

// Gauss–Legendre nodes on [0, 1], in symmetric pairs (x, 1 - x), and their
// weights, which sum to 1.
const node_0 = 0.019855071751231884158;
const node_1 = 0.1016667612931866302;
const node_2 = 0.23723379504183550709;
const node_3 = 0.40828267875217509753;
const weight_0 = 0.050614268145188129576;
const weight_1 = 0.11119051722668723527;
const weight_2 = 0.15685332293894364367;
const weight_3 = 0.18134189168918099148;

/// Returns the length of `curve` from parameter `t0` to `t1`.
///
/// The result is signed: negative when `t1` is less than `t0`.
///
/// Requires `t0` and `t1` from 0 to 1, and control-point components no larger
/// than about 1e18 in magnitude, so that squared speeds stay finite.
///
/// A sampled speed, the length of the derivative at one of the eight points,
/// may count as zero when it is below about 2^-63, about 1.1e-19, because its
/// square can underflow or flush. So very slow or very short pieces of a curve
/// can return 0.
///
/// The quadrature error depends on how sharply the control polygon turns:
/// the largest angle between consecutive legs, such as `p1 - p0` and
/// `p2 - p1`. Over the whole curve, in a search over control points that
/// included very short legs, the relative error stayed below:
///
/// - 0.003% for angles up to 60°;
/// - 0.01% for angles up to 90°;
/// - 0.02% for angles up to 120°;
/// - 3% for sharper turns, where the curve can double back.
///
/// These are measured, not proven, bounds. Shorter parameter ranges are more
/// accurate. When every sampled speed is zero or at least about 2^-63, rounding
/// adds a few ULP of the result.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_arc_length
/// @variant type=vec2f
@must_use
public fn quadratic_bezier_arc_length_vec2f(curve: QuadraticBezier_vec2f, t0: f32, t1: f32) -> f32 {
    let span = t1 - t0;
    let speeds =
        weight_0
        * (length(quadratic_bezier_derivative_vec2f(curve, t0 + span * node_0))
            + length(quadratic_bezier_derivative_vec2f(curve, t1 - span * node_0)))
        + weight_1
        * (length(quadratic_bezier_derivative_vec2f(curve, t0 + span * node_1))
            + length(quadratic_bezier_derivative_vec2f(curve, t1 - span * node_1)))
        + weight_2
        * (length(quadratic_bezier_derivative_vec2f(curve, t0 + span * node_2))
            + length(quadratic_bezier_derivative_vec2f(curve, t1 - span * node_2)))
        + weight_3
        * (length(quadratic_bezier_derivative_vec2f(curve, t0 + span * node_3))
            + length(quadratic_bezier_derivative_vec2f(curve, t1 - span * node_3)));
    return span * speeds;
}

/// Returns the length of `curve` from parameter `t0` to `t1`.
///
/// The result is signed: negative when `t1` is less than `t0`.
///
/// Requires `t0` and `t1` from 0 to 1, and control-point components no larger
/// than about 1e18 in magnitude, so that squared speeds stay finite.
///
/// A sampled speed, the length of the derivative at one of the eight points,
/// may count as zero when it is below about 2^-63, about 1.1e-19, because its
/// square can underflow or flush. So very slow or very short pieces of a curve
/// can return 0.
///
/// The quadrature error depends on how sharply the control polygon turns:
/// the largest angle between consecutive legs, such as `p1 - p0` and
/// `p2 - p1`. Over the whole curve, in a search over control points that
/// included very short legs, the relative error stayed below:
///
/// - 0.005% for angles up to 30°;
/// - 0.05% for angles up to 60°;
/// - 2% for angles up to 90°;
/// - 3% for angles up to 120°;
/// - 5% for sharper turns, where the curve can have a cusp.
///
/// These are measured, not proven, bounds. Shorter parameter ranges are more
/// accurate. When every sampled speed is zero or at least about 2^-63, rounding
/// adds a few ULP of the result.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_arc_length
/// @variant type=vec2f
@must_use
public fn cubic_bezier_arc_length_vec2f(curve: CubicBezier_vec2f, t0: f32, t1: f32) -> f32 {
    let span = t1 - t0;
    let speeds =
        weight_0
        * (length(cubic_bezier_derivative_vec2f(curve, t0 + span * node_0))
            + length(cubic_bezier_derivative_vec2f(curve, t1 - span * node_0)))
        + weight_1
        * (length(cubic_bezier_derivative_vec2f(curve, t0 + span * node_1))
            + length(cubic_bezier_derivative_vec2f(curve, t1 - span * node_1)))
        + weight_2
        * (length(cubic_bezier_derivative_vec2f(curve, t0 + span * node_2))
            + length(cubic_bezier_derivative_vec2f(curve, t1 - span * node_2)))
        + weight_3
        * (length(cubic_bezier_derivative_vec2f(curve, t0 + span * node_3))
            + length(cubic_bezier_derivative_vec2f(curve, t1 - span * node_3)));
    return span * speeds;
}

/// Returns the length of `curve` from parameter `t0` to `t1`.
///
/// The result is signed: negative when `t1` is less than `t0`.
///
/// Requires `t0` and `t1` from 0 to 1, and control-point components no larger
/// than about 1e18 in magnitude, so that squared speeds stay finite.
///
/// A sampled speed, the length of the derivative at one of the eight points,
/// may count as zero when it is below about 2^-63, about 1.1e-19, because its
/// square can underflow or flush. So very slow or very short pieces of a curve
/// can return 0.
///
/// The quadrature error depends on how sharply the control polygon turns:
/// the largest angle between consecutive legs, such as `p1 - p0` and
/// `p2 - p1`. Over the whole curve, in a search over control points that
/// included very short legs, the relative error stayed below:
///
/// - 0.003% for angles up to 60°;
/// - 0.01% for angles up to 90°;
/// - 0.02% for angles up to 120°;
/// - 3% for sharper turns, where the curve can double back.
///
/// These are measured, not proven, bounds. Shorter parameter ranges are more
/// accurate. When every sampled speed is zero or at least about 2^-63, rounding
/// adds a few ULP of the result.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_arc_length
/// @variant type=vec3f
@must_use
public fn quadratic_bezier_arc_length_vec3f(curve: QuadraticBezier_vec3f, t0: f32, t1: f32) -> f32 {
    let span = t1 - t0;
    let speeds =
        weight_0
        * (length(quadratic_bezier_derivative_vec3f(curve, t0 + span * node_0))
            + length(quadratic_bezier_derivative_vec3f(curve, t1 - span * node_0)))
        + weight_1
        * (length(quadratic_bezier_derivative_vec3f(curve, t0 + span * node_1))
            + length(quadratic_bezier_derivative_vec3f(curve, t1 - span * node_1)))
        + weight_2
        * (length(quadratic_bezier_derivative_vec3f(curve, t0 + span * node_2))
            + length(quadratic_bezier_derivative_vec3f(curve, t1 - span * node_2)))
        + weight_3
        * (length(quadratic_bezier_derivative_vec3f(curve, t0 + span * node_3))
            + length(quadratic_bezier_derivative_vec3f(curve, t1 - span * node_3)));
    return span * speeds;
}

/// Returns the length of `curve` from parameter `t0` to `t1`.
///
/// The result is signed: negative when `t1` is less than `t0`.
///
/// Requires `t0` and `t1` from 0 to 1, and control-point components no larger
/// than about 1e18 in magnitude, so that squared speeds stay finite.
///
/// A sampled speed, the length of the derivative at one of the eight points,
/// may count as zero when it is below about 2^-63, about 1.1e-19, because its
/// square can underflow or flush. So very slow or very short pieces of a curve
/// can return 0.
///
/// The quadrature error depends on how sharply the control polygon turns:
/// the largest angle between consecutive legs, such as `p1 - p0` and
/// `p2 - p1`. Over the whole curve, in a search over control points that
/// included very short legs, the relative error stayed below:
///
/// - 0.005% for angles up to 30°;
/// - 0.05% for angles up to 60°;
/// - 2% for angles up to 90°;
/// - 3% for angles up to 120°;
/// - 5% for sharper turns, where the curve can have a cusp.
///
/// These are measured, not proven, bounds. Shorter parameter ranges are more
/// accurate. When every sampled speed is zero or at least about 2^-63, rounding
/// adds a few ULP of the result.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_arc_length
/// @variant type=vec3f
@must_use
public fn cubic_bezier_arc_length_vec3f(curve: CubicBezier_vec3f, t0: f32, t1: f32) -> f32 {
    let span = t1 - t0;
    let speeds =
        weight_0
        * (length(cubic_bezier_derivative_vec3f(curve, t0 + span * node_0))
            + length(cubic_bezier_derivative_vec3f(curve, t1 - span * node_0)))
        + weight_1
        * (length(cubic_bezier_derivative_vec3f(curve, t0 + span * node_1))
            + length(cubic_bezier_derivative_vec3f(curve, t1 - span * node_1)))
        + weight_2
        * (length(cubic_bezier_derivative_vec3f(curve, t0 + span * node_2))
            + length(cubic_bezier_derivative_vec3f(curve, t1 - span * node_2)))
        + weight_3
        * (length(cubic_bezier_derivative_vec3f(curve, t0 + span * node_3))
            + length(cubic_bezier_derivative_vec3f(curve, t1 - span * node_3)));
    return span * speeds;
}

/// Returns the length of `curve` from parameter `t0` to `t1`.
///
/// The result is signed: negative when `t1` is less than `t0`.
///
/// Requires `t0` and `t1` from 0 to 1, and control-point components no larger
/// than about 1e18 in magnitude, so that squared speeds stay finite.
///
/// A sampled speed, the length of the derivative at one of the eight points,
/// may count as zero when it is below about 2^-63, about 1.1e-19, because its
/// square can underflow or flush. So very slow or very short pieces of a curve
/// can return 0.
///
/// The quadrature error depends on how sharply the control polygon turns:
/// the largest angle between consecutive legs, such as `p1 - p0` and
/// `p2 - p1`. Over the whole curve, in a search over control points that
/// included very short legs, the relative error stayed below:
///
/// - 0.003% for angles up to 60°;
/// - 0.01% for angles up to 90°;
/// - 0.02% for angles up to 120°;
/// - 3% for sharper turns, where the curve can double back.
///
/// These are measured, not proven, bounds. Shorter parameter ranges are more
/// accurate. When every sampled speed is zero or at least about 2^-63, rounding
/// adds a few ULP of the result.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family quadratic_bezier_arc_length
/// @variant type=vec4f
@must_use
public fn quadratic_bezier_arc_length_vec4f(curve: QuadraticBezier_vec4f, t0: f32, t1: f32) -> f32 {
    let span = t1 - t0;
    let speeds =
        weight_0
        * (length(quadratic_bezier_derivative_vec4f(curve, t0 + span * node_0))
            + length(quadratic_bezier_derivative_vec4f(curve, t1 - span * node_0)))
        + weight_1
        * (length(quadratic_bezier_derivative_vec4f(curve, t0 + span * node_1))
            + length(quadratic_bezier_derivative_vec4f(curve, t1 - span * node_1)))
        + weight_2
        * (length(quadratic_bezier_derivative_vec4f(curve, t0 + span * node_2))
            + length(quadratic_bezier_derivative_vec4f(curve, t1 - span * node_2)))
        + weight_3
        * (length(quadratic_bezier_derivative_vec4f(curve, t0 + span * node_3))
            + length(quadratic_bezier_derivative_vec4f(curve, t1 - span * node_3)));
    return span * speeds;
}

/// Returns the length of `curve` from parameter `t0` to `t1`.
///
/// The result is signed: negative when `t1` is less than `t0`.
///
/// Requires `t0` and `t1` from 0 to 1, and control-point components no larger
/// than about 1e18 in magnitude, so that squared speeds stay finite.
///
/// A sampled speed, the length of the derivative at one of the eight points,
/// may count as zero when it is below about 2^-63, about 1.1e-19, because its
/// square can underflow or flush. So very slow or very short pieces of a curve
/// can return 0.
///
/// The quadrature error depends on how sharply the control polygon turns:
/// the largest angle between consecutive legs, such as `p1 - p0` and
/// `p2 - p1`. Over the whole curve, in a search over control points that
/// included very short legs, the relative error stayed below:
///
/// - 0.005% for angles up to 30°;
/// - 0.05% for angles up to 60°;
/// - 2% for angles up to 90°;
/// - 3% for angles up to 120°;
/// - 5% for sharper turns, where the curve can have a cusp.
///
/// These are measured, not proven, bounds. Shorter parameter ranges are more
/// accurate. When every sampled speed is zero or at least about 2^-63, rounding
/// adds a few ULP of the result.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_bezier_arc_length
/// @variant type=vec4f
@must_use
public fn cubic_bezier_arc_length_vec4f(curve: CubicBezier_vec4f, t0: f32, t1: f32) -> f32 {
    let span = t1 - t0;
    let speeds =
        weight_0
        * (length(cubic_bezier_derivative_vec4f(curve, t0 + span * node_0))
            + length(cubic_bezier_derivative_vec4f(curve, t1 - span * node_0)))
        + weight_1
        * (length(cubic_bezier_derivative_vec4f(curve, t0 + span * node_1))
            + length(cubic_bezier_derivative_vec4f(curve, t1 - span * node_1)))
        + weight_2
        * (length(cubic_bezier_derivative_vec4f(curve, t0 + span * node_2))
            + length(cubic_bezier_derivative_vec4f(curve, t1 - span * node_2)))
        + weight_3
        * (length(cubic_bezier_derivative_vec4f(curve, t0 + span * node_3))
            + length(cubic_bezier_derivative_vec4f(curve, t1 - span * node_3)));
    return span * speeds;
}
