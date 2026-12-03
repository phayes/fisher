// Generated from src/shaders/hash/integer.wesl.j2. Do not edit.
//! Integer hashing, repeatable random values, and stable assignment of keys to slots.
//!
//! A [hash](https://en.wikipedia.org/wiki/Hash_function) turns a `u32` into a well-scrambled `u32`: nearby inputs such as `0`, `1`, `2`
//! give results that look unrelated. Use these to derive varied values from an
//! index, for example one [pseudo-random](https://en.wikipedia.org/wiki/Pseudorandom_number_generator) value per invocation without an input
//! buffer. They are deterministic and have no state, so the same input always
//! gives the same result on every device. They are not [cryptographic](https://en.wikipedia.org/wiki/Cryptographic_hash_function): don't use
//! them where an adversary could exploit predictable output.
//!
//! `pcg` and `lowbias32` each map distinct inputs to distinct results, so they
//! never create [collisions](https://en.wikipedia.org/wiki/Hash_collision) on their own. `hash_combine` folds several words into
//! one hash. `pcg3d` and `pcg4d` hash three or four words at once, returning as
//! many words.
//!
//! - `hash_combine` and `hash_combine_xor` combine several integers into one
//!   hash by mixing each integer in turn into a running hash. They use different
//!   mixing rules and generally produce different results.
//! - `counter_stream` lets you read any position in a repeatable random sequence
//!   without storing or advancing a generator.
//! - `rendezvous_slot` spreads keys across numbered slots while keeping
//!   assignments stable when slots are added or removed from the end.
//!   Use `rendezvous_score` to choose among your own set of slot numbers,
//!   including sets with gaps.
//!
//! This example chooses from slot numbers stored in your buffer, such as
//! the object variants allowed in a region:
//!
//! ```wesl
//! import nibe_gpu::hash::integer::rendezvous_score_u32;
//!
//! @group(0) @binding(0) var<storage, read> allowed_slots: array<u32>;
//!
//! // Returns the slot chosen for `key` from `count` entries starting at `first`.
//! // `count` must be at least `1`, and all entries must be within `allowed_slots`.
//! // Validate a count read from a buffer: a huge count can take long enough
//! // for the GPU driver to reset the device.
//! fn choose_allowed_slot(key: u32, first: u32, count: u32) -> u32 {
//!     var best_slot = allowed_slots[first];
//!     var best_score = rendezvous_score_u32(key, best_slot);
//!     for (var i = 1u; i < count; i++) {
//!         let slot = allowed_slots[first + i];
//!         let score = rendezvous_score_u32(key, slot);
//!         if (score > best_score) {
//!             best_slot = slot;
//!             best_score = score;
//!         }
//!     }
//!     return best_slot;
//! }
//! ```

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
// `hash_combine_u32` is Nibe's own composition of `pcg_u32`.
//
// `hash_combine_xor_u32` and `counter_stream_u32` combine Nibe's existing
// hashes to match procgena's CPU `pcg2` and `Rng::next_u32`, respectively.
// `rendezvous_score_u32` supplies the scores used by `rendezvous_slot_u32`,
// which matches procgena's `choose_slot` but also accepts counts above `256`.
// Choosing the slot with the highest score is called rendezvous hashing.
// The method is described by Thaler and Ravishankar in "Using Name-Based
// Mappings to Increase Hit Rates", IEEE/ACM Transactions on Networking 6(1),
// 1998, doi:10.1109/90.663936.
//
// `pcg3d_vec3u` and `pcg4d_vec4u` reproduce the `pcg3d` and `pcg4d` listings in
// section 6.1 of Mark Jarzynski and Marc Olano, "Hash Functions for GPU
// Rendering", Journal of Computer Graphics Techniques 9(3), 20-38, 2020,
// https://jcgt.org/published/0009/03/02/. The code was ported from `wgsl-fns`, 
// which is licensed MIT. 

/// Returns the [PCG](https://en.wikipedia.org/wiki/Permuted_congruential_generator) hash of `value`. A good default hash for one `u32`.
///
/// Distinct values always give distinct results.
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

/// Returns Chris Wellons' `lowbias32` hash of `value`: two multiply-[xorshift](https://en.wikipedia.org/wiki/Xorshift)
/// rounds with low bias, so each input bit flips each output bit with close
/// to even odds.
///
/// Distinct values always give distinct results. `lowbias32` maps `0` to `0`, so
/// add or combine a nonzero constant first if a zero input must not give zero.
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

/// Returns a new hash by mixing `value` into the running hash `seed` using
/// bitwise exclusive OR (XOR).
///
/// To hash several integers, start with a seed such as `0`, then pass each
/// result as the seed for the next integer. The order of the integers matters.
/// With a fixed seed, different values produce different results. With a
/// fixed value, different seeds also produce different results.
/// The result equals `pcg_u32(seed ^ pcg_u32(value))`.
///
/// `hash_combine_u32` uses addition instead of XOR. The two return the same
/// result when `seed` and `pcg_u32(value)` have no bit positions where both
/// are `1`, including when `seed` is `0`. Do not use them as independent
/// hashes of the same inputs.
///
/// @family hash_combine_xor
/// @variant type=u32
@must_use public fn hash_combine_xor_u32(seed: u32, value: u32) -> u32 {
    return pcg_u32(seed ^ pcg_u32(value));
}

/// Returns a repeatable pseudorandom integer at position `counter` in the
/// sequence selected by `seed` and `stream`.
///
/// - `counter` selects the position: `0` for the first value, `1` for the next,
///   and so on. Read positions in any order without storing generator state.
/// - `seed` selects a sequence, for example one per world or frame.
/// - `stream` selects a sequence for a particular purpose within that seed.
///   Use different stream numbers for different purposes.
///
/// The same arguments always return the same value, so shader invocations
/// can read the sequence without coordinating. Changing an argument scrambles
/// the result, but different inputs can still return the same value.
/// The result equals `pcg3d_vec3u(vec3u(counter, seed, stream)).x`.
/// Convert it to a value in \\([0, 1)\\) with `hash_to_unit_f32` from
/// `nibe_gpu::hash::float`.
///
/// To get three values at each position, call
/// `pcg3d_vec3u(vec3u(counter, seed, stream))` and use all three components.
///
/// For a generator that stores its position and draws values in order, use
/// `Pcg32` from `nibe_gpu::rand::pcg`. It produces a different sequence.
///
/// @family counter_stream
/// @variant type=u32
@must_use public fn counter_stream_u32(counter: u32, seed: u32, stream: u32) -> u32 {
    return pcg3d_vec3u(vec3u(counter, seed, stream)).x;
}

/// Returns a repeatable score for assigning `key` to `slot`. To choose among
/// your own slot numbers, score each slot and choose the one with the highest
/// score. A key can be an object ID; a slot can identify an object variant.
///
/// - Distinct slot numbers never tie for the same key, so visiting order
///   does not affect the choice. Repeating a slot number has no effect either.
/// - Choices stay consistent across nested subsets: if the chosen slot is
///   still in a smaller set, it remains the choice. Adding slots can move a
///   key only to one of the new slots.
/// - Across many keys, each slot is chosen about equally often.
///
/// See the module example for choosing from slot numbers in a buffer.
/// For consecutive slots numbered `0` to `n - 1`, use `rendezvous_slot_u32`.
/// The score equals `hash_combine_xor_u32(key, slot)`.
///
/// @family rendezvous_score
/// @variant type=u32
@must_use public fn rendezvous_score_u32(key: u32, slot: u32) -> u32 {
    return hash_combine_xor_u32(key, slot);
}

/// Returns the slot chosen for `key` from `0` through `slot_count - 1`.
/// A `slot_count` of `0` returns `0`.
///
/// Use this to spread keys, such as object IDs, roughly evenly among slots,
/// such as available object variants. Changing the number of slots preserves
/// assignments wherever possible:
///
/// - Adding slots at the end moves keys only to the new slots.
/// - Removing slots from the end moves only keys assigned to those slots.
///   All other keys keep their assignments.
///
/// The chosen slot has the highest `rendezvous_score_u32(key, slot)`.
/// Use `rendezvous_score_u32` directly to choose among your own slot numbers,
/// including sets with gaps.
///
/// Selection costs one hash per slot and suits counts up to a few thousand.
/// Validate `slot_count` before calling if it comes from a buffer: a huge
/// count can run long enough for the GPU driver to reset the device.
/// For large sets of consecutive slots, a jump consistent hash is a better
/// fit because it needs far fewer steps.
///
/// @family rendezvous_slot
/// @variant type=u32
@must_use public fn rendezvous_slot_u32(key: u32, slot_count: u32) -> u32 {
    var best_slot = 0u;
    var best_score = rendezvous_score_u32(key, 0u);
    for(var slot = 1u; slot < slot_count; slot++) {
        let score = rendezvous_score_u32(key, slot);
        if score > best_score {
            best_slot = slot;
            best_score = score;
        }
    }
    return best_slot;
}
