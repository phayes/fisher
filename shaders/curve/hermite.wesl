// Generated from src/shaders/curve/hermite.wesl.j2. Do not edit.
//! [Cubic Hermite](https://en.wikipedia.org/wiki/Cubic_Hermite_spline) and uniform [Catmull–Rom](https://en.wikipedia.org/wiki/Cubic_Hermite_spline#Catmull%E2%80%93Rom_spline) curve segments, and their conversion
//! to cubic Bézier curves.
//!
//! A Hermite segment runs from `p0` at `t` = 0 to `p1` at `t` = 1, leaving `p0`
//! with velocity `m0` and arriving at `p1` with velocity `m1` (derivatives with
//! respect to `t`). Segments that share an end point and its velocity join
//! smoothly.
//!
//! A uniform Catmull–Rom segment runs from `p1` to `p2` through four
//! consecutive points of a sequence. It is the Hermite segment whose velocities
//! are `(p2 - p0) / 2` and `(p3 - p1) / 2`, so a chain of segments over a
//! sequence passes through every interior point with a continuous velocity.
//!
//! Functions take `f32` or 2D, 3D, or 4D vectors.
//!
//! ```wesl
//! import nibe::curve::hermite::cubic_hermite_point_vec3f;
//!
//! // The position at `time` between two keyframes: `p0` with velocity `v0` at
//! // time `t0`, and `p1` with velocity `v1` at time `t1`. Velocities are per
//! // second, so they are scaled to the segment's parameter, which runs from 0
//! // to 1 over `t1 - t0` seconds.
//! fn animate(p0: vec3f, v0: vec3f, t0: f32, p1: vec3f, v1: vec3f, t1: f32, time: f32) -> vec3f {
//!     let span = t1 - t0;
//!     return cubic_hermite_point_vec3f(p0, v0 * span, p1, v1 * span, (time - t0) / span);
//! }
//! ```

import nibe::curve::bezier::{
    CubicBezier_f32,
    CubicBezier_vec2f,
    CubicBezier_vec3f,
    CubicBezier_vec4f
};

/// Returns the point at `t` of the Hermite segment from `p0` with velocity
/// `m0` to `p1` with velocity `m1`.
///
/// For normal components, the result at `t` = 0 is `p0` and at `t` = 1 is
/// `p1`, so segments that share an end point join without a gap.
///
/// Requires `t` from 0 to 1, and point and velocity components no larger than
/// about 1e37 in magnitude. Outside [0, 1] the polynomial is extrapolated, with
/// no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_hermite_point
/// @variant type=f32
@must_use public fn cubic_hermite_point_f32(p0: f32, m0: f32, p1: f32, m1: f32, t: f32) -> f32 {
    // Hermite basis functions.
    let tt = t * t;
    let ttt = tt * t;
    let h00 = 2.0 * ttt - 3.0 * tt + 1.0;
    let h10 = ttt - 2.0 * tt + t;
    let h01 = 3.0 * tt - 2.0 * ttt;
    let h11 = ttt - tt;
    return p0 * h00 + m0 * h10 + p1 * h01 + m1 * h11;
}

/// Returns the derivative with respect to `t`, the velocity, at `t` of the
/// Hermite segment from `p0` with velocity `m0` to `p1` with velocity `m1`.
///
/// It is `m0` at `t` = 0 and `m1` at `t` = 1.
///
/// Requires `t` from 0 to 1, and point and velocity components no larger than
/// about 1e37 in magnitude. Outside [0, 1] the polynomial is extrapolated, with
/// no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_hermite_derivative
/// @variant type=f32
@must_use
public fn cubic_hermite_derivative_f32(p0: f32, m0: f32, p1: f32, m1: f32, t: f32) -> f32 {
    // Derivatives of the Hermite basis functions.
    let tt = t * t;
    let d00 = 6.0 * tt - 6.0 * t;
    let d10 = 3.0 * tt - 4.0 * t + 1.0;
    let d11 = 3.0 * tt - 2.0 * t;
    return (p0 - p1) * d00 + m0 * d10 + m1 * d11;
}

/// Returns the cubic Bézier curve that traces the same segment as the Hermite
/// segment from `p0` with velocity `m0` to `p1` with velocity `m1`:
/// control points `p0`, `p0 + m0 / 3`, `p1 - m1 / 3`, and `p1`.
///
/// Use it to apply the Bézier functions, such as arc length or splitting, to a
/// Hermite segment.
///
/// Requires point and velocity components no larger than about 1e37 in
/// magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_hermite_to_bezier
/// @variant type=f32
@must_use
public fn cubic_hermite_to_bezier_f32(p0: f32, m0: f32, p1: f32, m1: f32) -> CubicBezier_f32 {
    return CubicBezier_f32(p0, p0 + m0 / 3.0, p1 - m1 / 3.0, p1);
}

/// Returns the point at `t` of the uniform Catmull–Rom segment from `p1` to
/// `p2`, with neighbours `p0` before and `p3` after.
///
/// For normal components, the result at `t` = 0 is `p1` and at `t` = 1 is
/// `p2`. The velocity there is `(p2 - p0) / 2` and `(p3 - p1) / 2`.
///
/// Requires `t` from 0 to 1, and point components no larger than about 1e37 in
/// magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family catmull_rom_point
/// @variant type=f32
@must_use public fn catmull_rom_point_f32(p0: f32, p1: f32, p2: f32, p3: f32, t: f32) -> f32 {
    return cubic_hermite_point_f32(p1, 0.5 * (p2 - p0), p2, 0.5 * (p3 - p1), t);
}

/// Returns the derivative with respect to `t`, the velocity, at `t` of the
/// uniform Catmull–Rom segment from `p1` to `p2`, with neighbours `p0` before
/// and `p3` after.
///
/// It is `(p2 - p0) / 2` at `t` = 0 and `(p3 - p1) / 2` at `t` = 1.
///
/// Requires `t` from 0 to 1, and point components no larger than about 1e37 in
/// magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family catmull_rom_derivative
/// @variant type=f32
@must_use public fn catmull_rom_derivative_f32(p0: f32, p1: f32, p2: f32, p3: f32, t: f32) -> f32 {
    return cubic_hermite_derivative_f32(p1, 0.5 * (p2 - p0), p2, 0.5 * (p3 - p1), t);
}

/// Returns the cubic Bézier curve that traces the same segment as the uniform
/// Catmull–Rom segment from `p1` to `p2`, with neighbours `p0` and `p3`:
/// control points `p1`, `p1 + (p2 - p0) / 6`, `p2 - (p3 - p1) / 6`, and `p2`.
///
/// Requires point components no larger than about 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family catmull_rom_to_bezier
/// @variant type=f32
@must_use
public fn catmull_rom_to_bezier_f32(p0: f32, p1: f32, p2: f32, p3: f32) -> CubicBezier_f32 {
    return CubicBezier_f32(p1, p1 + (p2 - p0) / 6.0, p2 - (p3 - p1) / 6.0, p2);
}

/// Returns the point at `t` of the Hermite segment from `p0` with velocity
/// `m0` to `p1` with velocity `m1`.
///
/// For normal components, the result at `t` = 0 is `p0` and at `t` = 1 is
/// `p1`, so segments that share an end point join without a gap.
///
/// Requires `t` from 0 to 1, and point and velocity components no larger than
/// about 1e37 in magnitude. Outside [0, 1] the polynomial is extrapolated, with
/// no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_hermite_point
/// @variant type=vec2f
@must_use
public fn cubic_hermite_point_vec2f(p0: vec2f, m0: vec2f, p1: vec2f, m1: vec2f, t: f32) -> vec2f {
    // Hermite basis functions.
    let tt = t * t;
    let ttt = tt * t;
    let h00 = 2.0 * ttt - 3.0 * tt + 1.0;
    let h10 = ttt - 2.0 * tt + t;
    let h01 = 3.0 * tt - 2.0 * ttt;
    let h11 = ttt - tt;
    return p0 * h00 + m0 * h10 + p1 * h01 + m1 * h11;
}

/// Returns the derivative with respect to `t`, the velocity, at `t` of the
/// Hermite segment from `p0` with velocity `m0` to `p1` with velocity `m1`.
///
/// It is `m0` at `t` = 0 and `m1` at `t` = 1.
///
/// Requires `t` from 0 to 1, and point and velocity components no larger than
/// about 1e37 in magnitude. Outside [0, 1] the polynomial is extrapolated, with
/// no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_hermite_derivative
/// @variant type=vec2f
@must_use
public fn cubic_hermite_derivative_vec2f(
    p0: vec2f,
    m0: vec2f,
    p1: vec2f,
    m1: vec2f,
    t: f32,
) -> vec2f {
    // Derivatives of the Hermite basis functions.
    let tt = t * t;
    let d00 = 6.0 * tt - 6.0 * t;
    let d10 = 3.0 * tt - 4.0 * t + 1.0;
    let d11 = 3.0 * tt - 2.0 * t;
    return (p0 - p1) * d00 + m0 * d10 + m1 * d11;
}

/// Returns the cubic Bézier curve that traces the same segment as the Hermite
/// segment from `p0` with velocity `m0` to `p1` with velocity `m1`:
/// control points `p0`, `p0 + m0 / 3`, `p1 - m1 / 3`, and `p1`.
///
/// Use it to apply the Bézier functions, such as arc length or splitting, to a
/// Hermite segment.
///
/// Requires point and velocity components no larger than about 1e37 in
/// magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_hermite_to_bezier
/// @variant type=vec2f
@must_use
public fn cubic_hermite_to_bezier_vec2f(
    p0: vec2f,
    m0: vec2f,
    p1: vec2f,
    m1: vec2f,
) -> CubicBezier_vec2f {
    return CubicBezier_vec2f(p0, p0 + m0 / 3.0, p1 - m1 / 3.0, p1);
}

/// Returns the point at `t` of the uniform Catmull–Rom segment from `p1` to
/// `p2`, with neighbours `p0` before and `p3` after.
///
/// For normal components, the result at `t` = 0 is `p1` and at `t` = 1 is
/// `p2`. The velocity there is `(p2 - p0) / 2` and `(p3 - p1) / 2`.
///
/// Requires `t` from 0 to 1, and point components no larger than about 1e37 in
/// magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family catmull_rom_point
/// @variant type=vec2f
@must_use
public fn catmull_rom_point_vec2f(p0: vec2f, p1: vec2f, p2: vec2f, p3: vec2f, t: f32) -> vec2f {
    return cubic_hermite_point_vec2f(p1, 0.5 * (p2 - p0), p2, 0.5 * (p3 - p1), t);
}

/// Returns the derivative with respect to `t`, the velocity, at `t` of the
/// uniform Catmull–Rom segment from `p1` to `p2`, with neighbours `p0` before
/// and `p3` after.
///
/// It is `(p2 - p0) / 2` at `t` = 0 and `(p3 - p1) / 2` at `t` = 1.
///
/// Requires `t` from 0 to 1, and point components no larger than about 1e37 in
/// magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family catmull_rom_derivative
/// @variant type=vec2f
@must_use
public fn catmull_rom_derivative_vec2f(
    p0: vec2f,
    p1: vec2f,
    p2: vec2f,
    p3: vec2f,
    t: f32,
) -> vec2f {
    return cubic_hermite_derivative_vec2f(p1, 0.5 * (p2 - p0), p2, 0.5 * (p3 - p1), t);
}

/// Returns the cubic Bézier curve that traces the same segment as the uniform
/// Catmull–Rom segment from `p1` to `p2`, with neighbours `p0` and `p3`:
/// control points `p1`, `p1 + (p2 - p0) / 6`, `p2 - (p3 - p1) / 6`, and `p2`.
///
/// Requires point components no larger than about 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family catmull_rom_to_bezier
/// @variant type=vec2f
@must_use
public fn catmull_rom_to_bezier_vec2f(
    p0: vec2f,
    p1: vec2f,
    p2: vec2f,
    p3: vec2f,
) -> CubicBezier_vec2f {
    return CubicBezier_vec2f(p1, p1 + (p2 - p0) / 6.0, p2 - (p3 - p1) / 6.0, p2);
}

/// Returns the point at `t` of the Hermite segment from `p0` with velocity
/// `m0` to `p1` with velocity `m1`.
///
/// For normal components, the result at `t` = 0 is `p0` and at `t` = 1 is
/// `p1`, so segments that share an end point join without a gap.
///
/// Requires `t` from 0 to 1, and point and velocity components no larger than
/// about 1e37 in magnitude. Outside [0, 1] the polynomial is extrapolated, with
/// no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_hermite_point
/// @variant type=vec3f
@must_use
public fn cubic_hermite_point_vec3f(p0: vec3f, m0: vec3f, p1: vec3f, m1: vec3f, t: f32) -> vec3f {
    // Hermite basis functions.
    let tt = t * t;
    let ttt = tt * t;
    let h00 = 2.0 * ttt - 3.0 * tt + 1.0;
    let h10 = ttt - 2.0 * tt + t;
    let h01 = 3.0 * tt - 2.0 * ttt;
    let h11 = ttt - tt;
    return p0 * h00 + m0 * h10 + p1 * h01 + m1 * h11;
}

/// Returns the derivative with respect to `t`, the velocity, at `t` of the
/// Hermite segment from `p0` with velocity `m0` to `p1` with velocity `m1`.
///
/// It is `m0` at `t` = 0 and `m1` at `t` = 1.
///
/// Requires `t` from 0 to 1, and point and velocity components no larger than
/// about 1e37 in magnitude. Outside [0, 1] the polynomial is extrapolated, with
/// no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_hermite_derivative
/// @variant type=vec3f
@must_use
public fn cubic_hermite_derivative_vec3f(
    p0: vec3f,
    m0: vec3f,
    p1: vec3f,
    m1: vec3f,
    t: f32,
) -> vec3f {
    // Derivatives of the Hermite basis functions.
    let tt = t * t;
    let d00 = 6.0 * tt - 6.0 * t;
    let d10 = 3.0 * tt - 4.0 * t + 1.0;
    let d11 = 3.0 * tt - 2.0 * t;
    return (p0 - p1) * d00 + m0 * d10 + m1 * d11;
}

/// Returns the cubic Bézier curve that traces the same segment as the Hermite
/// segment from `p0` with velocity `m0` to `p1` with velocity `m1`:
/// control points `p0`, `p0 + m0 / 3`, `p1 - m1 / 3`, and `p1`.
///
/// Use it to apply the Bézier functions, such as arc length or splitting, to a
/// Hermite segment.
///
/// Requires point and velocity components no larger than about 1e37 in
/// magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_hermite_to_bezier
/// @variant type=vec3f
@must_use
public fn cubic_hermite_to_bezier_vec3f(
    p0: vec3f,
    m0: vec3f,
    p1: vec3f,
    m1: vec3f,
) -> CubicBezier_vec3f {
    return CubicBezier_vec3f(p0, p0 + m0 / 3.0, p1 - m1 / 3.0, p1);
}

/// Returns the point at `t` of the uniform Catmull–Rom segment from `p1` to
/// `p2`, with neighbours `p0` before and `p3` after.
///
/// For normal components, the result at `t` = 0 is `p1` and at `t` = 1 is
/// `p2`. The velocity there is `(p2 - p0) / 2` and `(p3 - p1) / 2`.
///
/// Requires `t` from 0 to 1, and point components no larger than about 1e37 in
/// magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family catmull_rom_point
/// @variant type=vec3f
@must_use
public fn catmull_rom_point_vec3f(p0: vec3f, p1: vec3f, p2: vec3f, p3: vec3f, t: f32) -> vec3f {
    return cubic_hermite_point_vec3f(p1, 0.5 * (p2 - p0), p2, 0.5 * (p3 - p1), t);
}

/// Returns the derivative with respect to `t`, the velocity, at `t` of the
/// uniform Catmull–Rom segment from `p1` to `p2`, with neighbours `p0` before
/// and `p3` after.
///
/// It is `(p2 - p0) / 2` at `t` = 0 and `(p3 - p1) / 2` at `t` = 1.
///
/// Requires `t` from 0 to 1, and point components no larger than about 1e37 in
/// magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family catmull_rom_derivative
/// @variant type=vec3f
@must_use
public fn catmull_rom_derivative_vec3f(
    p0: vec3f,
    p1: vec3f,
    p2: vec3f,
    p3: vec3f,
    t: f32,
) -> vec3f {
    return cubic_hermite_derivative_vec3f(p1, 0.5 * (p2 - p0), p2, 0.5 * (p3 - p1), t);
}

/// Returns the cubic Bézier curve that traces the same segment as the uniform
/// Catmull–Rom segment from `p1` to `p2`, with neighbours `p0` and `p3`:
/// control points `p1`, `p1 + (p2 - p0) / 6`, `p2 - (p3 - p1) / 6`, and `p2`.
///
/// Requires point components no larger than about 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family catmull_rom_to_bezier
/// @variant type=vec3f
@must_use
public fn catmull_rom_to_bezier_vec3f(
    p0: vec3f,
    p1: vec3f,
    p2: vec3f,
    p3: vec3f,
) -> CubicBezier_vec3f {
    return CubicBezier_vec3f(p1, p1 + (p2 - p0) / 6.0, p2 - (p3 - p1) / 6.0, p2);
}

/// Returns the point at `t` of the Hermite segment from `p0` with velocity
/// `m0` to `p1` with velocity `m1`.
///
/// For normal components, the result at `t` = 0 is `p0` and at `t` = 1 is
/// `p1`, so segments that share an end point join without a gap.
///
/// Requires `t` from 0 to 1, and point and velocity components no larger than
/// about 1e37 in magnitude. Outside [0, 1] the polynomial is extrapolated, with
/// no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_hermite_point
/// @variant type=vec4f
@must_use
public fn cubic_hermite_point_vec4f(p0: vec4f, m0: vec4f, p1: vec4f, m1: vec4f, t: f32) -> vec4f {
    // Hermite basis functions.
    let tt = t * t;
    let ttt = tt * t;
    let h00 = 2.0 * ttt - 3.0 * tt + 1.0;
    let h10 = ttt - 2.0 * tt + t;
    let h01 = 3.0 * tt - 2.0 * ttt;
    let h11 = ttt - tt;
    return p0 * h00 + m0 * h10 + p1 * h01 + m1 * h11;
}

/// Returns the derivative with respect to `t`, the velocity, at `t` of the
/// Hermite segment from `p0` with velocity `m0` to `p1` with velocity `m1`.
///
/// It is `m0` at `t` = 0 and `m1` at `t` = 1.
///
/// Requires `t` from 0 to 1, and point and velocity components no larger than
/// about 1e37 in magnitude. Outside [0, 1] the polynomial is extrapolated, with
/// no accuracy bound.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_hermite_derivative
/// @variant type=vec4f
@must_use
public fn cubic_hermite_derivative_vec4f(
    p0: vec4f,
    m0: vec4f,
    p1: vec4f,
    m1: vec4f,
    t: f32,
) -> vec4f {
    // Derivatives of the Hermite basis functions.
    let tt = t * t;
    let d00 = 6.0 * tt - 6.0 * t;
    let d10 = 3.0 * tt - 4.0 * t + 1.0;
    let d11 = 3.0 * tt - 2.0 * t;
    return (p0 - p1) * d00 + m0 * d10 + m1 * d11;
}

/// Returns the cubic Bézier curve that traces the same segment as the Hermite
/// segment from `p0` with velocity `m0` to `p1` with velocity `m1`:
/// control points `p0`, `p0 + m0 / 3`, `p1 - m1 / 3`, and `p1`.
///
/// Use it to apply the Bézier functions, such as arc length or splitting, to a
/// Hermite segment.
///
/// Requires point and velocity components no larger than about 1e37 in
/// magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cubic_hermite_to_bezier
/// @variant type=vec4f
@must_use
public fn cubic_hermite_to_bezier_vec4f(
    p0: vec4f,
    m0: vec4f,
    p1: vec4f,
    m1: vec4f,
) -> CubicBezier_vec4f {
    return CubicBezier_vec4f(p0, p0 + m0 / 3.0, p1 - m1 / 3.0, p1);
}

/// Returns the point at `t` of the uniform Catmull–Rom segment from `p1` to
/// `p2`, with neighbours `p0` before and `p3` after.
///
/// For normal components, the result at `t` = 0 is `p1` and at `t` = 1 is
/// `p2`. The velocity there is `(p2 - p0) / 2` and `(p3 - p1) / 2`.
///
/// Requires `t` from 0 to 1, and point components no larger than about 1e37 in
/// magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family catmull_rom_point
/// @variant type=vec4f
@must_use
public fn catmull_rom_point_vec4f(p0: vec4f, p1: vec4f, p2: vec4f, p3: vec4f, t: f32) -> vec4f {
    return cubic_hermite_point_vec4f(p1, 0.5 * (p2 - p0), p2, 0.5 * (p3 - p1), t);
}

/// Returns the derivative with respect to `t`, the velocity, at `t` of the
/// uniform Catmull–Rom segment from `p1` to `p2`, with neighbours `p0` before
/// and `p3` after.
///
/// It is `(p2 - p0) / 2` at `t` = 0 and `(p3 - p1) / 2` at `t` = 1.
///
/// Requires `t` from 0 to 1, and point components no larger than about 1e37 in
/// magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family catmull_rom_derivative
/// @variant type=vec4f
@must_use
public fn catmull_rom_derivative_vec4f(
    p0: vec4f,
    p1: vec4f,
    p2: vec4f,
    p3: vec4f,
    t: f32,
) -> vec4f {
    return cubic_hermite_derivative_vec4f(p1, 0.5 * (p2 - p0), p2, 0.5 * (p3 - p1), t);
}

/// Returns the cubic Bézier curve that traces the same segment as the uniform
/// Catmull–Rom segment from `p1` to `p2`, with neighbours `p0` and `p3`:
/// control points `p1`, `p1 + (p2 - p0) / 6`, `p2 - (p3 - p1) / 6`, and `p2`.
///
/// Requires point components no larger than about 1e37 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family catmull_rom_to_bezier
/// @variant type=vec4f
@must_use
public fn catmull_rom_to_bezier_vec4f(
    p0: vec4f,
    p1: vec4f,
    p2: vec4f,
    p3: vec4f,
) -> CubicBezier_vec4f {
    return CubicBezier_vec4f(p1, p1 + (p2 - p0) / 6.0, p2 - (p3 - p1) / 6.0, p2);
}
