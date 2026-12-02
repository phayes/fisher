// Generated from src/shaders/curve/frame.wesl.j2. Do not edit.
//! Rotation-minimizing frames along a sampled 3D curve.
//!
//! A rotation-minimizing frame follows a curve without twisting about its
//! tangent, unlike the [Frenet frame](https://en.wikipedia.org/wiki/Frenet%E2%80%93Serret_formulas), which flips at [inflections](https://en.wikipedia.org/wiki/Inflection_point) and is undefined
//! on straight parts. Use it to orient tubes, ribbons, branches, and cameras
//! along a path. Start with any unit reference vector perpendicular to the first
//! tangent, then step it from sample to sample.
//!
//! ```wesl
//! import nibe::curve::bezier::{CubicBezier_vec3f, cubic_bezier_point_vec3f, cubic_bezier_tangent_vec3f};
//! import nibe::curve::frame::rotation_minimizing_step;
//! import nibe::trans::frame::orthonormal_basis;
//!
//! // The reference vector after `steps` equal steps along `curve`, starting from
//! // an arbitrary perpendicular at `t` = 0.
//! fn reference_at_end(curve: CubicBezier_vec3f, steps: u32) -> vec3f {
//!     var point = curve.p0;
//!     var tangent = cubic_bezier_tangent_vec3f(curve, 0.0);
//!     var reference = orthonormal_basis(tangent)[0];
//!     for (var i = 1u; i <= steps; i++) {
//!         let t = f32(i) / f32(steps);
//!         let next_point = cubic_bezier_point_vec3f(curve, t);
//!         let next_tangent = cubic_bezier_tangent_vec3f(curve, t);
//!         reference = rotation_minimizing_step(point, tangent, reference, next_point, next_tangent);
//!         point = next_point;
//!         tangent = next_tangent;
//!     }
//!     return reference;
//! }
//! ```

import nibe::trans::frame::frame_from_tangent;

// Squared chord lengths below 2^-102 give no direction to reflect in.
const min_chord_squared = 1.9721522630525295e-31;

// When the reflected tangent is within 2^-10 of the next tangent, rounding
// would dominate the second reflection's direction.
const min_tangent_gap_squared = 9.5367431640625e-7;

/// Returns the reference vector at `x1` of a rotation-minimizing frame, given
/// the frame at the previous sample `x0`: its unit tangent `t0` and unit
/// reference `r0`, perpendicular to `t0`. `t1` is the unit tangent at `x1`.
///
/// The result is a unit vector perpendicular to `t1`. Complete the frame with
/// `cross(t1, result)`, or with `frame_from_tangent(t1, result)` from
/// `nibe::trans::frame`.
///
/// Uses the double reflection method of Wang, Jüttler, Zheng, and Liu,
/// "Computation of Rotation Minimizing Frames" (ACM TOG, 2008): reflect the
/// frame across the plane halfway between the samples, then across the plane
/// that takes the reflected tangent to `t1`. The frame then turns about the
/// tangent no more than the curve requires. The result approximates the exact
/// rotation-minimizing frame more closely the smaller the steps; the tangent
/// should turn only a little between samples.
///
/// Falls back to the part of `r0` perpendicular to `t1`, normalized:
///
/// - when `x1` is within 2^-51, about 4.4e-16, of `x0`;
/// - when the first reflection takes `t0` to within 2^-10 of `t1`. This happens
///   only when both tangents are nearly perpendicular to the chord `x1 - x0`,
///   which means the curve is sampled too coarsely.
///
/// The final step uses `frame_from_tangent` from `nibe::trans::frame`, with
/// its fallback: if the reflected or projected reference is within about
/// 0.056° of `t1` or `-t1` (an angle whose sine is below 2^-10), the result is
/// the first column of `orthonormal_basis(t1)` instead. For example, a fallback
/// step with `t1 = (0, 1, 2^-12)` and `r0 = (0, 1, 0)` returns `(1, 0, 0)`.
///
/// The result is made perpendicular to `t1` again at every step, so rounding
/// does not accumulate into a frame that is no longer orthonormal.
///
/// Requires unit-length `t0`, `t1`, and `r0`, accurate to a few ULP, `r0`
/// perpendicular to `t0` to a few ULP, and point components no larger than about
/// 1e18 in magnitude, so that the squared chord length stays finite.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. Near either fallback threshold, this can decide which
/// result is returned. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use
public fn rotation_minimizing_step(x0: vec3f, t0: vec3f, r0: vec3f, x1: vec3f, t1: vec3f) -> vec3f {
    // Reflect the frame across the plane halfway between the two samples.
    let chord = x1 - x0;
    let chord_squared = dot(chord, chord);
    let usable_chord = chord_squared >= min_chord_squared;
    let scale_1 = 2.0 / select(1.0, chord_squared, usable_chord);
    let reflected_reference = r0 - (scale_1 * dot(chord, r0)) * chord;
    let reflected_tangent = t0 - (scale_1 * dot(chord, t0)) * chord;

    // Reflect again across the plane that takes the reflected tangent to `t1`.
    let gap = t1 - reflected_tangent;
    let gap_squared = dot(gap, gap);
    let usable_gap = gap_squared >= min_tangent_gap_squared;
    let scale_2 = 2.0 / select(1.0, gap_squared, usable_gap);
    let stepped = reflected_reference - (scale_2 * dot(gap, reflected_reference)) * gap;

    // Use the projection of `r0` in the degenerate cases, then make the result
    // exactly perpendicular to `t1` and unit length.
    let reference = select(r0, stepped, usable_chord && usable_gap);
    return frame_from_tangent(t1, reference)[1];
}
