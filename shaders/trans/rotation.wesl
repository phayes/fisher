// Generated from src/shaders/trans/rotation.wesl.j2. Do not edit.
//! Rotations of vectors and [rotation matrices](https://en.wikipedia.org/wiki/Rotation_matrix), in 2D and about an axis in 3D.
//!
//! Angles are in [radians](https://en.wikipedia.org/wiki/Radian). Rotations are counter-clockwise: in 2D from +x
//! toward +y, and in 3D when viewed from the tip of the axis looking toward the
//! origin ([right-handed](https://en.wikipedia.org/wiki/Right-hand_rule)). For example, a quarter turn about +z takes +x to +y.
//! Each `rotate_*` function rotates a vector; the matching `rotation_matrix_*`
//! returns the matrix that does the same, so that `m * v` rotates `v`.
//!
//! For quaternions, see `nibe::trans::quaternion`.
//!
//! The `sin` and `cos` that these functions use are accurate to about 2^-11 by
//! WGSL's bound for angles from -π to π, and have no bound outside that range.
//! Most GPUs are far more accurate.

import nibe::trans::quaternion::{quat_from_to, quat_to_mat3};

/// Returns `v` rotated counter-clockwise by `angle` radians.
///
/// A quarter turn, `angle` = π/2, matches `perp_vec2f` from
/// `nibe::math::vector` up to rounding of `sin` and `cos`. Treating `v` as a
/// complex number, this matches
/// `complex_mul_vec2f(complex_from_angle(angle), v)` from
/// `nibe::math::complex`.
///
/// Requires an `angle` from -π to π for the accuracy bound above, and
/// components of `v` no larger than about 1e19 in magnitude. Each component of
/// the result is within about 2^-10 times the length of `v` of the exact value.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn rotate_2d(v: vec2f, angle: f32) -> vec2f {
    let c = cos(angle);
    let s = sin(angle);
    return vec2f(c * v.x - s * v.y, s * v.x + c * v.y);
}

/// Returns the matrix that rotates 2D vectors counter-clockwise by `angle`
/// radians: columns `(cos, sin)` and `(-sin, cos)`.
///
/// Requires an `angle` from -π to π for the accuracy bound above. Each entry
/// is within about 2^-11 of the exact value.
@must_use public fn rotation_matrix_2d(angle: f32) -> mat2x2f {
    let c = cos(angle);
    let s = sin(angle);
    return mat2x2f(
            vec2f(c, s),
            vec2f(-s, c),
        );
}

/// Returns `v` rotated by `angle` radians about the unit vector `axis`, by
/// [Rodrigues' formula](https://en.wikipedia.org/wiki/Rodrigues%27_rotation_formula).
///
/// Requires a unit-length `axis`, accurate to a few ULP, an `angle` from -π
/// to π for the accuracy bound above, and components of `v` no larger than
/// about 1e18 in magnitude. Each component of the result is within about 2^-9
/// times the length of `v` of the exact value. A non-unit `axis` gives a result
/// that is not a rotation of `v`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn rotate_axis_angle(v: vec3f, axis: vec3f, angle: f32) -> vec3f {
    let c = cos(angle);
    let s = sin(angle);
    return v * c + cross(axis, v) * s + axis * (dot(axis, v) * (1.0 - c));
}

/// Returns the matrix that rotates by `angle` radians about the unit vector
/// `axis`.
///
/// Requires a unit-length `axis`, accurate to a few ULP, and an `angle` from
/// -π to π for the accuracy bound above. Each entry is within about 2^-9 of the
/// exact value.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn rotation_matrix_axis_angle(axis: vec3f, angle: f32) -> mat3x3f {
    let c = cos(angle);
    let s = sin(angle);
    let t = axis * (1.0 - c);
    let a = axis * s;
    return mat3x3f(
            vec3f(t.x * axis.x + c, t.x * axis.y + a.z, t.x * axis.z - a.y),
            vec3f(t.y * axis.x - a.z, t.y * axis.y + c, t.y * axis.z + a.x),
            vec3f(t.z * axis.x + a.y, t.z * axis.y - a.x, t.z * axis.z + c),
        );
}

/// Returns the matrix of the shortest rotation that takes the unit vector
/// `from_dir` to the unit vector `to_dir`.
///
/// This is the matrix of `quat_from_to` from `nibe::trans::quaternion`, whose
/// contract applies, including the half turn used when `to_dir` is `-from_dir`. It uses
/// no `sin` or `cos`, so the bound above does not apply: entries are within a
/// few ULP of 1 of the exact rotation.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn rotation_matrix_from_to(from_dir: vec3f, to_dir: vec3f) -> mat3x3f {
    return quat_to_mat3(quat_from_to(from_dir, to_dir));
}
