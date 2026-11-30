// Generated from src/shaders/rand/sequence.wesl.j2. Do not edit.
//! Repeatable sample points that fill [0, 1) with fewer clumps and gaps than random
//! samples. These are called low-discrepancy sequences.
//!
//! Pass a sample index to get a point with every component in [0, 1). Consecutive
//! indices spread points across the range, helping averages over the first `n`
//! samples usually converge faster. Use them for sample patterns, stratified
//! jitter, or numerical integration. The same index always gives the same point.
//!
//! - `van_der_corput` produces the base 2 sequence `0`, `0.5`, `0.25`, `0.75`, and
//!   so on. `radical_inverse_base3`, `radical_inverse_base5` and
//!   `radical_inverse_base7` use the same construction in bases 3, 5 and 7.
//! - `halton` combines bases 2, 3, 5 and 7 into points with two to four dimensions.
//! - `kronecker` adds a fixed step for each index and wraps at one. `r1` and `r2`
//!   use steps from Martin Roberts' R sequences, which spread points well for
//!   every number of samples.
//!
//! Offset or scramble a sequence when using it for several independent purposes.
//! For example, use a different `offset` with `kronecker` for each purpose.

// Provenance:
//
// The steps used by `r1` and `r2` follow Martin Roberts, "The Unreasonable Effectiveness of
// Quasirandom Sequences", 2018,
// https://extremelearning.com.au/unreasonable-effectiveness-of-quasirandom-sequences/:
// R2 uses `g^-k` for component `k`, where the plastic number `g` is the real
// root of `x^3 = x + 1`. R1 uses the golden ratio. To store these steps as
// fixed-point integers, multiply by 2^32 and round to the nearest integer.

import fisher::hash::float::{
    hash_to_unit_f32,
    hash_to_unit_vec2f,
    hash_to_unit_vec3f,
    hash_to_unit_vec4f
};

/// Returns sample `index` of the base 2 van der Corput sequence. Reverse the binary
/// digits of `index` and place them after the binary point: for example, `6`
/// (binary `110`) becomes binary `0.011`, or `0.375`.
///
/// Returns an exact multiple of 2^-24 in [0, 1). Indices below 2^24 produce distinct,
/// exact values. Only the low 24 bits of `index` are used, so the sequence repeats
/// every 2^24 indices: `index` and `index + 2^24` produce the same value.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `index`.
///
/// @family van_der_corput
/// @variant type=f32
@must_use public fn van_der_corput_f32(index: u32) -> f32 {
    return hash_to_unit_f32(reverseBits(index));
}

/// Returns sample `index` of the base 3 van der Corput sequence. Reverse
/// the base 3 digits of `index` and place them after the point. For example,
/// `index = 1` gives 1/3, and `index = 3` gives 1/9.
///
/// Returns a value in [0, 1). Only the lowest 20 base 3 digits
/// of `index` are used, so the sequence repeats every 3^20 =
/// 3486784401 indices. If rounding would produce `1.0`, returns `0.99999994`,
/// the largest `f32` below it.
///
/// The result is within 7 ULP of the exact reversed-digit value when operations
/// are evaluated in source order.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `index`.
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

/// Returns sample `index` of the base 5 van der Corput sequence. Reverse
/// the base 5 digits of `index` and place them after the point. For example,
/// `index = 1` gives 1/5, and `index = 5` gives 1/25.
///
/// Returns a value in [0, 1). Only the lowest 13 base 5 digits
/// of `index` are used, so the sequence repeats every 5^13 =
/// 1220703125 indices. If rounding would produce `1.0`, returns `0.99999994`,
/// the largest `f32` below it.
///
/// The result is within 7 ULP of the exact reversed-digit value when operations
/// are evaluated in source order.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `index`.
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

/// Returns sample `index` of the base 7 van der Corput sequence. Reverse
/// the base 7 digits of `index` and place them after the point. For example,
/// `index = 1` gives 1/7, and `index = 7` gives 1/49.
///
/// Returns a value in [0, 1). Only the lowest 11 base 7 digits
/// of `index` are used, so the sequence repeats every 7^11 =
/// 1977326743 indices. If rounding would produce `1.0`, returns `0.99999994`,
/// the largest `f32` below it.
///
/// The result is within 7 ULP of the exact reversed-digit value when operations
/// are evaluated in source order.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `index`.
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

/// Returns sample `index` of the 2-dimensional Halton sequence. Each
/// component uses a van der Corput sequence with a different prime base:
/// 2, 3, in component order.
///
/// Every component is in [0, 1). The `x` component uses `van_der_corput_f32(index)`;
/// the others use the corresponding `radical_inverse_base*` functions. Each has
/// its source function's period and accuracy. The `x` component repeats first,
/// every 2^24 indices.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `index`.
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

/// Returns sample `index` of the 3-dimensional Halton sequence. Each
/// component uses a van der Corput sequence with a different prime base:
/// 2, 3, 5, in component order.
///
/// Every component is in [0, 1). The `x` component uses `van_der_corput_f32(index)`;
/// the others use the corresponding `radical_inverse_base*` functions. Each has
/// its source function's period and accuracy. The `x` component repeats first,
/// every 2^24 indices.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `index`.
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

/// Returns sample `index` of the 4-dimensional Halton sequence. Each
/// component uses a van der Corput sequence with a different prime base:
/// 2, 3, 5, 7, in component order.
///
/// Every component is in [0, 1). The `x` component uses `van_der_corput_f32(index)`;
/// the others use the corresponding `radical_inverse_base*` functions. Each has
/// its source function's period and accuracy. The `x` component repeats first,
/// every 2^24 indices.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `index`.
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

/// Returns sample `index` of a sequence that starts at `offset`, adds `step` for
/// each index, and wraps at one. This is a Kronecker sequence. Vectors compute
/// each component separately.
///
/// Pass `step` and `offset` as 32-bit fixed-point fractions: an integer `v` represents
/// `v / 2^32`. The fractional part of `offset + index * step` is computed exactly
/// with wrapping `u32` arithmetic, then converted with `hash_to_unit`. The result
/// is an exact multiple of 2^-24 in [0, 1). The sequence repeats after at most
/// 2^32 indices.
///
/// The choice of `step` controls how evenly points spread. Use a value close to an
/// irrational number that is poorly approximated by fractions, such as the golden
/// ratio's fractional part. Vector steps must not be related by simple fractions.
/// `r1_f32` and `r2_vec2f` provide suitable steps. A random `offset` shifts the whole
/// sequence to give independent-looking copies.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `index`, `step` and `offset`. Arithmetic wraps modulo 2^32.
///
/// @family kronecker
/// @variant type=f32
@must_use public fn kronecker_f32(index: u32, step: u32, offset: u32) -> f32 {
    return hash_to_unit_f32(offset + index * step);
}

/// Returns sample `index` of a sequence that starts at `offset`, adds `step` for
/// each index, and wraps at one. This is a Kronecker sequence. Vectors compute
/// each component separately.
///
/// Pass `step` and `offset` as 32-bit fixed-point fractions: an integer `v` represents
/// `v / 2^32`. The fractional part of `offset + index * step` is computed exactly
/// with wrapping `u32` arithmetic, then converted with `hash_to_unit`. The result
/// is an exact multiple of 2^-24 in [0, 1). The sequence repeats after at most
/// 2^32 indices.
///
/// The choice of `step` controls how evenly points spread. Use a value close to an
/// irrational number that is poorly approximated by fractions, such as the golden
/// ratio's fractional part. Vector steps must not be related by simple fractions.
/// `r1_f32` and `r2_vec2f` provide suitable steps. A random `offset` shifts the whole
/// sequence to give independent-looking copies.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `index`, `step` and `offset`. Arithmetic wraps modulo 2^32.
///
/// @family kronecker
/// @variant type=vec2f
@must_use public fn kronecker_vec2f(index: u32, step: vec2u, offset: vec2u) -> vec2f {
    return hash_to_unit_vec2f(offset + index * step);
}

/// Returns sample `index` of a sequence that starts at `offset`, adds `step` for
/// each index, and wraps at one. This is a Kronecker sequence. Vectors compute
/// each component separately.
///
/// Pass `step` and `offset` as 32-bit fixed-point fractions: an integer `v` represents
/// `v / 2^32`. The fractional part of `offset + index * step` is computed exactly
/// with wrapping `u32` arithmetic, then converted with `hash_to_unit`. The result
/// is an exact multiple of 2^-24 in [0, 1). The sequence repeats after at most
/// 2^32 indices.
///
/// The choice of `step` controls how evenly points spread. Use a value close to an
/// irrational number that is poorly approximated by fractions, such as the golden
/// ratio's fractional part. Vector steps must not be related by simple fractions.
/// `r1_f32` and `r2_vec2f` provide suitable steps. A random `offset` shifts the whole
/// sequence to give independent-looking copies.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `index`, `step` and `offset`. Arithmetic wraps modulo 2^32.
///
/// @family kronecker
/// @variant type=vec3f
@must_use public fn kronecker_vec3f(index: u32, step: vec3u, offset: vec3u) -> vec3f {
    return hash_to_unit_vec3f(offset + index * step);
}

/// Returns sample `index` of a sequence that starts at `offset`, adds `step` for
/// each index, and wraps at one. This is a Kronecker sequence. Vectors compute
/// each component separately.
///
/// Pass `step` and `offset` as 32-bit fixed-point fractions: an integer `v` represents
/// `v / 2^32`. The fractional part of `offset + index * step` is computed exactly
/// with wrapping `u32` arithmetic, then converted with `hash_to_unit`. The result
/// is an exact multiple of 2^-24 in [0, 1). The sequence repeats after at most
/// 2^32 indices.
///
/// The choice of `step` controls how evenly points spread. Use a value close to an
/// irrational number that is poorly approximated by fractions, such as the golden
/// ratio's fractional part. Vector steps must not be related by simple fractions.
/// `r1_f32` and `r2_vec2f` provide suitable steps. A random `offset` shifts the whole
/// sequence to give independent-looking copies.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `index`, `step` and `offset`. Arithmetic wraps modulo 2^32.
///
/// @family kronecker
/// @variant type=vec4f
@must_use public fn kronecker_vec4f(index: u32, step: vec4u, offset: vec4u) -> vec4f {
    return hash_to_unit_vec4f(offset + index * step);
}

/// Returns sample `index` of R1, a one-dimensional Kronecker sequence starting at
/// `0.0`. Its step is the golden ratio's fractional part, about 0.618034, stored
/// as `0x9e3779b9`.
///
/// Equivalent to `kronecker_f32(index, 0x9e3779b9u, 0u)`, with the same exact
/// results and range.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `index`.
///
/// @family r1
/// @variant type=f32
@must_use public fn r1_f32(index: u32) -> f32 {
    return kronecker_f32(index, 0x9e3779b9u, 0u);
}

/// Returns sample `index` of Martin Roberts' R2 sequence, a two-dimensional
/// Kronecker sequence starting at `vec2f(0.0)`. Its steps, about 0.754878 and
/// 0.569840, are the first two negative powers of the plastic number. They are
/// stored as `vec2u(0xc13fa9a9u, 0x91e10da6u)`.
///
/// R2 spreads samples evenly across the unit square without requiring a sample
/// count in advance. It is equivalent to `kronecker_vec2f(index, step, vec2u(0u))`
/// with the steps above, and has the same exact results and range.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `index`.
///
/// @family r2
/// @variant type=vec2f
@must_use public fn r2_vec2f(index: u32) -> vec2f {
    return kronecker_vec2f(index, vec2u(0xc13fa9a9u, 0x91e10da6u), vec2u(0u));
}
