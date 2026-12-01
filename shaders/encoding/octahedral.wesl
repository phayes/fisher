// Generated from src/shaders/encoding/octahedral.wesl.j2. Do not edit.
//! Store a 3D direction, such as a surface normal, as two coordinates or one `u32`.
//!
//! - `octahedral_encode`: convert a direction to a point in [-1, 1]^2.
//! - `octahedral_decode`: recover a unit-length direction from a point.
//! - `octahedral_pack`: store a direction in one `u32`.
//! - `octahedral_unpack`: recover a unit-length direction from a packed value.
//!
//! Packed coordinates support `2..=16` bits each; fewer bits save space but add
//! angular error. Nearby directions can map to opposite edges of the square.
//!
//! These examples store and recover a normal using two floats or 16 bits per
//! packed coordinate:
//!
//! ```wesl
//! import fisher::encoding::octahedral::{
//!     octahedral_decode, octahedral_encode, octahedral_pack, octahedral_unpack,
//! };
//!
//! fn normal_round_trip(normal: vec3f) -> vec3f {
//!     // A normal of vec3f(0.0, 0.6, -0.8) is stored as two coordinates,
//!     // approximately vec2f(0.5714286, 1.0).
//!     let point = octahedral_encode(normal);
//!     return octahedral_decode(point);
//! }
//!
//! fn packed_normal_round_trip(normal: vec3f) -> vec3f {
//!     // A normal of vec3f(0.0, 0.6, -0.8) is stored as 0x7FFF4924u.
//!     let packed = octahedral_pack(normal, 16u);
//!     return octahedral_unpack(packed, 16u);
//! }
//! ```
//!
//! For the example input, both functions recover approximately
//! `vec3f(0.0, 0.6, -0.8)`; storing and recovering a direction can add rounding error.
//!
//! To store an encoded point without `octahedral_pack`, use `pack2x16snorm` or
//! `fisher::encoding::quantize`.
//!
//! Octahedral mapping: Meyer et al. (2010); Cigolle et al. (2014).

import fisher::encoding::quantize::unpack_snorm_vec2f;
import fisher::encoding::quantize::dequantize_snorm_vec2f;

// Return `1.0` for nonnegative components (including both zeros), else `-1.0`.
fn sign_not_zero(value: vec2f) -> vec2f {
    return select(vec2f(-1.0), vec2f(1.0), value >= vec2f(0.0));
}

// Fold between the square's inner diamond and its corner triangles.
fn fold(point: vec2f) -> vec2f {
    return (vec2f(1.0) - abs(point.yx)) * sign_not_zero(point);
}

/// Returns a point in [-1, 1]^2 representing the orientation of `direction`.
///
/// - Components must be finite; NaN and infinity are outside the supported domain.
/// - Length must be from 2^-60 to 2^60; unit length is not required. The zero
///   vector gives an unspecified result.
///
/// Coordinates stay in [-1, 1] after rounding. The upper half maps to the diamond
/// `|x| + |y| <= 1`; the lower half folds into corner triangles. When
/// `direction.z >= 0`, zero `x` or `y` gives an exactly zero coordinate; below the
/// equator it need not.
/// The poles map exactly: `(0, 0, 1)` to `(0, 0)`, and `(0, 0, -1)` to `(1, 1)`.
/// Directions in the `z = 0` plane lie on the inner diamond's edge; `(1, 0, 0)`
/// maps to `(1, 0)`, up to rounding in the first coordinate.
///
/// Observed on an Apple M1 Max through Metal: decoding with `octahedral_decode`
/// recovered the direction within 2^-20 radians (about 9.5e-7). This is not a
/// guarantee for every input or device. Tests covered axes, poles, octant
/// boundaries and a grid of 8,320 directions over the sphere.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal; reordered arithmetic or division
/// replaced by reciprocal multiplication can change the last bits. The observed
/// bound above was measured with fast math enabled. Exact zeros and the [-1, 1]
/// coordinate range are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn octahedral_encode(direction: vec3f) -> vec2f {
    // Project onto the octahedron, preserving exact zeros before folding.
    let l1_length = abs(direction.x) + abs(direction.y) + abs(direction.z);
    let upper = select(direction.xy / l1_length, vec2f(0.0), direction.xy == vec2f(0.0));

    // Fold the lower half into corner triangles; clamp rounding at the edges.
    let point = select(upper, fold(upper), direction.z < 0.0);
    return clamp(point, vec2f(-1.0), vec2f(1.0));
}

/// Returns the unit-length direction represented by the octahedral `point`.
///
/// Pass finite components, such as a result from `octahedral_encode`; NaN and
/// infinity are outside the supported domain.
///
/// Clamps to [-1, 1], so every finite input gives a direction. `(0, 0)` maps to
/// `(0, 0, 1)`; all four corners map to `(0, 0, -1)`. Mirrored outer-edge points,
/// such as `(1, 0.5)` and `(1, -0.5)`, give the same direction.
///
/// Length is within a few ULP of `1.0` (ULP is floating-point spacing). Components
/// exactly zero before normalization stay exactly zero, including `x` and `y` at
/// both poles.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. Reordered arithmetic can change
/// the last bits; exact zeros are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn octahedral_decode(point: vec2f) -> vec3f {
    // Clamp to the square, recover height, and unfold the lower half.
    let inside = clamp(point, vec2f(-1.0), vec2f(1.0));
    let z = 1.0 - abs(inside.x) - abs(inside.y);
    let xy = select(inside, fold(inside), z < 0.0);

    // Restore exact zeros after normalization.
    let unnormalized = vec3f(xy, z);
    return select(normalize(unnormalized), vec3f(0.0), unnormalized == vec3f(0.0));
}

/// Returns one `u32` storing the orientation of `direction` as two coordinates.
///
/// - `bits` is the width of each coordinate, in `2..=16`; other counts give
///   unspecified results. Pass the same `bits` to `octahedral_unpack`.
/// - Components must be finite; NaN and infinity are outside the supported domain.
/// - Length must be from 2^-60 to 2^60; only orientation is stored. The zero vector
///   gives an unspecified result.
///
/// Fields use two's complement snorm codes for [-1, 1], as in `quantize_snorm`.
/// The first occupies bits `0` to `bits - 1`, the second sits directly above it,
/// and higher bits are zero. With `bits = 16`, `(0, 0, 1)` gives `0x00000000` and
/// `(0, 0, -1)` gives `0x7FFF7FFF`.
///
/// It stores the nearby code that decodes closest to `direction`, so the recovered
/// direction can be more accurate than when quantizing the result of
/// `octahedral_encode` directly.
///
/// Observed on an Apple M1 Max through Metal: unpacking recovered the direction
/// within `1.5 / (2^(bits - 1) - 1)` radians for every `bits` in `2..=16`. That is
/// about 0.0118 at `bits = 8` and 4.6e-5 at `bits = 16`. This is not a guarantee for
/// every input or device. Tests covered axes, poles, octant boundaries and a grid
/// of 8,320 directions over the sphere.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal; reordered arithmetic or division
/// replaced by reciprocal multiplication can change the chosen code when two
/// candidates nearly tie. The observed bound above was measured with fast math
/// enabled. See [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn octahedral_pack(direction: vec3f, bits: u32) -> u32 {
    let scale = i32((1u << (bits - 1u)) - 1u);
    let unit = normalize(direction);

    // Round each scaled coordinate down to an integer code, clamped to the valid
    // range. Try all four pairs of that code and the next higher code, capped at
    // the largest code. Keep the pair whose decoded direction is closest to
    // `unit`; keep the first pair on ties.
    let point = octahedral_encode(direction);
    let base = clamp(vec2i(floor(point * f32(scale))), vec2i(-scale), vec2i(scale));
    var best = base;
    var best_distance = 5.0;
    for(var step = 0u; step < 4u; step++) {
        let offset = vec2i(i32(step & 1u), i32(step >> 1u));
        let candidate = min(base + offset, vec2i(scale));
        let decoded = octahedral_decode(dequantize_snorm_vec2f(candidate, vec2u(bits)));
        let difference = decoded - unit;
        let distance = dot(difference, difference);
        if distance < best_distance {
            best = candidate;
            best_distance = distance;
        }
    }

    // Pack the two's complement fields.
    let fields = bitcast<vec2u>(best);
    return insertBits(insertBits(0u, fields.x, 0u, bits), fields.y, bits, bits);
}

/// Returns the unit-length direction stored in `packed`.
///
/// Pass `bits` in `2..=16`, matching the width used by `octahedral_pack`; other
/// counts give unspecified results.
///
/// The first coordinate occupies bits `0` to `bits - 1`, the second sits directly
/// above it, and higher bits are ignored. Fields use two's complement snorm codes,
/// converted to [-1, 1] by `dequantize_snorm`, then decoded by `octahedral_decode`.
/// Code `-2^(bits - 1)` reads as `-1.0`, though `octahedral_pack` never writes it.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: wgpu enables fast math on Metal. Reordered arithmetic can change
/// the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn octahedral_unpack(packed: u32, bits: u32) -> vec3f {
    return octahedral_decode(unpack_snorm_vec2f(packed, vec2u(bits)));
}
