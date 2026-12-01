// Generated from src/shaders/noise/fractal.wesl.j2. Do not edit.
//! Fractal sums of noise (fBm): several octaves of noise at doubling
//! frequencies and shrinking amplitudes, for detail at many scales.
//!
//! - `fbm_gradient_split` sums 2D gradient noise from `fisher::noise::gradient`
//!   at a split coordinate, doubling the frequency exactly each octave, so
//!   detail doesn't fade far from the origin.
//! - `fbm_gradient` sums 2D gradient noise at an `f32` position, with any
//!   lacunarity (frequency ratio) and a rotation between octaves.
//! - The `_grad` versions also return the gradient.
//! - `fractal_octave_seed` and `fractal_octave_offset` give each octave its
//!   own seed and a shift of up to one cell, so octaves don't line up. Use
//!   them to sum any other noise the same way:
//!
//! ```wesl
//! import fisher::noise::fractal::{fractal_octave_offset_vec2f, fractal_octave_seed};
//! import fisher::noise::split::{Split_vec2f, split_double_vec2f, split_translate_vec2f};
//! import fisher::noise::value::value_noise_split_vec2f;
//!
//! // Returns five octaves of value noise at `p`, each half the amplitude of the
//! // one before, scaled back to the range of a single octave.
//! fn value_fbm(p: Split_vec2f, seed: u32) -> f32 {
//!     var running = p;
//!     var sum = 0.0;
//!     var amplitude = 1.0;
//!     var total = 0.0;
//!     for (var i = 0u; i < 5u; i++) {
//!         if (i > 0u) {
//!             running = split_double_vec2f(running);
//!         }
//!         let q = split_translate_vec2f(running, fractal_octave_offset_vec2f(seed, i));
//!         sum += amplitude * value_noise_split_vec2f(q, fractal_octave_seed(seed, i));
//!         total += amplitude;
//!         amplitude *= 0.5;
//!     }
//!     return sum / total;
//! }
//! ```
//!
//! Every sum is divided by the total amplitude, so its result stays within the
//! range of one octave: at most `sqrt(2) / 2`, about `0.7071`, in magnitude for
//! 2D gradient noise.

// Provenance: original Fisher code. `fractal_octave_seed` is procgena's
// `derive_seed` (`procgena_terrain::hash`, MIT): the first word of
// `pcg3d(seed, octave, 0x7e44a1d5)`.

import fisher::hash::float::{hash_to_unit_vec2f, hash_to_unit_vec3f};
import fisher::hash::integer::pcg3d_vec3u;
import fisher::noise::gradient::{
    gradient_noise_grad_vec2f,
    gradient_noise_split_grad_vec2f,
    gradient_noise_split_vec2f,
    gradient_noise_vec2f
};
import fisher::noise::split::{Split_vec2f, split_double_vec2f, split_translate_vec2f};

// The most octaves a sum takes. With lacunarity 2, the 24th octave's frequency
// is 2^23, where a split fraction's 24 bits are used up.
const max_octaves = 24u;

/// Returns the seed for octave `octave` of a fractal sum with seed `seed`.
///
/// Different octaves, and different seeds, give unrelated octave seeds.
///
/// @family fractal_octave_seed
/// @variant type=u32
@must_use public fn fractal_octave_seed_u32(seed: u32, octave: u32) -> u32 {
    return pcg3d_vec3u(vec3u(seed, octave, 0x7e44a1d5u)).x;
}

/// Returns a pseudo-random shift for octave `octave` of a fractal sum with seed
/// `seed`, at least `0` and below `1` in every component.
///
/// Sample each octave at its own shift, in its own cells, so the lattices of
/// different octaves don't line up. The 2D shift is the first two components
/// of the 3D one.
///
/// @family fractal_octave_offset
/// @variant type=vec2f
@must_use public fn fractal_octave_offset_vec2f(seed: u32, octave: u32) -> vec2f {
    return hash_to_unit_vec2f(pcg3d_vec3u(vec3u(seed, octave, 0x000ff5e7u)).xy);
}

/// Returns a pseudo-random shift for octave `octave` of a fractal sum with seed
/// `seed`, at least `0` and below `1` in every component.
///
/// Sample each octave at its own shift, in its own cells, so the lattices of
/// different octaves don't line up.
///
/// @family fractal_octave_offset
/// @variant type=vec3f
@must_use public fn fractal_octave_offset_vec3f(seed: u32, octave: u32) -> vec3f {
    return hash_to_unit_vec3f(pcg3d_vec3u(vec3u(seed, octave, 0x000ff5e7u)));
}

// The split fBm and its gradient, `(value, d/dx, d/dy)`. Octave `i` samples
// gradient noise at `2^i p` shifted by its offset, with its own seed.
fn fbm_split_sum(p: Split_vec2f, seed: u32, octaves: u32, gain: f32) -> vec3f {
    let count = min(octaves, max_octaves);
    if count == 0u {
        return vec3f(0.0);
    }
    var running = p;
    var sum = vec3f(0.0);
    var amplitude = 1.0;
    var total = 0.0;
    var frequency = 1.0;
    for(var i = 0u; i < count; i++) {
        // Double before each octave after the first, so the last isn't doubled.
        if i > 0u {
            running = split_double_vec2f(running);
            frequency *= 2.0;
        }
        let q = split_translate_vec2f(running, fractal_octave_offset_vec2f(seed, i));
        let n = gradient_noise_split_grad_vec2f(q, fractal_octave_seed_u32(seed, i));
        sum += amplitude * vec3f(n.x, frequency * n.yz);
        total += amplitude;
        amplitude *= gain;
    }
    return sum / total;
}

/// Returns fractal 2D gradient noise at split coordinate `p` for `seed`.
///
/// Octave `i`, from `0`, samples `gradient_noise_split` at `2^i p` shifted by
/// `fractal_octave_offset(seed, i)`, with seed `fractal_octave_seed(seed, i)`,
/// and amplitude `gain^i`. Doubling is exact, so every octave keeps full detail
/// at any distance from the origin.
///
/// `octaves` sets how many octaves to sum: `0` gives `0`, and values above 24
/// count as 24. `gain` is the amplitude of each octave relative to the one
/// before, from `0` to `1`. The sum is divided by the total amplitude, so it is
/// at most `sqrt(2) / 2`, about `0.7071`, in magnitude, up to rounding.
///
/// Requires every `p.cell` component from `-2^(31 - n)` to `2^(31 - n) - 1`,
/// where `n` is the number of octaves summed, so every octave's cells stay in
/// the `i32` range. For 8 octaves that is `-2^23` to `2^23 - 1`.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family fbm_gradient_split
/// @variant type=vec2f
@must_use
public fn fbm_gradient_split_vec2f(p: Split_vec2f, seed: u32, octaves: u32, gain: f32) -> f32 {
    let count = min(octaves, max_octaves);
    if count == 0u {
        return 0.0;
    }
    var running = p;
    var sum = 0.0;
    var amplitude = 1.0;
    var total = 0.0;
    for(var i = 0u; i < count; i++) {
        // Double before each octave after the first, so the last isn't doubled.
        if i > 0u {
            running = split_double_vec2f(running);
        }
        let q = split_translate_vec2f(running, fractal_octave_offset_vec2f(seed, i));
        sum += amplitude * gradient_noise_split_vec2f(q, fractal_octave_seed_u32(seed, i));
        total += amplitude;
        amplitude *= gain;
    }
    return sum / total;
}

/// Returns fractal 2D gradient noise at split coordinate `p` for `seed`, with
/// its gradient: `(value, d/dx, d/dy)`.
///
/// The value is the same as `fbm_gradient_split` gives, up to rounding. The
/// gradient is the rate of change per cell of `p`, along each axis.
///
/// `octaves` sets how many octaves to sum: `0` gives `0`, and values above 24
/// count as 24. `gain` is the amplitude of each octave relative to the one
/// before, from `0` to `1`. The sum is divided by the total amplitude, so it is
/// at most `sqrt(2) / 2`, about `0.7071`, in magnitude, up to rounding.
///
/// Requires every `p.cell` component from `-2^(31 - n)` to `2^(31 - n) - 1`,
/// where `n` is the number of octaves summed, so every octave's cells stay in
/// the `i32` range. For 8 octaves that is `-2^23` to `2^23 - 1`.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family fbm_gradient_split_grad
/// @variant type=vec2f
@must_use
public fn fbm_gradient_split_grad_vec2f(
    p: Split_vec2f,
    seed: u32,
    octaves: u32,
    gain: f32,
) -> vec3f {
    return fbm_split_sum(p, seed, octaves, gain);
}

// The `f32` fBm and its gradient, `(value, d/dx, d/dy)`. Octave `i` samples
// gradient noise at `M_i position` shifted by its offset, with
// `M_i = (lacunarity * rotation)^i`; its gradient by `position` is
// `transpose(M_i)` times the noise's own gradient.
fn fbm_sum(
    position: vec2f,
    seed: u32,
    octaves: u32,
    lacunarity: f32,
    gain: f32,
    rotation: mat2x2f,
) -> vec3f {
    let count = min(octaves, max_octaves);
    if count == 0u {
        return vec3f(0.0);
    }
    let step = lacunarity * rotation;
    var m = mat2x2f(
            vec2f(1.0, 0.0),
            vec2f(0.0, 1.0),
        );
    var sum = vec3f(0.0);
    var amplitude = 1.0;
    var total = 0.0;
    for(var i = 0u; i < count; i++) {
        let q = m * position + fractal_octave_offset_vec2f(seed, i);
        let n = gradient_noise_grad_vec2f(q, fractal_octave_seed_u32(seed, i));
        sum += amplitude * vec3f(n.x, transpose(m) * n.yz);
        total += amplitude;
        amplitude *= gain;
        m = step * m;
    }
    return sum / total;
}

/// Returns fractal 2D gradient noise at `position` for `seed`.
///
/// Octave `i`, from `0`, samples `gradient_noise` at
/// `(lacunarity * rotation)^i * position` shifted by
/// `fractal_octave_offset(seed, i)`, with seed `fractal_octave_seed(seed, i)`,
/// and amplitude `gain^i`.
///
/// `octaves` sets how many octaves to sum: `0` gives `0`, and values above 24
/// count as 24. `gain` is the amplitude of each octave relative to the one
/// before, from `0` to `1`. The sum is divided by the total amplitude, so it is
/// at most `sqrt(2) / 2`, about `0.7071`, in magnitude, up to rounding.
///
/// `lacunarity` is each octave's frequency relative to the one before, at least
/// `1`; values just off `2`, such as `2.03`, keep octave lattices from lining up.
/// `rotation` turns each octave relative to the one before.
///
/// Requires, where `n` is the number of octaves summed:
/// - `rotation` to be a rotation matrix (orthonormal), so it doesn't stretch
///   the noise;
/// - `lacunarity^(n - 1)` at most 2^30;
/// - finite `position` with `|position| * lacunarity^(n - 1)` below 2^30, so
///   every octave's position is within `gradient_noise`'s domain.
///
/// Detail fades far from the origin, as `f32` spacing grows: an octave
/// position of 2^16 is already rounded to 2^-7 of a cell. Use
/// `fbm_gradient_split` there.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family fbm_gradient
/// @variant type=vec2f
@must_use
public fn fbm_gradient_vec2f(
    position: vec2f,
    seed: u32,
    octaves: u32,
    lacunarity: f32,
    gain: f32,
    rotation: mat2x2f,
) -> f32 {
    let count = min(octaves, max_octaves);
    if count == 0u {
        return 0.0;
    }
    let step = lacunarity * rotation;
    var m = mat2x2f(
            vec2f(1.0, 0.0),
            vec2f(0.0, 1.0),
        );
    var sum = 0.0;
    var amplitude = 1.0;
    var total = 0.0;
    for(var i = 0u; i < count; i++) {
        sum += amplitude * gradient_noise_vec2f(
                m * position + fractal_octave_offset_vec2f(seed, i),
                fractal_octave_seed_u32(seed, i),
            );
        total += amplitude;
        amplitude *= gain;
        m = step * m;
    }
    return sum / total;
}

/// Returns fractal 2D gradient noise at `position` for `seed`, with its
/// gradient: `(value, d/dx, d/dy)`.
///
/// The value is the same as `fbm_gradient` gives, up to rounding. The gradient
/// is the rate of change per unit of `position`, along each axis.
///
/// `octaves` sets how many octaves to sum: `0` gives `0`, and values above 24
/// count as 24. `gain` is the amplitude of each octave relative to the one
/// before, from `0` to `1`. The sum is divided by the total amplitude, so it is
/// at most `sqrt(2) / 2`, about `0.7071`, in magnitude, up to rounding.
///
/// `lacunarity` is each octave's frequency relative to the one before, at least
/// `1`; values just off `2`, such as `2.03`, keep octave lattices from lining up.
/// `rotation` turns each octave relative to the one before.
///
/// Requires, where `n` is the number of octaves summed:
/// - `rotation` to be a rotation matrix (orthonormal), so it doesn't stretch
///   the noise;
/// - `lacunarity^(n - 1)` at most 2^30;
/// - finite `position` with `|position| * lacunarity^(n - 1)` below 2^30, so
///   every octave's position is within `gradient_noise`'s domain.
///
/// Detail fades far from the origin, as `f32` spacing grows: an octave
/// position of 2^16 is already rounded to 2^-7 of a cell. Use
/// `fbm_gradient_split` there.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family fbm_gradient_grad
/// @variant type=vec2f
@must_use
public fn fbm_gradient_grad_vec2f(
    position: vec2f,
    seed: u32,
    octaves: u32,
    lacunarity: f32,
    gain: f32,
    rotation: mat2x2f,
) -> vec3f {
    return fbm_sum(position, seed, octaves, lacunarity, gain, rotation);
}
