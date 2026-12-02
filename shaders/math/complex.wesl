// Generated from src/shaders/math/complex.wesl.j2. Do not edit.
//! [Complex numbers](https://en.wikipedia.org/wiki/Complex_number) stored as `vec2f`: `x` is the real part and `y` the
//! imaginary part, so `vec2f(3.0, 4.0)` is 3 + 4i.
//!
//! A `mat2x2f`, `mat3x2f` or `mat4x2f` holds two, three or four complex numbers,
//! one per column, so `m[i]` is the number at index `i`. The `conj`, `mul`, `div`
//! and `abs` families work on each column separately, `complex_scale`
//! multiplies every column by one complex number, and `complex_dot` is the
//! [Hermitian inner product](https://en.wikipedia.org/wiki/Sesquilinear_form) of two such matrices.
//!
//! Plain arithmetic already covers addition, subtraction, negation and scaling
//! by a real number, for `vec2f` and for matrices. Beware that `a * b` on two
//! `vec2f` values multiplies component by component, and on two matrices is a
//! real matrix product; use `complex_mul` for complex products. `dot(z, z)` is
//! |z|².
//!
//! Error bounds assume every input component is zero or at least 2^-126 (about
//! 1.2e-38) in magnitude. Smaller inputs, intermediate values and results may be
//! flushed to zero.
//!
//! Angles are in [radians](https://en.wikipedia.org/wiki/Radian). `complex_arg` returns an angle from -π to π, and
//! `complex_log`, `complex_sqrt` and `complex_pow` return [principal values](https://en.wikipedia.org/wiki/Principal_value), with
//! the [branch cut](https://en.wikipedia.org/wiki/Branch_point#Branch_cuts) along the negative real axis.
//!
//! `complex_root_of_unity` gives the [twiddle factors](https://en.wikipedia.org/wiki/Twiddle_factor) of a [Fourier transform](https://en.wikipedia.org/wiki/Discrete_Fourier_transform).
//!
//! ```wesl
//! import nibe::math::complex::{complex_conj_vec2f, complex_mul_vec2f, complex_root_of_unity};
//!
//! // One term of a forward discrete Fourier transform of size `n`:
//! // sample `x` at index `j`, weighted for output bin `k`.
//! fn dft_term(x: vec2f, j: u32, k: u32, n: u32) -> vec2f {
//!     // `j * k` may wrap past 2^32; for a power-of-two `n` that leaves the
//!     // twiddle factor unchanged.
//!     let twiddle = complex_conj_vec2f(complex_root_of_unity(j * k, n));
//!     return complex_mul_vec2f(x, twiddle);
//! }
//! ```

import nibe::math::consts::pi;
import nibe::math::float::sign::copysign_f32;
import nibe::math::float::stable::{hypot_f32, hypot_vec2f, hypot_vec3f, hypot_vec4f, log1p_f32};
import nibe::math::integer::division::div_floor_u32;

// The smallest normal `f32`, 2^-126.
const min_normal = 1.1754943508222875e-38;

// 2^126, the largest divisor for which WGSL bounds the accuracy of division.
const max_divisor = 85070591730234615865843651857942052864.0;

// 1 / sqrt(2), the components of the root of unity at an odd multiple of π/4.
const sqrt_half = 0.70710678118654752440084436210484903;

/// Returns the complex conjugate: the imaginary part negated.
///
/// @family complex_conj
/// @variant type=vec2f
@must_use public fn complex_conj_vec2f(z: vec2f) -> vec2f {
    let z_re = z.x;
    let z_im = z.y;
    return vec2f(z_re, -z_im);
}

/// Returns the complex conjugate: the imaginary part negated.
///
/// Works on each column separately; every requirement and bound applies to
/// each column.
///
/// @family complex_conj
/// @variant type=mat2x2f
@must_use public fn complex_conj_mat2x2f(z: mat2x2f) -> mat2x2f {
    let z_parts = transpose(z);
    let z_re = z_parts[0];
    let z_im = z_parts[1];
    return transpose(
            mat2x2f(
                z_re,
                -z_im,
            ),
        );
}

/// Returns the complex conjugate: the imaginary part negated.
///
/// Works on each column separately; every requirement and bound applies to
/// each column.
///
/// @family complex_conj
/// @variant type=mat3x2f
@must_use public fn complex_conj_mat3x2f(z: mat3x2f) -> mat3x2f {
    let z_parts = transpose(z);
    let z_re = z_parts[0];
    let z_im = z_parts[1];
    return transpose(mat2x3f(z_re, -z_im));
}

/// Returns the complex conjugate: the imaginary part negated.
///
/// Works on each column separately; every requirement and bound applies to
/// each column.
///
/// @family complex_conj
/// @variant type=mat4x2f
@must_use public fn complex_conj_mat4x2f(z: mat4x2f) -> mat4x2f {
    let z_parts = transpose(z);
    let z_re = z_parts[0];
    let z_im = z_parts[1];
    return transpose(mat2x4f(z_re, -z_im));
}

/// Returns the complex product `a * b`.
///
/// Requires components no larger than about 9e18 in magnitude, so that every
/// product and sum stays finite.
///
/// Each component of the result is within a few [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) of the larger of its two
/// products. When those products nearly cancel, the relative error of that
/// component can be large. Products below 2^-126 in magnitude may be flushed to
/// zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing
/// the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family complex_mul
/// @variant type=vec2f
@must_use public fn complex_mul_vec2f(a: vec2f, b: vec2f) -> vec2f {
    let a_re = a.x;
    let a_im = a.y;

    let b_re = b.x;
    let b_im = b.y;
    return vec2f(a_re * b_re - a_im * b_im, a_re * b_im + a_im * b_re);
}

/// Returns the complex product `a * b`.
///
/// Works on each column separately; every requirement and bound applies to
/// each column.
///
/// Requires components no larger than about 9e18 in magnitude, so that every
/// product and sum stays finite.
///
/// Each component of the result is within a few [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) of the larger of its two
/// products. When those products nearly cancel, the relative error of that
/// component can be large. Products below 2^-126 in magnitude may be flushed to
/// zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing
/// the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family complex_mul
/// @variant type=mat2x2f
@must_use public fn complex_mul_mat2x2f(a: mat2x2f, b: mat2x2f) -> mat2x2f {
    let a_parts = transpose(a);
    let a_re = a_parts[0];
    let a_im = a_parts[1];

    let b_parts = transpose(b);
    let b_re = b_parts[0];
    let b_im = b_parts[1];
    return transpose(
            mat2x2f(
                a_re * b_re - a_im * b_im,
                a_re * b_im + a_im * b_re,
            ),
        );
}

/// Returns the complex product `a * b`.
///
/// Works on each column separately; every requirement and bound applies to
/// each column.
///
/// Requires components no larger than about 9e18 in magnitude, so that every
/// product and sum stays finite.
///
/// Each component of the result is within a few [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) of the larger of its two
/// products. When those products nearly cancel, the relative error of that
/// component can be large. Products below 2^-126 in magnitude may be flushed to
/// zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing
/// the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family complex_mul
/// @variant type=mat3x2f
@must_use public fn complex_mul_mat3x2f(a: mat3x2f, b: mat3x2f) -> mat3x2f {
    let a_parts = transpose(a);
    let a_re = a_parts[0];
    let a_im = a_parts[1];

    let b_parts = transpose(b);
    let b_re = b_parts[0];
    let b_im = b_parts[1];
    return transpose(mat2x3f(a_re * b_re - a_im * b_im, a_re * b_im + a_im * b_re));
}

/// Returns the complex product `a * b`.
///
/// Works on each column separately; every requirement and bound applies to
/// each column.
///
/// Requires components no larger than about 9e18 in magnitude, so that every
/// product and sum stays finite.
///
/// Each component of the result is within a few [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) of the larger of its two
/// products. When those products nearly cancel, the relative error of that
/// component can be large. Products below 2^-126 in magnitude may be flushed to
/// zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing
/// the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family complex_mul
/// @variant type=mat4x2f
@must_use public fn complex_mul_mat4x2f(a: mat4x2f, b: mat4x2f) -> mat4x2f {
    let a_parts = transpose(a);
    let a_re = a_parts[0];
    let a_im = a_parts[1];

    let b_parts = transpose(b);
    let b_re = b_parts[0];
    let b_im = b_parts[1];
    return transpose(mat2x4f(a_re * b_re - a_im * b_im, a_re * b_im + a_im * b_re));
}

/// Returns the complex quotient `a / b`.
///
/// Avoids the overflow and underflow of the textbook formula, which divides by
/// |b|²: dividing by values near 1e20 or 1e-20 works.
///
/// Requires nonzero `b` whose larger component magnitude is at most 2^124
/// (about 2.1e37), components of `a` below 2^126 (about 8.5e37) in magnitude,
/// and a quotient whose components are finite.
///
/// Each component of the result is within a few ULP of |a| / |b| of the exact
/// value when the larger component magnitude of `a` is zero or at least 2^-100
/// (about 7.9e-31), and that of `b` is at least 2^-100. Below that, underflow
/// can add error. Result components below 2^-126 in magnitude may be flushed to
/// zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace a
/// division with a reciprocal multiply, changing the last bits of the result.
/// See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family complex_div
/// @variant type=vec2f
@must_use public fn complex_div_vec2f(a: vec2f, b: vec2f) -> vec2f {
    let a_re = a.x;
    let a_im = a.y;

    let b_re = b.x;
    let b_im = b.y;

    // Divide through by the larger component of `b`, so the ratio of the
    // smaller to the larger is at most 1 in magnitude (Smith's algorithm).
    let swap = abs(b_im) > abs(b_re);
    let larger = select(b_re, b_im, swap);
    let smaller = select(b_im, b_re, swap);
    let ratio = smaller / larger;
    let scaled_denominator = larger + smaller * ratio;

    // With the parts of `a` swapped to match, both cases share one formula;
    // the imaginary part changes sign where `b`'s parts were swapped.
    let p_re = select(a_re, a_im, swap);
    let p_im = select(a_im, a_re, swap);
    let real = (p_re + p_im * ratio) / scaled_denominator;
    let imaginary = (p_im - p_re * ratio) / scaled_denominator;
    return vec2f(real, select(imaginary, -imaginary, swap));
}

/// Returns the complex quotient `a / b`.
///
/// Works on each column separately; every requirement and bound applies to
/// each column.
///
/// Avoids the overflow and underflow of the textbook formula, which divides by
/// |b|²: dividing by values near 1e20 or 1e-20 works.
///
/// Requires nonzero `b` whose larger component magnitude is at most 2^124
/// (about 2.1e37), components of `a` below 2^126 (about 8.5e37) in magnitude,
/// and a quotient whose components are finite.
///
/// Each component of the result is within a few ULP of |a| / |b| of the exact
/// value when the larger component magnitude of `a` is zero or at least 2^-100
/// (about 7.9e-31), and that of `b` is at least 2^-100. Below that, underflow
/// can add error. Result components below 2^-126 in magnitude may be flushed to
/// zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace a
/// division with a reciprocal multiply, changing the last bits of the result.
/// See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family complex_div
/// @variant type=mat2x2f
@must_use public fn complex_div_mat2x2f(a: mat2x2f, b: mat2x2f) -> mat2x2f {
    let a_parts = transpose(a);
    let a_re = a_parts[0];
    let a_im = a_parts[1];

    let b_parts = transpose(b);
    let b_re = b_parts[0];
    let b_im = b_parts[1];

    // Divide through by the larger component of `b`, so the ratio of the
    // smaller to the larger is at most 1 in magnitude (Smith's algorithm).
    let swap = abs(b_im) > abs(b_re);
    let larger = select(b_re, b_im, swap);
    let smaller = select(b_im, b_re, swap);
    let ratio = smaller / larger;
    let scaled_denominator = larger + smaller * ratio;

    // With the parts of `a` swapped to match, both cases share one formula;
    // the imaginary part changes sign where `b`'s parts were swapped.
    let p_re = select(a_re, a_im, swap);
    let p_im = select(a_im, a_re, swap);
    let real = (p_re + p_im * ratio) / scaled_denominator;
    let imaginary = (p_im - p_re * ratio) / scaled_denominator;
    return transpose(
            mat2x2f(
                real,
                select(imaginary, -imaginary, swap),
            ),
        );
}

/// Returns the complex quotient `a / b`.
///
/// Works on each column separately; every requirement and bound applies to
/// each column.
///
/// Avoids the overflow and underflow of the textbook formula, which divides by
/// |b|²: dividing by values near 1e20 or 1e-20 works.
///
/// Requires nonzero `b` whose larger component magnitude is at most 2^124
/// (about 2.1e37), components of `a` below 2^126 (about 8.5e37) in magnitude,
/// and a quotient whose components are finite.
///
/// Each component of the result is within a few ULP of |a| / |b| of the exact
/// value when the larger component magnitude of `a` is zero or at least 2^-100
/// (about 7.9e-31), and that of `b` is at least 2^-100. Below that, underflow
/// can add error. Result components below 2^-126 in magnitude may be flushed to
/// zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace a
/// division with a reciprocal multiply, changing the last bits of the result.
/// See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family complex_div
/// @variant type=mat3x2f
@must_use public fn complex_div_mat3x2f(a: mat3x2f, b: mat3x2f) -> mat3x2f {
    let a_parts = transpose(a);
    let a_re = a_parts[0];
    let a_im = a_parts[1];

    let b_parts = transpose(b);
    let b_re = b_parts[0];
    let b_im = b_parts[1];

    // Divide through by the larger component of `b`, so the ratio of the
    // smaller to the larger is at most 1 in magnitude (Smith's algorithm).
    let swap = abs(b_im) > abs(b_re);
    let larger = select(b_re, b_im, swap);
    let smaller = select(b_im, b_re, swap);
    let ratio = smaller / larger;
    let scaled_denominator = larger + smaller * ratio;

    // With the parts of `a` swapped to match, both cases share one formula;
    // the imaginary part changes sign where `b`'s parts were swapped.
    let p_re = select(a_re, a_im, swap);
    let p_im = select(a_im, a_re, swap);
    let real = (p_re + p_im * ratio) / scaled_denominator;
    let imaginary = (p_im - p_re * ratio) / scaled_denominator;
    return transpose(mat2x3f(real, select(imaginary, -imaginary, swap)));
}

/// Returns the complex quotient `a / b`.
///
/// Works on each column separately; every requirement and bound applies to
/// each column.
///
/// Avoids the overflow and underflow of the textbook formula, which divides by
/// |b|²: dividing by values near 1e20 or 1e-20 works.
///
/// Requires nonzero `b` whose larger component magnitude is at most 2^124
/// (about 2.1e37), components of `a` below 2^126 (about 8.5e37) in magnitude,
/// and a quotient whose components are finite.
///
/// Each component of the result is within a few ULP of |a| / |b| of the exact
/// value when the larger component magnitude of `a` is zero or at least 2^-100
/// (about 7.9e-31), and that of `b` is at least 2^-100. Below that, underflow
/// can add error. Result components below 2^-126 in magnitude may be flushed to
/// zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace a
/// division with a reciprocal multiply, changing the last bits of the result.
/// See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family complex_div
/// @variant type=mat4x2f
@must_use public fn complex_div_mat4x2f(a: mat4x2f, b: mat4x2f) -> mat4x2f {
    let a_parts = transpose(a);
    let a_re = a_parts[0];
    let a_im = a_parts[1];

    let b_parts = transpose(b);
    let b_re = b_parts[0];
    let b_im = b_parts[1];

    // Divide through by the larger component of `b`, so the ratio of the
    // smaller to the larger is at most 1 in magnitude (Smith's algorithm).
    let swap = abs(b_im) > abs(b_re);
    let larger = select(b_re, b_im, swap);
    let smaller = select(b_im, b_re, swap);
    let ratio = smaller / larger;
    let scaled_denominator = larger + smaller * ratio;

    // With the parts of `a` swapped to match, both cases share one formula;
    // the imaginary part changes sign where `b`'s parts were swapped.
    let p_re = select(a_re, a_im, swap);
    let p_im = select(a_im, a_re, swap);
    let real = (p_re + p_im * ratio) / scaled_denominator;
    let imaginary = (p_im - p_re * ratio) / scaled_denominator;
    return transpose(mat2x4f(real, select(imaginary, -imaginary, swap)));
}

/// Returns |z|, the distance of `z` from zero.
///
/// Unlike `length`, avoids overflow and underflow from squaring very large or
/// very small components. This is `hypot` from `nibe::math::float::stable`
/// applied to the real and imaginary parts; its requirements, accuracy and
/// known issue apply.
///
/// @family complex_abs
/// @variant type=vec2f
@must_use public fn complex_abs_vec2f(z: vec2f) -> f32 {
    let z_re = z.x;
    let z_im = z.y;
    return hypot_f32(z_re, z_im);
}

/// Returns |z|, the distance of `z` from zero, for each column.
///
/// Unlike `length`, avoids overflow and underflow from squaring very large or
/// very small components. This is `hypot` from `nibe::math::float::stable`
/// applied to the real and imaginary parts; its requirements, accuracy and
/// known issue apply.
///
/// @family complex_abs
/// @variant type=mat2x2f
@must_use public fn complex_abs_mat2x2f(z: mat2x2f) -> vec2f {
    let z_parts = transpose(z);
    let z_re = z_parts[0];
    let z_im = z_parts[1];
    return hypot_vec2f(z_re, z_im);
}

/// Returns |z|, the distance of `z` from zero, for each column.
///
/// Unlike `length`, avoids overflow and underflow from squaring very large or
/// very small components. This is `hypot` from `nibe::math::float::stable`
/// applied to the real and imaginary parts; its requirements, accuracy and
/// known issue apply.
///
/// @family complex_abs
/// @variant type=mat3x2f
@must_use public fn complex_abs_mat3x2f(z: mat3x2f) -> vec3f {
    let z_parts = transpose(z);
    let z_re = z_parts[0];
    let z_im = z_parts[1];
    return hypot_vec3f(z_re, z_im);
}

/// Returns |z|, the distance of `z` from zero, for each column.
///
/// Unlike `length`, avoids overflow and underflow from squaring very large or
/// very small components. This is `hypot` from `nibe::math::float::stable`
/// applied to the real and imaginary parts; its requirements, accuracy and
/// known issue apply.
///
/// @family complex_abs
/// @variant type=mat4x2f
@must_use public fn complex_abs_mat4x2f(z: mat4x2f) -> vec4f {
    let z_parts = transpose(z);
    let z_re = z_parts[0];
    let z_im = z_parts[1];
    return hypot_vec4f(z_re, z_im);
}

/// Returns every column of `m` multiplied by the complex number `w`.
///
/// Requires components no larger than about 9e18 in magnitude, so that every
/// product and sum stays finite.
///
/// Each component of the result is within a few ULP of the larger of its two
/// products. When those products nearly cancel, the relative error of that
/// component can be large. Products below 2^-126 in magnitude may be flushed to
/// zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing
/// the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family complex_scale
/// @variant type=mat2x2f
@must_use public fn complex_scale_mat2x2f(m: mat2x2f, w: vec2f) -> mat2x2f {
    return complex_to_real_matrix(w) * m;
}

/// Returns every column of `m` multiplied by the complex number `w`.
///
/// Requires components no larger than about 9e18 in magnitude, so that every
/// product and sum stays finite.
///
/// Each component of the result is within a few ULP of the larger of its two
/// products. When those products nearly cancel, the relative error of that
/// component can be large. Products below 2^-126 in magnitude may be flushed to
/// zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing
/// the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family complex_scale
/// @variant type=mat3x2f
@must_use public fn complex_scale_mat3x2f(m: mat3x2f, w: vec2f) -> mat3x2f {
    return complex_to_real_matrix(w) * m;
}

/// Returns every column of `m` multiplied by the complex number `w`.
///
/// Requires components no larger than about 9e18 in magnitude, so that every
/// product and sum stays finite.
///
/// Each component of the result is within a few ULP of the larger of its two
/// products. When those products nearly cancel, the relative error of that
/// component can be large. Products below 2^-126 in magnitude may be flushed to
/// zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing
/// the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family complex_scale
/// @variant type=mat4x2f
@must_use public fn complex_scale_mat4x2f(m: mat4x2f, w: vec2f) -> mat4x2f {
    return complex_to_real_matrix(w) * m;
}

/// Returns the Hermitian inner product of `a` and `b`: the sum over columns of
/// `complex_conj_vec2f(a[i])` times `b[i]`.
///
/// `complex_dot` of a matrix with itself is, mathematically, the sum of the
/// squared magnitudes of its columns, with a zero imaginary part. The computed
/// imaginary part may differ from zero by the rounding error below.
///
/// Requires components no larger than about 6e18 in magnitude, so that every
/// product and sum stays finite.
///
/// Each component of the result is within a few ULP of the sum of the
/// magnitudes of the products it adds. When those products nearly cancel, the
/// relative error can be large. Products below 2^-126 in magnitude may be
/// flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing
/// the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family complex_dot
/// @variant type=mat2x2f
@must_use public fn complex_dot_mat2x2f(a: mat2x2f, b: mat2x2f) -> vec2f {
    let a_parts = transpose(a);
    let a_re = a_parts[0];
    let a_im = a_parts[1];

    let b_parts = transpose(b);
    let b_re = b_parts[0];
    let b_im = b_parts[1];
    return vec2f(dot(a_re, b_re) + dot(a_im, b_im), dot(a_re, b_im) - dot(a_im, b_re));
}

/// Returns the Hermitian inner product of `a` and `b`: the sum over columns of
/// `complex_conj_vec2f(a[i])` times `b[i]`.
///
/// `complex_dot` of a matrix with itself is, mathematically, the sum of the
/// squared magnitudes of its columns, with a zero imaginary part. The computed
/// imaginary part may differ from zero by the rounding error below.
///
/// Requires components no larger than about 6e18 in magnitude, so that every
/// product and sum stays finite.
///
/// Each component of the result is within a few ULP of the sum of the
/// magnitudes of the products it adds. When those products nearly cancel, the
/// relative error can be large. Products below 2^-126 in magnitude may be
/// flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing
/// the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family complex_dot
/// @variant type=mat3x2f
@must_use public fn complex_dot_mat3x2f(a: mat3x2f, b: mat3x2f) -> vec2f {
    let a_parts = transpose(a);
    let a_re = a_parts[0];
    let a_im = a_parts[1];

    let b_parts = transpose(b);
    let b_re = b_parts[0];
    let b_im = b_parts[1];
    return vec2f(dot(a_re, b_re) + dot(a_im, b_im), dot(a_re, b_im) - dot(a_im, b_re));
}

/// Returns the Hermitian inner product of `a` and `b`: the sum over columns of
/// `complex_conj_vec2f(a[i])` times `b[i]`.
///
/// `complex_dot` of a matrix with itself is, mathematically, the sum of the
/// squared magnitudes of its columns, with a zero imaginary part. The computed
/// imaginary part may differ from zero by the rounding error below.
///
/// Requires components no larger than about 6e18 in magnitude, so that every
/// product and sum stays finite.
///
/// Each component of the result is within a few ULP of the sum of the
/// magnitudes of the products it adds. When those products nearly cancel, the
/// relative error can be large. Products below 2^-126 in magnitude may be
/// flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing
/// the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family complex_dot
/// @variant type=mat4x2f
@must_use public fn complex_dot_mat4x2f(a: mat4x2f, b: mat4x2f) -> vec2f {
    let a_parts = transpose(a);
    let a_re = a_parts[0];
    let a_im = a_parts[1];

    let b_parts = transpose(b);
    let b_re = b_parts[0];
    let b_im = b_parts[1];
    return vec2f(dot(a_re, b_re) + dot(a_im, b_im), dot(a_re, b_im) - dot(a_im, b_re));
}

/// Returns the complex reciprocal `1 / z`.
///
/// Requires `z` whose larger component magnitude is from 2^-100 to 2^124,
/// about 7.9e-31 to 2.1e37. Each component of the result is within a few ULP
/// of 1 / |z| of the exact value. Result components below 2^-126 in magnitude
/// may be flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace a
/// division with a reciprocal multiply, changing the last bits of the result.
/// See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn complex_recip(z: vec2f) -> vec2f {
    return complex_div_vec2f(vec2f(1.0, 0.0), z);
}

/// Returns the argument of `z`, its angle from the positive real axis, in
/// radians from -π to π. Returns 0 for zero.
///
/// A negative real `z` returns π or -π: an imaginary part of zero may be
/// treated as either sign.
///
/// The error is at most 4096 ULP of the angle between `z` and the nearest axis
/// (at most π/4), which is the bound WGSL gives `atan`, plus a few multiples of
/// 2^-24 radians. That is at most about 2.5e-4 radians; most GPUs are far more
/// accurate.
///
/// The bound holds when each component is zero or at least 2^-126 (about
/// 1.2e-38) in magnitude. A smaller component may be used as given or treated
/// as zero; when both are smaller, the result is 0.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, so the documented
/// accuracy is not guaranteed. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn complex_arg(z: vec2f) -> f32 {
    // Reduce to `atan` of a ratio in [0, 1]. WGSL bounds the accuracy of `atan`
    // for every input, but not that of `atan2` when either operand is zero.
    let ax = abs(z.x);
    let ay = abs(z.y);
    let larger = max(ax, ay);
    let usable = larger >= min_normal;

    // Scale very large inputs by 1/4, exactly, so the divisor stays in the
    // range where WGSL bounds the accuracy of division.
    let scale = select(1.0, 0.25, larger > max_divisor);
    let ratio = (min(ax, ay) * scale) / select(1.0, larger * scale, usable);
    let reduced = atan(ratio);

    // Map the reduced angle to the first quadrant, then to the quadrant of `z`.
    let first_quadrant = select(0.5 * pi - reduced, reduced, ay <= ax);
    let upper_half = select(first_quadrant, pi - first_quadrant, z.x < 0.0);
    let angle = select(upper_half, -upper_half, z.y < 0.0);
    return select(0.0, angle, usable);
}

/// Returns the unit complex number at `angle` radians, `vec2f(cos(angle),
/// sin(angle))`.
///
/// WGSL bounds the error of `sin` and `cos` to 2^-11 (about 4.9e-4) for angles
/// from -π to π, and gives no bound outside that range. Most GPUs are far more
/// accurate. For the angles of a Fourier transform, `complex_root_of_unity`
/// stays inside the bounded range for every input.
@must_use public fn complex_from_angle(angle: f32) -> vec2f {
    return vec2f(cos(angle), sin(angle));
}

/// Returns the complex number with magnitude `r` at `angle` radians,
/// `r * vec2f(cos(angle), sin(angle))`.
///
/// A negative `r` points the opposite way. Requires |r| at most 2^127 (about
/// 1.7e38).
///
/// Requires an `angle` from -π to π for the accuracy bound: each component is
/// within about 2^-11 times |r| of the exact value, from WGSL's bound for `sin`
/// and `cos`. Most GPUs are far more accurate. Components below 2^-126 in
/// magnitude may be flushed to zero.
@must_use public fn complex_from_polar(r: f32, angle: f32) -> vec2f {
    return r * complex_from_angle(angle);
}

/// Returns `z` as a 2×2 real matrix, with columns `(z.x, z.y)` and
/// `(-z.y, z.x)`.
///
/// Multiplying the matrix by a `vec2f` gives `complex_mul_vec2f(z, v)`, and
/// multiplying it by a matrix of complex numbers gives `complex_scale(m, z)`.
/// For a unit `z` it is the rotation matrix for the angle `complex_arg(z)`.
@must_use public fn complex_to_real_matrix(z: vec2f) -> mat2x2f {
    return mat2x2f(
            z,
            vec2f(-z.y, z.x),
        );
}

/// Returns `e` raised to the complex power `z`: `exp(z.x)` times the unit
/// complex number at `z.y` radians.
///
/// Requires `z.x` no larger than 88, so that `exp(z.x)` stays finite. For
/// `z.x` from -87 to 88 and `z.y` from -π to π, each component is within about
/// 2^-10 times `exp(z.x)` of the exact value, from WGSL's bounds for `exp`,
/// `sin` and `cos`; outside those ranges there is no bound. Most GPUs are far more accurate. Components
/// below 2^-126 in magnitude may be flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing
/// the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn complex_exp(z: vec2f) -> vec2f {
    return exp(z.x) * complex_from_angle(z.y);
}

/// Returns the principal natural logarithm of `z`: `log(|z|)` as the real part
/// and `complex_arg(z)` as the imaginary part.
///
/// Requires `z` whose larger component magnitude is at least 2^-126, about
/// 1.2e-38, and below about 2.4e38.
///
/// The imaginary part has the accuracy of `complex_arg`, under the same
/// conditions. For |z| from 0.5 to 2, the real part's error is at most about
/// 2^-20. When the larger component magnitude is also at least 1, the real part
/// stays within a relative error of about 2^-19, so a tiny real part, as for
/// `z` just outside the unit circle, keeps its leading digits; a real part below
/// 2^-100 in magnitude may lose that accuracy or be flushed to zero. For other
/// |z| the real part's relative error is at most about 2^-19.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, so the documented
/// accuracy is not guaranteed. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn complex_log(z: vec2f) -> vec2f {
    let magnitude = complex_abs_vec2f(z);

    // Near the unit circle, `log(|z|)` loses the digits of a result close to
    // zero. Take half of `log1p(|z|² - 1)` instead, with `|z|² - 1` formed as
    // `(m - 1)(m + 1) + s²` from the larger and smaller component magnitudes.
    // Clamp them to keep this finite even when its result is not selected.
    let ax = abs(z.x);
    let ay = abs(z.y);
    let larger = min(max(ax, ay), 2.0);
    let smaller = min(min(ax, ay), 2.0);
    let squared_minus_one = (larger - 1.0) * (larger + 1.0) + smaller * smaller;
    let near_real = 0.5 * log1p_f32(max(squared_minus_one, -0.75));

    // Elsewhere the logarithm of the magnitude is accurate.
    let far_real = log(max(magnitude, min_normal));
    let is_near = (magnitude >= 0.5) & (magnitude <= 2.0);
    return vec2f(select(far_real, near_real, is_near), complex_arg(z));
}

/// Returns the principal square root of `z`, the root whose real part is not
/// negative. Returns zero for zero.
///
/// On the negative real axis the result is ±i·sqrt(|z.x|): an imaginary part
/// of zero may be treated as either sign, which picks the side of the branch
/// cut.
///
/// Requires |z| below about 3.4e38. When each component of `z` is zero or at
/// least 2^-124 (about 4.7e-38) in magnitude, each component of the result is
/// within a relative error of about 2^-19 of the magnitude of the result.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, so the documented
/// accuracy is not guaranteed. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn complex_sqrt(z: vec2f) -> vec2f {
    // `t` is the larger component of the root, in magnitude: the real part for
    // `z.x >= 0`, otherwise the imaginary part. Halving each term before adding
    // keeps the sum finite.
    let t = sqrt(0.5 * abs(z.x) + 0.5 * complex_abs_vec2f(z));
    let other = abs(z.y) / (2.0 * max(t, min_normal));

    // The imaginary part takes the sign of `z.y`.
    let right_half = vec2f(t, copysign_f32(other, z.y));
    let left_half = vec2f(other, copysign_f32(t, z.y));
    let root = select(right_half, left_half, z.x < 0.0);
    return select(root, vec2f(0.0), t == 0.0);
}

/// Returns the principal value of `z` raised to the real power `p`,
/// `complex_exp(p * complex_log(z))`.
///
/// Returns zero for zero `z` with positive `p`. Otherwise requires the input
/// domain of `complex_log`, and both components of `p * complex_log(z)` to be
/// finite, with the real part no larger than 88.
///
/// The error grows with |p|: relative to |z|^p, each component is within about
/// 2^-10 plus |p| times the absolute error of `complex_log(z)`. The bound
/// requires the real part of `p * complex_log(z)` to be at least -87, and
/// |p · complex_arg(z)| to be at most π. Most GPUs are far more
/// accurate. Components below 2^-126 in magnitude may be flushed to zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, so the documented
/// accuracy is not guaranteed. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn complex_pow(z: vec2f, p: f32) -> vec2f {
    // Substitute 1 for zero so the logarithm stays finite, then return zero.
    let is_zero = all(z == vec2f(0.0));
    let safe = select(z, vec2f(1.0, 0.0), is_zero);
    let power = complex_exp(p * complex_log(safe));
    return select(power, vec2f(0.0), is_zero);
}

/// Returns the `n`th root of unity raised to the power `k`: the unit complex
/// number at angle 2π·k/n radians.
///
/// A forward Fourier transform multiplies by the conjugate,
/// `complex_conj_vec2f(complex_root_of_unity(k, n))`.
///
/// Requires `n` from 1 to 2^29. Any `k` is accepted and is taken modulo `n`.
///
/// When the angle is a multiple of π/2, the components are exactly 0, 1 or -1;
/// a zero may have either sign. Other components are within about 2^-11 of the
/// exact value, WGSL's bound for `sin` and `cos`, because the angle passed to
/// them never exceeds π/4. Most GPUs are far more accurate.
@must_use public fn complex_root_of_unity(k: u32, n: u32) -> vec2f {
    // Split the angle into whole eighths of a turn and the remainder:
    // 2π·k/n = (π/4)·(octant + remainder / n). `div_floor_u32` avoids a `u32`
    // division defect on Apple Silicon (see known issues).
    let wrapped = k - div_floor_u32(k, n) * n;
    let eighths = 8u * wrapped;
    let octant = div_floor_u32(eighths, n);
    let remainder = eighths - octant * n;

    // Measure from the nearer end of the octant, so `sin` and `cos` see an angle
    // of at most π/4. Odd octants measure back from their end.
    let odd = (octant & 1u) == 1u;
    let steps = select(remainder, n - remainder, odd);
    let small_angle = 0.25 * pi * (f32(steps) / f32(n));
    let computed = vec2f(cos(small_angle), sin(small_angle));
    let at_start = select(computed, vec2f(1.0, 0.0), steps == 0u);
    let in_octant = select(at_start, vec2f(sqrt_half), steps == n);

    // In odd octants the angle runs back from the next quarter turn, which
    // swaps cosine and sine within the quarter.
    let in_quarter = select(in_octant, in_octant.yx, odd);

    // Turn by the whole quarter turns: each one maps (c, s) to (-s, c).
    let quarter = octant >> 1u;
    let turned_once = select(in_quarter, vec2f(-in_quarter.y, in_quarter.x), (quarter & 1u) == 1u);
    return select(turned_once, -turned_once, quarter >= 2u);
}
