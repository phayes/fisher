// Generated from src/shaders/noise/value.wesl.j2. Do not edit.
//! Value noise in 2D and 3D, with analytic gradients.
//!
//! [Value noise](https://en.wikipedia.org/wiki/Value_noise) gives smoothly varying [pseudo-random](https://en.wikipedia.org/wiki/Pseudorandom_number_generator) values: every integer
//! lattice point gets a pseudo-random value from `seed`, from `-1` to just
//! below `1`, and the noise blends smoothly between them. It's cheaper than
//! [gradient noise](https://en.wikipedia.org/wiki/Gradient_noise) from `nibe::noise::gradient`, but its features line up
//! more visibly with the lattice. Features are about one cell across, so scale
//! the position to choose their size.
//!
//! - `value_noise` takes an `f32` position. It's convenient near the origin,
//!   but loses detail as the position grows.
//! - `value_noise_split` takes a split coordinate from `nibe::noise::split`,
//!   and keeps full detail at any distance from the origin.
//! - The `_grad` versions also return the [gradient](https://en.wikipedia.org/wiki/Gradient).
//!
//! ```wesl
//! import nibe::noise::value::value_noise_grad_vec3f;
//!
//! // Returns a density from 0 to 1 at `position`, varying over about 8 units,
//! // and the direction in which it increases fastest.
//! fn density(position: vec3f, seed: u32) -> vec4f {
//!     let sample = value_noise_grad_vec3f(position / 8.0, seed);
//!     return vec4f(0.5 + 0.5 * sample.x, 0.5 * sample.yzw / 8.0);
//! }
//! ```
//!
//! The same position and seed give the same result on every device, up to
//! `f32` rounding. Different seeds give unrelated noise.

// Provenance: original Nibe code. The blend and its derivatives follow Inigo
// Quilez's analytic-derivative formulation of value noise.
//
// Lattice values: `hash_to_signed_unit(hash_cell(cell, seed).x)`, blended with
// the quintic fade. Every blend weight is from 0 to 1 and they sum to 1, so the
// result lies between the smallest and largest corner value.

import nibe::hash::float::hash_to_signed_unit_f32;
import nibe::hash::vector::{hash_cell_vec2i, hash_cell_vec3i};
import nibe::math::interpolation::{
    fade_quintic_derivative_vec2f,
    fade_quintic_derivative_vec3f,
    fade_quintic_vec2f,
    fade_quintic_vec3f
};
import nibe::noise::split::{Split_vec2f, Split_vec3f, split_from_vec2f, split_from_vec3f};

fn lattice_value_vec2f(cell: vec2i, seed: u32) -> f32 {
    return hash_to_signed_unit_f32(hash_cell_vec2i(cell, seed).x);
}

fn lattice_value_vec3f(cell: vec3i, seed: u32) -> f32 {
    return hash_to_signed_unit_f32(hash_cell_vec3i(cell, seed).x);
}

// The blend coefficients of 2D cell `cell`, so that the noise is
// `k.x + k.y u.x + k.z u.y + k.w u.x u.y`.
fn coefficients_vec2f(cell: vec2i, seed: u32) -> vec4f {
    let a = lattice_value_vec2f(cell, seed);
    let b = lattice_value_vec2f(cell + vec2i(1, 0), seed);
    let c = lattice_value_vec2f(cell + vec2i(0, 1), seed);
    let d = lattice_value_vec2f(cell + vec2i(1, 1), seed);
    return vec4f(a, b - a, c - a, a - b - c + d);
}

// The blend coefficients of 3D cell `cell`, so that the noise is
// `k.x + k.y u.x + k.z u.y + k.w u.z + j.x u.x u.y + j.y u.y u.z + j.z u.z u.x
// + j.w u.x u.y u.z`. Returned as columns `k` and `j`.
fn coefficients_vec3f(cell: vec3i, seed: u32) -> mat2x4f {
    // Corners a to h: (0,0,0), (1,0,0), (0,1,0), (1,1,0), then the same at z + 1.
    let a = lattice_value_vec3f(cell, seed);
    let b = lattice_value_vec3f(cell + vec3i(1, 0, 0), seed);
    let c = lattice_value_vec3f(cell + vec3i(0, 1, 0), seed);
    let d = lattice_value_vec3f(cell + vec3i(1, 1, 0), seed);
    let e = lattice_value_vec3f(cell + vec3i(0, 0, 1), seed);
    let f = lattice_value_vec3f(cell + vec3i(1, 0, 1), seed);
    let g = lattice_value_vec3f(cell + vec3i(0, 1, 1), seed);
    let h = lattice_value_vec3f(cell + vec3i(1, 1, 1), seed);
    return mat2x4f(
            vec4f(a, b - a, c - a, e - a),
            vec4f(a - b - c + d, a - c - e + g, a - b - e + f, -a + b + c - d + e - f - g + h),
        );
}

/// Returns 2D value noise at split coordinate `p` for `seed`.
///
/// The result is from `-1` to below `1`, up to rounding, and equals the lattice
/// value at each lattice point. It has continuous first and second derivatives.
///
/// Requires every `p.cell` component below the `i32` maximum, so the cell's
/// far corner can be addressed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family value_noise_split
/// @variant type=vec2f
@must_use public fn value_noise_split_vec2f(p: Split_vec2f, seed: u32) -> f32 {
    let k = coefficients_vec2f(p.cell, seed);
    let u = fade_quintic_vec2f(p.fraction);
    return k.x + k.y * u.x + k.z * u.y + k.w * u.x * u.y;
}

/// Returns 2D value noise at split coordinate `p` for `seed`, with its
/// gradient: `(value, d/dx, d/dy)`.
///
/// The value is the same as `value_noise_split` gives, up to rounding. The
/// gradient is the rate of change per cell, along each axis, and is zero at
/// lattice points.
///
/// Requires every `p.cell` component below the `i32` maximum, so the cell's
/// far corner can be addressed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family value_noise_split_grad
/// @variant type=vec2f
@must_use public fn value_noise_split_grad_vec2f(p: Split_vec2f, seed: u32) -> vec3f {
    let k = coefficients_vec2f(p.cell, seed);
    let u = fade_quintic_vec2f(p.fraction);
    let du = fade_quintic_derivative_vec2f(p.fraction);
    let value = k.x + k.y * u.x + k.z * u.y + k.w * u.x * u.y;
    return vec3f(value, du * (k.yz + k.w * u.yx));
}

/// Returns 2D value noise at `position` for `seed`.
///
/// The same as `value_noise_split` at `split_from(position)`.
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
/// @family value_noise
/// @variant type=vec2f
@must_use public fn value_noise_vec2f(position: vec2f, seed: u32) -> f32 {
    return value_noise_split_vec2f(split_from_vec2f(position), seed);
}

/// Returns 2D value noise at `position` for `seed`, with its gradient:
/// `(value, d/dx, d/dy)`.
///
/// The same as `value_noise_split_grad` at `split_from(position)`.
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
/// @family value_noise_grad
/// @variant type=vec2f
@must_use public fn value_noise_grad_vec2f(position: vec2f, seed: u32) -> vec3f {
    return value_noise_split_grad_vec2f(split_from_vec2f(position), seed);
}

/// Returns 3D value noise at split coordinate `p` for `seed`.
///
/// The result is from `-1` to below `1`, up to rounding, and equals the lattice
/// value at each lattice point. It has continuous first and second derivatives.
///
/// Requires every `p.cell` component below the `i32` maximum, so the cell's
/// far corners can be addressed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family value_noise_split
/// @variant type=vec3f
@must_use public fn value_noise_split_vec3f(p: Split_vec3f, seed: u32) -> f32 {
    let c = coefficients_vec3f(p.cell, seed);
    let k = c[0];
    let j = c[1];
    let u = fade_quintic_vec3f(p.fraction);
    return k.x + k.y * u.x + k.z * u.y + k.w * u.z + j.x * u.x * u.y + j.y * u.y * u.z
        + j.z * u.z * u.x + j.w * u.x * u.y * u.z;
}

/// Returns 3D value noise at split coordinate `p` for `seed`, with its
/// gradient: `(value, d/dx, d/dy, d/dz)`.
///
/// The value is the same as `value_noise_split` gives, up to rounding. The
/// gradient is the rate of change per cell, along each axis, and is zero at
/// lattice points.
///
/// Requires every `p.cell` component below the `i32` maximum, so the cell's
/// far corners can be addressed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family value_noise_split_grad
/// @variant type=vec3f
@must_use public fn value_noise_split_grad_vec3f(p: Split_vec3f, seed: u32) -> vec4f {
    let c = coefficients_vec3f(p.cell, seed);
    let k = c[0];
    let j = c[1];
    let u = fade_quintic_vec3f(p.fraction);
    let du = fade_quintic_derivative_vec3f(p.fraction);
    let value =
        k.x + k.y * u.x + k.z * u.y + k.w * u.z + j.x * u.x * u.y + j.y * u.y * u.z
        + j.z * u.z * u.x + j.w * u.x * u.y * u.z;
    let gradient = du * vec3f(
            k.y + j.x * u.y + j.z * u.z + j.w * u.y * u.z,
            k.z + j.y * u.z + j.x * u.x + j.w * u.z * u.x,
            k.w + j.z * u.x + j.y * u.y + j.w * u.x * u.y,
        );
    return vec4f(value, gradient);
}

/// Returns 3D value noise at `position` for `seed`.
///
/// The same as `value_noise_split` at `split_from(position)`.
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
/// @family value_noise
/// @variant type=vec3f
@must_use public fn value_noise_vec3f(position: vec3f, seed: u32) -> f32 {
    return value_noise_split_vec3f(split_from_vec3f(position), seed);
}

/// Returns 3D value noise at `position` for `seed`, with its gradient:
/// `(value, d/dx, d/dy, d/dz)`.
///
/// The same as `value_noise_split_grad` at `split_from(position)`.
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
/// @family value_noise_grad
/// @variant type=vec3f
@must_use public fn value_noise_grad_vec3f(position: vec3f, seed: u32) -> vec4f {
    return value_noise_split_grad_vec3f(split_from_vec3f(position), seed);
}
