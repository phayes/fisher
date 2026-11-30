// Generated from src/shaders/hash/integer.wesl.j2. Do not edit.
//! Integer hashes: `pcg`, `lowbias32`, `hash_combine`, `pcg3d`, and `pcg4d`.
//!
//! A hash turns a `u32` into a well-scrambled `u32`: nearby inputs such as `0`, `1`, `2`
//! give results that look unrelated. Use these to derive varied values from an
//! index, for example one pseudo-random value per invocation without an input
//! buffer. They are deterministic and have no state, so the same input always
//! gives the same result on every device. They are not cryptographic: don't use
//! them where an adversary could exploit predictable output.
//!
//! `pcg` and `lowbias32` each map distinct inputs to distinct results, so they
//! never create collisions on their own. `hash_combine` folds several words into
//! one hash. `pcg3d` and `pcg4d` hash three or four words at once, returning as
//! many words.

// Provenance:
//
// `pcg_u32` is one step of the PCG generator's 32-bit linear congruential state
// followed by its RXS-M-XS output permutation, with the constants of
// pcg-cpp's `default_multiplier`, `default_increment` and `mcg_multiplier` for
// `uint32_t`. Jarzynski and Olano recommend it as a GPU hash in "Hash Functions
// for GPU Rendering", JCGT 9(3), 2020 (https://jcgt.org/published/0009/03/02/).
// Ported from pcg-cpp, https://github.com/imneme/pcg-cpp, `include/pcg_random.hpp`:
//
//   PCG Random Number Generation for C++
//   Copyright 2014-2022 Melissa O'Neill <oneill@pcg-random.org>,
//                       and the PCG Project contributors.
//   SPDX-License-Identifier: (Apache-2.0 OR MIT)
//
// `lowbias32_u32` is Chris Wellons' `lowbias32` from hash-prospector,
// https://github.com/skeeto/hash-prospector, released into the public domain
// under the Unlicense. It uses the README's `lowbias32` constants.
//
// `hash_combine_u32` is Fisher's own composition of `pcg_u32`.
//
// `pcg3d_vec3u` and `pcg4d_vec4u` reproduce the `pcg3d` and `pcg4d` listings in
// section 6.1 of Mark Jarzynski and Marc Olano, "Hash Functions for GPU
// Rendering", Journal of Computer Graphics Techniques 9(3), 20-38, 2020,
// https://jcgt.org/published/0009/03/02/. The code was ported from `wgsl-fns`, 
// which is licensed MIT. 

/// Returns the PCG hash of `value`. A good default hash for one `u32`.
///
/// Distinct values always give distinct results.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `u32`. Arithmetic wraps modulo 2^32.
///
/// @family pcg
/// @variant type=u32
@must_use public fn pcg_u32(value: u32) -> u32 {
    // Advance a 32-bit linear congruential generator from `value`.
    let state = value * 747796405u + 2891336453u;
    // RXS-M-XS output permutation: an xorshift whose distance comes from the top four
    // bits, a multiply, then a fixed xorshift.
    let word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

/// Returns Chris Wellons' `lowbias32` hash of `value`: two multiply-xorshift
/// rounds with low bias, so each input bit flips each output bit with close
/// to even odds.
///
/// Distinct values always give distinct results. `lowbias32` maps `0` to `0`, so
/// add or combine a nonzero constant first if a zero input must not give zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `u32`. Arithmetic wraps modulo 2^32.
///
/// @family lowbias32
/// @variant type=u32
@must_use public fn lowbias32_u32(value: u32) -> u32 {
    var x = value;
    x ^= x >> 16u;
    x *= 0x7feb352du;
    x ^= x >> 15u;
    x *= 0x846ca68bu;
    x ^= x >> 16u;
    return x;
}

/// Mixes `value` into the running hash `seed` and returns the new hash.
///
/// To hash several words, start from any seed, such as `0`, and fold each word
/// in turn: `hash_combine_u32(hash_combine_u32(seed, a), b)`. The result depends
/// on the order of the words. For a fixed seed, distinct values give distinct
/// results, and for a fixed value, distinct seeds do too. The result equals
/// `pcg_u32(seed + pcg_u32(value))`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `u32` `seed` and `value`. Arithmetic wraps modulo 2^32.
///
/// @family hash_combine
/// @variant type=u32
@must_use public fn hash_combine_u32(seed: u32, value: u32) -> u32 {
    return pcg_u32(seed + pcg_u32(value));
}

/// Returns the `pcg3d` hash of `value`: three words in, three well-mixed words out.
/// Every output word depends on all three input words, so use it to hash 3D
/// coordinates or `(x, y, seed)` triples directly.
///
/// Distinct values always give distinct results.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `vec3u`. Arithmetic wraps modulo 2^32.
///
/// @family pcg3d
/// @variant type=vec3u
@must_use public fn pcg3d_vec3u(value: vec3u) -> vec3u {
    var v = value;
    v = v * 1664525u + 1013904223u;
    v.x += v.y * v.z;
    v.y += v.z * v.x;
    v.z += v.x * v.y;
    v ^= v >> vec3u(16u);
    v.x += v.y * v.z;
    v.y += v.z * v.x;
    v.z += v.x * v.y;
    return v;
}

/// Returns the `pcg4d` hash of `value`: four words in, four well-mixed words out.
/// Every output word depends on all four input words, so use it to hash 4D
/// coordinates or `(x, y, z, seed)` tuples directly.
///
/// Distinct values always give distinct results.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `vec4u`. Arithmetic wraps modulo 2^32.
///
/// @family pcg4d
/// @variant type=vec4u
@must_use public fn pcg4d_vec4u(value: vec4u) -> vec4u {
    var v = value;
    v = v * 1664525u + 1013904223u;
    v.x += v.y * v.w;
    v.y += v.z * v.x;
    v.z += v.x * v.y;
    v.w += v.y * v.z;
    v ^= v >> vec4u(16u);
    v.x += v.y * v.w;
    v.y += v.z * v.x;
    v.z += v.x * v.y;
    v.w += v.y * v.z;
    return v;
}
