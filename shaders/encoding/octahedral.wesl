// Generated from src/shaders/encoding/octahedral.wesl.j2. Do not edit.
//! Store a 3D direction, such as a surface normal, as two numbers instead of three.
//!
//! Octahedral encoding projects the direction onto an octahedron, an eight-sided
//! shape with corners on the axes, then unfolds it into the square [-1, 1] x [-1, 1].
//! Directions with `z >= 0` map to the inner diamond, where `|x| + |y| <= 1`;
//! directions with `z < 0` map to the four corner triangles. The centre represents
//! `(0, 0, 1)`, and all four corners represent `(0, 0, -1)`.
//!
//! `octahedral_encode` converts a direction to a point in this square.
//! `octahedral_decode` converts the point back to a unit-length direction. To save
//! more space, quantize the two coordinates with WGSL's `pack2x16snorm` or
//! `fisher::encoding::quantize`. Quantization introduces additional error. Nearby
//! directions can lie on opposite edges of the square at a seam.
//!
//! The mapping follows Meyer et al., "On Floating-Point Normal Vectors" (2010), and
//! Cigolle et al., "A Survey of Efficient Representations for Independent Unit
//! Vectors" (2014).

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
/// Only orientation matters; `direction` need not have unit length. `(0, 0, 1)` maps
/// to `(0, 0)`, and `(0, 0, -1)` maps to `(1, 1)`. Directions in the `z = 0` plane
/// lie on the inner diamond's edge: for example, `(1, 0, 0)` maps to `(1, 0)`.
///
/// Decoding the result with `octahedral_decode` recovers the input direction within
/// 2^-20 radians (about 9.5e-7). This bound has been tested on axes, poles,
/// boundaries between octants, and a grid over the sphere; it is not proven for every
/// input. It holds for arithmetic evaluated in source order.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite components and a length from 2^-60 to 2^60. The zero vector has no
/// direction, and its result is unspecified. NaN and infinity are outside the
/// supported input domain.
///
/// Known issue: wgpu enables fast math on Metal. The compiler may reorder arithmetic
/// or replace division with multiplication by a reciprocal, so the error bound is not
/// guaranteed. The encoded point still stays in the square. See [known
/// issues](../known_issues.md#fast-math-on-metal).
@must_use public fn octahedral_encode(direction: vec3f) -> vec2f {
    // Project onto the octahedron `|x| + |y| + |z| = 1`. Its first two coordinates
    // already encode directions in the upper half.
    let l1_length = abs(direction.x) + abs(direction.y) + abs(direction.z);
    let upper = direction.xy / l1_length;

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
/// are exactly zero in the mapping, such as `x` and `y` at the poles, remain zero.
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
    return normalize(vec3f(xy, z));
}
