// Generated from src/shaders/encoding/octahedral.wesl.j2. Do not edit.
//! Store a 3D direction, such as a surface normal, as two numbers instead of three.
//!
//! Octahedral encoding projects the direction onto an octahedron, an eight-sided
//! shape with corners on the axes, then unfolds it into the square [-1, 1] x [-1, 1].
//! Directions with `z >= 0` map to the inner diamond, where `|x| + |y| <= 1`;
//! directions with `z < 0` map to the four corner triangles. The centre represents
//! `(0, 0, 1)`, and all four corners represent `(0, 0, -1)`.
//!
//! `octahedral_encode` converts a direction to a point in this square, and
//! `octahedral_decode` converts it back to a unit-length direction. To store a
//! direction in one `u32`, use `octahedral_pack` and read it with `octahedral_unpack`.
//! Choose the number of bits per coordinate to control the storage precision.
//! Rounding to the available codes adds error to the recovered direction. Nearby
//! directions can map to opposite edges of the square where the mapping joins.
//!
//! These examples store and recover a surface normal, the direction a surface
//! faces. The first uses two floats; the second uses one `u32` with 16 bits per
//! coordinate:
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
//! The mapping follows Meyer et al., "On Floating-Point Normal Vectors" (2010), and
//! Cigolle et al., "A Survey of Efficient Representations for Independent Unit
//! Vectors" (2014).

import fisher::encoding::quantize::unpack_snorm_vec2f;
import fisher::encoding::quantize::dequantize_snorm_vec2f;

// Returns `1.0` for nonnegative components of `value` and `-1.0` for negative
// components. Unlike WGSL's `sign`, this never returns zero. Both `0.0` and `-0.0`
// compare as nonnegative.
fn sign_not_zero(value: vec2f) -> vec2f {
    return select(vec2f(-1.0), vec2f(1.0), value >= vec2f(0.0));
}

// Folds a point between the square's inner diamond and its corner triangles. This
// lets encoding and decoding use the same formula for directions below the equator.
fn fold(point: vec2f) -> vec2f {
    return (vec2f(1.0) - abs(point.yx)) * sign_not_zero(point);
}

/// Returns a two-coordinate representation of `direction` in the square [-1, 1] x
/// [-1, 1]. Each result component stays in [-1, 1], including after rounding.
///
/// Only orientation matters; `direction` need not have unit length. When
/// `direction.z >= 0`, zero input components in `x` or `y` give exactly zero
/// coordinates. For `direction.z < 0`, the mapping folds these coordinates toward
/// the square's edges, so they need not remain zero. The poles map exactly:
/// `(0, 0, 1)` to `(0, 0)`, and `(0, 0, -1)` to `(1, 1)`. Directions in the
/// `z = 0` plane lie on the inner diamond's edge: for example, `(1, 0, 0)` maps
/// to `(1, 0)`, up to rounding in the first coordinate.
///
/// In tests on an Apple M1 Max through Metal, decoding the result with
/// `octahedral_decode` recovered the input direction with an angular error no
/// greater than 2^-20 radians (about 9.5e-7). This is an observed bound, not a
/// guarantee for every input or device. Tests covered the axes, the poles, the
/// boundaries between the eight sign combinations, and a grid of 8,320 directions
/// over the sphere.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite components and a length from 2^-60 to 2^60. The zero vector has no
/// direction, and its result is unspecified. NaN and infinity are outside the
/// supported input domain.
///
/// Known issue: wgpu enables fast math on Metal, allowing the compiler to reorder
/// calculations or multiply by a reciprocal instead of dividing. Results may
/// therefore differ in their last bits from calculations in source order. The
/// observed bound above was measured with fast math enabled. The exact-zero
/// behavior described above and the [-1, 1] coordinate range still hold. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn octahedral_encode(direction: vec3f) -> vec2f {
    // Project onto the octahedron `|x| + |y| + |z| = 1`. Its first two coordinates
    // already encode directions in the upper half.
    // Select exact zeros before folding; division alone does not guarantee them.
    let l1_length = abs(direction.x) + abs(direction.y) + abs(direction.z);
    let upper = select(direction.xy / l1_length, vec2f(0.0), direction.xy == vec2f(0.0));

    // Fold lower-half directions into the corner triangles, then clamp any rounding
    // error at the square's edges.
    let point = select(upper, fold(upper), direction.z < 0.0);
    return clamp(point, vec2f(-1.0), vec2f(1.0));
}

/// Returns the unit-length direction represented by the octahedral coordinates in
/// `point`. Use this to decode a result from `octahedral_encode`.
///
/// Clamps each component of `point` to [-1, 1] first, so every finite input gives a
/// direction. `(0, 0)` maps to `(0, 0, 1)`, and all four corners map to `(0, 0, -1)`.
/// Points on an outer edge that mirror each other across an axis, such as `(1, 0.5)`
/// and `(1, -0.5)`, represent the same direction.
///
/// The result is normalized with WGSL's `normalize`; its length is within a few ULP
/// of `1.0`. ULP measures error in units of floating-point spacing. Components that
/// are exactly zero before normalization remain exactly zero in the result.
/// This includes `x` and `y` at both poles.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite components. NaN and infinity are outside the supported input
/// domain.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may reorder arithmetic,
/// changing the last bits of the result. See [known
/// issues](../known_issues.md#fast-math-on-metal).
@must_use public fn octahedral_decode(point: vec2f) -> vec3f {
    // Clamp to the square, recover the height, and fold points outside the inner
    // diamond back onto the octahedron's lower half.
    let inside = clamp(point, vec2f(-1.0), vec2f(1.0));
    let z = 1.0 - abs(inside.x) - abs(inside.y);
    let xy = select(inside, fold(inside), z < 0.0);

    // Restore exact zeros after normalization; `normalize` alone does not
    // guarantee that zero components stay zero.
    let unnormalized = vec3f(xy, z);
    return select(normalize(unnormalized), vec3f(0.0), unnormalized == vec3f(0.0));
}

/// Stores `direction` in one `u32`, using `bits` bits for each of its two
/// octahedral coordinates. Only orientation is stored, not length. Read the result
/// with `octahedral_unpack`, passing the same `bits`.
///
/// Each coordinate uses a signed integer code to represent a value in [-1, 1],
/// following the format described by `quantize_snorm`. Codes use two's complement:
/// the first occupies bits `0` to `bits - 1`, and the second occupies the next
/// `bits` bits. Higher bits are zero. With `bits = 16`, for example, `(0, 0, 1)`
/// gives `0x00000000` and `(0, 0, -1)` gives `0x7FFF7FFF`.
///
/// Rather than rounding each coordinate separately, this tries the four codes
/// around the encoded point and keeps the one whose decoded direction is closest
/// to `direction`. That gives a smaller error than quantizing the result of
/// `octahedral_encode` directly.
///
/// In tests on an Apple M1 Max through Metal, unpacking the result recovered the
/// input direction with an angular error no greater than
/// `1.5 / (2^(bits - 1) - 1)` radians for every `bits` from `2` to `16`. For example,
/// the error was within about 0.0118 radians for `bits = 8` and 4.6e-5 for `bits = 16`.
/// This is an observed bound,
/// not a guarantee for every input or device. Tests covered the axes, the poles,
/// the boundaries between the eight sign combinations, and a grid of 8,320
/// directions over the sphere.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires `bits` from `2` to `16`, finite components of `direction`, and a
/// length from 2^-60 to 2^60. Other bit counts give an unspecified result. The zero
/// vector has no direction, so its result is unspecified. NaN and infinity are
/// outside the supported input domain.
///
/// Known issue: wgpu enables fast math on Metal, allowing the compiler to reorder
/// calculations or multiply by a reciprocal instead of dividing. Small rounding
/// differences can change the stored code when two choices recover nearly equally
/// accurate directions. The observed bound above was measured with fast math
/// enabled. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn octahedral_pack(direction: vec3f, bits: u32) -> u32 {
    let scale = i32((1u << (bits - 1u)) - 1u);
    let unit = normalize(direction);

    // Start with the code at or below each coordinate and try all four combinations
    // of that code and the next one, clamping at the largest code. Choose the decoded
    // direction closest to `unit`; keep the first candidate on a tie.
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

    // Write each signed code into its own `bits`-wide field in two's complement.
    let fields = bitcast<vec2u>(best);
    return insertBits(insertBits(0u, fields.x, 0u, bits), fields.y, bits, bits);
}

/// Recovers a unit-length direction from `packed`. To read a result from
/// `octahedral_pack`, pass the same `bits` used to pack it.
///
/// The first coordinate occupies bits `0` to `bits - 1`, and the second occupies
/// the next `bits` bits. Higher bits are ignored. Each signed integer code is
/// converted to a coordinate in [-1, 1] as described by `dequantize_snorm`, then
/// the pair is decoded with `octahedral_decode`. The most negative code,
/// `-2^(bits - 1)`, reads as `-1.0`, although `octahedral_pack` never writes it.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires `bits` from `2` to `16`. Other bit counts give an unspecified result.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may reorder
/// arithmetic, changing the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn octahedral_unpack(packed: u32, bits: u32) -> vec3f {
    return octahedral_decode(unpack_snorm_vec2f(packed, vec2u(bits)));
}
