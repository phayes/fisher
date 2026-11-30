// Generated from src/shaders/math/float/comparison.wesl.j2. Do not edit.
//! Floating-point approximate equality.
//!
//! `approx_eq`, `approx_eq_abs`, and `approx_eq_rel` return a single `bool` that is `true`
//! only when every component of `a` and `b` matches. `approx_eq_each` returns a
//! per-component mask instead.
//!
//! A component matches when `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
//! `abs_tol` is a fixed allowance, useful near zero; `rel_tol` scales with the
//! larger magnitude, useful for large values. Swapping `a` and `b` never changes
//! the result.

/// Compares `a` and `b` component by component, accepting a component when
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// Returns `true` when `a` and `b` match.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_each
/// @variant type=f32
@must_use public fn approx_eq_each_f32(a: f32, b: f32, abs_tol: f32, rel_tol: f32) -> bool {
    return abs(a - b) <= max(abs_tol, rel_tol * max(abs(a), abs(b)));
}

/// Compares `a` and `b` component by component, accepting a component when
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// Returns a mask that is `true` in each component where `a` and `b` match.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_each
/// @variant type=vec2f
@must_use
public fn approx_eq_each_vec2f(a: vec2f, b: vec2f, abs_tol: f32, rel_tol: f32) -> vec2<bool> {
    return abs(a - b) <= max(vec2f(abs_tol), rel_tol * max(abs(a), abs(b)));
}

/// Compares `a` and `b` component by component, accepting a component when
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// Returns a mask that is `true` in each component where `a` and `b` match.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_each
/// @variant type=vec3f
@must_use
public fn approx_eq_each_vec3f(a: vec3f, b: vec3f, abs_tol: f32, rel_tol: f32) -> vec3<bool> {
    return abs(a - b) <= max(vec3f(abs_tol), rel_tol * max(abs(a), abs(b)));
}

/// Compares `a` and `b` component by component, accepting a component when
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// Returns a mask that is `true` in each component where `a` and `b` match.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_each
/// @variant type=vec4f
@must_use
public fn approx_eq_each_vec4f(a: vec4f, b: vec4f, abs_tol: f32, rel_tol: f32) -> vec4<bool> {
    return abs(a - b) <= max(vec4f(abs_tol), rel_tol * max(abs(a), abs(b)));
}

/// Compares `a` and `b` component by component, accepting a component when
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// Returns a numeric mask, since WGSL has no boolean matrices: `1.0` in each
/// element where `a` and `b` match and `0.0` elsewhere.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_each
/// @variant type=mat2x2f
@must_use
public fn approx_eq_each_mat2x2f(a: mat2x2f, b: mat2x2f, abs_tol: f32, rel_tol: f32) -> mat2x2f {
    return mat2x2f(
            select(vec2f(0.0), vec2f(1.0), approx_eq_each_vec2f(a[0], b[0], abs_tol, rel_tol)),
            select(vec2f(0.0), vec2f(1.0), approx_eq_each_vec2f(a[1], b[1], abs_tol, rel_tol)),
        );
}

/// Compares `a` and `b` component by component, accepting a component when
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// Returns a numeric mask, since WGSL has no boolean matrices: `1.0` in each
/// element where `a` and `b` match and `0.0` elsewhere.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_each
/// @variant type=mat2x3f
@must_use
public fn approx_eq_each_mat2x3f(a: mat2x3f, b: mat2x3f, abs_tol: f32, rel_tol: f32) -> mat2x3f {
    return mat2x3f(
            select(vec3f(0.0), vec3f(1.0), approx_eq_each_vec3f(a[0], b[0], abs_tol, rel_tol)),
            select(vec3f(0.0), vec3f(1.0), approx_eq_each_vec3f(a[1], b[1], abs_tol, rel_tol)),
        );
}

/// Compares `a` and `b` component by component, accepting a component when
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// Returns a numeric mask, since WGSL has no boolean matrices: `1.0` in each
/// element where `a` and `b` match and `0.0` elsewhere.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_each
/// @variant type=mat2x4f
@must_use
public fn approx_eq_each_mat2x4f(a: mat2x4f, b: mat2x4f, abs_tol: f32, rel_tol: f32) -> mat2x4f {
    return mat2x4f(
            select(vec4f(0.0), vec4f(1.0), approx_eq_each_vec4f(a[0], b[0], abs_tol, rel_tol)),
            select(vec4f(0.0), vec4f(1.0), approx_eq_each_vec4f(a[1], b[1], abs_tol, rel_tol)),
        );
}

/// Compares `a` and `b` component by component, accepting a component when
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// Returns a numeric mask, since WGSL has no boolean matrices: `1.0` in each
/// element where `a` and `b` match and `0.0` elsewhere.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_each
/// @variant type=mat3x2f
@must_use
public fn approx_eq_each_mat3x2f(a: mat3x2f, b: mat3x2f, abs_tol: f32, rel_tol: f32) -> mat3x2f {
    return mat3x2f(
            select(vec2f(0.0), vec2f(1.0), approx_eq_each_vec2f(a[0], b[0], abs_tol, rel_tol)),
            select(vec2f(0.0), vec2f(1.0), approx_eq_each_vec2f(a[1], b[1], abs_tol, rel_tol)),
            select(vec2f(0.0), vec2f(1.0), approx_eq_each_vec2f(a[2], b[2], abs_tol, rel_tol)),
        );
}

/// Compares `a` and `b` component by component, accepting a component when
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// Returns a numeric mask, since WGSL has no boolean matrices: `1.0` in each
/// element where `a` and `b` match and `0.0` elsewhere.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_each
/// @variant type=mat3x3f
@must_use
public fn approx_eq_each_mat3x3f(a: mat3x3f, b: mat3x3f, abs_tol: f32, rel_tol: f32) -> mat3x3f {
    return mat3x3f(
            select(vec3f(0.0), vec3f(1.0), approx_eq_each_vec3f(a[0], b[0], abs_tol, rel_tol)),
            select(vec3f(0.0), vec3f(1.0), approx_eq_each_vec3f(a[1], b[1], abs_tol, rel_tol)),
            select(vec3f(0.0), vec3f(1.0), approx_eq_each_vec3f(a[2], b[2], abs_tol, rel_tol)),
        );
}

/// Compares `a` and `b` component by component, accepting a component when
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// Returns a numeric mask, since WGSL has no boolean matrices: `1.0` in each
/// element where `a` and `b` match and `0.0` elsewhere.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_each
/// @variant type=mat3x4f
@must_use
public fn approx_eq_each_mat3x4f(a: mat3x4f, b: mat3x4f, abs_tol: f32, rel_tol: f32) -> mat3x4f {
    return mat3x4f(
            select(vec4f(0.0), vec4f(1.0), approx_eq_each_vec4f(a[0], b[0], abs_tol, rel_tol)),
            select(vec4f(0.0), vec4f(1.0), approx_eq_each_vec4f(a[1], b[1], abs_tol, rel_tol)),
            select(vec4f(0.0), vec4f(1.0), approx_eq_each_vec4f(a[2], b[2], abs_tol, rel_tol)),
        );
}

/// Compares `a` and `b` component by component, accepting a component when
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// Returns a numeric mask, since WGSL has no boolean matrices: `1.0` in each
/// element where `a` and `b` match and `0.0` elsewhere.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_each
/// @variant type=mat4x2f
@must_use
public fn approx_eq_each_mat4x2f(a: mat4x2f, b: mat4x2f, abs_tol: f32, rel_tol: f32) -> mat4x2f {
    return mat4x2f(
            select(vec2f(0.0), vec2f(1.0), approx_eq_each_vec2f(a[0], b[0], abs_tol, rel_tol)),
            select(vec2f(0.0), vec2f(1.0), approx_eq_each_vec2f(a[1], b[1], abs_tol, rel_tol)),
            select(vec2f(0.0), vec2f(1.0), approx_eq_each_vec2f(a[2], b[2], abs_tol, rel_tol)),
            select(vec2f(0.0), vec2f(1.0), approx_eq_each_vec2f(a[3], b[3], abs_tol, rel_tol)),
        );
}

/// Compares `a` and `b` component by component, accepting a component when
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// Returns a numeric mask, since WGSL has no boolean matrices: `1.0` in each
/// element where `a` and `b` match and `0.0` elsewhere.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_each
/// @variant type=mat4x3f
@must_use
public fn approx_eq_each_mat4x3f(a: mat4x3f, b: mat4x3f, abs_tol: f32, rel_tol: f32) -> mat4x3f {
    return mat4x3f(
            select(vec3f(0.0), vec3f(1.0), approx_eq_each_vec3f(a[0], b[0], abs_tol, rel_tol)),
            select(vec3f(0.0), vec3f(1.0), approx_eq_each_vec3f(a[1], b[1], abs_tol, rel_tol)),
            select(vec3f(0.0), vec3f(1.0), approx_eq_each_vec3f(a[2], b[2], abs_tol, rel_tol)),
            select(vec3f(0.0), vec3f(1.0), approx_eq_each_vec3f(a[3], b[3], abs_tol, rel_tol)),
        );
}

/// Compares `a` and `b` component by component, accepting a component when
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// Returns a numeric mask, since WGSL has no boolean matrices: `1.0` in each
/// element where `a` and `b` match and `0.0` elsewhere.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_each
/// @variant type=mat4x4f
@must_use
public fn approx_eq_each_mat4x4f(a: mat4x4f, b: mat4x4f, abs_tol: f32, rel_tol: f32) -> mat4x4f {
    return mat4x4f(
            select(vec4f(0.0), vec4f(1.0), approx_eq_each_vec4f(a[0], b[0], abs_tol, rel_tol)),
            select(vec4f(0.0), vec4f(1.0), approx_eq_each_vec4f(a[1], b[1], abs_tol, rel_tol)),
            select(vec4f(0.0), vec4f(1.0), approx_eq_each_vec4f(a[2], b[2], abs_tol, rel_tol)),
            select(vec4f(0.0), vec4f(1.0), approx_eq_each_vec4f(a[3], b[3], abs_tol, rel_tol)),
        );
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// `rel_tol` alone accepts only exact equality at zero and very little near it;
/// give `abs_tol` a small positive value when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq
/// @variant type=f32
@must_use public fn approx_eq_f32(a: f32, b: f32, abs_tol: f32, rel_tol: f32) -> bool {
    return approx_eq_each_f32(a, b, abs_tol, rel_tol);
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// `rel_tol` alone accepts only exact equality at zero and very little near it;
/// give `abs_tol` a small positive value when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq
/// @variant type=vec2f
@must_use public fn approx_eq_vec2f(a: vec2f, b: vec2f, abs_tol: f32, rel_tol: f32) -> bool {
    return all(approx_eq_each_vec2f(a, b, abs_tol, rel_tol));
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// `rel_tol` alone accepts only exact equality at zero and very little near it;
/// give `abs_tol` a small positive value when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq
/// @variant type=vec3f
@must_use public fn approx_eq_vec3f(a: vec3f, b: vec3f, abs_tol: f32, rel_tol: f32) -> bool {
    return all(approx_eq_each_vec3f(a, b, abs_tol, rel_tol));
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// `rel_tol` alone accepts only exact equality at zero and very little near it;
/// give `abs_tol` a small positive value when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq
/// @variant type=vec4f
@must_use public fn approx_eq_vec4f(a: vec4f, b: vec4f, abs_tol: f32, rel_tol: f32) -> bool {
    return all(approx_eq_each_vec4f(a, b, abs_tol, rel_tol));
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// `rel_tol` alone accepts only exact equality at zero and very little near it;
/// give `abs_tol` a small positive value when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq
/// @variant type=mat2x2f
@must_use public fn approx_eq_mat2x2f(a: mat2x2f, b: mat2x2f, abs_tol: f32, rel_tol: f32) -> bool {
    return all(approx_eq_each_vec2f(a[0], b[0], abs_tol, rel_tol))
        && all(approx_eq_each_vec2f(a[1], b[1], abs_tol, rel_tol));
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// `rel_tol` alone accepts only exact equality at zero and very little near it;
/// give `abs_tol` a small positive value when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq
/// @variant type=mat2x3f
@must_use public fn approx_eq_mat2x3f(a: mat2x3f, b: mat2x3f, abs_tol: f32, rel_tol: f32) -> bool {
    return all(approx_eq_each_vec3f(a[0], b[0], abs_tol, rel_tol))
        && all(approx_eq_each_vec3f(a[1], b[1], abs_tol, rel_tol));
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// `rel_tol` alone accepts only exact equality at zero and very little near it;
/// give `abs_tol` a small positive value when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq
/// @variant type=mat2x4f
@must_use public fn approx_eq_mat2x4f(a: mat2x4f, b: mat2x4f, abs_tol: f32, rel_tol: f32) -> bool {
    return all(approx_eq_each_vec4f(a[0], b[0], abs_tol, rel_tol))
        && all(approx_eq_each_vec4f(a[1], b[1], abs_tol, rel_tol));
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// `rel_tol` alone accepts only exact equality at zero and very little near it;
/// give `abs_tol` a small positive value when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq
/// @variant type=mat3x2f
@must_use public fn approx_eq_mat3x2f(a: mat3x2f, b: mat3x2f, abs_tol: f32, rel_tol: f32) -> bool {
    return all(approx_eq_each_vec2f(a[0], b[0], abs_tol, rel_tol))
        && all(approx_eq_each_vec2f(a[1], b[1], abs_tol, rel_tol))
        && all(approx_eq_each_vec2f(a[2], b[2], abs_tol, rel_tol));
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// `rel_tol` alone accepts only exact equality at zero and very little near it;
/// give `abs_tol` a small positive value when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq
/// @variant type=mat3x3f
@must_use public fn approx_eq_mat3x3f(a: mat3x3f, b: mat3x3f, abs_tol: f32, rel_tol: f32) -> bool {
    return all(approx_eq_each_vec3f(a[0], b[0], abs_tol, rel_tol))
        && all(approx_eq_each_vec3f(a[1], b[1], abs_tol, rel_tol))
        && all(approx_eq_each_vec3f(a[2], b[2], abs_tol, rel_tol));
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// `rel_tol` alone accepts only exact equality at zero and very little near it;
/// give `abs_tol` a small positive value when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq
/// @variant type=mat3x4f
@must_use public fn approx_eq_mat3x4f(a: mat3x4f, b: mat3x4f, abs_tol: f32, rel_tol: f32) -> bool {
    return all(approx_eq_each_vec4f(a[0], b[0], abs_tol, rel_tol))
        && all(approx_eq_each_vec4f(a[1], b[1], abs_tol, rel_tol))
        && all(approx_eq_each_vec4f(a[2], b[2], abs_tol, rel_tol));
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// `rel_tol` alone accepts only exact equality at zero and very little near it;
/// give `abs_tol` a small positive value when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq
/// @variant type=mat4x2f
@must_use public fn approx_eq_mat4x2f(a: mat4x2f, b: mat4x2f, abs_tol: f32, rel_tol: f32) -> bool {
    return all(approx_eq_each_vec2f(a[0], b[0], abs_tol, rel_tol))
        && all(approx_eq_each_vec2f(a[1], b[1], abs_tol, rel_tol))
        && all(approx_eq_each_vec2f(a[2], b[2], abs_tol, rel_tol))
        && all(approx_eq_each_vec2f(a[3], b[3], abs_tol, rel_tol));
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// `rel_tol` alone accepts only exact equality at zero and very little near it;
/// give `abs_tol` a small positive value when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq
/// @variant type=mat4x3f
@must_use public fn approx_eq_mat4x3f(a: mat4x3f, b: mat4x3f, abs_tol: f32, rel_tol: f32) -> bool {
    return all(approx_eq_each_vec3f(a[0], b[0], abs_tol, rel_tol))
        && all(approx_eq_each_vec3f(a[1], b[1], abs_tol, rel_tol))
        && all(approx_eq_each_vec3f(a[2], b[2], abs_tol, rel_tol))
        && all(approx_eq_each_vec3f(a[3], b[3], abs_tol, rel_tol));
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= max(abs_tol, rel_tol * max(|a|, |b|))`.
///
/// `rel_tol` alone accepts only exact equality at zero and very little near it;
/// give `abs_tol` a small positive value when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `abs_tol` and a `rel_tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq
/// @variant type=mat4x4f
@must_use public fn approx_eq_mat4x4f(a: mat4x4f, b: mat4x4f, abs_tol: f32, rel_tol: f32) -> bool {
    return all(approx_eq_each_vec4f(a[0], b[0], abs_tol, rel_tol))
        && all(approx_eq_each_vec4f(a[1], b[1], abs_tol, rel_tol))
        && all(approx_eq_each_vec4f(a[2], b[2], abs_tol, rel_tol))
        && all(approx_eq_each_vec4f(a[3], b[3], abs_tol, rel_tol));
}

/// Returns `true` when every component of `a` and `b` satisfies `|a - b| <= tol`.
///
/// Equivalent to `approx_eq` with `abs_tol = tol` and `rel_tol = 0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `tol`.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_abs
/// @variant type=f32
@must_use public fn approx_eq_abs_f32(a: f32, b: f32, tol: f32) -> bool {
    return approx_eq_f32(a, b, tol, 0.0);
}

/// Returns `true` when every component of `a` and `b` satisfies `|a - b| <= tol`.
///
/// Equivalent to `approx_eq` with `abs_tol = tol` and `rel_tol = 0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `tol`.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_abs
/// @variant type=vec2f
@must_use public fn approx_eq_abs_vec2f(a: vec2f, b: vec2f, tol: f32) -> bool {
    return approx_eq_vec2f(a, b, tol, 0.0);
}

/// Returns `true` when every component of `a` and `b` satisfies `|a - b| <= tol`.
///
/// Equivalent to `approx_eq` with `abs_tol = tol` and `rel_tol = 0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `tol`.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_abs
/// @variant type=vec3f
@must_use public fn approx_eq_abs_vec3f(a: vec3f, b: vec3f, tol: f32) -> bool {
    return approx_eq_vec3f(a, b, tol, 0.0);
}

/// Returns `true` when every component of `a` and `b` satisfies `|a - b| <= tol`.
///
/// Equivalent to `approx_eq` with `abs_tol = tol` and `rel_tol = 0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `tol`.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_abs
/// @variant type=vec4f
@must_use public fn approx_eq_abs_vec4f(a: vec4f, b: vec4f, tol: f32) -> bool {
    return approx_eq_vec4f(a, b, tol, 0.0);
}

/// Returns `true` when every component of `a` and `b` satisfies `|a - b| <= tol`.
///
/// Equivalent to `approx_eq` with `abs_tol = tol` and `rel_tol = 0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `tol`.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_abs
/// @variant type=mat2x2f
@must_use public fn approx_eq_abs_mat2x2f(a: mat2x2f, b: mat2x2f, tol: f32) -> bool {
    return approx_eq_mat2x2f(a, b, tol, 0.0);
}

/// Returns `true` when every component of `a` and `b` satisfies `|a - b| <= tol`.
///
/// Equivalent to `approx_eq` with `abs_tol = tol` and `rel_tol = 0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `tol`.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_abs
/// @variant type=mat2x3f
@must_use public fn approx_eq_abs_mat2x3f(a: mat2x3f, b: mat2x3f, tol: f32) -> bool {
    return approx_eq_mat2x3f(a, b, tol, 0.0);
}

/// Returns `true` when every component of `a` and `b` satisfies `|a - b| <= tol`.
///
/// Equivalent to `approx_eq` with `abs_tol = tol` and `rel_tol = 0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `tol`.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_abs
/// @variant type=mat2x4f
@must_use public fn approx_eq_abs_mat2x4f(a: mat2x4f, b: mat2x4f, tol: f32) -> bool {
    return approx_eq_mat2x4f(a, b, tol, 0.0);
}

/// Returns `true` when every component of `a` and `b` satisfies `|a - b| <= tol`.
///
/// Equivalent to `approx_eq` with `abs_tol = tol` and `rel_tol = 0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `tol`.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_abs
/// @variant type=mat3x2f
@must_use public fn approx_eq_abs_mat3x2f(a: mat3x2f, b: mat3x2f, tol: f32) -> bool {
    return approx_eq_mat3x2f(a, b, tol, 0.0);
}

/// Returns `true` when every component of `a` and `b` satisfies `|a - b| <= tol`.
///
/// Equivalent to `approx_eq` with `abs_tol = tol` and `rel_tol = 0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `tol`.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_abs
/// @variant type=mat3x3f
@must_use public fn approx_eq_abs_mat3x3f(a: mat3x3f, b: mat3x3f, tol: f32) -> bool {
    return approx_eq_mat3x3f(a, b, tol, 0.0);
}

/// Returns `true` when every component of `a` and `b` satisfies `|a - b| <= tol`.
///
/// Equivalent to `approx_eq` with `abs_tol = tol` and `rel_tol = 0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `tol`.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_abs
/// @variant type=mat3x4f
@must_use public fn approx_eq_abs_mat3x4f(a: mat3x4f, b: mat3x4f, tol: f32) -> bool {
    return approx_eq_mat3x4f(a, b, tol, 0.0);
}

/// Returns `true` when every component of `a` and `b` satisfies `|a - b| <= tol`.
///
/// Equivalent to `approx_eq` with `abs_tol = tol` and `rel_tol = 0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `tol`.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_abs
/// @variant type=mat4x2f
@must_use public fn approx_eq_abs_mat4x2f(a: mat4x2f, b: mat4x2f, tol: f32) -> bool {
    return approx_eq_mat4x2f(a, b, tol, 0.0);
}

/// Returns `true` when every component of `a` and `b` satisfies `|a - b| <= tol`.
///
/// Equivalent to `approx_eq` with `abs_tol = tol` and `rel_tol = 0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `tol`.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_abs
/// @variant type=mat4x3f
@must_use public fn approx_eq_abs_mat4x3f(a: mat4x3f, b: mat4x3f, tol: f32) -> bool {
    return approx_eq_mat4x3f(a, b, tol, 0.0);
}

/// Returns `true` when every component of `a` and `b` satisfies `|a - b| <= tol`.
///
/// Equivalent to `approx_eq` with `abs_tol = tol` and `rel_tol = 0`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a finite nonnegative `tol`.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_abs
/// @variant type=mat4x4f
@must_use public fn approx_eq_abs_mat4x4f(a: mat4x4f, b: mat4x4f, tol: f32) -> bool {
    return approx_eq_mat4x4f(a, b, tol, 0.0);
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= tol * max(|a|, |b|)`.
///
/// Equivalent to `approx_eq` with `abs_tol = 0` and `rel_tol = tol`. At zero this
/// accepts only exact equality, and the bound may flush to zero for values near
/// zero; use `approx_eq` with a positive `abs_tol` when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a `tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_rel
/// @variant type=f32
@must_use public fn approx_eq_rel_f32(a: f32, b: f32, tol: f32) -> bool {
    return approx_eq_f32(a, b, 0.0, tol);
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= tol * max(|a|, |b|)`.
///
/// Equivalent to `approx_eq` with `abs_tol = 0` and `rel_tol = tol`. At zero this
/// accepts only exact equality, and the bound may flush to zero for values near
/// zero; use `approx_eq` with a positive `abs_tol` when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a `tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_rel
/// @variant type=vec2f
@must_use public fn approx_eq_rel_vec2f(a: vec2f, b: vec2f, tol: f32) -> bool {
    return approx_eq_vec2f(a, b, 0.0, tol);
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= tol * max(|a|, |b|)`.
///
/// Equivalent to `approx_eq` with `abs_tol = 0` and `rel_tol = tol`. At zero this
/// accepts only exact equality, and the bound may flush to zero for values near
/// zero; use `approx_eq` with a positive `abs_tol` when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a `tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_rel
/// @variant type=vec3f
@must_use public fn approx_eq_rel_vec3f(a: vec3f, b: vec3f, tol: f32) -> bool {
    return approx_eq_vec3f(a, b, 0.0, tol);
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= tol * max(|a|, |b|)`.
///
/// Equivalent to `approx_eq` with `abs_tol = 0` and `rel_tol = tol`. At zero this
/// accepts only exact equality, and the bound may flush to zero for values near
/// zero; use `approx_eq` with a positive `abs_tol` when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a `tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_rel
/// @variant type=vec4f
@must_use public fn approx_eq_rel_vec4f(a: vec4f, b: vec4f, tol: f32) -> bool {
    return approx_eq_vec4f(a, b, 0.0, tol);
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= tol * max(|a|, |b|)`.
///
/// Equivalent to `approx_eq` with `abs_tol = 0` and `rel_tol = tol`. At zero this
/// accepts only exact equality, and the bound may flush to zero for values near
/// zero; use `approx_eq` with a positive `abs_tol` when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a `tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_rel
/// @variant type=mat2x2f
@must_use public fn approx_eq_rel_mat2x2f(a: mat2x2f, b: mat2x2f, tol: f32) -> bool {
    return approx_eq_mat2x2f(a, b, 0.0, tol);
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= tol * max(|a|, |b|)`.
///
/// Equivalent to `approx_eq` with `abs_tol = 0` and `rel_tol = tol`. At zero this
/// accepts only exact equality, and the bound may flush to zero for values near
/// zero; use `approx_eq` with a positive `abs_tol` when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a `tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_rel
/// @variant type=mat2x3f
@must_use public fn approx_eq_rel_mat2x3f(a: mat2x3f, b: mat2x3f, tol: f32) -> bool {
    return approx_eq_mat2x3f(a, b, 0.0, tol);
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= tol * max(|a|, |b|)`.
///
/// Equivalent to `approx_eq` with `abs_tol = 0` and `rel_tol = tol`. At zero this
/// accepts only exact equality, and the bound may flush to zero for values near
/// zero; use `approx_eq` with a positive `abs_tol` when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a `tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_rel
/// @variant type=mat2x4f
@must_use public fn approx_eq_rel_mat2x4f(a: mat2x4f, b: mat2x4f, tol: f32) -> bool {
    return approx_eq_mat2x4f(a, b, 0.0, tol);
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= tol * max(|a|, |b|)`.
///
/// Equivalent to `approx_eq` with `abs_tol = 0` and `rel_tol = tol`. At zero this
/// accepts only exact equality, and the bound may flush to zero for values near
/// zero; use `approx_eq` with a positive `abs_tol` when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a `tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_rel
/// @variant type=mat3x2f
@must_use public fn approx_eq_rel_mat3x2f(a: mat3x2f, b: mat3x2f, tol: f32) -> bool {
    return approx_eq_mat3x2f(a, b, 0.0, tol);
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= tol * max(|a|, |b|)`.
///
/// Equivalent to `approx_eq` with `abs_tol = 0` and `rel_tol = tol`. At zero this
/// accepts only exact equality, and the bound may flush to zero for values near
/// zero; use `approx_eq` with a positive `abs_tol` when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a `tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_rel
/// @variant type=mat3x3f
@must_use public fn approx_eq_rel_mat3x3f(a: mat3x3f, b: mat3x3f, tol: f32) -> bool {
    return approx_eq_mat3x3f(a, b, 0.0, tol);
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= tol * max(|a|, |b|)`.
///
/// Equivalent to `approx_eq` with `abs_tol = 0` and `rel_tol = tol`. At zero this
/// accepts only exact equality, and the bound may flush to zero for values near
/// zero; use `approx_eq` with a positive `abs_tol` when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a `tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_rel
/// @variant type=mat3x4f
@must_use public fn approx_eq_rel_mat3x4f(a: mat3x4f, b: mat3x4f, tol: f32) -> bool {
    return approx_eq_mat3x4f(a, b, 0.0, tol);
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= tol * max(|a|, |b|)`.
///
/// Equivalent to `approx_eq` with `abs_tol = 0` and `rel_tol = tol`. At zero this
/// accepts only exact equality, and the bound may flush to zero for values near
/// zero; use `approx_eq` with a positive `abs_tol` when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a `tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_rel
/// @variant type=mat4x2f
@must_use public fn approx_eq_rel_mat4x2f(a: mat4x2f, b: mat4x2f, tol: f32) -> bool {
    return approx_eq_mat4x2f(a, b, 0.0, tol);
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= tol * max(|a|, |b|)`.
///
/// Equivalent to `approx_eq` with `abs_tol = 0` and `rel_tol = tol`. At zero this
/// accepts only exact equality, and the bound may flush to zero for values near
/// zero; use `approx_eq` with a positive `abs_tol` when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a `tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_rel
/// @variant type=mat4x3f
@must_use public fn approx_eq_rel_mat4x3f(a: mat4x3f, b: mat4x3f, tol: f32) -> bool {
    return approx_eq_mat4x3f(a, b, 0.0, tol);
}

/// Returns `true` when every component of `a` and `b` satisfies
/// `|a - b| <= tol * max(|a|, |b|)`.
///
/// Equivalent to `approx_eq` with `abs_tol = 0` and `rel_tol = tol`. At zero this
/// accepts only exact equality, and the bound may flush to zero for values near
/// zero; use `approx_eq` with a positive `abs_tol` when values can be close to zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite `a` and `b` and finite `a - b` in every component.
/// Also requires a `tol` from `0` to `1` inclusive.
/// NaNs and infinities are outside the supported input domain.
///
/// Comparisons follow WGSL `f32` evaluation; subnormal inputs, differences, and
/// relative bounds may flush to zero. Positive and negative zero compare equal.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The comparison may report a match for values that would differ if
/// rounded separately: the compiler can combine an argument's expression with
/// the comparison's arithmetic. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family approx_eq_rel
/// @variant type=mat4x4f
@must_use public fn approx_eq_rel_mat4x4f(a: mat4x4f, b: mat4x4f, tol: f32) -> bool {
    return approx_eq_mat4x4f(a, b, 0.0, tol);
}
