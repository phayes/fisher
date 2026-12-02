// Generated from src/shaders/noise/simplex.wesl.j2. Do not edit.
//! Simplex noise in 2D, 3D and 4D, with analytic gradients.
//!
//! [Simplex noise](https://en.wikipedia.org/wiki/Simplex_noise) gives smoothly varying [pseudo-random](https://en.wikipedia.org/wiki/Pseudorandom_number_generator) values, roughly from `-1`
//! to `1`, with features about one lattice cell across. It samples a lattice of
//! triangles (2D), [tetrahedra](https://en.wikipedia.org/wiki/Tetrahedron) (3D) or their 4D counterparts instead of squares
//! or cubes, so it shows fewer axis-aligned artefacts than
//! `nibe::noise::gradient`, and each sample blends only 3, 4 or 5 lattice
//! points. 4D noise suits 3D noise that changes smoothly over time.
//!
//! - `simplex_noise` returns the noise at a position for `seed`.
//! - `simplex_noise_grad` also returns the [gradient](https://en.wikipedia.org/wiki/Gradient).
//!
//! Different seeds give unrelated noise, and the noise doesn't repeat.
//!
//! ```wesl
//! import nibe::noise::simplex::simplex_noise_vec3f;
//!
//! // Returns a wind gust strength from about 0 to 1 at `position`, in metres,
//! // and time `t`, in seconds: gusts about 20 metres across that change over
//! // about 5 seconds.
//! fn gust(position: vec2f, t: f32, seed: u32) -> f32 {
//!     return 0.5 + 0.5 * simplex_noise_vec3f(vec3f(position / 20.0, t / 5.0), seed);
//! }
//! ```
//!
//! The same position and seed give the same result on every device, up to
//! `f32` rounding.

// Provenance: the lattice geometry follows the simplex noise of webgl-noise,
// https://github.com/stegu/webgl-noise at commit
// 22434e04d7753f7e949e8d724ab3da2864c17a0f (`src/noise2D.glsl`,
// `src/noise3D.glsl`, `src/noise3Dgrad.glsl` and `src/noise4D.glsl`, by Ian
// McEwan, Ashima Arts, maintained by Stefan Gustavson): the skew and unskew
// factors, the choice and order of corners (in 4D, by ranking the components
// of the offset from the first corner), and the radial falloff. Its licence
// notice reads:
//
//   Copyright (C) 2011 by Ashima Arts (Simplex noise)
//   Copyright (C) 2011-2016 by Stefan Gustavson (Classic noise and others)
//
//   Permission is hereby granted, free of charge, to any person obtaining a copy
//   of this software and associated documentation files (the "Software"), to deal
//   in the Software without restriction, including without limitation the rights
//   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
//   copies of the Software, and to permit persons to whom the Software is
//   furnished to do so, subject to the following conditions:
//
//   The above copyright notice and this permission notice shall be included in
//   all copies or substantial portions of the Software.
//
//   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
//   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
//   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
//   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
//   THE SOFTWARE.
//
// Differences from webgl-noise:
// - Corner gradients come from `hash_cell` of each corner's integer lattice
//   cell and a seed, through the lattice gradients shared with
//   `nibe::noise::gradient`, instead of the `mod289` permutation polynomial
//   and its 41-point and 7x7 gradient grids. The noise therefore takes a seed
//   and doesn't repeat every 289 cells. In 4D the gradient is one of the 32
//   directions `(0, +-1, +-1, +-1)` and their permutations, scaled to unit
//   length, number `k = hash_cell_vec4i(cell, seed).x & 31`: bits 3 and 4 of `k`
//   pick the zero axis (x, y, z, then w), and bits 0 to 2 negate the remaining
//   components in order.
// - 4D ties: each pair of components `i < j` of the offset is compared with
//   `x0[i] >= x0[j]`, so equal components rank lower axes first and every tie
//   picks a valid corner.
// - 3D ties: upstream orders the corners with `step(x0.yzx, x0.xyz)`, which
//   picks `(0, 0, 0)` as the second corner where all three components of `x0`
//   are equal, duplicating the first corner. Its noise is then discontinuous at
//   every lattice point and along each cell's main diagonal. Here the third
//   comparison is strict (`x0.z > x0.x`), so every tie picks a valid corner.
// - Every kernel uses a squared radius of 0.5. The nearest lattice point
//   outside a sample's simplex is at squared distance 0.5 or more (exactly 0.5
//   at the closest point of a face, in 2D, 3D and, by numerical minimization
//   over the simplex, 4D), so those points contribute nothing and the noise is
//   continuous across simplex faces. Upstream 2D uses 0.5 too; older revisions
//   of `noise3D.glsl` used 0.6.
// - The output scales, 99.2 in 2D, 107.6 in 3D and 108.5 in 4D, are derived for
//   these gradients and kernels. Each corner contributes `t^4 (g . d)` with
//   `t = max(0.5 - |d|^2, 0)` and unit `g`, so the sum is at most
//   `S = max over positions of the sum of t^4 |d|`. Maximizing that numerically
//   over a simplex gives `S` = 0.0100802 in 2D, 0.0092891 in 3D and 0.0092108
//   in 4D; the scales are just below `1 / S`, so the result stays within
//   `[-1, 1]` up to rounding if that maximum is right. Random samples reach
//   0.99997 in 2D, 0.990 in 3D and 0.986 in 4D.
//
// Domain: the skewed position is at most 2.24 times the largest position
// component in magnitude, and the unskew sums the base cell coordinates. With
// components up to 2^21 in 2D and 3D, or 2^20 in 4D, those are whole numbers
// below 2^24, exact in `f32`, and the cells and the `+1` corners fit in `i32`.

import nibe::hash::vector::{hash_cell_vec2i, hash_cell_vec3i, hash_cell_vec4i};
import nibe::math::consts::frac_1_sqrt_2;

// Lattice gradients, shared by `nibe::noise::gradient` and
// `nibe::noise::simplex`:
// - 2D: one of 16 unit directions at multiples of 22.5 degrees, number
//   `hash_cell_vec2i(cell, seed).x >> 28`, counting anticlockwise from +x.
//   This is procgena's terrain table and index.
// - 3D: one of the 12 cube edge directions `(+-1, +-1, 0)`, `(+-1, 0, +-1)`
//   and `(0, +-1, +-1)`, scaled to unit length, number
//   `k = hash_cell_vec3i(cell, seed).x % 12`. Bits 2 and 3 of `k` pick the
//   zero axis (z, then y, then x), bit 0 the sign of the first non-zero
//   component and bit 1 the sign of the second. Because 2^32 isn't a multiple
//   of 12, the first four directions are more likely by about 3e-9: practically
//   uniform.

// `cos(k * 22.5 degrees)` for `k` from 0 to 15.
fn cos_sixteenth(k: u32) -> f32 {
    // Fold the angle into the first quadrant, then restore the sign.
    let half_turn = min(k, 16u - k);
    let quadrant = min(half_turn, 8u - half_turn);
    let magnitude = select(
            vec4f(1.0, 0.9238795, frac_1_sqrt_2, 0.38268343)[min(quadrant, 3u)],
            0.0,
            quadrant == 4u,
        );
    return select(magnitude, -magnitude, half_turn > 4u);
}

// The unit gradient at 2D lattice point `cell`.
fn lattice_gradient_vec2f(cell: vec2i, seed: u32) -> vec2f {
    let k = hash_cell_vec2i(cell, seed).x >> 28u;
    // `sin(a) = cos(a - 90 degrees)`, four sixteenths of a turn back.
    return vec2f(cos_sixteenth(k), cos_sixteenth((k + 12u) & 15u));
}

// The unit gradient at 3D lattice point `cell`.
fn lattice_gradient_vec3f(cell: vec3i, seed: u32) -> vec3f {
    // A constant divisor: not affected by the `u32` remainder defect on Apple
    // Silicon, which needs a divisor known only at run time.
    let k = hash_cell_vec3i(cell, seed).x % 12u;
    let first = select(frac_1_sqrt_2, -frac_1_sqrt_2, (k & 1u) != 0u);
    let second = select(frac_1_sqrt_2, -frac_1_sqrt_2, (k & 2u) != 0u);
    let zero_axis = k >> 2u;
    return select(
            select(vec3f(0.0, first, second), vec3f(first, 0.0, second), zero_axis == 1u),
            vec3f(first, second, 0.0),
            zero_axis == 0u,
        );
}

// The unit gradient at 4D lattice point `cell`.
fn lattice_gradient_vec4f(cell: vec4i, seed: u32) -> vec4f {
    let k = hash_cell_vec4i(cell, seed).x & 31u;
    let a = select(0.57735026, -0.57735026, (k & 1u) != 0u);
    let b = select(0.57735026, -0.57735026, (k & 2u) != 0u);
    let c = select(0.57735026, -0.57735026, (k & 4u) != 0u);
    let zero_axis = k >> 3u;
    return select(
            select(
                select(vec4f(a, b, c, 0.0), vec4f(a, b, 0.0, c), zero_axis == 2u),
                vec4f(a, 0.0, b, c),
                zero_axis == 1u,
            ),
            vec4f(0.0, a, b, c),
            zero_axis == 0u,
        );
}

// One corner's contribution and its gradient, unscaled: `d` is the position
// minus the corner, and `g` the corner's unit gradient.
fn corner_vec2f(d: vec2f, g: vec2f) -> vec3f {
    let t = max(0.5 - dot(d, d), 0.0);
    let t2 = t * t;
    let gd = dot(g, d);
    return vec3f(t2 * t2 * gd, t2 * t2 * g - 8.0 * t2 * t * gd * d);
}

fn corner_vec3f(d: vec3f, g: vec3f) -> vec4f {
    let t = max(0.5 - dot(d, d), 0.0);
    let t2 = t * t;
    let gd = dot(g, d);
    return vec4f(t2 * t2 * gd, t2 * t2 * g - 8.0 * t2 * t * gd * d);
}

// 2D simplex noise and its gradient, `(value, d/dx, d/dy)`.
fn simplex_vec2f(position: vec2f, seed: u32) -> vec3f {
    const F = 0.36602540378443865; // (sqrt(3) - 1) / 2
    const G = 0.21132486540518713; // (3 - sqrt(3)) / 6

    // Skew to find the base cell, then unskew the offset from its first corner.
    let base = floor(position + (position.x + position.y) * F);
    let x0 = position - base + (base.x + base.y) * G;

    // The middle corner: along x first if x0 is below the diagonal.
    let i1 = select(vec2f(0.0, 1.0), vec2f(1.0, 0.0), x0.x > x0.y);
    let x1 = x0 - i1 + G;
    let x2 = x0 - 1.0 + 2.0 * G;

    // Sum the corners' contributions.
    let cell = vec2i(base);
    let sum =
        corner_vec2f(x0, lattice_gradient_vec2f(cell, seed))
        + corner_vec2f(x1, lattice_gradient_vec2f(cell + vec2i(i1), seed))
        + corner_vec2f(x2, lattice_gradient_vec2f(cell + vec2i(1, 1), seed));
    return 99.2 * sum;
}

// 3D simplex noise and its gradient, `(value, d/dx, d/dy, d/dz)`.
fn simplex_vec3f(position: vec3f, seed: u32) -> vec4f {
    const F = 1.0 / 3.0;
    const G = 1.0 / 6.0;

    // Skew to find the base cell, then unskew the offset from its first corner.
    let base = floor(position + (position.x + position.y + position.z) * F);
    let x0 = position - base + (base.x + base.y + base.z) * G;

    // The second and third corners, from the order of x0's components. The
    // strict last comparison breaks every tie consistently.
    let g = vec3f(step(x0.y, x0.x), step(x0.z, x0.y), select(0.0, 1.0, x0.z > x0.x));
    let l = 1.0 - g;
    let i1 = min(g, l.zxy);
    let i2 = max(g, l.zxy);
    let x1 = x0 - i1 + G;
    let x2 = x0 - i2 + 2.0 * G;
    let x3 = x0 - 0.5; // -1 + 3 * G

    // Sum the corners' contributions.
    let cell = vec3i(base);
    let sum =
        corner_vec3f(x0, lattice_gradient_vec3f(cell, seed))
        + corner_vec3f(x1, lattice_gradient_vec3f(cell + vec3i(i1), seed))
        + corner_vec3f(x2, lattice_gradient_vec3f(cell + vec3i(i2), seed))
        + corner_vec3f(x3, lattice_gradient_vec3f(cell + vec3i(1, 1, 1), seed));
    return 107.6 * sum;
}

/// Returns 2D simplex noise at `position` for `seed`.
///
/// The result is roughly from `-1` to `1`, and has continuous first and second
/// derivatives. It is `0` at the origin, and close to `0` at the other lattice
/// points, up to the rounding of the position.
///
/// Requires finite `position` with every component at most 2^21 in magnitude.
/// Detail fades far from the origin, as `f32` spacing grows: at 2^16 the
/// position is already rounded to 2^-7 of a cell.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family simplex_noise
/// @variant type=vec2f
@must_use public fn simplex_noise_vec2f(position: vec2f, seed: u32) -> f32 {
    return simplex_vec2f(position, seed).x;
}

/// Returns 2D simplex noise at `position` for `seed`, with its
/// gradient: `(value, d/dx, d/dy)`.
///
/// The value is the same as `simplex_noise` gives, up to rounding. The gradient
/// is the rate of change per unit of `position`, along each axis.
///
/// Requires finite `position` with every component at most 2^21 in magnitude.
/// Detail fades far from the origin, as `f32` spacing grows: at 2^16 the
/// position is already rounded to 2^-7 of a cell.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family simplex_noise_grad
/// @variant type=vec2f
@must_use public fn simplex_noise_grad_vec2f(position: vec2f, seed: u32) -> vec3f {
    return simplex_vec2f(position, seed);
}

/// Returns 3D simplex noise at `position` for `seed`.
///
/// The result is roughly from `-1` to `1`, and has continuous first and second
/// derivatives. It is `0` at the origin, and close to `0` at the other lattice
/// points, up to the rounding of the position.
///
/// Requires finite `position` with every component at most 2^21 in magnitude.
/// Detail fades far from the origin, as `f32` spacing grows: at 2^16 the
/// position is already rounded to 2^-7 of a cell.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family simplex_noise
/// @variant type=vec3f
@must_use public fn simplex_noise_vec3f(position: vec3f, seed: u32) -> f32 {
    return simplex_vec3f(position, seed).x;
}

/// Returns 3D simplex noise at `position` for `seed`, with its
/// gradient: `(value, d/dx, d/dy, d/dz)`.
///
/// The value is the same as `simplex_noise` gives, up to rounding. The gradient
/// is the rate of change per unit of `position`, along each axis.
///
/// Requires finite `position` with every component at most 2^21 in magnitude.
/// Detail fades far from the origin, as `f32` spacing grows: at 2^16 the
/// position is already rounded to 2^-7 of a cell.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family simplex_noise_grad
/// @variant type=vec3f
@must_use public fn simplex_noise_grad_vec3f(position: vec3f, seed: u32) -> vec4f {
    return simplex_vec3f(position, seed);
}

/// 4D simplex noise at one position: its value and gradient.
/// @family SimplexGrad
/// @variant type=vec4f
public struct SimplexGrad_vec4f {
    /// The noise value, as `simplex_noise_vec4f` gives, up to rounding.
    value: f32,

    /// The rate of change of `value` per unit of the position, along each axis.
    gradient: vec4f,
}

// One corner's contribution and its gradient, unscaled: `d` is the position
// minus the corner, and `g` the corner's unit gradient.
fn corner_vec4f(d: vec4f, g: vec4f) -> SimplexGrad_vec4f {
    let t = max(0.5 - dot(d, d), 0.0);
    let t2 = t * t;
    let gd = dot(g, d);
    return SimplexGrad_vec4f(t2 * t2 * gd, t2 * t2 * g - 8.0 * t2 * t * gd * d);
}

// 4D simplex noise and its gradient.
fn simplex_vec4f(position: vec4f, seed: u32) -> SimplexGrad_vec4f {
    const F = 0.30901699437494745; // (sqrt(5) - 1) / 4
    const G = 0.1381966011250105; // (5 - sqrt(5)) / 20

    // Skew to find the base cell, then unskew the offset from its first corner.
    let base = floor(position + (position.x + position.y + position.z + position.w) * F);
    let x0 = position - base + (base.x + base.y + base.z + base.w) * G;

    // Rank the components of x0, from 0 (smallest) to 3 (largest). Each pair
    // `i < j` counts for `i` when `x0[i] >= x0[j]`, so ties rank lower axes first.
    let xy = step(x0.y, x0.x);
    let xz = step(x0.z, x0.x);
    let xw = step(x0.w, x0.x);
    let yz = step(x0.z, x0.y);
    let yw = step(x0.w, x0.y);
    let zw = step(x0.w, x0.z);
    let rank = vec4f(
            xy + xz + xw,
            (1.0 - xy) + yz + yw,
            (1.0 - xz) + (1.0 - yz) + zw,
            (1.0 - xw) + (1.0 - yw) + (1.0 - zw),
        );

    // The middle corners step along the highest-ranked axes first.
    let i1 = step(vec4f(3.0), rank);
    let i2 = step(vec4f(2.0), rank);
    let i3 = step(vec4f(1.0), rank);
    let x1 = x0 - i1 + G;
    let x2 = x0 - i2 + 2.0 * G;
    let x3 = x0 - i3 + 3.0 * G;
    let x4 = x0 - 1.0 + 4.0 * G;

    // Sum the corners' contributions.
    let cell = vec4i(base);
    let c0 = corner_vec4f(x0, lattice_gradient_vec4f(cell, seed));
    let c1 = corner_vec4f(x1, lattice_gradient_vec4f(cell + vec4i(i1), seed));
    let c2 = corner_vec4f(x2, lattice_gradient_vec4f(cell + vec4i(i2), seed));
    let c3 = corner_vec4f(x3, lattice_gradient_vec4f(cell + vec4i(i3), seed));
    let c4 = corner_vec4f(x4, lattice_gradient_vec4f(cell + vec4i(1, 1, 1, 1), seed));
    return SimplexGrad_vec4f(
            108.5 * (c0.value + c1.value + c2.value + c3.value + c4.value),
            108.5 * (c0.gradient + c1.gradient + c2.gradient + c3.gradient + c4.gradient),
        );
}

/// Returns 4D simplex noise at `position` for `seed`.
///
/// The result is roughly from `-1` to `1`, and has continuous first and second
/// derivatives. It is `0` at the origin, and close to `0` at the other lattice
/// points, up to the rounding of the position.
///
/// Requires finite `position` with every component at most 2^20 in magnitude.
/// Detail fades far from the origin, as `f32` spacing grows: at 2^16 the
/// position is already rounded to 2^-7 of a cell.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family simplex_noise
/// @variant type=vec4f
@must_use public fn simplex_noise_vec4f(position: vec4f, seed: u32) -> f32 {
    return simplex_vec4f(position, seed).value;
}

/// Returns 4D simplex noise at `position` for `seed`, with its gradient.
///
/// The value is the same as `simplex_noise` gives, up to rounding.
///
/// Requires finite `position` with every component at most 2^20 in magnitude.
/// Detail fades far from the origin, as `f32` spacing grows: at 2^16 the
/// position is already rounded to 2^-7 of a cell.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family simplex_noise_grad
/// @variant type=vec4f
@must_use public fn simplex_noise_grad_vec4f(position: vec4f, seed: u32) -> SimplexGrad_vec4f {
    return simplex_vec4f(position, seed);
}
