// Generated from src/shaders/linalg/matrix.wesl.j2. Do not edit.
//! Matrix operations that WGSL lacks: inverse, cofactor and adjugate matrices,
//! outer products, and the cross-product matrix.
//!
//! WGSL already provides `determinant` and `transpose`. Matrices are
//! column-major: `m[j]` is column `j`, and constructors list columns.
//!
//! NaNs and infinities are outside the supported input domain of every function.

/// Returns the cofactor matrix of `m`: the matrix whose entry at row `i`,
/// column `j` is the determinant of `m` with row `i` and column `j` removed,
/// negated when `i + j` is odd.
///
/// For an invertible `m` this equals `determinant(m) * transpose(inverse(m))`,
/// but it is defined for every `m`, including singular ones. Its transpose is
/// the adjugate; see `adjugate`.
///
/// The entries are those of `m`, rearranged and negated, so the result is exact.
///
/// @family cofactor
/// @variant type=mat2x2f
@must_use public fn cofactor_mat2x2f(m: mat2x2f) -> mat2x2f {
    return mat2x2f(
            vec2f(m[1].y, -m[1].x),
            vec2f(-m[0].y, m[0].x),
        );
}

/// Returns the cofactor matrix of `m`: the matrix whose entry at row `i`,
/// column `j` is the determinant of `m` with row `i` and column `j` removed,
/// negated when `i + j` is odd.
///
/// For an invertible `m` this equals `determinant(m) * transpose(inverse(m))`,
/// but it is defined for every `m`, including singular ones. Its transpose is
/// the adjugate; see `adjugate`.
///
/// For a linear map `m`, `cofactor(m) * cross(a, b)` equals
/// `cross(m * a, m * b)`, so it maps surface normals consistently with the
/// winding of transformed triangles.
///
/// Requires entries no larger than about 1.3e19 in magnitude, so that
/// every product of 2 entries and its sums stay finite.
///
/// When every product and sum is exactly representable, as for small integer
/// entries, the result is exact.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing the
/// last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cofactor
/// @variant type=mat3x3f
@must_use public fn cofactor_mat3x3f(m: mat3x3f) -> mat3x3f {
    // Each column of the cofactor matrix is the cross product of the other two
    // columns of `m`, in cyclic order.
    return mat3x3f(
            cross(m[1], m[2]),
            cross(m[2], m[0]),
            cross(m[0], m[1]),
        );
}

/// Returns the cofactor matrix of `m`: the matrix whose entry at row `i`,
/// column `j` is the determinant of `m` with row `i` and column `j` removed,
/// negated when `i + j` is odd.
///
/// For an invertible `m` this equals `determinant(m) * transpose(inverse(m))`,
/// but it is defined for every `m`, including singular ones. Its transpose is
/// the adjugate; see `adjugate`.
///
/// Requires entries no larger than about 3.8e12 in magnitude, so that
/// every product of 3 entries and its sums stay finite.
///
/// When every product and sum is exactly representable, as for small integer
/// entries, the result is exact.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing the
/// last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cofactor
/// @variant type=mat4x4f
@must_use public fn cofactor_mat4x4f(m: mat4x4f) -> mat4x4f {
    return cofactor_parts_mat4x4f(m).cofactor;
}

// The cofactor matrix of a 4x4 matrix and its determinant, computed together
// because both reuse the same 3D cross products.
struct CofactorParts4 {
    cofactor: mat4x4f,
    determinant: f32,
}

// Returns the cofactor matrix of `m` with its determinant.
//
// Follows Lengyel, "Foundations of Game Engine Development", vol. 1, §1.7.5:
// with columns a, b, c, d split into their xyz parts and w components x, y, z,
// w, the rows of the adjugate are built from s = a × b, t = c × d,
// u = y a - x b, and v = w c - z d. Here they become columns of the cofactor
// matrix.
fn cofactor_parts_mat4x4f(m: mat4x4f) -> CofactorParts4 {
    let a = m[0].xyz;
    let b = m[1].xyz;
    let c = m[2].xyz;
    let d = m[3].xyz;
    let x = m[0].w;
    let y = m[1].w;
    let z = m[2].w;
    let w = m[3].w;

    let s = cross(a, b);
    let t = cross(c, d);
    let u = a * y - b * x;
    let v = c * w - d * z;

    let cofactor = mat4x4f(
            vec4f(cross(b, v) + t * y, -dot(b, t)),
            vec4f(cross(v, a) - t * x, dot(a, t)),
            vec4f(cross(d, u) + s * w, -dot(d, s)),
            vec4f(cross(u, c) - s * z, dot(c, s)),
        );
    return CofactorParts4(cofactor, dot(s, v) + dot(t, u));
}

/// Returns the adjugate of `m`: the transpose of its cofactor matrix.
///
/// `m * adjugate(m)` equals `determinant(m)` times the identity, for every `m`.
/// For an invertible `m`, the adjugate is `determinant(m) * inverse(m)`.
///
/// The entries are those of `m`, rearranged and negated, so the result is exact.
///
/// @family adjugate
/// @variant type=mat2x2f
@must_use public fn adjugate_mat2x2f(m: mat2x2f) -> mat2x2f {
    return transpose(cofactor_mat2x2f(m));
}

/// Returns the adjugate of `m`: the transpose of its cofactor matrix.
///
/// `m * adjugate(m)` equals `determinant(m)` times the identity, for every `m`.
/// For an invertible `m`, the adjugate is `determinant(m) * inverse(m)`.
///
/// Requires entries no larger than about 1.3e19 in magnitude, so that
/// every product of 2 entries and its sums stay finite.
///
/// When every product and sum is exactly representable, as for small integer
/// entries, the result is exact.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing the
/// last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family adjugate
/// @variant type=mat3x3f
@must_use public fn adjugate_mat3x3f(m: mat3x3f) -> mat3x3f {
    return transpose(cofactor_mat3x3f(m));
}

/// Returns the adjugate of `m`: the transpose of its cofactor matrix.
///
/// `m * adjugate(m)` equals `determinant(m)` times the identity, for every `m`.
/// For an invertible `m`, the adjugate is `determinant(m) * inverse(m)`.
///
/// Requires entries no larger than about 3.8e12 in magnitude, so that
/// every product of 3 entries and its sums stay finite.
///
/// When every product and sum is exactly representable, as for small integer
/// entries, the result is exact.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing the
/// last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family adjugate
/// @variant type=mat4x4f
@must_use public fn adjugate_mat4x4f(m: mat4x4f) -> mat4x4f {
    return transpose(cofactor_mat4x4f(m));
}

/// Returns the inverse of `m`, so that `m * inverse(m)` is the identity.
///
/// Requires an invertible `m` whose determinant is from 2^-126 to 2^126, about
/// 1.2e-38 to 8.5e37, in magnitude, so that its reciprocal is a normal `f32`.
/// The result for a singular matrix is not specified. To
/// detect one, check `determinant(m)` first, relative to the scale of the
/// entries.
///
/// Requires entries no larger than about 1.3e19 in magnitude, so that
/// every product of 2 entries and its sums stay finite.
///
/// The error grows with the condition number of `m`; no bound is promised.
/// Well-conditioned matrices, such as rotations and moderate scales, give
/// results within a few ULP of their largest entry. When every cofactor
/// product and sum is exactly representable, the determinant is a power of
/// two, and every nonzero entry of the result is at least 2^-126 in magnitude,
/// the result is exact. Smaller entries may be flushed to zero.
///
/// For a rotation, `transpose` gives the inverse exactly and more cheaply.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing the
/// last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family inverse
/// @variant type=mat2x2f
@must_use public fn inverse_mat2x2f(m: mat2x2f) -> mat2x2f {
    return adjugate_mat2x2f(m) * (1.0 / determinant(m));
}

/// Returns the inverse of `m`, so that `m * inverse(m)` is the identity.
///
/// Requires an invertible `m` whose determinant is from 2^-126 to 2^126, about
/// 1.2e-38 to 8.5e37, in magnitude, so that its reciprocal is a normal `f32`.
/// The result for a singular matrix is not specified. To
/// detect one, check `determinant(m)` first, relative to the scale of the
/// entries.
///
/// Requires entries no larger than about 3.8e12 in magnitude, so that
/// every product of 3 entries and its sums stay finite.
///
/// The error grows with the condition number of `m`; no bound is promised.
/// Well-conditioned matrices, such as rotations and moderate scales, give
/// results within a few ULP of their largest entry. When every cofactor
/// product and sum is exactly representable, the determinant is a power of
/// two, and every nonzero entry of the result is at least 2^-126 in magnitude,
/// the result is exact. Smaller entries may be flushed to zero.
///
/// For a rotation, `transpose` gives the inverse exactly and more cheaply.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing the
/// last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family inverse
/// @variant type=mat3x3f
@must_use public fn inverse_mat3x3f(m: mat3x3f) -> mat3x3f {
    let cofactor = cofactor_mat3x3f(m);
    return transpose(cofactor) * (1.0 / dot(m[0], cofactor[0]));
}

/// Returns the inverse of `m`, so that `m * inverse(m)` is the identity.
///
/// Requires an invertible `m` whose determinant is from 2^-126 to 2^126, about
/// 1.2e-38 to 8.5e37, in magnitude, so that its reciprocal is a normal `f32`.
/// The result for a singular matrix is not specified. To
/// detect one, check `determinant(m)` first, relative to the scale of the
/// entries.
///
/// Requires entries no larger than about 1.9e9 in magnitude, so that
/// every product of 4 entries and its sums stay finite.
///
/// The error grows with the condition number of `m`; no bound is promised.
/// Well-conditioned matrices, such as rotations and moderate scales, give
/// results within a few ULP of their largest entry. When every cofactor
/// product and sum is exactly representable, the determinant is a power of
/// two, and every nonzero entry of the result is at least 2^-126 in magnitude,
/// the result is exact. Smaller entries may be flushed to zero.
///
/// For a rotation, `transpose` gives the inverse exactly and more cheaply.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing the
/// last bits of inexact results. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family inverse
/// @variant type=mat4x4f
@must_use public fn inverse_mat4x4f(m: mat4x4f) -> mat4x4f {
    let parts = cofactor_parts_mat4x4f(m);
    return transpose(parts.cofactor) * (1.0 / parts.determinant);
}

/// Returns the outer product of `a` and `b`: the 2×2
/// matrix whose entry at row `i`, column `j` is `a[i] * b[j]`.
///
/// Column `j` of the result is `a * b[j]`. Multiplying the result by a vector
/// `v` gives `a * dot(b, v)`.
///
/// Requires every product `a[i] * b[j]` to be finite. NaNs and infinities are
/// outside the supported input domain.
///
/// Each entry is a single correctly rounded product, so the result is exact
/// whenever the products are representable. A nonzero product below 2^-126 in
/// magnitude is subnormal and may be flushed to zero.
///
/// @family outer_product
/// @variant type=mat2x2f
@must_use public fn outer_product_mat2x2f(a: vec2f, b: vec2f) -> mat2x2f {
    return mat2x2f(
            a * b[0],
            a * b[1],
        );
}

/// Returns the outer product of `a` and `b`: the 3×2
/// matrix whose entry at row `i`, column `j` is `a[i] * b[j]`.
///
/// Column `j` of the result is `a * b[j]`. Multiplying the result by a vector
/// `v` gives `a * dot(b, v)`.
///
/// Requires every product `a[i] * b[j]` to be finite. NaNs and infinities are
/// outside the supported input domain.
///
/// Each entry is a single correctly rounded product, so the result is exact
/// whenever the products are representable. A nonzero product below 2^-126 in
/// magnitude is subnormal and may be flushed to zero.
///
/// @family outer_product
/// @variant type=mat2x3f
@must_use public fn outer_product_mat2x3f(a: vec3f, b: vec2f) -> mat2x3f {
    return mat2x3f(a * b[0], a * b[1]);
}

/// Returns the outer product of `a` and `b`: the 4×2
/// matrix whose entry at row `i`, column `j` is `a[i] * b[j]`.
///
/// Column `j` of the result is `a * b[j]`. Multiplying the result by a vector
/// `v` gives `a * dot(b, v)`.
///
/// Requires every product `a[i] * b[j]` to be finite. NaNs and infinities are
/// outside the supported input domain.
///
/// Each entry is a single correctly rounded product, so the result is exact
/// whenever the products are representable. A nonzero product below 2^-126 in
/// magnitude is subnormal and may be flushed to zero.
///
/// @family outer_product
/// @variant type=mat2x4f
@must_use public fn outer_product_mat2x4f(a: vec4f, b: vec2f) -> mat2x4f {
    return mat2x4f(a * b[0], a * b[1]);
}

/// Returns the outer product of `a` and `b`: the 2×3
/// matrix whose entry at row `i`, column `j` is `a[i] * b[j]`.
///
/// Column `j` of the result is `a * b[j]`. Multiplying the result by a vector
/// `v` gives `a * dot(b, v)`.
///
/// Requires every product `a[i] * b[j]` to be finite. NaNs and infinities are
/// outside the supported input domain.
///
/// Each entry is a single correctly rounded product, so the result is exact
/// whenever the products are representable. A nonzero product below 2^-126 in
/// magnitude is subnormal and may be flushed to zero.
///
/// @family outer_product
/// @variant type=mat3x2f
@must_use public fn outer_product_mat3x2f(a: vec2f, b: vec3f) -> mat3x2f {
    return mat3x2f(a * b[0], a * b[1], a * b[2]);
}

/// Returns the outer product of `a` and `b`: the 3×3
/// matrix whose entry at row `i`, column `j` is `a[i] * b[j]`.
///
/// Column `j` of the result is `a * b[j]`. Multiplying the result by a vector
/// `v` gives `a * dot(b, v)`.
///
/// Requires every product `a[i] * b[j]` to be finite. NaNs and infinities are
/// outside the supported input domain.
///
/// Each entry is a single correctly rounded product, so the result is exact
/// whenever the products are representable. A nonzero product below 2^-126 in
/// magnitude is subnormal and may be flushed to zero.
///
/// @family outer_product
/// @variant type=mat3x3f
@must_use public fn outer_product_mat3x3f(a: vec3f, b: vec3f) -> mat3x3f {
    return mat3x3f(
            a * b[0],
            a * b[1],
            a * b[2],
        );
}

/// Returns the outer product of `a` and `b`: the 4×3
/// matrix whose entry at row `i`, column `j` is `a[i] * b[j]`.
///
/// Column `j` of the result is `a * b[j]`. Multiplying the result by a vector
/// `v` gives `a * dot(b, v)`.
///
/// Requires every product `a[i] * b[j]` to be finite. NaNs and infinities are
/// outside the supported input domain.
///
/// Each entry is a single correctly rounded product, so the result is exact
/// whenever the products are representable. A nonzero product below 2^-126 in
/// magnitude is subnormal and may be flushed to zero.
///
/// @family outer_product
/// @variant type=mat3x4f
@must_use public fn outer_product_mat3x4f(a: vec4f, b: vec3f) -> mat3x4f {
    return mat3x4f(a * b[0], a * b[1], a * b[2]);
}

/// Returns the outer product of `a` and `b`: the 2×4
/// matrix whose entry at row `i`, column `j` is `a[i] * b[j]`.
///
/// Column `j` of the result is `a * b[j]`. Multiplying the result by a vector
/// `v` gives `a * dot(b, v)`.
///
/// Requires every product `a[i] * b[j]` to be finite. NaNs and infinities are
/// outside the supported input domain.
///
/// Each entry is a single correctly rounded product, so the result is exact
/// whenever the products are representable. A nonzero product below 2^-126 in
/// magnitude is subnormal and may be flushed to zero.
///
/// @family outer_product
/// @variant type=mat4x2f
@must_use public fn outer_product_mat4x2f(a: vec2f, b: vec4f) -> mat4x2f {
    return mat4x2f(a * b[0], a * b[1], a * b[2], a * b[3]);
}

/// Returns the outer product of `a` and `b`: the 3×4
/// matrix whose entry at row `i`, column `j` is `a[i] * b[j]`.
///
/// Column `j` of the result is `a * b[j]`. Multiplying the result by a vector
/// `v` gives `a * dot(b, v)`.
///
/// Requires every product `a[i] * b[j]` to be finite. NaNs and infinities are
/// outside the supported input domain.
///
/// Each entry is a single correctly rounded product, so the result is exact
/// whenever the products are representable. A nonzero product below 2^-126 in
/// magnitude is subnormal and may be flushed to zero.
///
/// @family outer_product
/// @variant type=mat4x3f
@must_use public fn outer_product_mat4x3f(a: vec3f, b: vec4f) -> mat4x3f {
    return mat4x3f(a * b[0], a * b[1], a * b[2], a * b[3]);
}

/// Returns the outer product of `a` and `b`: the 4×4
/// matrix whose entry at row `i`, column `j` is `a[i] * b[j]`.
///
/// Column `j` of the result is `a * b[j]`. Multiplying the result by a vector
/// `v` gives `a * dot(b, v)`.
///
/// Requires every product `a[i] * b[j]` to be finite. NaNs and infinities are
/// outside the supported input domain.
///
/// Each entry is a single correctly rounded product, so the result is exact
/// whenever the products are representable. A nonzero product below 2^-126 in
/// magnitude is subnormal and may be flushed to zero.
///
/// @family outer_product
/// @variant type=mat4x4f
@must_use public fn outer_product_mat4x4f(a: vec4f, b: vec4f) -> mat4x4f {
    return mat4x4f(
            a * b[0],
            a * b[1],
            a * b[2],
            a * b[3],
        );
}

/// Returns the cross-product matrix of `v`: the matrix `k` with `k * w` equal
/// to `cross(v, w)` for every `w`.
///
/// The matrix is skew-symmetric: `transpose(k)` is `-k`, so `w * k` equals
/// `cross(w, v)`. Its entries are those of `v`, negated or zero, so the result is
/// exact.
///
/// @family cross_matrix
/// @variant type=vec3f
@must_use public fn cross_matrix_vec3f(v: vec3f) -> mat3x3f {
    return mat3x3f(
            vec3f(0.0, v.z, -v.y),
            vec3f(-v.z, 0.0, v.x),
            vec3f(v.y, -v.x, 0.0),
        );
}
