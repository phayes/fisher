// Generated from src/shaders/rand/sequence.wesl.j2. Do not edit.
//! [Low-discrepancy sequences](https://en.wikipedia.org/wiki/Low-discrepancy_sequence) cover [0, 1) more evenly than random points, for sample
//! patterns, jitter and [numerical integration](https://en.wikipedia.org/wiki/Quasi-Monte_Carlo_method). Each sample index gives a repeatable point.
//!
//! - `van_der_corput`: one dimension, base 2 (`0`, `0.5`, `0.25`, `0.75`, ...).
//! - `radical_inverse_base3`: one dimension, base 3.
//! - `radical_inverse_base5`: one dimension, base 5.
//! - `radical_inverse_base7`: one dimension, base 7.
//! - `halton`: two to four dimensions, one prime base per component.
//! - `kronecker`: a starting point plus a fixed step per index, wrapping at one.
//! - `r1`: one-dimensional [Kronecker sequence](https://en.wikipedia.org/wiki/Low-discrepancy_sequence#Additive_recurrence) for any sample count.
//! - `r2`: two-dimensional Kronecker sequence for any sample count.
//! - `fibonacci_sphere`: `count` directions spread evenly over the unit sphere,
//!   rather than points in [0, 1).
//!
//! To use one sequence for several independent purposes, give each a different
//! `kronecker` `offset`.

// Provenance:
//
// The steps used by `r1` and `r2` follow Martin Roberts, "The Unreasonable Effectiveness of
// Quasirandom Sequences", 2018,
// https://extremelearning.com.au/unreasonable-effectiveness-of-quasirandom-sequences/:
// R2 uses `g^-k` for component `k`, where the plastic number `g` is the real
// root of `x^3 = x + 1`. R1 uses the golden ratio. To store these steps as
// fixed-point integers, multiply by 2^32 and round to the nearest integer.

import nibe::hash::float::{
    hash_to_signed_unit_f32,
    hash_to_unit_f32,
    hash_to_unit_vec2f,
    hash_to_unit_vec3f,
    hash_to_unit_vec4f
};

// The largest `f32` below pi, about 3.14159250 (bits `0x40490fda`). Scaling by
// this value keeps angles in [-pi, pi], where WGSL bounds `cos` and `sin` error.
const below_pi: f32 = 3.1415925025939941;

/// Returns sample `index` of the base 2 [van der Corput sequence](https://en.wikipedia.org/wiki/Van_der_Corput_sequence): the binary digits of
/// `index` mirrored after the binary point. For example, `6` (binary `110`) gives
/// binary `0.011`, which is `0.375`.
///
/// - The result is an exact multiple of 2^-24 in [0, 1).
/// - Only the low 24 bits of `index` are used, so the sequence repeats every 2^24
///   indices. Indices below 2^24 give exact, distinct values.
///
/// @family van_der_corput
/// @variant type=f32
@must_use public fn van_der_corput_f32(index: u32) -> f32 {
    return hash_to_unit_f32(reverseBits(index));
}

/// Returns sample `index` of the base 3 van der Corput sequence: the base
/// 3 digits of `index` mirrored after the point. For example, `index = 1`
/// gives 1/3, and `index = 3` gives 1/9.
///
/// - Only the lowest 20 base 3 digits of `index` are used, so the
///   sequence repeats every 3^20 = 3486784401 indices.
/// - The result is in [0, 1), within 7 ULP (float spacings) of the exact mirrored
///   value of those digits when evaluated in source order. A result that would round
///   to `1.0` is returned as `0.99999994`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
@must_use public fn radical_inverse_base3_f32(index: u32) -> f32 {
    // Store the reversed digits in `mirrored` and their scale in `denominator`,
    // a power of 3. Both are at most 3486784401, which fits in a `u32`.
    var remaining = index % 3486784401u;
    var mirrored = 0u;
    var denominator = 1u;
    while remaining != 0u {
        mirrored = mirrored * 3u + remaining % 3u;
        denominator *= 3u;
        remaining /= 3u;
    }
    return min(f32(mirrored) / f32(denominator), 0.99999994);
}

/// Returns sample `index` of the base 5 van der Corput sequence: the base
/// 5 digits of `index` mirrored after the point. For example, `index = 1`
/// gives 1/5, and `index = 5` gives 1/25.
///
/// - Only the lowest 13 base 5 digits of `index` are used, so the
///   sequence repeats every 5^13 = 1220703125 indices.
/// - The result is in [0, 1), within 7 ULP (float spacings) of the exact mirrored
///   value of those digits when evaluated in source order. A result that would round
///   to `1.0` is returned as `0.99999994`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
@must_use public fn radical_inverse_base5_f32(index: u32) -> f32 {
    // Store the reversed digits in `mirrored` and their scale in `denominator`,
    // a power of 5. Both are at most 1220703125, which fits in a `u32`.
    var remaining = index % 1220703125u;
    var mirrored = 0u;
    var denominator = 1u;
    while remaining != 0u {
        mirrored = mirrored * 5u + remaining % 5u;
        denominator *= 5u;
        remaining /= 5u;
    }
    return min(f32(mirrored) / f32(denominator), 0.99999994);
}

/// Returns sample `index` of the base 7 van der Corput sequence: the base
/// 7 digits of `index` mirrored after the point. For example, `index = 1`
/// gives 1/7, and `index = 7` gives 1/49.
///
/// - Only the lowest 11 base 7 digits of `index` are used, so the
///   sequence repeats every 7^11 = 1977326743 indices.
/// - The result is in [0, 1), within 7 ULP (float spacings) of the exact mirrored
///   value of those digits when evaluated in source order. A result that would round
///   to `1.0` is returned as `0.99999994`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
@must_use public fn radical_inverse_base7_f32(index: u32) -> f32 {
    // Store the reversed digits in `mirrored` and their scale in `denominator`,
    // a power of 7. Both are at most 1977326743, which fits in a `u32`.
    var remaining = index % 1977326743u;
    var mirrored = 0u;
    var denominator = 1u;
    while remaining != 0u {
        mirrored = mirrored * 7u + remaining % 7u;
        denominator *= 7u;
        remaining /= 7u;
    }
    return min(f32(mirrored) / f32(denominator), 0.99999994);
}

/// Returns sample `index` of the 2-dimensional [Halton sequence](https://en.wikipedia.org/wiki/Halton_sequence), using bases
/// 2, 3 for the components in order.
///
/// Component `x` is `van_der_corput_f32(index)` and the others are the matching
/// `radical_inverse_base*` results, with the same ranges, accuracy and periods.
/// Component `x` repeats soonest, every 2^24 indices.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family halton
/// @variant type=vec2f
@must_use public fn halton_vec2f(index: u32) -> vec2f {
    return vec2f(van_der_corput_f32(index), radical_inverse_base3_f32(index));
}

/// Returns sample `index` of the 3-dimensional [Halton sequence](https://en.wikipedia.org/wiki/Halton_sequence), using bases
/// 2, 3, 5 for the components in order.
///
/// Component `x` is `van_der_corput_f32(index)` and the others are the matching
/// `radical_inverse_base*` results, with the same ranges, accuracy and periods.
/// Component `x` repeats soonest, every 2^24 indices.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family halton
/// @variant type=vec3f
@must_use public fn halton_vec3f(index: u32) -> vec3f {
    return vec3f(
            van_der_corput_f32(index),
            radical_inverse_base3_f32(index),
            radical_inverse_base5_f32(index),
        );
}

/// Returns sample `index` of the 4-dimensional [Halton sequence](https://en.wikipedia.org/wiki/Halton_sequence), using bases
/// 2, 3, 5, 7 for the components in order.
///
/// Component `x` is `van_der_corput_f32(index)` and the others are the matching
/// `radical_inverse_base*` results, with the same ranges, accuracy and periods.
/// Component `x` repeats soonest, every 2^24 indices.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family halton
/// @variant type=vec4f
@must_use public fn halton_vec4f(index: u32) -> vec4f {
    return vec4f(
            van_der_corput_f32(index),
            radical_inverse_base3_f32(index),
            radical_inverse_base5_f32(index),
            radical_inverse_base7_f32(index),
        );
}

/// Returns the fractional part of `offset + index * step`: sample `index` of the
/// Kronecker sequence that starts at `offset` and moves by `step` per index.
///
/// - `step` and `offset` are fractions in 32-bit fixed point: `v` stands for
///   `v / 2^32`.
/// - The result is that fraction rounded down to a multiple of 2^-24, in [0, 1). The
///   sequence repeats after at most 2^32 indices.
/// - Points spread evenly only for a good `step`, such as the golden ratio's
///   fractional part. Vector components need unrelated steps. `r1_f32` and
///   `r2_vec2f` use good steps.
/// - A random `offset` gives an independent-looking copy of the sequence.
///
/// @family kronecker
/// @variant type=f32
@must_use public fn kronecker_f32(index: u32, step: u32, offset: u32) -> f32 {
    return hash_to_unit_f32(offset + index * step);
}

/// Returns the fractional part of `offset + index * step`: sample `index` of the
/// Kronecker sequence that starts at `offset` and moves by `step` per index.
///
/// Works on each component separately.
///
/// - `step` and `offset` are fractions in 32-bit fixed point: `v` stands for
///   `v / 2^32`.
/// - The result is that fraction rounded down to a multiple of 2^-24, in [0, 1). The
///   sequence repeats after at most 2^32 indices.
/// - Points spread evenly only for a good `step`, such as the golden ratio's
///   fractional part. Vector components need unrelated steps. `r1_f32` and
///   `r2_vec2f` use good steps.
/// - A random `offset` gives an independent-looking copy of the sequence.
///
/// @family kronecker
/// @variant type=vec2f
@must_use public fn kronecker_vec2f(index: u32, step: vec2u, offset: vec2u) -> vec2f {
    return hash_to_unit_vec2f(offset + index * step);
}

/// Returns the fractional part of `offset + index * step`: sample `index` of the
/// Kronecker sequence that starts at `offset` and moves by `step` per index.
///
/// Works on each component separately.
///
/// - `step` and `offset` are fractions in 32-bit fixed point: `v` stands for
///   `v / 2^32`.
/// - The result is that fraction rounded down to a multiple of 2^-24, in [0, 1). The
///   sequence repeats after at most 2^32 indices.
/// - Points spread evenly only for a good `step`, such as the golden ratio's
///   fractional part. Vector components need unrelated steps. `r1_f32` and
///   `r2_vec2f` use good steps.
/// - A random `offset` gives an independent-looking copy of the sequence.
///
/// @family kronecker
/// @variant type=vec3f
@must_use public fn kronecker_vec3f(index: u32, step: vec3u, offset: vec3u) -> vec3f {
    return hash_to_unit_vec3f(offset + index * step);
}

/// Returns the fractional part of `offset + index * step`: sample `index` of the
/// Kronecker sequence that starts at `offset` and moves by `step` per index.
///
/// Works on each component separately.
///
/// - `step` and `offset` are fractions in 32-bit fixed point: `v` stands for
///   `v / 2^32`.
/// - The result is that fraction rounded down to a multiple of 2^-24, in [0, 1). The
///   sequence repeats after at most 2^32 indices.
/// - Points spread evenly only for a good `step`, such as the golden ratio's
///   fractional part. Vector components need unrelated steps. `r1_f32` and
///   `r2_vec2f` use good steps.
/// - A random `offset` gives an independent-looking copy of the sequence.
///
/// @family kronecker
/// @variant type=vec4f
@must_use public fn kronecker_vec4f(index: u32, step: vec4u, offset: vec4u) -> vec4f {
    return hash_to_unit_vec4f(offset + index * step);
}

/// Returns sample `index` of the R1 sequence: `kronecker_f32(index, 0x9e3779b9u, 0u)`,
/// whose step is the [golden ratio](https://en.wikipedia.org/wiki/Golden_ratio)'s fractional part, about 0.618034.
///
/// @family r1
/// @variant type=f32
@must_use public fn r1_f32(index: u32) -> f32 {
    return kronecker_f32(index, 0x9e3779b9u, 0u);
}

/// Returns sample `index` of Martin Roberts' R2 sequence:
/// `kronecker_vec2f(index, vec2u(0xc13fa9a9u, 0x91e10da6u), vec2u(0u))`.
///
/// R2 covers the unit square evenly for any number of samples, so you don't need to
/// choose a sample count in advance. Its steps are about 0.754878 and 0.569840.
///
/// @family r2
/// @variant type=vec2f
@must_use public fn r2_vec2f(index: u32) -> vec2f {
    return kronecker_vec2f(index, vec2u(0xc13fa9a9u, 0x91e10da6u), vec2u(0u));
}

/// Returns direction `index` of `count` unit directions spread evenly over the
/// sphere, on a [Fibonacci spiral](https://en.wikipedia.org/wiki/Fibonacci_sphere).
///
/// Requires `0 < count` and `index < count`.
///
/// - Heights along `z` are evenly spaced: `z = 1 - (2 * index + 1) / count`. Index
///   `0` is nearest `(0, 0, 1)` and index `count - 1` nearest `(0, 0, -1)`.
/// - Each index turns a further [golden angle](https://en.wikipedia.org/wiki/Golden_angle) (about 137.5°) around `z`,
///   measured from `+x` toward `+y`. Index `0` points toward `+x`.
/// - The result's length is within 0.001 of 1, the error WGSL allows in `cos` and
///   `sin`.
/// - From `index = 2^23`, `2 * index + 1` is rounded to an `f32`, so neighbouring
///   indices can share a height. The directions still have unit length.
///
/// @family fibonacci_sphere
/// @variant type=vec3f
@must_use public fn fibonacci_sphere_vec3f(index: u32, count: u32) -> vec3f {
    // `t = 1 - z` runs from near 0 to near 2. The ring radius sqrt(1 - z^2) is
    // written as sqrt(t * (2 - t)), which avoids cancellation near the poles.
    let t = (2.0 * f32(index) + 1.0) / f32(count);
    let ring = sqrt(max(t * (2.0 - t), 0.0));

    // The step is 2 - golden ratio turns, rounded to a 32-bit fixed-point
    // fraction (0x61c88647 / 2^32). Multiplying it by `index` wraps exactly, so
    // large indices lose no precision, though the step itself is not irrational.
    // Reading the fraction as signed gives the same angle, wrapped to [-pi, pi).
    let angle = below_pi * hash_to_signed_unit_f32(index * 0x61c88647u);
    return vec3f(ring * cos(angle), ring * sin(angle), 1.0 - t);
}
