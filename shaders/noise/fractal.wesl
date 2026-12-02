// Generated from src/shaders/noise/fractal.wesl.j2. Do not edit.
//! Fractal sums of noise ([fBm](https://en.wikipedia.org/wiki/Fractional_Brownian_motion)): several octaves of noise at doubling
//! frequencies and shrinking amplitudes, for detail at many scales.
//!
//! - `fbm_gradient_split` sums 2D [gradient noise](https://en.wikipedia.org/wiki/Gradient_noise) from `nibe::noise::gradient`
//!   at a split coordinate, doubling the frequency exactly each octave, so
//!   detail doesn't fade far from the origin.
//! - `fbm_gradient` sums 2D gradient noise at an `f32` position, with any
//!   [lacunarity](https://en.wikipedia.org/wiki/Lacunarity) (frequency ratio) and a rotation between octaves.
//! - `ridged_gradient_split` turns each octave's zero crossings into sharp
//!   crests, for mountain ridges; `turbulence_gradient_split` sums each
//!   octave's magnitude, for billowing clouds and fire.
//! - `eroded_gradient_split` damps each octave where the octaves below it are
//!   steep, for terrain with smooth slopes and detailed valleys and crests.
//! - `warp_gradient_split` samples fBm at a position moved by more fBm, for
//!   swirling, folded patterns.
//! - The `_grad` versions also return the [gradient](https://en.wikipedia.org/wiki/Gradient).
//! - `fractal_octave_seed` and `fractal_octave_offset` give each octave its
//!   own seed and a shift of up to one cell, so octaves don't line up. Use
//!   them to sum any other noise the same way:
//!
//! ```wesl
//! import nibe::noise::fractal::{fractal_octave_offset_vec2f, fractal_octave_seed};
//! import nibe::noise::split::{Split_vec2f, split_double_vec2f, split_translate_vec2f};
//! import nibe::noise::value::value_noise_split_vec2f;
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
//! Every sum is divided by the total amplitude. fBm, turbulence and eroded
//! noise then stay within the range of one octave of 2D gradient noise: at most
//! `sqrt(2) / 2`, about `0.7071`, in magnitude. Ridged noise is from `0` to `1`.

// Provenance: original Nibe code. `fractal_octave_seed` is procgena's
// `derive_seed` (`procgena_terrain::hash`, MIT): the first word of
// `pcg3d(seed, octave, 0x7e44a1d5)`. Ridged noise follows procgena's `ridged`,
// with its weighting by the octave below (after Game-Heightmap-Generator, MIT)
// made a parameter. Eroded noise follows procgena's `fbm` with erosion, after
// Inigo Quilez's derivative-damped fBm; its analytic gradient follows
// procgena's `fbm_slope`.
//
// Eroded domain: over every choice of corner gradients, on a 1/24 grid of each
// cell, 2D gradient noise's gradient reaches 2.07 in magnitude and its Hessian
// 9.18 in norm. So `|S|` is below 2.1 times the sum of at most 24 amplitudes,
// about 51, and `|bend|` below 9.2 times the sum of `2^k` for 24 octaves,
// below 2^28. The largest product in the gradient, `2 * erosion * bend * S` in
// any association, then stays below 2^124 for `erosion` up to 2^90, and
// `erosion * |S|^2` below 2^102.

import nibe::hash::float::{hash_to_unit_vec2f, hash_to_unit_vec3f};
import nibe::hash::integer::pcg3d_vec3u;
import nibe::math::consts::sqrt_2;
import nibe::noise::gradient::{
    gradient_noise_grad_vec2f,
    gradient_noise_split_grad_vec2f,
    gradient_noise_split_hessian_vec2f,
    gradient_noise_split_vec2f,
    gradient_noise_vec2f
};
import nibe::noise::split::{Split_vec2f, split_double_vec2f, split_translate_vec2f};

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

/// Returns ridged fractal 2D gradient noise at split coordinate `p` for
/// `seed`.
///
/// Each octave `n`, sampled as in `fbm_gradient_split`, becomes the crest
/// `r = max(1 - sqrt(2) |n|, 0)^2`: `1` where `n` crosses zero, falling to `0`
/// at the noise's largest magnitude. Each crest is weighted by the one below
/// it, `w = (1 - feedback) + feedback * r_previous`, with `w = 1` for the first
/// octave, so higher octaves add detail along ridges and less in valleys. The
/// result is the sum of `gain^i * r * w`, divided by the total amplitude, from
/// `0` to `1`, up to rounding.
///
/// `octaves` sets how many octaves to sum: `0` gives `0`, and values above 24
/// count as 24. `gain` is the amplitude of each octave relative to the one
/// before, and `feedback` how strongly each crest is weighted by the one below;
/// both from `0` to `1`. procgena's terrain uses `feedback = 0.45`.
///
/// Requires every `p.cell` component from `-2^(31 - n)` to `2^(31 - n) - 1`,
/// where `n` is the number of octaves summed, so every octave's cells stay in
/// the `i32` range. For 8 octaves that is `-2^23` to `2^23 - 1`.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family ridged_gradient_split
/// @variant type=vec2f
@must_use
public fn ridged_gradient_split_vec2f(
    p: Split_vec2f,
    seed: u32,
    octaves: u32,
    gain: f32,
    feedback: f32,
) -> f32 {
    let count = min(octaves, max_octaves);
    if count == 0u {
        return f32(0.0);
    }
    var running = p;
    var amplitude = 1.0;
    var total = 0.0;
    var weight = 1.0;
    var sum = 0.0;
    for(var i = 0u; i < count; i++) {
        // Double before each octave after the first, so the last isn't doubled.
        if i > 0u {
            running = split_double_vec2f(running);
        }
        let q = split_translate_vec2f(running, fractal_octave_offset_vec2f(seed, i));
        let n = gradient_noise_split_vec2f(q, fractal_octave_seed_u32(seed, i));

        // The crest, weighted by the octave below.
        let crest = max(1.0 - sqrt_2 * abs(n), 0.0);
        let r = crest * crest;
        sum += amplitude * r * weight;
        weight = (1.0 - feedback) + feedback * r;
        total += amplitude;
        amplitude *= gain;
    }
    return sum / total;
}

/// Returns ridged fractal 2D gradient noise at split coordinate `p` for
/// `seed`, with its gradient: `(value, d/dx, d/dy)`.
///
/// Each octave `n`, sampled as in `fbm_gradient_split`, becomes the crest
/// `r = max(1 - sqrt(2) |n|, 0)^2`: `1` where `n` crosses zero, falling to `0`
/// at the noise's largest magnitude. Each crest is weighted by the one below
/// it, `w = (1 - feedback) + feedback * r_previous`, with `w = 1` for the first
/// octave, so higher octaves add detail along ridges and less in valleys. The
/// result is the sum of `gain^i * r * w`, divided by the total amplitude, from
/// `0` to `1`, up to rounding.
///
/// The value is the same as `ridged_gradient_split` gives, up to rounding. The
/// gradient is the rate of change per cell of `p`. On a crest, where an
/// octave's noise is exactly `0`, the result has no gradient; there the
/// function leaves out that octave's slope.
///
/// `octaves` sets how many octaves to sum: `0` gives `0`, and values above 24
/// count as 24. `gain` is the amplitude of each octave relative to the one
/// before, and `feedback` how strongly each crest is weighted by the one below;
/// both from `0` to `1`. procgena's terrain uses `feedback = 0.45`.
///
/// Requires every `p.cell` component from `-2^(31 - n)` to `2^(31 - n) - 1`,
/// where `n` is the number of octaves summed, so every octave's cells stay in
/// the `i32` range. For 8 octaves that is `-2^23` to `2^23 - 1`.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family ridged_gradient_split_grad
/// @variant type=vec2f
@must_use
public fn ridged_gradient_split_grad_vec2f(
    p: Split_vec2f,
    seed: u32,
    octaves: u32,
    gain: f32,
    feedback: f32,
) -> vec3f {
    let count = min(octaves, max_octaves);
    if count == 0u {
        return vec3f(0.0);
    }
    var running = p;
    var amplitude = 1.0;
    var total = 0.0;
    var weight = 1.0;
    var sum = 0.0;
    var frequency = 1.0;
    var gradient = vec2f(0.0);
    var weight_slope = vec2f(0.0);
    for(var i = 0u; i < count; i++) {
        // Double before each octave after the first, so the last isn't doubled.
        if i > 0u {
            running = split_double_vec2f(running);
            frequency *= 2.0;
        }
        let q = split_translate_vec2f(running, fractal_octave_offset_vec2f(seed, i));
        // This octave's noise, and its gradient per cell of `p`.
        let octave = gradient_noise_split_grad_vec2f(q, fractal_octave_seed_u32(seed, i));
        let n = octave.x;
        let dn = frequency * octave.yz;

        // The crest, weighted by the octave below.
        let crest = max(1.0 - sqrt_2 * abs(n), 0.0);
        let r = crest * crest;
        sum += amplitude * r * weight;
        // `r` has slope `2 crest * -sqrt(2) sign(n) dn` where `crest > 0`, and
        // is flat elsewhere.
        let r_slope = select(vec2f(0.0), (-2.0 * sqrt_2 * crest * sign(n)) * dn, crest > 0.0);
        gradient += amplitude * (r_slope * weight + r * weight_slope);
        weight_slope = feedback * r_slope;
        weight = (1.0 - feedback) + feedback * r;
        total += amplitude;
        amplitude *= gain;
    }
    return vec3f(sum, gradient) / total;
}

/// Returns turbulence from 2D gradient noise at split coordinate `p` for
/// `seed`.
///
/// Each octave is sampled as in `fbm_gradient_split`, and its magnitude `|n|`
/// is summed with amplitude `gain^i`. The sum is divided by the total
/// amplitude, so the result is from `0` to `sqrt(2) / 2`, about `0.7071`, up to
/// rounding.
///
/// `octaves` sets how many octaves to sum: `0` gives `0`, and values above 24
/// count as 24. `gain` is the amplitude of each octave relative to the one
/// before, from `0` to `1`.
///
/// Requires every `p.cell` component from `-2^(31 - n)` to `2^(31 - n) - 1`,
/// where `n` is the number of octaves summed, so every octave's cells stay in
/// the `i32` range. For 8 octaves that is `-2^23` to `2^23 - 1`.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family turbulence_gradient_split
/// @variant type=vec2f
@must_use
public fn turbulence_gradient_split_vec2f(
    p: Split_vec2f,
    seed: u32,
    octaves: u32,
    gain: f32,
) -> f32 {
    let count = min(octaves, max_octaves);
    if count == 0u {
        return f32(0.0);
    }
    var running = p;
    var amplitude = 1.0;
    var total = 0.0;
    var sum = 0.0;
    for(var i = 0u; i < count; i++) {
        // Double before each octave after the first, so the last isn't doubled.
        if i > 0u {
            running = split_double_vec2f(running);
        }
        let q = split_translate_vec2f(running, fractal_octave_offset_vec2f(seed, i));
        let n = gradient_noise_split_vec2f(q, fractal_octave_seed_u32(seed, i));

        sum += amplitude * abs(n);
        total += amplitude;
        amplitude *= gain;
    }
    return sum / total;
}

/// Returns turbulence from 2D gradient noise at split coordinate `p` for
/// `seed`, with its gradient: `(value, d/dx, d/dy)`.
///
/// Each octave is sampled as in `fbm_gradient_split`, and its magnitude `|n|`
/// is summed with amplitude `gain^i`. The sum is divided by the total
/// amplitude, so the result is from `0` to `sqrt(2) / 2`, about `0.7071`, up to
/// rounding.
///
/// The value is the same as `turbulence_gradient_split` gives, up to rounding.
/// The gradient is the rate of change per cell of `p`. Where an octave's noise
/// is exactly `0`, the result has no gradient; there the function leaves out
/// that octave's slope.
///
/// `octaves` sets how many octaves to sum: `0` gives `0`, and values above 24
/// count as 24. `gain` is the amplitude of each octave relative to the one
/// before, from `0` to `1`.
///
/// Requires every `p.cell` component from `-2^(31 - n)` to `2^(31 - n) - 1`,
/// where `n` is the number of octaves summed, so every octave's cells stay in
/// the `i32` range. For 8 octaves that is `-2^23` to `2^23 - 1`.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family turbulence_gradient_split_grad
/// @variant type=vec2f
@must_use
public fn turbulence_gradient_split_grad_vec2f(
    p: Split_vec2f,
    seed: u32,
    octaves: u32,
    gain: f32,
) -> vec3f {
    let count = min(octaves, max_octaves);
    if count == 0u {
        return vec3f(0.0);
    }
    var running = p;
    var amplitude = 1.0;
    var total = 0.0;
    var sum = 0.0;
    var frequency = 1.0;
    var gradient = vec2f(0.0);
    for(var i = 0u; i < count; i++) {
        // Double before each octave after the first, so the last isn't doubled.
        if i > 0u {
            running = split_double_vec2f(running);
            frequency *= 2.0;
        }
        let q = split_translate_vec2f(running, fractal_octave_offset_vec2f(seed, i));
        // This octave's noise, and its gradient per cell of `p`.
        let octave = gradient_noise_split_grad_vec2f(q, fractal_octave_seed_u32(seed, i));
        let n = octave.x;
        let dn = frequency * octave.yz;

        sum += amplitude * abs(n);
        gradient += amplitude * sign(n) * dn;
        total += amplitude;
        amplitude *= gain;
    }
    return vec3f(sum, gradient) / total;
}

/// Returns derivative-damped ("eroded") fractal 2D gradient noise at split
/// coordinate `p` for `seed`.
///
/// Each octave is sampled as in `fbm_gradient_split`, and damped where the
/// octaves up to it are steep: octave `i` adds `gain^i * n / (1 + erosion * |S|^2)`,
/// where `S` sums `gain^k` times each octave's own gradient, in that octave's
/// cells, for octaves `k` up to `i`. Slopes stay smooth while valleys and
/// crests keep their detail, as on eroded terrain. The sum is divided by the
/// total amplitude, so it is at most `sqrt(2) / 2`, about `0.7071`, in
/// magnitude, up to rounding. Damping lowers the typical amplitude; `erosion`
/// of `0` gives the same noise as `fbm_gradient_split`, up to rounding.
///
/// `octaves` sets how many octaves to sum: `0` gives `0`, and values above 24
/// count as 24. `gain` is the amplitude of each octave relative to the one
/// before, from `0` to `1`. `erosion` is the strength of the damping, from
/// `0` to 2^90.
///
/// Requires every `p.cell` component from `-2^(31 - n)` to `2^(31 - n) - 1`,
/// where `n` is the number of octaves summed, so every octave's cells stay in
/// the `i32` range. For 8 octaves that is `-2^23` to `2^23 - 1`.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family eroded_gradient_split
/// @variant type=vec2f
@must_use
public fn eroded_gradient_split_vec2f(
    p: Split_vec2f,
    seed: u32,
    octaves: u32,
    gain: f32,
    erosion: f32,
) -> f32 {
    let count = min(octaves, max_octaves);
    if count == 0u {
        return f32(0.0);
    }
    var running = p;
    var amplitude = 1.0;
    var total = 0.0;
    var sum = 0.0;
    var slope = vec2f(0.0);
    for(var i = 0u; i < count; i++) {
        // Double before each octave after the first, so the last isn't doubled.
        if i > 0u {
            running = split_double_vec2f(running);
        }
        let q = split_translate_vec2f(running, fractal_octave_offset_vec2f(seed, i));
        let octave_seed = fractal_octave_seed_u32(seed, i);
        let octave = gradient_noise_split_grad_vec2f(q, octave_seed);

        // Damp this octave by the slope of the octaves up to it, measured in
        // each octave's own cells.
        slope += amplitude * octave.yz;
        let inverse_damping = 1.0 / (1.0 + erosion * dot(slope, slope));
        sum += amplitude * octave.x * inverse_damping;
        total += amplitude;
        amplitude *= gain;
    }
    return sum / total;
}

/// Returns derivative-damped ("eroded") fractal 2D gradient noise at split
/// coordinate `p` for `seed`, with its gradient: `(value, d/dx, d/dy)`.
///
/// Each octave is sampled as in `fbm_gradient_split`, and damped where the
/// octaves up to it are steep: octave `i` adds `gain^i * n / (1 + erosion * |S|^2)`,
/// where `S` sums `gain^k` times each octave's own gradient, in that octave's
/// cells, for octaves `k` up to `i`. Slopes stay smooth while valleys and
/// crests keep their detail, as on eroded terrain. The sum is divided by the
/// total amplitude, so it is at most `sqrt(2) / 2`, about `0.7071`, in
/// magnitude, up to rounding. Damping lowers the typical amplitude; `erosion`
/// of `0` gives the same noise as `fbm_gradient_split`, up to rounding.
///
/// The value is the same as `eroded_gradient_split` gives, up to rounding. The
/// gradient is the full analytic derivative, per cell of `p`: it includes the
/// damping's own rate of change, from each octave's second derivatives.
///
/// `octaves` sets how many octaves to sum: `0` gives `0`, and values above 24
/// count as 24. `gain` is the amplitude of each octave relative to the one
/// before, from `0` to `1`. `erosion` is the strength of the damping, from
/// `0` to 2^90.
///
/// Requires every `p.cell` component from `-2^(31 - n)` to `2^(31 - n) - 1`,
/// where `n` is the number of octaves summed, so every octave's cells stay in
/// the `i32` range. For 8 octaves that is `-2^23` to `2^23 - 1`.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family eroded_gradient_split_grad
/// @variant type=vec2f
@must_use
public fn eroded_gradient_split_grad_vec2f(
    p: Split_vec2f,
    seed: u32,
    octaves: u32,
    gain: f32,
    erosion: f32,
) -> vec3f {
    let count = min(octaves, max_octaves);
    if count == 0u {
        return vec3f(0.0);
    }
    var running = p;
    var amplitude = 1.0;
    var total = 0.0;
    var sum = 0.0;
    var slope = vec2f(0.0);
    var frequency = 1.0;
    var gradient = vec2f(0.0);
    // The rate of change of `slope` per cell of `p`, a symmetric matrix held
    // as `(xx, xy, yy)`.
    var bend = vec3f(0.0);
    for(var i = 0u; i < count; i++) {
        // Double before each octave after the first, so the last isn't doubled.
        if i > 0u {
            running = split_double_vec2f(running);
            frequency *= 2.0;
        }
        let q = split_translate_vec2f(running, fractal_octave_offset_vec2f(seed, i));
        let octave_seed = fractal_octave_seed_u32(seed, i);
        let octave = gradient_noise_split_grad_vec2f(q, octave_seed);

        // Damp this octave by the slope of the octaves up to it, measured in
        // each octave's own cells.
        slope += amplitude * octave.yz;
        let inverse_damping = 1.0 / (1.0 + erosion * dot(slope, slope));
        sum += amplitude * octave.x * inverse_damping;

        // The octave's own gradient per cell of `p`, plus the damping's rate
        // of change: `d/dp (1 / D) = -2 erosion (bend * slope) / D^2`.
        // `erosion * inverse_damping` stays finite however large `erosion` is.
        bend += amplitude * frequency * gradient_noise_split_hessian_vec2f(q, octave_seed);
        let bend_slope = vec2f(
                bend.x * slope.x + bend.y * slope.y,
                bend.y * slope.x + bend.z * slope.y,
            );
        let damping_slope = (-2.0 * erosion * inverse_damping) * inverse_damping * bend_slope;
        gradient += amplitude
            * (frequency * octave.yz * inverse_damping + octave.x * damping_slope);
        total += amplitude;
        amplitude *= gain;
    }
    return vec3f(sum, gradient) / total;
}

/// Returns domain-warped fractal 2D gradient noise at split coordinate `p` for
/// `seed`: fBm sampled at a position moved by more fBm, for swirling, folded
/// patterns such as marble, smoke or eroded rock.
///
/// The position is first moved by `strength` times two fBm samples: one at `p`
/// shifted by `offset_x`, for the x displacement, and one at `p` shifted by
/// `offset_y`, for the y displacement. The result is `fbm_gradient_split` at
/// the moved position. All three samples use `seed`, `octaves` and `gain`; pick
/// offsets several cells apart, such as `(5.2, 1.3)` and `(-17.7, 9.2)`, so the
/// samples are unrelated. `strength` is in cells: each displacement is at most
/// `0.7071 * |strength|`. The result is at most `sqrt(2) / 2`, about `0.7071`,
/// in magnitude, up to rounding.
///
/// `octaves` sets how many octaves to sum: `0` gives `0`, and values above 24
/// count as 24. `gain` is the amplitude of each octave relative to the one
/// before, from `0` to `1`.
///
/// Requires, where `n` is the number of octaves summed:
/// - finite `offset_x`, `offset_y` and `strength`, with `|strength|` at most
///   2^20;
/// - every `p.cell` component, moved by up to `|offset_x| + 1`, by up to
///   `|offset_y| + 1`, and by up to `|strength| + 1`, still from `-2^(31 - n)`
///   to `2^(31 - n) - 1`, so every sample is within `fbm_gradient_split`'s
///   domain.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family warp_gradient_split
/// @variant type=vec2f
@must_use
public fn warp_gradient_split_vec2f(
    p: Split_vec2f,
    seed: u32,
    octaves: u32,
    gain: f32,
    strength: f32,
    offset_x: vec2f,
    offset_y: vec2f,
) -> f32 {
    let warp_x = fbm_gradient_split_vec2f(split_translate_vec2f(p, offset_x), seed, octaves, gain);
    let warp_y = fbm_gradient_split_vec2f(split_translate_vec2f(p, offset_y), seed, octaves, gain);
    return fbm_gradient_split_vec2f(
            split_translate_vec2f(p, strength * vec2f(warp_x, warp_y)),
            seed,
            octaves,
            gain,
        );
}

/// Returns domain-warped fractal 2D gradient noise at split coordinate `p` for
/// `seed`, with its gradient: `(value, d/dx, d/dy)`.
///
/// The value is the same as `warp_gradient_split` gives, up to rounding. The
/// gradient is the full analytic derivative per cell of `p`, by the chain
/// rule: it includes how the displacement changes with `p`.
///
/// The position is first moved by `strength` times two fBm samples: one at `p`
/// shifted by `offset_x`, for the x displacement, and one at `p` shifted by
/// `offset_y`, for the y displacement. The result is `fbm_gradient_split` at
/// the moved position. All three samples use `seed`, `octaves` and `gain`; pick
/// offsets several cells apart, such as `(5.2, 1.3)` and `(-17.7, 9.2)`, so the
/// samples are unrelated. `strength` is in cells: each displacement is at most
/// `0.7071 * |strength|`. The result is at most `sqrt(2) / 2`, about `0.7071`,
/// in magnitude, up to rounding.
///
/// `octaves` sets how many octaves to sum: `0` gives `0`, and values above 24
/// count as 24. `gain` is the amplitude of each octave relative to the one
/// before, from `0` to `1`.
///
/// Requires, where `n` is the number of octaves summed:
/// - finite `offset_x`, `offset_y` and `strength`, with `|strength|` at most
///   2^20;
/// - every `p.cell` component, moved by up to `|offset_x| + 1`, by up to
///   `|offset_y| + 1`, and by up to `|strength| + 1`, still from `-2^(31 - n)`
///   to `2^(31 - n) - 1`, so every sample is within `fbm_gradient_split`'s
///   domain.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family warp_gradient_split_grad
/// @variant type=vec2f
@must_use
public fn warp_gradient_split_grad_vec2f(
    p: Split_vec2f,
    seed: u32,
    octaves: u32,
    gain: f32,
    strength: f32,
    offset_x: vec2f,
    offset_y: vec2f,
) -> vec3f {
    let warp_x = fbm_split_sum(split_translate_vec2f(p, offset_x), seed, octaves, gain);
    let warp_y = fbm_split_sum(split_translate_vec2f(p, offset_y), seed, octaves, gain);
    let f = fbm_split_sum(
            split_translate_vec2f(p, strength * vec2f(warp_x.x, warp_y.x)),
            seed,
            octaves,
            gain,
        );

    // The moved position is `p + strength * (warp_x, warp_y)`, so the gradient
    // by `p` is `f`'s own gradient plus `strength` times each displacement's
    // gradient, weighted by `f`'s rate of change along that displacement.
    return vec3f(f.x, f.yz + strength * (f.y * warp_x.yz + f.z * warp_y.yz));
}
