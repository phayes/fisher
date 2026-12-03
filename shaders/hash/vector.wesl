// Generated from src/shaders/hash/vector.wesl.j2. Do not edit.
//! Hash coordinates into integer values with `pcg2d`, `hash`, `xxhash32` and
//! `hash_cell`, or scramble a single integer with `fmix32`.
//!
//! - Use `pcg2d` when a 2D coordinate should produce two [pseudo-random](https://en.wikipedia.org/wiki/Pseudorandom_number_generator) values.
//! - Use `hash` when a two-, three-, or four-component vector should produce
//!   one `u32`, for example one value per grid cell.
//! - Use `xxhash32` to hash one to four `u32` words into one `u32` with a GPU
//!   form of [xxHash32](https://github.com/Cyan4973/xxHash).
//! - Use `hash_cell` for signed lattice cells and a seed, as in noise: one call
//!   gives several independent words for the cell.
//! - `fmix32` is the final mixing step from [MurmurHash3](https://en.wikipedia.org/wiki/MurmurHash), available here to
//!   hash a single `u32`.
//!
//! These functions are deterministic and have no state: the same input always
//! gives the same result on every device. They are not [cryptographic](https://en.wikipedia.org/wiki/Cryptographic_hash_function); do not
//! use them where someone could exploit predictable output.

// Provenance:
//
// `pcg2d_vec2u` is ported from `pcg2d.hlsl` in the PCG3D repository of Mark
// Jarzynski and Marc Olano, https://github.com/markjarzynski/PCG3D, the code
// accompanying their paper "Hash Functions for GPU Rendering", Journal of
// Computer Graphics Techniques 9(3), 20-38, 2020,
// https://jcgt.org/published/0009/03/02/. That file is under the MIT licence:
//
//   Copyright 2020 Mark Jarzynski & Marc Olano
//
//   Permission is hereby granted, free of charge, to any person obtaining a copy
//   of this software and associated documentation files (the "Software"), to deal
//   in the Software without restriction, including without limitation the rights
//   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
//   copies of the Software, and to permit persons to whom the Software is
//   furnished to do so, subject to the following conditions:
//
//   The above copyright notice and this permission notice shall be included in
//   all copies or substantial portions of the Software.
//
//   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
//   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
//   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
//   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
//   SOFTWARE.
//
// `fmix32_u32` is the 32-bit finalization mix `fmix32` of Austin Appleby's
// MurmurHash3, https://github.com/aappleby/smhasher, `src/MurmurHash3.cpp`,
// whose header reads: "MurmurHash3 was written by Austin Appleby, and is placed
// in the public domain. The author hereby disclaims copyright to this source
// code."
//
// `xxhash32_u32`, `xxhash32_vec2u`, `xxhash32_vec3u` and `xxhash32_vec4u`
// reproduce the "xxHash32 (1 → 1)" and "(multibyte)" listings, sections 34 and
// 34.4-34.6 of the supplement to Mark Jarzynski and Marc Olano, "Hash Functions
// for GPU Rendering", Journal of Computer Graphics Techniques 9(3), 21-38,
// 2020, https://jcgt.org/published/0009/03/02/. The supplement states no
// licence for its listings. Those listings are built from xxHash32's
// PRIME32_2..PRIME32_5, its 4-byte round and its avalanche; the constants and
// steps were checked against `xxhash.h` in https://github.com/Cyan4973/xxHash:
//
//   xxHash - Extremely Fast Hash algorithm
//   Copyright (C) 2012-2023 Yann Collet
//
//   BSD 2-Clause License (https://www.opensource.org/licenses/bsd-license.php)
//
//   Redistribution and use in source and binary forms, with or without
//   modification, are permitted provided that the following conditions are
//   met:
//
//      * Redistributions of source code must retain the above copyright
//        notice, this list of conditions and the following disclaimer.
//      * Redistributions in binary form must reproduce the above
//        copyright notice, this list of conditions and the following disclaimer
//        in the documentation and/or other materials provided with the
//        distribution.
//
//   THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
//   "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
//   LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
//   A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
//   OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
//   SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
//   LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
//   DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
//   THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
//   (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
//   OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
//
// In xxHash terms, the last component plays the seed and the other components
// are the 4-byte words, but the length term is left out. So
// `xxhash32_vecNu(v)` equals the reference `XXH32` of the first N-1 components
// (little-endian) with seed `v[N-1] - 4 * (N-1)`, and `xxhash32_u32(p)` equals
// `XXH32` of one zero word with seed `p - 4`.
//
// `hash_vec2u`, `hash_vec3u` and `hash_vec4u` are Nibe's own composition of
// `nibe_gpu::hash::integer::pcg_u32`. `hash_cell_vec2i`, `hash_cell_vec3i` and
// `hash_cell_vec4i` are Nibe's own use of `pcg3d_vec3u` and `pcg4d_vec4u`.

import nibe_gpu::hash::integer::pcg_u32;
import nibe_gpu::hash::integer::hash_combine_u32;
import nibe_gpu::hash::integer::{pcg3d_vec3u, pcg4d_vec4u};

/// Returns two scrambled integers from `value` using the `pcg2d` hash.
/// Both output components depend on both input components. Use it for 2D
/// coordinates or an `(index, seed)` pair when two output values are needed.
///
/// Distinct input vectors always give distinct output vectors.
///
/// @family pcg2d
/// @variant type=vec2u
@must_use public fn pcg2d_vec2u(value: vec2u) -> vec2u {
    var v = value;
    v = v * 1664525u + 1013904223u;
    v.x += v.y * 1664525u;
    v.y += v.x * 1664525u;
    v ^= v >> vec2u(16u);
    v.x += v.y * 1664525u;
    v.y += v.x * 1664525u;
    v ^= v >> vec2u(16u);
    return v;
}

/// Returns one `u32` hash combining both components of `value`.
///
/// Component order matters. Changing just one component always changes the
/// result. Different vectors can still produce the same hash, so the result
/// is not a unique identifier for a vector.
///
/// This is the same as `hash_combine_u32(value.x, value.y)` from
/// `nibe_gpu::hash::integer`.
///
/// @family hash
/// @variant type=vec2u
@must_use public fn hash_vec2u(value: vec2u) -> u32 {
    return hash_combine_u32(value.x, value.y);
}

/// Returns one `u32` hash combining all three components of `value`.
///
/// Component order matters. Changing just one component always changes the
/// result. Different vectors can still produce the same hash, so the result
/// is not a unique identifier for a vector.
///
/// @family hash
/// @variant type=vec3u
@must_use public fn hash_vec3u(value: vec3u) -> u32 {
    return pcg_u32(value.x + hash_vec2u(value.yz));
}

/// Returns one `u32` hash combining all four components of `value`.
///
/// Component order matters. Changing just one component always changes the
/// result. Different vectors can still produce the same hash, so the result
/// is not a unique identifier for a vector.
///
/// @family hash
/// @variant type=vec4u
@must_use public fn hash_vec4u(value: vec4u) -> u32 {
    return pcg_u32(value.x + hash_vec3u(value.yzw));
}

// xxHash32's PRIME32_2 to PRIME32_5. The listings don't use PRIME32_1.
const xxhash32_prime_2 = 0x85ebca77u;
const xxhash32_prime_3 = 0xc2b2ae3du;
const xxhash32_prime_4 = 0x27d4eb2fu;
const xxhash32_prime_5 = 0x165667b1u;

// Finishes xxHash32's 4-byte round on `h`, after the word has been added:
// rotate left by 17, then multiply by PRIME32_4.
fn xxhash32_round(h: u32) -> u32 {
    return xxhash32_prime_4 * ((h << 17u) | (h >> 15u));
}

// Returns xxHash32's final avalanche of `value`.
fn xxhash32_avalanche(value: u32) -> u32 {
    var h = value;
    h = xxhash32_prime_2 * (h ^ (h >> 15u));
    h = xxhash32_prime_3 * (h ^ (h >> 13u));
    return h ^ (h >> 16u);
}

/// Returns the xxHash32 hash of `value` as one `u32`, in the GPU form given by
/// Jarzynski and Olano in
/// [Hash Functions for GPU Rendering](https://jcgt.org/published/0009/03/02/)
/// (JCGT, 2020).
///
/// The result is not the standard xxHash32 of the same bytes, so it won't match
/// a host `XXH32` call.
///
/// Distinct values always give distinct results.
///
/// @family xxhash32
/// @variant type=u32
@must_use public fn xxhash32_u32(value: u32) -> u32 {
    return xxhash32_avalanche(xxhash32_round(value + xxhash32_prime_5));
}

/// Returns the xxHash32 hash of `value` as one `u32`, in the GPU form given by
/// Jarzynski and Olano in
/// [Hash Functions for GPU Rendering](https://jcgt.org/published/0009/03/02/)
/// (JCGT, 2020).
///
/// The result is not the standard xxHash32 of the same bytes, so it won't match
/// a host `XXH32` call.
///
/// Component order matters. Changing just one component always changes the
/// result. Different vectors can still produce the same hash, so the result
/// is not a unique identifier for a vector.
///
/// When `value.x` is `0`, the result equals `xxhash32_u32(value.y)`.
///
/// @family xxhash32
/// @variant type=vec2u
@must_use public fn xxhash32_vec2u(value: vec2u) -> u32 {
    let h = value.y + xxhash32_prime_5 + value.x * xxhash32_prime_3;
    return xxhash32_avalanche(xxhash32_round(h));
}

/// Returns the xxHash32 hash of `value` as one `u32`, in the GPU form given by
/// Jarzynski and Olano in
/// [Hash Functions for GPU Rendering](https://jcgt.org/published/0009/03/02/)
/// (JCGT, 2020).
///
/// The result is not the standard xxHash32 of the same bytes, so it won't match
/// a host `XXH32` call.
///
/// Component order matters. Changing just one component always changes the
/// result. Different vectors can still produce the same hash, so the result
/// is not a unique identifier for a vector.
///
/// @family xxhash32
/// @variant type=vec3u
@must_use public fn xxhash32_vec3u(value: vec3u) -> u32 {
    // `z` seeds the hash; `x` and `y` are the words, one round each.
    var h = xxhash32_round(value.z + xxhash32_prime_5 + value.x * xxhash32_prime_3);
    h = xxhash32_round(h + value.y * xxhash32_prime_3);
    return xxhash32_avalanche(h);
}

/// Returns the xxHash32 hash of `value` as one `u32`, in the GPU form given by
/// Jarzynski and Olano in
/// [Hash Functions for GPU Rendering](https://jcgt.org/published/0009/03/02/)
/// (JCGT, 2020).
///
/// The result is not the standard xxHash32 of the same bytes, so it won't match
/// a host `XXH32` call.
///
/// Component order matters. Changing just one component always changes the
/// result. Different vectors can still produce the same hash, so the result
/// is not a unique identifier for a vector.
///
/// @family xxhash32
/// @variant type=vec4u
@must_use public fn xxhash32_vec4u(value: vec4u) -> u32 {
    // `w` seeds the hash; `x`, `y` and `z` are the words, one round each.
    var h = xxhash32_round(value.w + xxhash32_prime_5 + value.x * xxhash32_prime_3);
    h = xxhash32_round(h + value.y * xxhash32_prime_3);
    h = xxhash32_round(h + value.z * xxhash32_prime_3);
    return xxhash32_avalanche(h);
}

/// Returns three hash words for the signed lattice cell `cell` under `seed`.
///
/// Every word depends on both cell components and the seed, so take as many
/// words as you need: for example `.x` for a gradient choice and `.yz` for a
/// jittered feature point. Neighbouring cells, swapped components, and
/// different seeds give unrelated results.
///
/// Distinct `(cell, seed)` pairs always give distinct results.
///
/// @family hash_cell
/// @variant type=vec2i
@must_use public fn hash_cell_vec2i(cell: vec2i, seed: u32) -> vec3u {
    return pcg3d_vec3u(vec3u(bitcast<vec2u>(cell), seed));
}

/// Returns four hash words for the signed lattice cell `cell` under `seed`.
///
/// Every word depends on all three cell components and the seed, so take as
/// many words as you need: for example `.x` for a gradient choice and `.yzw` for
/// a jittered feature point. Neighbouring cells, swapped components, and
/// different seeds give unrelated results.
///
/// Distinct `(cell, seed)` pairs always give distinct results.
///
/// @family hash_cell
/// @variant type=vec3i
@must_use public fn hash_cell_vec3i(cell: vec3i, seed: u32) -> vec4u {
    return pcg4d_vec4u(vec4u(bitcast<vec3u>(cell), seed));
}

/// Returns four hash words for the signed lattice cell `cell` under `seed`.
///
/// Every word depends on all four cell components and the seed, so take as
/// many words as you need. Neighbouring cells, swapped components, and
/// different seeds give unrelated results.
///
/// Under one seed, distinct cells always give distinct results. Five words
/// don't fit in four, so a cell under one seed can, rarely, give the same
/// result as another cell under another seed.
///
/// @family hash_cell
/// @variant type=vec4i
@must_use public fn hash_cell_vec4i(cell: vec4i, seed: u32) -> vec4u {
    // Scramble the cell with a key derived from the seed, then hash it.
    let key = pcg4d_vec4u(vec4u(seed));
    return pcg4d_vec4u(bitcast<vec4u>(cell) ^ key);
}

/// Returns a scrambled `u32` using `fmix32`, MurmurHash3's final mixing step.
/// Use it to hash one integer or to finish mixing an existing hash value.
///
/// Distinct inputs always give distinct results. Zero maps to zero; add or
/// combine a nonzero constant first if a zero input must give a nonzero result.
///
/// @family fmix32
/// @variant type=u32
@must_use public fn fmix32_u32(value: u32) -> u32 {
    var h = value;
    h ^= h >> 16u;
    h *= 0x85ebca6bu;
    h ^= h >> 13u;
    h *= 0xc2b2ae35u;
    h ^= h >> 16u;
    return h;
}
