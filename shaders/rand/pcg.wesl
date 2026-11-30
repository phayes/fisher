// Generated from src/shaders/rand/pcg.wesl.j2. Do not edit.
//! PCG32 generates a repeatable sequence of pseudo-random values using 64-bit state
//! and 32-bit output.
//!
//! Create a `Pcg32` with `pcg32_from_seed` or `pcg32_from_seed_stream` and store it in
//! a function-scope `var`. Draw integers with `pcg32_next_u32`, values in [0, 1) with
//! `pcg32_next_f32`, integers below a chosen bound with `pcg32_next_bounded_u32`,
//! values in a chosen range with `pcg32_next_range_f32`, or normally distributed pairs
//! with `pcg32_next_normal_pair_vec2f`.
//! Pass `&rng` to each draw: its `ptr<function, Pcg32>` argument lets it update the
//! generator. Use `pcg32_advance` to skip ahead, for example to assign each invocation
//! a block of a shared sequence.
//!
//! Each member of `Pcg32` stores a 64-bit number as `vec2u(lo, hi)`: the low 32 bits
//! are in `x` and the high 32 bits in `y`. The `state` member tracks the position in
//! the sequence; the odd `increment` selects one of 2^63 independent streams.
//! Use the creation functions to ensure that `increment` is odd.
//!
//! The sequence repeats after 2^64 draws. For the same seed and stream, results match
//! the reference PCG `pcg32` generator and can be reproduced with its C or C++ code.
//!
//! Use `Pcg32` for a long run of values, repeatable sequences, or skipping ahead.
//! For one or a few values derived from an index, consider the stateless `pcg_u32`
//! hash in `fisher::hash::integer`. Despite the shared PCG name, that hash uses
//! 32-bit state and returns one value per input. Neither is cryptographic: do not
//! use them where predictable output could be exploited.
//!
//! This example gives each invocation its own generator, seeded from a hash of its
//! index and a caller-chosen seed, then draws a raw `u32`, a uniform value and a pair
//! of normal values from it.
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
//!
//! If you already have random bits, for example from a hash, use the functions in
//! `fisher::rand::distribution` to turn them into these distributions directly.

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

/// Holds the state needed to continue a PCG32 sequence. Create it with
/// `pcg32_from_seed` or `pcg32_from_seed_stream` and store it in a function-scope
/// `var`. Each member is a 64-bit number stored as `vec2u(lo, hi)`.
public struct Pcg32 {
    /// Tracks the current position; drawing a value updates this member.
    state: vec2u,
    /// Selects the sequence. Always odd when created by `pcg32_from_seed` or
    /// `pcg32_from_seed_stream`.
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

/// Creates a PCG32 generator with a chosen starting point and sequence. Pass the
/// 64-bit `seed` and `stream` as `vec2u(lo, hi)`, or use `vec2u(value, 0u)` for a
/// 32-bit seed or stream.
///
/// `seed` selects the starting position; `stream` selects one of 2^63 sequences.
/// Different streams give unrelated sequences, so giving each invocation its own
/// `stream`, such as its global index, is a simple way to get independent generators.
/// The top bit of `stream` (bit `31` of `stream.y`) is ignored, so two streams that
/// differ only there give the same sequence.
///
/// For example, the first value drawn for `seed = vec2u(42u, 0u)` and `stream = vec2u(54u, 0u)` is
/// `0xa15c02b7`, matching the reference `pcg32` demonstration program.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `seed` and `stream`.
///
@must_use public fn pcg32_from_seed_stream(seed: vec2u, stream: vec2u) -> Pcg32 {
    // Shift `stream` left one bit and set bit `0` to make `increment` odd.
    let increment = vec2u((stream.x << 1u) | 1u, (stream.y << 1u) | (stream.x >> 31u));
    let state = pcg32_step(add_u64(increment, seed), increment);
    return Pcg32(state, increment);
}

/// Creates a PCG32 generator on the default stream. Pass the 64-bit `seed` as
/// `vec2u(lo, hi)`, or use `vec2u(value, 0u)` for a 32-bit seed.
///
/// This matches the reference C++ call `pcg32(seed)`. It is equivalent to
/// `pcg32_from_seed_stream(seed, vec2u(0x7bb3c0a7u, 0x0a02bdbfu))`. Generators with
/// different seeds on the same stream walk the same cycle from different starting
/// points; for independent generators per invocation, use `pcg32_from_seed_stream`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `seed`.
///
@must_use public fn pcg32_from_seed(seed: vec2u) -> Pcg32 {
    return pcg32_from_seed_stream(seed, vec2u(0x7bb3c0a7u, 0x0a02bdbfu));
}

/// Draws the next 32-bit value and advances `rng` by one step.
///
/// Every `u32` value occurs equally often over the generator's full period.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// `rng` must point to a generator created by `pcg32_from_seed` or `pcg32_from_seed_stream`.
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

/// Draws an `f32` in [0, 1) and advances `rng` by one step.
///
/// Uses `hash_to_unit_f32(pcg32_next_u32(rng))` to produce an exact multiple of 2^-24,
/// with each of the 2^24 possible values equally likely. The largest result is
/// `0.99999994`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// `rng` must point to a generator created by `pcg32_from_seed` or `pcg32_from_seed_stream`.
///
@must_use public fn pcg32_next_f32(rng: ptr<function, Pcg32>) -> f32 {
    return hash_to_unit_f32(pcg32_next_u32(rng));
}

/// Draws an `f32` from `low` to `high` and advances `rng` by one step.
///
/// The result is `uniform_range_f32(pcg32_next_u32(rng), low, high)`, so it has that
/// function's contract, including its preconditions on `low` and `high`: it never
/// leaves [`low`, `high`], and rounding can make it equal `high`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// `rng` must point to a generator created by `pcg32_from_seed` or
/// `pcg32_from_seed_stream`.
///
@must_use public fn pcg32_next_range_f32(rng: ptr<function, Pcg32>, low: f32, high: f32) -> f32 {
    return uniform_range_f32(pcg32_next_u32(rng), low, high);
}

/// Draws two independent standard normal values (mean `0.0`, standard deviation
/// `1.0`) and advances `rng` by two steps.
///
/// The first value drawn from `rng` becomes the `x` word and the second the `y` word
/// of the bits passed to `normal_pair_vec2f`, so the result has that function's
/// contract and error bound.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// `rng` must point to a generator created by `pcg32_from_seed` or
/// `pcg32_from_seed_stream`.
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

/// Draws an integer from `0` to `bound - 1`, with equal probability for each value.
/// Advances `rng` once for each draw needed to produce the result.
///
/// Unlike `pcg32_next_u32(rng) % bound`, the result has no bias toward small values.
/// Most calls use one step. A draw that would favour some results is discarded and
/// replaced with another. The rejection probability is below `bound / 2^32`; even
/// for the largest bounds, at most one call in two needs a second step. The number
/// of steps varies, so different invocations may advance their sequences by
/// different amounts.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// `rng` must point to a generator created by `pcg32_from_seed` or
/// `pcg32_from_seed_stream`. Requires a nonzero `bound`.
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

/// Skips `steps` draws without producing their values. Leaves `rng` in the same
/// state as calling `pcg32_next_u32` that many times.
///
/// Takes at most 32 iterations, with cost proportional to the number of bits in
/// `steps`. To give each invocation its own block of `count` values from
/// one sequence, create the same generator in each and advance it by
/// `index * count` steps, keeping that product below 2^32.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// `rng` must point to a generator created by `pcg32_from_seed` or
/// `pcg32_from_seed_stream`. Accepts every `steps`; `0` leaves `rng` unchanged.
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
