// Generated from src/shaders/trans/quaternion.wesl.j2. Do not edit.
//! Rotation [quaternions](https://en.wikipedia.org/wiki/Quaternions_and_spatial_rotation) stored as `vec4f` in XYZW order: `xyz` is the vector
//! part and `w` the scalar part.
//!
//! A [unit quaternion](https://en.wikipedia.org/wiki/Versor) `(sin(a / 2) * axis, cos(a / 2))` rotates by angle `a`
//! ([radians](https://en.wikipedia.org/wiki/Radian)) about the unit vector `axis`. Rotations are [right-handed](https://en.wikipedia.org/wiki/Right-hand_rule): a
//! positive angle turns counter-clockwise when viewed from the tip of `axis`
//! looking toward the origin. For example, a quarter turn about +z takes +x
//! to +y. `q` and `-q` describe the same rotation.
//!
//! `quat_mul(a, b)` is the [Hamilton product](https://en.wikipedia.org/wiki/Quaternion#Hamilton_product): rotating by it rotates by `b`
//! first, then by `a`, matching matrix order (`quat_to_mat3(quat_mul(a, b))`
//! equals `quat_to_mat3(a) * quat_to_mat3(b)`).
//!
//! Functions that rotate or convert expect unit quaternions, accurate to a few
//! [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place). Products and interpolations of unit quaternions drift from unit length
//! as rounding accumulates; `quat_normalize` restores it.
//!
//! ```wesl
//! import nibe::trans::quaternion::{quat_from_axis_angle, quat_mul, quat_rotate};
//!
//! // Yaw about +y, then pitch about the rotated +x, applied to `v`.
//! fn turn(v: vec3f, yaw: f32, pitch: f32) -> vec3f {
//!     let q = quat_mul(
//!         quat_from_axis_angle(vec3f(0.0, 1.0, 0.0), yaw),
//!         quat_from_axis_angle(vec3f(1.0, 0.0, 0.0), pitch),
//!     );
//!     return quat_rotate(q, v);
//! }
//! ```

import nibe::math::vector::{angle_between_vec2f, normalize_or_vec3f, normalize_or_vec4f};
import nibe::trans::frame::orthonormal_basis;

/// The identity rotation, `vec4f(0.0, 0.0, 0.0, 1.0)`.
public const quat_identity = vec4f(0.0, 0.0, 0.0, 1.0);

/// A rotation given as a unit axis and an angle in radians.
public struct AxisAngle {
    /// Unit vector to rotate about.
    axis: vec3f,

    /// Angle in radians, counter-clockwise when viewed from the tip of `axis`.
    angle: f32,
}

/// Returns the unit quaternion that rotates by `angle` radians about the unit
/// vector `axis`.
///
/// Requires a unit-length `axis`, accurate to a few ULP, and an `angle` from
/// -2π to 2π. Outside that range WGSL gives no accuracy bound for `sin` and
/// `cos`. Each component is within about 2^-11 of the exact value by WGSL's
/// bound for `sin` and `cos`; most GPUs are far more accurate.
@must_use public fn quat_from_axis_angle(axis: vec3f, angle: f32) -> vec4f {
    let half = 0.5 * angle;
    return vec4f(axis * sin(half), cos(half));
}

/// Returns the axis and angle of the rotation `q`, with the angle from 0 to π.
///
/// `q` and `-q` give the same result, except for a half turn (`q.w` = 0): then
/// either sign of the axis may be returned, and `q` and `-q` return opposite
/// signs.
///
/// Requires a unit-length `q`, accurate to a few ULP.
///
/// The axis is +x when the computed length of `q.xyz` is below 2^-51, about
/// 4.4e-16, as for the identity. The angle is then below about 9e-16 radians.
///
/// The angle is twice an angle from `angle_between` in `nibe::math::vector`,
/// and has twice its error: at most about 5e-4 radians by WGSL's `atan` bound,
/// and far smaller on most GPUs.
@must_use public fn quat_to_axis_angle(q: vec4f) -> AxisAngle {
    // Use the representative with w >= 0, so the angle is at most π.
    let s = select(1.0, -1.0, q.w < 0.0);
    let vector = q.xyz * s;
    let half = angle_between_vec2f(vec2f(1.0, 0.0), vec2f(abs(q.w), length(vector)));
    return AxisAngle(normalize_or_vec3f(vector, vec3f(1.0, 0.0, 0.0)), 2.0 * half);
}

/// Returns the Hamilton product `a * b`: the rotation by `b` followed by the
/// rotation by `a`.
///
/// The product is not commutative. For unit `a` and `b` the result is unit
/// length to within a few ULP.
///
/// Requires components no larger than about 9e18 in magnitude, so that every
/// product and sum stays finite.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing the
/// last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn quat_mul(a: vec4f, b: vec4f) -> vec4f {
    return vec4f(a.w * b.xyz + b.w * a.xyz + cross(a.xyz, b.xyz), a.w * b.w - dot(a.xyz, b.xyz));
}

/// Returns the conjugate of `q`, `vec4f(-q.xyz, q.w)`.
///
/// For a unit `q` this is the inverse rotation.
@must_use public fn quat_conjugate(q: vec4f) -> vec4f {
    return vec4f(-q.xyz, q.w);
}

/// Returns the inverse of `q`, its conjugate divided by its squared length, so
/// that `quat_mul(q, quat_inverse(q))` is the identity.
///
/// For a unit `q`, `quat_conjugate` gives the same rotation more cheaply.
///
/// Requires a squared length `dot(q, q)` from 2^-126 to 2^126, about 1.2e-38
/// to 8.5e37. The result is within a few ULP of the exact inverse.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the sum of squares or replace the
/// division with a reciprocal multiply, changing the last bits of the result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn quat_inverse(q: vec4f) -> vec4f {
    return quat_conjugate(q) / dot(q, q);
}

/// Returns `q` scaled to unit length, or the identity when `q` is too short to
/// normalize reliably.
///
/// The identity is returned when the computed squared length of `q` is below
/// 2^-102, as in `normalize_or` from `nibe::math::vector`, whose requirements
/// and accuracy apply.
@must_use public fn quat_normalize(q: vec4f) -> vec4f {
    return normalize_or_vec4f(q, quat_identity);
}

/// Returns `v` rotated by the unit quaternion `q`.
///
/// Equals `quat_to_mat3(q) * v` up to rounding, and is cheaper for a single
/// vector. For many vectors, convert to a matrix once.
///
/// Requires a unit-length `q`, accurate to a few ULP, and components of `v` no
/// larger than about 1e18 in magnitude. The error in each component is a few
/// ULP of the length of `v`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing the
/// last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn quat_rotate(q: vec4f, v: vec3f) -> vec3f {
    let t = 2.0 * cross(q.xyz, v);
    return v + q.w * t + cross(q.xyz, t);
}

/// Returns the rotation matrix of the unit quaternion `q`.
///
/// The matrix times a vector rotates it as `quat_rotate` does. Its columns are
/// the images of +x, +y, and +z.
///
/// Requires a unit-length `q`, accurate to a few ULP. The entries are within a
/// few ULP of 1 of the exact rotation.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing the
/// last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn quat_to_mat3(q: vec4f) -> mat3x3f {
    let x2 = q.x + q.x;
    let y2 = q.y + q.y;
    let z2 = q.z + q.z;
    let xx = q.x * x2;
    let yy = q.y * y2;
    let zz = q.z * z2;
    let xy = q.x * y2;
    let xz = q.x * z2;
    let yz = q.y * z2;
    let wx = q.w * x2;
    let wy = q.w * y2;
    let wz = q.w * z2;
    return mat3x3f(
            vec3f(1.0 - (yy + zz), xy + wz, xz - wy),
            vec3f(xy - wz, 1.0 - (xx + zz), yz + wx),
            vec3f(xz + wy, yz - wx, 1.0 - (xx + yy)),
        );
}

/// Returns the unit quaternion of the rotation matrix `m`, with `w` at least 0.
///
/// For a half turn, where `w` is 0, either sign of the vector part may be
/// returned.
///
/// Requires a rotation matrix: orthonormal columns with determinant +1,
/// accurate to a few ULP. The result is normalized, so small drift in `m` does
/// not make it non-unit. Its components are within a few ULP of 1 of the exact
/// value.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn quat_from_mat3(m: mat3x3f) -> vec4f {
    // Shepperd's method: solve for the largest of |w|, |x|, |y|, and |z| from
    // the diagonal, then take the others from the off-diagonal sums and
    // differences. `m[c][r]` is the entry at row r, column c.
    let m00 = m[0][0];
    let m11 = m[1][1];
    let m22 = m[2][2];
    let trace = m00 + m11 + m22;
    var q: vec4f;
    if trace > 0.0 {
        let s = 2.0 * sqrt(1.0 + trace);
        q = vec4f(
                (m[1][2] - m[2][1]) / s,
                (m[2][0] - m[0][2]) / s,
                (m[0][1] - m[1][0]) / s,
                0.25 * s,
            );
    } else if m00 > m11 && m00 > m22 {
        let s = 2.0 * sqrt(1.0 + m00 - m11 - m22);
        q = vec4f(
                0.25 * s,
                (m[1][0] + m[0][1]) / s,
                (m[2][0] + m[0][2]) / s,
                (m[1][2] - m[2][1]) / s,
            );
    } else if m11 > m22 {
        let s = 2.0 * sqrt(1.0 + m11 - m00 - m22);
        q = vec4f(
                (m[1][0] + m[0][1]) / s,
                0.25 * s,
                (m[2][1] + m[1][2]) / s,
                (m[2][0] - m[0][2]) / s,
            );
    } else {
        let s = 2.0 * sqrt(1.0 + m22 - m00 - m11);
        q = vec4f(
                (m[2][0] + m[0][2]) / s,
                (m[2][1] + m[1][2]) / s,
                0.25 * s,
                (m[0][1] - m[1][0]) / s,
            );
    }

    // Choose the representative with w >= 0 and remove drift from unit length.
    let sign = select(1.0, -1.0, q.w < 0.0);
    return quat_normalize(q * sign);
}

// Returns `b`, or `-b` when it is on the other side of `a`, so that
// interpolating from `a` takes the shorter way.
fn same_hemisphere(a: vec4f, b: vec4f) -> vec4f {
    return select(b, -b, dot(a, b) < 0.0);
}

/// Returns the normalized linear interpolation from `a` (at `t` = 0) to `b`
/// (at `t` = 1).
///
/// Takes the shorter way: when `dot(a, b)` is negative, interpolates toward
/// `-b`, which is the same rotation as `b`, so the result at `t` = 1 may be
/// `-b`. The rotation angle does not change at a constant rate in `t`, unlike
/// `quat_slerp`, but the path is the same and the cost lower.
///
/// Requires unit-length `a` and `b`, accurate to a few ULP, and `t` from 0 to 1.
/// The result is unit length, as for `quat_normalize`.
@must_use public fn quat_nlerp(a: vec4f, b: vec4f, t: f32) -> vec4f {
    return quat_normalize(mix(a, same_hemisphere(a, b), t));
}

// The sine of the angle between two unit quaternions below which `quat_slerp`
// uses normalized linear interpolation, 2^-12. Below it the two differ by less
// than about 2^-38 radians.
const min_slerp_sine = 0.000244140625;

/// Returns the [spherical linear interpolation](https://en.wikipedia.org/wiki/Spherical_linear_interpolation) from `a` (at `t` = 0) to `b`
/// (at `t` = 1): the rotation a fraction `t` of the way along the shortest
/// path, turning at a constant rate.
///
/// Takes the shorter way: when `dot(a, b)` is negative, interpolates toward
/// `-b`, which is the same rotation as `b`, so the result at `t` = 1 may be
/// `-b`. When `a` and `b` are within an angle whose sine is 2^-12 of each other,
/// uses `quat_nlerp`, which is then equal to within rounding.
///
/// Requires unit-length `a` and `b`, accurate to a few ULP, and `t` from 0 to 1.
///
/// The interpolation weights use `sin`, so by WGSL's bound each component's
/// error is up to about 2^-10 divided by the sine of the angle between `a` and
/// `b` (the quaternion angle, half the rotation angle between them). Most GPUs
/// are far more accurate. For angles with small sines, `quat_nlerp` gives a
/// more predictable error.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn quat_slerp(a: vec4f, b: vec4f, t: f32) -> vec4f {
    let near = same_hemisphere(a, b);
    let cosine = dot(a, near);
    let sine = length(near - a * cosine);
    if sine < min_slerp_sine {
        return quat_normalize(mix(a, near, t));
    }

    // Weights sin((1 - t) * angle) / sin(angle) and sin(t * angle) / sin(angle).
    let angle = angle_between_vec2f(vec2f(1.0, 0.0), vec2f(cosine, sine));
    return (sin((1.0 - t) * angle) * a + sin(t * angle) * near) / sine;
}

/// Returns the unit quaternion of the shortest rotation that takes the unit
/// vector `from_dir` to the unit vector `to_dir`.
///
/// The rotation axis is perpendicular to both vectors and the angle is the
/// angle between them, up to rounding, including for nearly opposite vectors.
///
/// When the vectors are opposite, every half turn about a perpendicular axis is
/// shortest. The axis used is the second column of `orthonormal_basis(from_dir)`
/// from `nibe::trans::frame`. This happens when `dot(from_dir, to_dir)` is
/// negative and the computed length of `cross(from_dir, from_dir + to_dir)` is
/// below 2^-51, about 4.4e-16: that is, when the vectors are within about 2^-51
/// radians of opposite.
///
/// Requires unit-length `from_dir` and `to_dir`, accurate to a few ULP. The
/// result is unit length to within a few ULP. Rotating `from_dir` by it lands
/// on `to_dir` to within a few ULP plus the difference in their lengths, at
/// every angle between them.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn quat_from_to(from_dir: vec3f, to_dir: vec3f) -> vec4f {
    // A rotation by angle `a` about unit `axis` is proportional to
    // (axis * sin(a), 1 + cos(a)), and also to (axis * (1 - cos(a)), sin(a)).
    // Use the first form when the vectors are within a quarter turn of each
    // other and the second otherwise, so that neither 1 + cos nor 1 - cos
    // cancels.
    let c = dot(from_dir, to_dir);
    if c >= 0.0 {
        return quat_normalize(vec4f(cross(from_dir, to_dir), 1.0 + c));
    }

    // Nearly opposite vectors: `from_dir + to_dir` is computed with small
    // relative error, so its cross product with `from_dir` gives an accurate
    // axis, where `cross(from_dir, to_dir)` would be dominated by rounding.
    let raw = cross(from_dir, from_dir + to_dir);
    let sine = length(raw);
    let fallback = orthonormal_basis(from_dir)[1];
    let candidate = normalize_or_vec3f(raw, fallback);

    // Remove any part along `from_dir` left by rounding: an axis that is not
    // perpendicular to `from_dir` would send it far from `to_dir` under a
    // nearly half turn.
    let axis = normalize_or_vec3f(cross(from_dir, cross(candidate, from_dir)), fallback);
    return quat_normalize(vec4f(axis * (1.0 - c), sine));
}
