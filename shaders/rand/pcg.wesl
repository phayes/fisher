// Generated from src/shaders/rand/pcg.wesl.j2. Do not edit.
//! PCG32 produces a repeatable sequence of values, matching the reference C and C++
//! `pcg32` generator, with a period of 2^64 draws. Keep a `Pcg32` in a function-scope
//! `var` and pass `&rng` to draw or skip values:
//!
//! - `pcg32_from_seed`: create a generator from a seed on the default stream.
//! - `pcg32_from_seed_stream`: also choose a stream (a separate sequence).
//! - `pcg32_next_u32`: any `u32`.
//! - `pcg32_next_f32`: an `f32` in [0, 1).
//! - `pcg32_next_bounded_u32`: a `u32` from `0` to `bound - 1`.
//! - `pcg32_next_range_f32`: an `f32` from `low` to `high`.
//! - `pcg32_next_normal_pair_vec2f`: two normally distributed values.
//! - `pcg32_advance`: skip ahead without drawing.
//!
//! The same seed and stream always give the same sequence. For one or a few values
//! derived from an index, use `pcg_u32` in `fisher::hash::integer`. Neither is
//! cryptographic. To transform existing random bits into these distributions, use
//! `fisher::rand::distribution`.
//!
//! This example gives each invocation its own generator, seeded from a hash of its
//! index and a caller-chosen seed, then draws a `u32`, a value in a range and a pair
//! of normal values:
//!
//! ```wesl
//! import fisher::hash::integer::hash_combine_u32;
//! import fisher::rand::pcg::{
//!     pcg32_from_seed,
//!     pcg32_next_normal_pair_vec2f,
//!     pcg32_next_range_f32,
//!     pcg32_next_u32,
//! };
//!
//! fn sample(index: u32, user_seed: u32) -> vec4f {
//!     var rng = pcg32_from_seed(vec2u(hash_combine_u32(user_seed, index), 0u));
//!     let id = pcg32_next_u32(&rng);
//!     let height = pcg32_next_range_f32(&rng, -1.0, 1.0);
//!     let offset = pcg32_next_normal_pair_vec2f(&rng);
//!     return vec4f(f32(id & 0xffu), height, offset);
//! }
//! ```

// Provenance:
//
// The seeding, output and skip-ahead functions are ported from pcg-cpp's `pcg32`
// (`setseq_xsh_rr_64_32`) in `include/pcg_random.hpp`:
// https://github.com/imneme/pcg-cpp.
// It updates a 64-bit state with `default_multiplier` and applies the XSH-RR
// output permutation before each step. Seeding follows `engine(state, stream)`;
// skipping follows `advance`, after Brown, "Random Number Generation with
// Arbitrary Stride", 1994.
//
//   PCG Random Number Generation for C++
//   Copyright 2014-2022 Melissa O'Neill <oneill@pcg-random.org>,
//                       and the PCG Project contributors.
//   SPDX-License-Identifier: (Apache-2.0 OR MIT)
//
// `pcg32_next_bounded_u32` implements Daniel Lemire's multiply-shift method,
// rejecting draws that would bias the result. It is written from the description
// in "Fast Random Integer Generation in an Interval", ACM Transactions on
// Modeling and Computer Simulation 29(1), 2019, https://arxiv.org/abs/1805.10941.

import fisher::bits::mask::rotate_right_u32;
import fisher::hash::float::hash_to_unit_f32;
import fisher::math::integer::wide::{add_carry_u32, mul_wide_u32};
import fisher::rand::distribution::{normal_pair_vec2f, uniform_range_f32};

/// A PCG32 generator. Create it with `pcg32_from_seed` or `pcg32_from_seed_stream`,
/// keep it in a function-scope `var`, and pass `&rng` to the `pcg32_*` functions.
/// Change it only through those functions; editing its members by hand can break
/// the sequence.
public struct Pcg32 {
    /// Position in the sequence. Every draw moves it forward.
    state: vec2u,
    /// Which stream the generator follows.
    increment: vec2u,
}

// PCG's 64-bit state multiplier, `6364136223846793005`, stored as `vec2u(lo, hi)`.
const pcg32_multiplier = vec2u(0x4c957f2du, 0x5851f42du);

// Adds the 64-bit numbers `a` and `b`, stored as `vec2u(lo, hi)`, modulo 2^64.
fn add_u64(a: vec2u, b: vec2u) -> vec2u {
    let lo = add_carry_u32(a.x, b.x, 0u);
    return vec2u(lo.x, a.y + b.y + lo.y);
}

// Multiplies the 64-bit numbers `a` and `b`, stored as `vec2u(lo, hi)`, modulo 2^64.
fn mul_u64(a: vec2u, b: vec2u) -> vec2u {
    // Only the low 32 bits of each cross product contribute to bits `32` to `63`.
    let lo = mul_wide_u32(a.x, b.x);
    return vec2u(lo.x, lo.y + a.x * b.y + a.y * b.x);
}

// Returns the next 64-bit `state`, multiplying then adding `increment` modulo 2^64.
fn pcg32_step(state: vec2u, increment: vec2u) -> vec2u {
    return add_u64(mul_u64(state, pcg32_multiplier), increment);
}

/// Returns a generator for `seed` on stream `stream`.
///
/// Accepts every `seed` and `stream`.
///
/// - `seed` picks the starting point and `stream` picks one of 2^63 independent
///   sequences. Both are 64-bit values passed as `vec2u(low_word, high_word)`; for a
///   32-bit value, pass `vec2u(value, 0u)`.
/// - For independent generators per invocation, give each its own `stream`, such as
///   its global index.
/// - The top bit of `stream` (bit `31` of `stream.y`) is ignored.
///
/// Seed `vec2u(42u, 0u)` on stream `vec2u(54u, 0u)` first draws `0xa15c02b7`, as
/// the reference `pcg32` demonstration program does.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
@must_use public fn pcg32_from_seed_stream(seed: vec2u, stream: vec2u) -> Pcg32 {
    // Shift `stream` left one bit and set bit `0` to make `increment` odd.
    let increment = vec2u((stream.x << 1u) | 1u, (stream.y << 1u) | (stream.x >> 31u));
    let state = pcg32_step(add_u64(increment, seed), increment);
    return Pcg32(state, increment);
}

/// Returns a generator for `seed` on the default stream, matching the reference C++
/// `pcg32(seed)`.
///
/// Accepts every `seed`.
///
/// `seed` is a 64-bit value passed as `vec2u(low_word, high_word)`; for a 32-bit
/// value, pass `vec2u(value, 0u)`. Equivalent to
/// `pcg32_from_seed_stream(seed, vec2u(0x7bb3c0a7u, 0x0a02bdbfu))`. Generators with
/// different seeds share one sequence and only start at different points in it. For
/// independent generators, use `pcg32_from_seed_stream`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
@must_use public fn pcg32_from_seed(seed: vec2u) -> Pcg32 {
    return pcg32_from_seed_stream(seed, vec2u(0x7bb3c0a7u, 0x0a02bdbfu));
}

/// Returns the next `u32` from `rng`, using one step. Over the generator's full period,
/// every `u32` occurs equally often.
///
/// `rng` must point to a generator created by `pcg32_from_seed` or `pcg32_from_seed_stream`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
@must_use public fn pcg32_next_u32(rng: ptr<function, Pcg32>) -> u32 {
    let old = (*rng).state;
    (*rng).state = pcg32_step(old, (*rng).increment);

    // The XSH-RR permutation mixes high bits into lower bits with an exclusive OR,
    // takes bits `27` to `58`, then rotates right by the original top five bits.
    let shifted = vec2u((old.x >> 18u) | (old.y << 14u), old.y >> 18u) ^ old;
    let xorshifted = (shifted.x >> 27u) | (shifted.y << 5u);
    return rotate_right_u32(xorshifted, old.y >> 27u);
}

/// Returns an `f32` in [0, 1) from `rng`, using one step.
///
/// `rng` must point to a generator created by `pcg32_from_seed` or `pcg32_from_seed_stream`.
///
/// The result is a multiple of 2^-24, and each of the 2^24 possible values is equally
/// likely. The largest is `0.99999994`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
@must_use public fn pcg32_next_f32(rng: ptr<function, Pcg32>) -> f32 {
    return hash_to_unit_f32(pcg32_next_u32(rng));
}

/// Returns an `f32` between `low` and `high`, drawing one step from `rng`.
///
/// `rng` must point to a generator created by `pcg32_from_seed` or
/// `pcg32_from_seed_stream`.
///
/// Same as `uniform_range_f32(pcg32_next_u32(rng), low, high)`, with the same
/// preconditions and guarantees, including when it can return `high` and how it
/// treats subnormal endpoints.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
@must_use public fn pcg32_next_range_f32(rng: ptr<function, Pcg32>, low: f32, high: f32) -> f32 {
    return uniform_range_f32(pcg32_next_u32(rng), low, high);
}

/// Returns two independent standard normal values (mean `0.0`, standard deviation
/// `1.0`) from `rng`, using two steps.
///
/// `rng` must point to a generator created by `pcg32_from_seed` or
/// `pcg32_from_seed_stream`.
///
/// Uses `normal_pair_vec2f`: first draw as `x`, second as `y`,
/// with the same guarantees and error bound.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
@must_use public fn pcg32_next_normal_pair_vec2f(rng: ptr<function, Pcg32>) -> vec2f {
    let first = pcg32_next_u32(rng);
    let second = pcg32_next_u32(rng);
    return normal_pair_vec2f(vec2u(first, second));
}

/// Returns a `u32` from `0` to `bound - 1` from `rng`, each value equally likely.
///
/// Preconditions:
///
/// - `rng` points to a generator created by `pcg32_from_seed` or
///   `pcg32_from_seed_stream`.
/// - `bound` is nonzero.
///
/// Unlike `pcg32_next_u32(rng) % bound`, small values are not favoured. Most calls
/// use one step, but a call can use more: each extra step happens with probability
/// below `bound / 2^32`, and below one half for any `bound`. Invocations can
/// therefore end up at different points in their sequences.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
@must_use public fn pcg32_next_bounded_u32(rng: ptr<function, Pcg32>, bound: u32) -> u32 {
    // The high word of the 64-bit product selects a value from `0` to `bound - 1`.
    // The low word determines whether that draw needs to be rejected.
    var product = mul_wide_u32(pcg32_next_u32(rng), bound);

    // Reject `2^32 mod bound` positions to give each output the same number of
    // possible inputs. Only compute this threshold when the low word is below
    // `bound`; all other draws are accepted.
    if product.x < bound {
        let threshold = (0u - bound) % bound;
        while product.x < threshold {
            product = mul_wide_u32(pcg32_next_u32(rng), bound);
        }
    }
    return product.y;
}

/// Moves `rng` forward by `steps` steps, as if `pcg32_next_u32` had been called that
/// many times, without computing the skipped values.
///
/// `rng` must point to a generator created by `pcg32_from_seed` or
/// `pcg32_from_seed_stream`. Accepts every `steps`; `0` leaves `rng` unchanged.
///
/// The cost grows with the number of bits in `steps`, at most 32 loop iterations,
/// not with `steps` itself. To give each
/// invocation its own block of `count` values from one sequence, create the same
/// generator in each and advance it by `index * count`, keeping that product below
/// 2^32.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
public fn pcg32_advance(rng: ptr<function, Pcg32>, steps: u32) {
    // Repeated squaring combines updates of the form `state * m + c`. After bit
    // `k` of `steps`, `cur_mult` and `cur_plus` describe `2^(k + 1)` steps.
    // The selected steps accumulate into `state * acc_mult + acc_plus`.
    var acc_mult = vec2u(1u, 0u);
    var acc_plus = vec2u(0u, 0u);
    var cur_mult = pcg32_multiplier;
    var cur_plus = (*rng).increment;
    var remaining = steps;
    while remaining != 0u {
        if (remaining & 1u) != 0u {
            acc_mult = mul_u64(acc_mult, cur_mult);
            acc_plus = add_u64(mul_u64(acc_plus, cur_mult), cur_plus);
        }
        cur_plus = mul_u64(add_u64(cur_mult, vec2u(1u, 0u)), cur_plus);
        cur_mult = mul_u64(cur_mult, cur_mult);
        remaining >>= 1u;
    }
    (*rng).state = add_u64(mul_u64((*rng).state, acc_mult), acc_plus);
}
