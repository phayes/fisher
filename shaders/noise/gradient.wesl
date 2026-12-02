// Generated from src/shaders/noise/gradient.wesl.j2. Do not edit.
//! Gradient ([Perlin](https://en.wikipedia.org/wiki/Perlin_noise)) noise in 2D and 3D, with analytic derivatives.
//!
//! [Gradient noise](https://en.wikipedia.org/wiki/Gradient_noise) gives smoothly varying [pseudo-random](https://en.wikipedia.org/wiki/Pseudorandom_number_generator) values: every integer
//! lattice point gets a pseudo-random direction from `seed`, the noise is zero
//! at lattice points, and it rises or falls between them along those
//! directions. Features are about one cell across, so scale the position to
//! choose their size. Values stay below about `0.71` in magnitude in 2D, and
//! `0.87` in 3D.
//!
//! - `gradient_noise` takes an `f32` position. It's convenient near the
//!   origin, but loses detail as the position grows.
//! - `gradient_noise_split` takes a split coordinate from
//!   `nibe::noise::split`, and keeps full detail at any distance from the
//!   origin.
//! - The `_periodic` versions repeat every whole number of cells you choose
//!   along each axis, for textures that tile seamlessly.
//! - The `_grad` versions also return the [gradient](https://en.wikipedia.org/wiki/Gradient), and the `_hessian`
//!   versions return the second derivatives, for slopes, normals and
//!   curvature without extra samples.
//!
//! ```wesl
//! import nibe::noise::gradient::gradient_noise_split_grad_vec2f;
//! import nibe::noise::split::split_from_parts_vec2f;
//!
//! // Terrain chunks are 256 metres square, and features about 64 metres across,
//! // so each chunk is 256 / 64 = 4 noise cells across.
//! const feature_metres = 64.0;
//! const cells_per_chunk = 4i;
//!
//! // Returns the height in metres, and its slope, at `local` metres into chunk
//! // `chunk`. Heights range up to about 30 metres either way.
//! fn terrain(chunk: vec2i, local: vec2f, seed: u32) -> vec3f {
//!     let p = split_from_parts_vec2f(chunk * cells_per_chunk, local / feature_metres);
//!     let sample = gradient_noise_split_grad_vec2f(p, seed);
//!     return vec3f(30.0 * sample.x, 30.0 * sample.yz / feature_metres);
//! }
//! ```
//!
//! The same position and seed give the same result on every device, up to
//! `f32` rounding. Different seeds give unrelated noise.

// Provenance: original Nibe code. The 2D blend and its derivatives follow
// Inigo Quilez's analytic-derivative formulation of gradient noise, as in
// procgena's terrain noise (`procgena_terrain::noise`, MIT).
//
// Lattice gradients are described with their helpers below. The 2D table and
// index are procgena's, so the 2D noise matches procgena's for cells with
// non-negative components.
//
// Range: the noise is a fade-weighted average of each corner's ramp
// `g . (f - corner)` with unit `g`. By Jensen's inequality its magnitude is at
// most the square root of the weighted sum of squared corner distances, which
// is a sum over axes of `(1 - u) t^2 + u (1 - t)^2 <= 1/4`. So the magnitude is
// at most `sqrt(N) / 2`.

import nibe::hash::vector::{hash_cell_vec2i, hash_cell_vec3i};
import nibe::math::consts::frac_1_sqrt_2;
import nibe::math::interpolation::{
    fade_quintic_derivative_vec2f,
    fade_quintic_derivative_vec3f,
    fade_quintic_second_derivative_vec2f,
    fade_quintic_vec2f,
    fade_quintic_vec3f
};
import nibe::math::integer::division::{rem_euclid_vec2i, rem_euclid_vec3i};
import nibe::noise::split::{Split_vec2f, Split_vec3f, split_from_vec2f, split_from_vec3f};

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

// The gradients at the corners of 2D cell `cell`, as columns: (0, 0), (1, 0),
// (0, 1) and (1, 1) from it.
fn corner_gradients_vec2f(cell: vec2i, seed: u32) -> mat4x2f {
    return mat4x2f(
            lattice_gradient_vec2f(cell, seed),
            lattice_gradient_vec2f(cell + vec2i(1, 0), seed),
            lattice_gradient_vec2f(cell + vec2i(0, 1), seed),
            lattice_gradient_vec2f(cell + vec2i(1, 1), seed),
        );
}

// The same, for noise that repeats every `period` cells: each corner's cell is
// taken modulo `period`, which must be at least 1 in every component.
fn corner_gradients_periodic_vec2f(cell: vec2i, period: vec2i, seed: u32) -> mat4x2f {
    // The near corner, wrapped, and the far corner one cell on, wrapped back to 0
    // at the period, so `cell + 1` is never formed.
    let near = rem_euclid_vec2i(cell, period);
    let far = select(near + 1, vec2i(0), near + 1 == period);
    return mat4x2f(
            lattice_gradient_vec2f(near, seed),
            lattice_gradient_vec2f(vec2i(far.x, near.y), seed),
            lattice_gradient_vec2f(vec2i(near.x, far.y), seed),
            lattice_gradient_vec2f(far, seed),
        );
}

// Each corner's ramp `g . (f - corner)` at fraction `f`, in the corner order of
// `corner_gradients_vec2f`.
fn corner_ramps_vec2f(g: mat4x2f, f: vec2f) -> vec4f {
    return vec4f(
            dot(g[0], f),
            dot(g[1], f - vec2f(1.0, 0.0)),
            dot(g[2], f - vec2f(0.0, 1.0)),
            dot(g[3], f - vec2f(1.0, 1.0)),
        );
}

// 2D gradient noise at fraction `f` of a cell whose corners have gradients `g`.
fn blend_vec2f(g: mat4x2f, f: vec2f) -> f32 {
    let r = corner_ramps_vec2f(g, f);
    let u = fade_quintic_vec2f(f);
    return r.x + u.x * (r.y - r.x) + u.y * (r.z - r.x) + u.x * u.y * (r.x - r.y - r.z + r.w);
}

// The same, with its gradient: `(value, d/dx, d/dy)`.
fn blend_grad_vec2f(g: mat4x2f, f: vec2f) -> vec3f {
    let r = corner_ramps_vec2f(g, f);
    let u = fade_quintic_vec2f(f);
    let du = fade_quintic_derivative_vec2f(f);

    // The value is `a + u.x b + u.y c + u.x u.y k` in the corner ramps.
    let k = r.x - r.y - r.z + r.w;
    let value = r.x + u.x * (r.y - r.x) + u.y * (r.z - r.x) + u.x * u.y * k;

    // Each ramp's own slope, blended, plus the slope of the blend weights.
    let blended = g[0] + u.x * (g[1] - g[0]) + u.y * (g[2] - g[0])
        + u.x * u.y * (g[0] - g[1] - g[2] + g[3]);
    let weights = du * (vec2f(u.y, u.x) * k + vec2f(r.y - r.x, r.z - r.x));
    return vec3f(value, blended + weights);
}

/// Returns 2D gradient noise at split coordinate `p` for `seed`.
///
/// The result is `0` at every lattice point and at most `sqrt(2) / 2`, about
/// `0.7071`, in magnitude, up to rounding. It has continuous first and second
/// derivatives.
///
/// Requires every `p.cell` component below the `i32` maximum, so the cell's
/// far corner can be addressed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_split
/// @variant type=vec2f
@must_use public fn gradient_noise_split_vec2f(p: Split_vec2f, seed: u32) -> f32 {
    return blend_vec2f(corner_gradients_vec2f(p.cell, seed), p.fraction);
}

/// Returns 2D gradient noise at split coordinate `p` for `seed`, with its
/// gradient: `(value, d/dx, d/dy)`.
///
/// The value is the same as `gradient_noise_split` gives, up to rounding. The
/// gradient is the rate of change per cell, along each axis.
///
/// Requires every `p.cell` component below the `i32` maximum, so the cell's
/// far corner can be addressed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_split_grad
/// @variant type=vec2f
@must_use public fn gradient_noise_split_grad_vec2f(p: Split_vec2f, seed: u32) -> vec3f {
    return blend_grad_vec2f(corner_gradients_vec2f(p.cell, seed), p.fraction);
}

/// Returns the second derivatives of 2D gradient noise at split coordinate `p`
/// for `seed`: `(d2/dx2, d2/dxdy, d2/dy2)`, per cell squared.
///
/// They are the [Hessian](https://en.wikipedia.org/wiki/Hessian_matrix) of `gradient_noise_split`, for example for curvature.
///
/// Requires every `p.cell` component below the `i32` maximum, so the cell's
/// far corner can be addressed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_split_hessian
/// @variant type=vec2f
@must_use public fn gradient_noise_split_hessian_vec2f(p: Split_vec2f, seed: u32) -> vec3f {
    let g = corner_gradients_vec2f(p.cell, seed);
    let r = corner_ramps_vec2f(g, p.fraction);
    let u = fade_quintic_vec2f(p.fraction);
    let du = fade_quintic_derivative_vec2f(p.fraction);
    let ddu = fade_quintic_second_derivative_vec2f(p.fraction);
    let k = r.x - r.y - r.z + r.w;
    let gk = g[0] - g[1] - g[2] + g[3];

    // Differentiate the gradient of `gradient_noise_split_grad` once more.
    let xx = 2.0 * du.x * (g[1].x - g[0].x + u.y * gk.x) + ddu.x * (r.y - r.x + u.y * k);
    let yy = 2.0 * du.y * (g[2].y - g[0].y + u.x * gk.y) + ddu.y * (r.z - r.x + u.x * k);
    let xy = du.y * (g[2].x - g[0].x + u.x * gk.x)
        + du.x * (g[1].y - g[0].y + u.y * gk.y + du.y * k);
    return vec3f(xx, xy, yy);
}

/// Returns 2D gradient noise at `position` for `seed`.
///
/// The same as `gradient_noise_split` at `split_from(position)`.
///
/// Requires finite `position` with every component above the `i32` minimum and
/// below the `i32` maximum. Detail fades far from the origin, as `f32` spacing
/// grows: at 2^16 the position is already rounded to 2^-7 of a cell. Use the
/// split version there.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise
/// @variant type=vec2f
@must_use public fn gradient_noise_vec2f(position: vec2f, seed: u32) -> f32 {
    return gradient_noise_split_vec2f(split_from_vec2f(position), seed);
}

/// Returns 2D gradient noise at `position` for `seed`, with its gradient:
/// `(value, d/dx, d/dy)`.
///
/// The same as `gradient_noise_split_grad` at `split_from(position)`.
///
/// Requires finite `position` with every component above the `i32` minimum and
/// below the `i32` maximum. Detail fades far from the origin, as `f32` spacing
/// grows: at 2^16 the position is already rounded to 2^-7 of a cell. Use the
/// split version there.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_grad
/// @variant type=vec2f
@must_use public fn gradient_noise_grad_vec2f(position: vec2f, seed: u32) -> vec3f {
    return gradient_noise_split_grad_vec2f(split_from_vec2f(position), seed);
}

/// Returns the second derivatives of 2D gradient noise at `position` for
/// `seed`: `(d2/dx2, d2/dxdy, d2/dy2)`.
///
/// The same as `gradient_noise_split_hessian` at `split_from(position)`.
///
/// Requires finite `position` with every component above the `i32` minimum and
/// below the `i32` maximum. Detail fades far from the origin, as `f32` spacing
/// grows: at 2^16 the position is already rounded to 2^-7 of a cell. Use the
/// split version there.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_hessian
/// @variant type=vec2f
@must_use public fn gradient_noise_hessian_vec2f(position: vec2f, seed: u32) -> vec3f {
    return gradient_noise_split_hessian_vec2f(split_from_vec2f(position), seed);
}

// The eight corner ramps and gradients of 3D cell `p.cell` at its fraction,
// with the blend coefficients, so that the noise is
// `k.x + k.y u.x + k.z u.y + k.w u.z + j.x u.x u.y + j.y u.y u.z + j.z u.z u.x
// + j.w u.x u.y u.z`.
struct Cell3 {
    k: vec4f,
    j: vec4f,
    // The same blend of the corner gradients, by coefficient.
    gk0: vec3f,
    gk1: vec3f,
    gk2: vec3f,
    gk3: vec3f,
    gj0: vec3f,
    gj1: vec3f,
    gj2: vec3f,
    gj3: vec3f,
}

// The gradients at the eight corners of a 3D cell, as columns: corners a to d,
// (0,0,0), (1,0,0), (0,1,0) and (1,1,0) from the cell, then e to h, the same at
// z + 1.
struct Corners3 {
    lower: mat4x3f,
    upper: mat4x3f,
}

fn corner_gradients_vec3f(cell: vec3i, seed: u32) -> Corners3 {
    return Corners3(
            mat4x3f(
                lattice_gradient_vec3f(cell, seed),
                lattice_gradient_vec3f(cell + vec3i(1, 0, 0), seed),
                lattice_gradient_vec3f(cell + vec3i(0, 1, 0), seed),
                lattice_gradient_vec3f(cell + vec3i(1, 1, 0), seed),
            ),
            mat4x3f(
                lattice_gradient_vec3f(cell + vec3i(0, 0, 1), seed),
                lattice_gradient_vec3f(cell + vec3i(1, 0, 1), seed),
                lattice_gradient_vec3f(cell + vec3i(0, 1, 1), seed),
                lattice_gradient_vec3f(cell + vec3i(1, 1, 1), seed),
            ),
        );
}

// The same, for noise that repeats every `period` cells: each corner's cell is
// taken modulo `period`, which must be at least 1 in every component.
fn corner_gradients_periodic_vec3f(cell: vec3i, period: vec3i, seed: u32) -> Corners3 {
    // The near corner, wrapped, and the far corner one cell on, wrapped back to 0
    // at the period, so `cell + 1` is never formed.
    let n = rem_euclid_vec3i(cell, period);
    let f = select(n + 1, vec3i(0), n + 1 == period);
    return Corners3(
            mat4x3f(
                lattice_gradient_vec3f(n, seed),
                lattice_gradient_vec3f(vec3i(f.x, n.y, n.z), seed),
                lattice_gradient_vec3f(vec3i(n.x, f.y, n.z), seed),
                lattice_gradient_vec3f(vec3i(f.x, f.y, n.z), seed),
            ),
            mat4x3f(
                lattice_gradient_vec3f(vec3i(n.x, n.y, f.z), seed),
                lattice_gradient_vec3f(vec3i(f.x, n.y, f.z), seed),
                lattice_gradient_vec3f(vec3i(n.x, f.y, f.z), seed),
                lattice_gradient_vec3f(f, seed),
            ),
        );
}

fn cell3(corners: Corners3, f: vec3f) -> Cell3 {
    let ga = corners.lower[0];
    let gb = corners.lower[1];
    let gc = corners.lower[2];
    let gd = corners.lower[3];
    let ge = corners.upper[0];
    let gf = corners.upper[1];
    let gg = corners.upper[2];
    let gh = corners.upper[3];
    let va = dot(ga, f);
    let vb = dot(gb, f - vec3f(1.0, 0.0, 0.0));
    let vc = dot(gc, f - vec3f(0.0, 1.0, 0.0));
    let vd = dot(gd, f - vec3f(1.0, 1.0, 0.0));
    let ve = dot(ge, f - vec3f(0.0, 0.0, 1.0));
    let vf = dot(gf, f - vec3f(1.0, 0.0, 1.0));
    let vg = dot(gg, f - vec3f(0.0, 1.0, 1.0));
    let vh = dot(gh, f - vec3f(1.0, 1.0, 1.0));
    return Cell3(
            vec4f(va, vb - va, vc - va, ve - va),
            vec4f(
                va - vb - vc + vd,
                va - vc - ve + vg,
                va - vb - ve + vf,
                -va + vb + vc - vd + ve - vf - vg + vh,
            ),
            ga,
            gb - ga,
            gc - ga,
            ge - ga,
            ga - gb - gc + gd,
            ga - gc - ge + gg,
            ga - gb - ge + gf,
            -ga + gb + gc - gd + ge - gf - gg + gh,
        );
}

// 3D gradient noise at fraction `f` of a cell whose corners have gradients
// `corners`.
fn blend_vec3f(corners: Corners3, f: vec3f) -> f32 {
    let c = cell3(corners, f);
    let u = fade_quintic_vec3f(f);
    return c.k.x + c.k.y * u.x + c.k.z * u.y + c.k.w * u.z + c.j.x * u.x * u.y + c.j.y * u.y * u.z
        + c.j.z * u.z * u.x + c.j.w * u.x * u.y * u.z;
}

// The same, with its gradient: `(value, d/dx, d/dy, d/dz)`.
fn blend_grad_vec3f(corners: Corners3, f: vec3f) -> vec4f {
    let c = cell3(corners, f);
    let u = fade_quintic_vec3f(f);
    let du = fade_quintic_derivative_vec3f(f);
    let value =
        c.k.x + c.k.y * u.x + c.k.z * u.y + c.k.w * u.z + c.j.x * u.x * u.y + c.j.y * u.y * u.z
        + c.j.z * u.z * u.x + c.j.w * u.x * u.y * u.z;

    // Each ramp's own slope, blended, plus the slope of the blend weights.
    let blended =
        c.gk0 + c.gk1 * u.x + c.gk2 * u.y + c.gk3 * u.z + c.gj0 * u.x * u.y + c.gj1 * u.y * u.z
        + c.gj2 * u.z * u.x + c.gj3 * u.x * u.y * u.z;
    let weights = du * vec3f(
            c.k.y + c.j.x * u.y + c.j.z * u.z + c.j.w * u.y * u.z,
            c.k.z + c.j.y * u.z + c.j.x * u.x + c.j.w * u.z * u.x,
            c.k.w + c.j.z * u.x + c.j.y * u.y + c.j.w * u.x * u.y,
        );
    return vec4f(value, blended + weights);
}

/// Returns 3D gradient noise at split coordinate `p` for `seed`.
///
/// The result is `0` at every lattice point and at most `sqrt(3) / 2`, about
/// `0.8660`, in magnitude, up to rounding. It has continuous first and second
/// derivatives.
///
/// Requires every `p.cell` component below the `i32` maximum, so the cell's
/// far corners can be addressed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_split
/// @variant type=vec3f
@must_use public fn gradient_noise_split_vec3f(p: Split_vec3f, seed: u32) -> f32 {
    return blend_vec3f(corner_gradients_vec3f(p.cell, seed), p.fraction);
}

/// Returns 3D gradient noise at split coordinate `p` for `seed`, with its
/// gradient: `(value, d/dx, d/dy, d/dz)`.
///
/// The value is the same as `gradient_noise_split` gives, up to rounding. The
/// gradient is the rate of change per cell, along each axis.
///
/// Requires every `p.cell` component below the `i32` maximum, so the cell's
/// far corners can be addressed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_split_grad
/// @variant type=vec3f
@must_use public fn gradient_noise_split_grad_vec3f(p: Split_vec3f, seed: u32) -> vec4f {
    return blend_grad_vec3f(corner_gradients_vec3f(p.cell, seed), p.fraction);
}

/// Returns 3D gradient noise at `position` for `seed`.
///
/// The same as `gradient_noise_split` at `split_from(position)`.
///
/// Requires finite `position` with every component above the `i32` minimum and
/// below the `i32` maximum. Detail fades far from the origin, as `f32` spacing
/// grows: at 2^16 the position is already rounded to 2^-7 of a cell. Use the
/// split version there.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise
/// @variant type=vec3f
@must_use public fn gradient_noise_vec3f(position: vec3f, seed: u32) -> f32 {
    return gradient_noise_split_vec3f(split_from_vec3f(position), seed);
}

/// Returns 3D gradient noise at `position` for `seed`, with its gradient:
/// `(value, d/dx, d/dy, d/dz)`.
///
/// The same as `gradient_noise_split_grad` at `split_from(position)`.
///
/// Requires finite `position` with every component above the `i32` minimum and
/// below the `i32` maximum. Detail fades far from the origin, as `f32` spacing
/// grows: at 2^16 the position is already rounded to 2^-7 of a cell. Use the
/// split version there.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_grad
/// @variant type=vec3f
@must_use public fn gradient_noise_grad_vec3f(position: vec3f, seed: u32) -> vec4f {
    return gradient_noise_split_grad_vec3f(split_from_vec3f(position), seed);
}

/// Returns 2D gradient noise at split coordinate `p` for `seed`,
/// repeating every `period` cells.
///
/// The noise repeats every `period` cells along each axis: it takes the same
/// value at `p` and at `p` moved by any whole number of periods, so it tiles
/// seamlessly. Within one period it's the same kind of noise as
/// `gradient_noise_split`, and equal to it where the whole cell, far corner
/// included, lies from `0` to `period - 1`.
///
/// Requires every `period` component to be at least `1`. Every `i32` cell is
/// accepted.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_periodic_split
/// @variant type=vec2f
@must_use
public fn gradient_noise_periodic_split_vec2f(p: Split_vec2f, period: vec2i, seed: u32) -> f32 {
    return blend_vec2f(corner_gradients_periodic_vec2f(p.cell, period, seed), p.fraction);
}

/// Returns 2D gradient noise at split coordinate `p` for `seed`,
/// repeating every `period` cells, with its gradient: `(value, d/dx, d/dy)`.
///
/// The value is the same as `gradient_noise_periodic_split` gives, up to
/// rounding. The gradient is the rate of change per cell, along each axis.
///
/// The noise repeats every `period` cells along each axis: it takes the same
/// value at `p` and at `p` moved by any whole number of periods, so it tiles
/// seamlessly. Within one period it's the same kind of noise as
/// `gradient_noise_split`, and equal to it where the whole cell, far corner
/// included, lies from `0` to `period - 1`.
///
/// Requires every `period` component to be at least `1`. Every `i32` cell is
/// accepted.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_periodic_split_grad
/// @variant type=vec2f
@must_use
public fn gradient_noise_periodic_split_grad_vec2f(
    p: Split_vec2f,
    period: vec2i,
    seed: u32,
) -> vec3f {
    return blend_grad_vec2f(corner_gradients_periodic_vec2f(p.cell, period, seed), p.fraction);
}

/// Returns 2D gradient noise at `position` for `seed`, repeating
/// every `period` units along each axis.
///
/// The same as `gradient_noise_periodic_split` at `split_from(position)`.
/// Requires every `period` component to be at least `1`.
///
/// Requires finite `position` with every component above the `i32` minimum and
/// below the `i32` maximum. Detail fades far from the origin, as `f32` spacing
/// grows: at 2^16 the position is already rounded to 2^-7 of a cell. Use the
/// split version there.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_periodic
/// @variant type=vec2f
@must_use
public fn gradient_noise_periodic_vec2f(position: vec2f, period: vec2i, seed: u32) -> f32 {
    return gradient_noise_periodic_split_vec2f(split_from_vec2f(position), period, seed);
}

/// Returns 2D gradient noise at `position` for `seed`, repeating
/// every `period` units along each axis, with its gradient: `(value, d/dx, d/dy)`.
///
/// The same as `gradient_noise_periodic_split_grad` at `split_from(position)`.
/// Requires every `period` component to be at least `1`.
///
/// Requires finite `position` with every component above the `i32` minimum and
/// below the `i32` maximum. Detail fades far from the origin, as `f32` spacing
/// grows: at 2^16 the position is already rounded to 2^-7 of a cell. Use the
/// split version there.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_periodic_grad
/// @variant type=vec2f
@must_use
public fn gradient_noise_periodic_grad_vec2f(position: vec2f, period: vec2i, seed: u32) -> vec3f {
    return gradient_noise_periodic_split_grad_vec2f(split_from_vec2f(position), period, seed);
}

/// Returns 3D gradient noise at split coordinate `p` for `seed`,
/// repeating every `period` cells.
///
/// The noise repeats every `period` cells along each axis: it takes the same
/// value at `p` and at `p` moved by any whole number of periods, so it tiles
/// seamlessly. Within one period it's the same kind of noise as
/// `gradient_noise_split`, and equal to it where the whole cell, far corner
/// included, lies from `0` to `period - 1`.
///
/// Requires every `period` component to be at least `1`. Every `i32` cell is
/// accepted.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_periodic_split
/// @variant type=vec3f
@must_use
public fn gradient_noise_periodic_split_vec3f(p: Split_vec3f, period: vec3i, seed: u32) -> f32 {
    return blend_vec3f(corner_gradients_periodic_vec3f(p.cell, period, seed), p.fraction);
}

/// Returns 3D gradient noise at split coordinate `p` for `seed`,
/// repeating every `period` cells, with its gradient: `(value, d/dx, d/dy, d/dz)`.
///
/// The value is the same as `gradient_noise_periodic_split` gives, up to
/// rounding. The gradient is the rate of change per cell, along each axis.
///
/// The noise repeats every `period` cells along each axis: it takes the same
/// value at `p` and at `p` moved by any whole number of periods, so it tiles
/// seamlessly. Within one period it's the same kind of noise as
/// `gradient_noise_split`, and equal to it where the whole cell, far corner
/// included, lies from `0` to `period - 1`.
///
/// Requires every `period` component to be at least `1`. Every `i32` cell is
/// accepted.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_periodic_split_grad
/// @variant type=vec3f
@must_use
public fn gradient_noise_periodic_split_grad_vec3f(
    p: Split_vec3f,
    period: vec3i,
    seed: u32,
) -> vec4f {
    return blend_grad_vec3f(corner_gradients_periodic_vec3f(p.cell, period, seed), p.fraction);
}

/// Returns 3D gradient noise at `position` for `seed`, repeating
/// every `period` units along each axis.
///
/// The same as `gradient_noise_periodic_split` at `split_from(position)`.
/// Requires every `period` component to be at least `1`.
///
/// Requires finite `position` with every component above the `i32` minimum and
/// below the `i32` maximum. Detail fades far from the origin, as `f32` spacing
/// grows: at 2^16 the position is already rounded to 2^-7 of a cell. Use the
/// split version there.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_periodic
/// @variant type=vec3f
@must_use
public fn gradient_noise_periodic_vec3f(position: vec3f, period: vec3i, seed: u32) -> f32 {
    return gradient_noise_periodic_split_vec3f(split_from_vec3f(position), period, seed);
}

/// Returns 3D gradient noise at `position` for `seed`, repeating
/// every `period` units along each axis, with its gradient: `(value, d/dx, d/dy, d/dz)`.
///
/// The same as `gradient_noise_periodic_split_grad` at `split_from(position)`.
/// Requires every `period` component to be at least `1`.
///
/// Requires finite `position` with every component above the `i32` minimum and
/// below the `i32` maximum. Detail fades far from the origin, as `f32` spacing
/// grows: at 2^16 the position is already rounded to 2^-7 of a cell. Use the
/// split version there.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family gradient_noise_periodic_grad
/// @variant type=vec3f
@must_use
public fn gradient_noise_periodic_grad_vec3f(position: vec3f, period: vec3i, seed: u32) -> vec4f {
    return gradient_noise_periodic_split_grad_vec3f(split_from_vec3f(position), period, seed);
}
