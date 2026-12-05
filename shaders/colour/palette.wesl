// Generated from src/shaders/colour/palette.wesl.j2. Do not edit.
//! Generate smoothly cycling RGB colours from a position or time value.

import nibe_gpu::math::consts::below_pi_f32;

/// Returns an RGB colour at position `t` in Inigo Quilez's cosine palette,
/// which smoothly varies each colour channel using:
///
/// ```math
/// a + b \cos\left(2\pi (c t + d)\right)
/// ```
///
/// Use `t` as a position or time value. The components of each vector control
/// red, green, and blue separately:
///
/// - `a` sets the centre value of each channel.
/// - `b` sets how far each channel swings from its centre. The endpoints are
///   `a - b` and `a + b`; a negative `b` reverses the swing.
/// - `c` sets the number of cycles per unit of `t`. Whole numbers make the
///   palette repeat exactly over `t` in [0, 1], up to rounding.
/// - `d` shifts each channel's starting point, measured in cycles. With
///   `d = 0`, the colour at `t = 0` is `a + b`.
///
/// Choose `a` and `b` in the RGB colour space you want to use. The function
/// does no colour-space conversion: parameters chosen for linear RGB produce
/// linear RGB, while parameters chosen for encoded sRGB produce encoded sRGB.
///
/// Each channel is within about $`|b| \cdot 2^{-11}`$ of the exact palette for
/// the rounded phase `c * t + d`, plus rounding error. This bound accounts
/// for the error WGSL permits in `cos`. The phase is the cycle position
/// `c * t + d`; adding whole cycles to its rounded value does not change the
/// colour, regardless of the phase magnitude.
///
/// Large phase values make smooth changes harder to represent. About
/// $`23 - \log_2(|c t + d|)`$ bits of a cycle remain in the phase. At a
/// magnitude of $`2^{23}`$ or more, the rounded phase contains
/// only whole cycles, so the result is `a + b` within the error bound above.
/// Keep the phase small for smooth changes: for example, pass `fract(t)`
/// when each component of `c` is a whole number.
///
/// @family cosine_palette
/// @variant type=vec3f
@must_use public fn cosine_palette_vec3f(t: f32, a: vec3f, b: vec3f, c: vec3f, d: vec3f) -> vec3f {
    // Wrap each phase to one cycle, then shift it by half a turn to put
    // the cosine argument in [-π, π], where WGSL bounds its error.
    // Subtract the cosine term to undo the sign change from that shift.
    let half_turns = 2.0 * fract(c * t + d) - 1.0;
    return a - b * cos(below_pi_f32 * half_turns);
}
