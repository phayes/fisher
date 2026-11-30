// Generated from src/shaders/hash/vector.wesl.j2. Do not edit.
//! Hash coordinates into integer values with `pcg2d` and `hash`, or scramble
//! a single integer with `fmix32`.
//!
//! Use `pcg2d` when a 2D coordinate should produce two pseudo-random values.
//! Use `hash` when a two-, three-, or four-component vector should produce
//! one `u32`, for example one value per grid cell. `fmix32` is the final mixing
//! step from MurmurHash3, available here to hash a single `u32`.
//!
//! These functions are deterministic and have no state: the same input always
//! gives the same result on every device. They are not cryptographic; do not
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
// `hash_vec2u`, `hash_vec3u` and `hash_vec4u` are Fisher's own composition of
// `fisher::hash::integer::pcg_u32`.

import fisher::hash::integer::pcg_u32;

/// Returns two scrambled integers from `value` using the `pcg2d` hash.
/// Both output components depend on both input components. Use it for 2D
/// coordinates or an `(index, seed)` pair when two output values are needed.
///
/// Distinct input vectors always give distinct output vectors.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `vec2u`. Arithmetic wraps modulo 2^32.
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
/// `fisher::hash::integer`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `vec2u`. Arithmetic wraps modulo 2^32.
///
/// @family hash
/// @variant type=vec2u
@must_use public fn hash_vec2u(value: vec2u) -> u32 {
    return pcg_u32(value.x + pcg_u32(value.y));
}

/// Returns one `u32` hash combining all three components of `value`.
///
/// Component order matters. Changing just one component always changes the
/// result. Different vectors can still produce the same hash, so the result
/// is not a unique identifier for a vector.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `vec3u`. Arithmetic wraps modulo 2^32.
///
/// @family hash
/// @variant type=vec3u
@must_use public fn hash_vec3u(value: vec3u) -> u32 {
    return pcg_u32(value.x + pcg_u32(value.y + pcg_u32(value.z)));
}

/// Returns one `u32` hash combining all four components of `value`.
///
/// Component order matters. Changing just one component always changes the
/// result. Different vectors can still produce the same hash, so the result
/// is not a unique identifier for a vector.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `vec4u`. Arithmetic wraps modulo 2^32.
///
/// @family hash
/// @variant type=vec4u
@must_use public fn hash_vec4u(value: vec4u) -> u32 {
    return pcg_u32(value.x + pcg_u32(value.y + pcg_u32(value.z + pcg_u32(value.w))));
}

/// Returns a scrambled `u32` using `fmix32`, MurmurHash3's final mixing step.
/// Use it to hash one integer or to finish mixing an existing hash value.
///
/// Distinct inputs always give distinct results. Zero maps to zero; add or
/// combine a nonzero constant first if a zero input must give a nonzero result.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every `u32`. Arithmetic wraps modulo 2^32.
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
