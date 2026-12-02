// Generated from src/shaders/trans/affine.wesl.j2. Do not edit.
//! [Affine transforms](https://en.wikipedia.org/wiki/Affine_transformation) of points, directions and normals: a compact
//! [scale–rotation–translation transform](https://en.wikipedia.org/wiki/Similarity_%28geometry%29), packed 3×4 rows, inverses of 4×4
//! affine matrices, and the normal transform.
//!
//! A `Similarity` scales uniformly, then rotates by a [quaternion](https://en.wikipedia.org/wiki/Quaternions_and_spatial_rotation) (XYZW, as in
//! `nibe::trans::quaternion`), then translates. Composing two gives another
//! `Similarity`, and so does inverting one, so instance data can stay in this
//! 32-byte form all the way to the vertex shader.
//!
//! Packed rows store the top three rows of a 4×4 affine matrix as the three
//! columns of a `mat3x4f`. That takes 48 bytes, where a `mat4x4f` takes 64,
//! and its WGSL storage layout is three consecutive `vec4f`, each one row
//! `(m0, m1, m2, translation)`.
//!
//! 4×4 matrices here are affine: the bottom row is `(0, 0, 0, 1)`, and points
//! transform as `m * vec4f(p, 1.0)`.
//!
//! ```wesl
//! import nibe::trans::affine::{Similarity, similarity_compose, similarity_point, transform_normal};
//!
//! // Places a vertex of an attached part: first into its host's space, then into
//! // the world.
//! fn place(world_from_host: Similarity, host_from_part: Similarity, p: vec3f) -> vec3f {
//!     return similarity_point(similarity_compose(world_from_host, host_from_part), p);
//! }
//!
//! // Moves a mesh normal into the world with a general linear part.
//! fn world_normal(world_from_local: mat4x4f, n: vec3f) -> vec3f {
//!     let linear = mat3x3f(world_from_local[0].xyz, world_from_local[1].xyz, world_from_local[2].xyz);
//!     return transform_normal(linear, n);
//! }
//! ```

import nibe::linalg::matrix::{cofactor_mat3x3f, inverse_mat3x3f};
import nibe::math::vector::normalize_or_zero_vec3f;
import nibe::trans::quaternion::{quat_conjugate, quat_mul, quat_rotate, quat_to_mat3};

/// A uniform scale, then a rotation, then a translation.
///
/// In storage and uniform buffers the struct is 32 bytes with 16-byte
/// alignment: `rotation` at byte 0, `translation` at byte 16, and `scale` at
/// byte 28.
public struct Similarity {
    /// Unit quaternion (XYZW) of the rotation.
    rotation: vec4f,

    /// Offset added after scaling and rotating.
    translation: vec3f,

    /// Uniform scale factor, applied first. Nonzero; a negative scale also
    /// mirrors through the origin.
    scale: f32,
}

/// Returns the point `p` transformed by `s`:
/// `s.translation + quat_rotate(s.rotation, p * s.scale)`.
///
/// Requires a unit-length `s.rotation`, accurate to a few ULP, and a scaled
/// point and result whose components stay below about 1e18 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn similarity_point(s: Similarity, p: vec3f) -> vec3f {
    return s.translation + quat_rotate(s.rotation, p * s.scale);
}

/// Returns the direction or offset `v` transformed by `s`, without the
/// translation: `quat_rotate(s.rotation, v * s.scale)`.
///
/// For a unit normal, rotate by `s.rotation` alone: a uniform scale does not
/// change normal directions. A negative scale reverses directions, so negate
/// such a normal too if it must keep pointing out of a surface.
///
/// Requires a unit-length `s.rotation`, accurate to a few ULP, and a scaled
/// vector whose components stay below about 1e18 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn similarity_vector(s: Similarity, v: vec3f) -> vec3f {
    return quat_rotate(s.rotation, v * s.scale);
}

/// Returns the transform that applies `b` first and then `a`.
///
/// `similarity_point(similarity_compose(a, b), p)` equals
/// `similarity_point(a, similarity_point(b, p))` up to rounding, matching the
/// order of `quat_mul` and of matrix products.
///
/// Requires unit-length rotations, accurate to a few ULP, a finite product of
/// scales, and `b.translation * a.scale` with components no larger than about
/// 1e18 in magnitude, as `quat_rotate` requires. The combined translation must
/// stay finite. The rotation of the
/// result drifts from unit length by a few ULP per composition; renormalize it
/// with `quat_normalize` after long chains.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn similarity_compose(a: Similarity, b: Similarity) -> Similarity {
    return Similarity(
            quat_mul(a.rotation, b.rotation),
            a.translation + quat_rotate(a.rotation, b.translation * a.scale),
            a.scale * b.scale,
        );
}

/// Returns the inverse of `s`, so that composing the two in either order gives
/// the identity transform.
///
/// Requires a unit-length `s.rotation`, accurate to a few ULP, and a scale from
/// 2^-126 to 2^126 in magnitude, about 1.2e-38 to 8.5e37, so that its
/// reciprocal is a normal `f32`. `s.translation / s.scale` must have components
/// no larger than about 1e18 in magnitude, as `quat_rotate` requires.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn similarity_inverse(s: Similarity) -> Similarity {
    let rotation = quat_conjugate(s.rotation);
    let inverse_scale = 1.0 / s.scale;
    return Similarity(
            rotation,
            -quat_rotate(rotation, s.translation * inverse_scale),
            inverse_scale,
        );
}

/// Returns the 4×4 affine matrix of `s`: `m * vec4f(p, 1.0)` equals
/// `vec4f(similarity_point(s, p), 1.0)` up to rounding.
///
/// Requires a unit-length `s.rotation`, accurate to a few ULP, and a finite
/// `s.scale`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn similarity_to_mat4(s: Similarity) -> mat4x4f {
    let linear = quat_to_mat3(s.rotation) * s.scale;
    return mat4x4f(
            vec4f(linear[0], 0.0),
            vec4f(linear[1], 0.0),
            vec4f(linear[2], 0.0),
            vec4f(s.translation, 1.0),
        );
}

/// Returns the packed rows of the affine matrix `m`: its top three rows, as the
/// columns of a `mat3x4f`.
///
/// The bottom row of `m` is ignored.
@must_use public fn affine_rows_from_mat4(m: mat4x4f) -> mat3x4f {
    return mat3x4f(
            vec4f(m[0].x, m[1].x, m[2].x, m[3].x),
            vec4f(m[0].y, m[1].y, m[2].y, m[3].y),
            vec4f(m[0].z, m[1].z, m[2].z, m[3].z),
        );
}

/// Returns the 4×4 affine matrix whose top three rows are the packed `rows`,
/// with `(0, 0, 0, 1)` as its bottom row.
@must_use public fn affine_rows_to_mat4(rows: mat3x4f) -> mat4x4f {
    let t = transpose(rows);
    return mat4x4f(
            vec4f(t[0], 0.0),
            vec4f(t[1], 0.0),
            vec4f(t[2], 0.0),
            vec4f(t[3], 1.0),
        );
}

/// Returns the point `p` transformed by the packed affine `rows`, including the
/// translation.
///
/// Equals `(affine_rows_to_mat4(rows) * vec4f(p, 1.0)).xyz` up to rounding.
///
/// Requires each row's dot product with `vec4f(p, 1.0)` to stay finite: for
/// example, entries and components below about 9e18 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn affine_rows_point(rows: mat3x4f, p: vec3f) -> vec3f {
    return vec4f(p, 1.0) * rows;
}

/// Returns the direction or offset `v` transformed by the packed affine `rows`,
/// without the translation.
///
/// For normals under a transform that is not a rotation, use `transform_normal`
/// with the linear part instead.
///
/// Requires each row's dot product with `vec4f(v, 0.0)` to stay finite: for
/// example, entries and components below about 9e18 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn affine_rows_vector(rows: mat3x4f, v: vec3f) -> vec3f {
    return vec4f(v, 0.0) * rows;
}

/// Returns the packed rows of the transform that applies `b` first and then
/// `a`, both given as packed rows.
///
/// Equals the packed rows of `affine_rows_to_mat4(a) * affine_rows_to_mat4(b)`
/// up to rounding.
///
/// Requires entries whose products and sums stay finite: for example, below
/// about 9e18 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn affine_rows_compose(a: mat3x4f, b: mat3x4f) -> mat3x4f {
    // Row i of the product is row i of `a` times the 4x4 form of `b`.
    let b4 = affine_rows_to_mat4(b);
    return mat3x4f(a[0] * b4, a[1] * b4, a[2] * b4);
}

/// Returns the inverse of the rigid transform `m`: a rotation followed by a
/// translation.
///
/// The inverse is the transposed rotation followed by the rotated, negated
/// translation, computed without a general matrix inverse. This is the usual way
/// to turn a camera's world-from-view matrix into its view matrix.
///
/// Requires an affine `m` whose top-left 3×3 block is a rotation: orthonormal
/// columns, accurate to a few ULP. For any other `m`, such as one with scaling,
/// the result is not its inverse; use `affine_inverse` instead.
///
/// Requires translation components no larger than about 1e38 in magnitude, so
/// that the inverse translation, a sum of three products with rotation
/// entries, stays finite.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn rigid_inverse(m: mat4x4f) -> mat4x4f {
    let rotation = transpose(
            mat3x3f(
                m[0].xyz,
                m[1].xyz,
                m[2].xyz,
            ),
        );
    return mat4x4f(
            vec4f(rotation[0], 0.0),
            vec4f(rotation[1], 0.0),
            vec4f(rotation[2], 0.0),
            vec4f(-(rotation * m[3].xyz), 1.0),
        );
}

/// Returns the inverse of the affine matrix `m`.
///
/// Inverts only the top-left 3×3 block, with `inverse_mat3x3f` from
/// `nibe::linalg::matrix`, whose contract applies to that block, and then
/// the translation. The bottom row of `m` is taken as `(0, 0, 0, 1)`.
///
/// Also requires the inverse translation, the inverted block times the
/// translation, to be finite, including each product and partial sum. For
/// example, a block of `0.5` times the identity with a translation component
/// of 2^127 gives an inverse translation of -2^128, which overflows.
///
/// For a rotation and translation, `rigid_inverse` is cheaper and more
/// accurate.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn affine_inverse(m: mat4x4f) -> mat4x4f {
    let linear = inverse_mat3x3f(
            mat3x3f(
                m[0].xyz,
                m[1].xyz,
                m[2].xyz,
            ),
        );
    return mat4x4f(
            vec4f(linear[0], 0.0),
            vec4f(linear[1], 0.0),
            vec4f(linear[2], 0.0),
            vec4f(-(linear * m[3].xyz), 1.0),
        );
}

/// Returns the unit normal of a surface after the linear transform `m`, given
/// its normal `n` before it.
///
/// The result is the direction of the inverse transpose of `m` times `n`, so it
/// stays perpendicular to the transformed surface under any scaling or shear.
/// Its side follows the sign of the computed determinant of `m`: it is negated
/// when that is negative, so for a mirroring `m` it keeps pointing to the same
/// side of the surface.
///
/// For a nearly singular or very small `m`, rounding or flushing of the
/// cofactors and the determinant can give the determinant the wrong sign, or
/// zero, and the opposite normal may come back. For example,
/// `m = diag(-2^20, 2^-70, 2^-76)` has determinant -2^-126, but the cofactor
/// 2^-146 that it is computed from may flush to zero, and then
/// `n = (0, 0, 1)` comes back as `(0, 0, -1)`.
///
/// `n` need not be unit length. Uses the cofactor matrix of `m`, so no inverse
/// is needed, and a singular `m` that flattens the surface still gives the
/// normal of the flattened surface. Returns the zero vector when the computed
/// transformed normal is shorter than 2^-51, about 4.4e-16, as when `m`
/// flattens the surface onto a line or a point.
///
/// To move a normal the other way, from the transformed space back, use
/// `transpose(m)` in place of the cofactor matrix: `normalize(transpose(m) * n)`.
///
/// Requires entries of `m` and components of `n` no larger than 2^20, about
/// 1e6, in magnitude, so that the determinant and the transformed normal,
/// products of three of them, stay finite and the transformed normal can be
/// normalized.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. For a nearly singular `m` this can also flip the sign of
/// a mirroring determinant. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn transform_normal(m: mat3x3f, n: vec3f) -> vec3f {
    // The cofactor matrix is determinant(m) times the inverse transpose; undo the
    // determinant's sign so mirroring keeps the normal on the same side.
    let cofactor = cofactor_mat3x3f(m);
    let determinant = dot(m[0], cofactor[0]);
    let side = select(1.0, -1.0, determinant < 0.0);
    return normalize_or_zero_vec3f(cofactor * n) * side;
}
