// Generated from src/shaders/trans/frame.wesl.j2. Do not edit.
//! [Orthonormal frames](https://en.wikipedia.org/wiki/Orthonormal_basis): three perpendicular unit vectors built from one or two
//! directions.
//!
//! Every function returns a `mat3x3f` whose columns are perpendicular unit
//! vectors, so `m * v` takes a vector from frame coordinates to the space of
//! the inputs, and `transpose(m) * v` goes the other way. The frames are
//! [right-handed](https://en.wikipedia.org/wiki/Right-hand_rule) rotations, with `cross(m[0], m[1])` equal to `m[2]`, except a
//! `tangent_frame` with negative handedness, which is mirrored.
//!
//! - `orthonormal_basis` completes a single unit direction to a frame.
//! - `frame_from_tangent` builds a frame along a tangent, turned toward a
//!   reference direction.
//! - `tangent_frame` builds a [tangent-space (TBN)](https://en.wikipedia.org/wiki/Normal_mapping) frame from a vertex normal and
//!   a [glTF](https://en.wikipedia.org/wiki/GlTF)-style tangent.
//! - `look_at_basis` builds a camera-style frame from forward and up vectors.
//!
//! When the second direction is parallel to the first, or shorter than 2^-51
//! (about 4.4e-16), the frame functions fall back to `orthonormal_basis`, so
//! the result is always a valid frame. The fallback is not continuous: frames on either side of it can
//! differ by any turn about the first direction.

import nibe::math::vector::normalize_or_zero_vec3f;

// A frame direction is usable when the sine of its angle to the axis is at
// least 2^-10, so that rounding of the cross product turns it by at most about
// 2^-13 radians.
const min_sine_squared = 9.5367431640625e-7;

/// Returns a right-handed orthonormal frame whose third column is the unit
/// vector `n`.
///
/// The first two columns are perpendicular unit vectors spanning the plane
/// perpendicular to `n`, with `cross(m[0], m[1])` equal to `n`. They vary
/// continuously with `n` except where `n.z` changes sign, where they jump. For
/// `n` equal to +z they are +x and +y; for -z they are +x and -y.
///
/// Requires a unit-length `n`, accurate to a few ULP. The columns are then unit
/// length and perpendicular to within a few ULP.
///
/// Uses the branchless construction of Duff et al., "Building an Orthonormal
/// Basis, Revisited" (JCGT, 2017).
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn orthonormal_basis(n: vec3f) -> mat3x3f {
    // `sign` is +1 or -1, chosen so that `sign + n.z` stays at least 1 in magnitude.
    let sign = select(-1.0, 1.0, n.z >= 0.0);
    let a = -1.0 / (sign + n.z);
    let b = n.x * n.y * a;
    let tangent = vec3f(1.0 + sign * n.x * n.x * a, sign * b, -sign * n.x);
    let bitangent = vec3f(b, sign + n.y * n.y * a, -n.y);
    return mat3x3f(
            tangent,
            bitangent,
            n,
        );
}

// Returns a unit vector perpendicular to the unit vector `axis`, in the plane
// of `axis` and `reference` and on the side of `reference`. Falls back to the
// first column of `orthonormal_basis(axis)` when `reference` is within an angle
// whose sine is 2^-10 of `axis` or `-axis`, or is shorter than 2^-51.
fn perpendicular_toward(axis: vec3f, reference: vec3f) -> vec3f {
    // Normalizing first keeps the squares below from underflowing for short
    // references; a reference too short to normalize becomes zero and falls back.
    let unit_reference = normalize_or_zero_vec3f(reference);

    // The cross product is perpendicular to `axis` whatever the angle; a second
    // cross product turns it back into the plane of `axis` and `reference`.
    let normal = cross(axis, unit_reference);
    let normal_squared = dot(normal, normal);
    let usable = normal_squared > min_sine_squared;
    let safe_squared = select(1.0, normal_squared, usable);
    let unit_normal = select(
            orthonormal_basis(axis)[1],
            normal * inverseSqrt(safe_squared),
            usable,
        );
    return cross(unit_normal, axis);
}

/// Returns a right-handed orthonormal frame whose first column is the unit
/// vector `tangent` and whose second column points toward `reference`.
///
/// The second column is the unit vector perpendicular to `tangent` in the plane
/// of `tangent` and `reference`, on the side of `reference`. The third column is
/// `cross(tangent, m[1])`. `reference` need not be unit length or perpendicular
/// to `tangent`.
///
/// When `reference` is shorter than 2^-51, about 4.4e-16, or within about
/// 0.056° of `tangent` or `-tangent` (an angle whose sine is below 2^-10), the
/// second and third columns are the first two columns of
/// `orthonormal_basis(tangent)` instead. Near either bound, rounding decides
/// which result is returned.
///
/// Requires a unit-length `tangent`, accurate to a few ULP, and a `reference`
/// whose squared length is finite: a length below about 1.8e19. The columns are
/// then unit length and perpendicular to within a few ULP. Outside the fallback
/// range, the second column is within about 2^-13 radians of the exact direction.
///
/// For frames along a curve that should not twist from one sample to the next,
/// see `rotation_minimizing_step` in `nibe::curve::frame`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn frame_from_tangent(tangent: vec3f, reference: vec3f) -> mat3x3f {
    let toward = perpendicular_toward(tangent, reference);
    return mat3x3f(
            tangent,
            toward,
            cross(tangent, toward),
        );
}

/// Returns the tangent-space (TBN) frame for a unit `normal` and a glTF-style
/// `tangent`: columns tangent, bitangent, and normal.
///
/// `tangent.xyz` is the tangent direction. It need not be unit length or
/// perpendicular to `normal`; its part perpendicular to `normal` is used.
/// `tangent.w` gives the handedness: the bitangent is
/// `cross(normal, tangent) * w`, as in glTF and MikkTSpace. A negative `w`
/// mirrors the bitangent; zero or positive leaves it.
///
/// Multiplying a tangent-space vector, such as a decoded normal-map sample, by
/// the result gives it in the space of `normal`.
///
/// When `tangent.xyz` is shorter than 2^-51, about 4.4e-16, or within about
/// 0.056° of `normal` or `-normal` (an angle whose sine is below 2^-10), the
/// tangent is the first column of `orthonormal_basis(normal)` instead.
///
/// Requires a unit-length `normal`, accurate to a few ULP, and a `tangent.xyz`
/// whose length is below about 1.8e19. The columns are unit length and
/// perpendicular to within a few ULP. With a negative `w` the frame is
/// left-handed.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn tangent_frame(normal: vec3f, tangent: vec4f) -> mat3x3f {
    let unit_tangent = perpendicular_toward(normal, tangent.xyz);
    let handedness = select(1.0, -1.0, tangent.w < 0.0);
    return mat3x3f(
            unit_tangent,
            cross(normal, unit_tangent) * handedness,
            normal,
        );
}

/// Returns the frame of a viewer looking along `forward` with `up` as the
/// approximate up direction: columns right, up, and back.
///
/// The columns are the view's +x (right), +y (up), and +z (back, opposite
/// `forward`) axes, as in OpenGL, Vulkan, and Bevy view space. So the result
/// rotates view-space vectors into the space of the inputs, and its transpose is
/// the rotation part of a view matrix.
///
/// The up column is the unit vector perpendicular to `forward` in the plane of
/// `forward` and `up`, on the side of `up`. Neither input needs unit length.
///
/// When `up` is shorter than 2^-51, about 4.4e-16, or within about 0.056° of
/// `forward` or `-forward` (an angle whose sine is below 2^-10), the up and
/// right columns are the first two columns of `orthonormal_basis` of the
/// forward direction instead.
///
/// Requires a `forward` with length from 2^-51, about 4.4e-16, to about 1.8e19,
/// and an `up` with length below about 1.8e19. The columns are unit length and
/// perpendicular to within a few ULP.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, changing the last
/// bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn look_at_basis(forward: vec3f, up: vec3f) -> mat3x3f {
    let unit_forward = forward * inverseSqrt(dot(forward, forward));
    let view_up = perpendicular_toward(unit_forward, up);
    return mat3x3f(
            cross(unit_forward, view_up),
            view_up,
            -unit_forward,
        );
}
