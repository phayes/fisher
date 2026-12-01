// Generated from src/shaders/math/complex.wesl.j2. Do not edit.
//! Complex numbers stored as `vec2f`: `x` is the real part and `y` the
//! imaginary part, so `vec2f(3.0, 4.0)` is 3 + 4i.
//!
//! Plain `vec2f` arithmetic already covers addition, subtraction, negation,
//! scaling by a real number, `mix` and `select`. `dot(z, z)` is |z|². Beware
//! that `a * b` on two `vec2f` values multiplies component by component; use
//! `complex_mul` for the complex product.
//!
//! Angles are in radians. `complex_arg` returns the angle in (-π, π], and
//! `complex_log`, `complex_sqrt` and `complex_pow` return principal values, with
//! the branch cut along the negative real axis.
//!
//! `complex_pair_mul` and `complex_pair_conj` work on two complex numbers packed
//! in one `vec4f`: the first in `xy`, the second in `zw`.
//!
//! `complex_root_of_unity` gives the twiddle factors of a Fourier transform.
//!
//! NaNs and infinities are outside the supported input domain of every function.
//!
//! ```wesl
//! import fisher::math::complex::{complex_conj, complex_mul, complex_root_of_unity};
//!
//! // One term of a forward discrete Fourier transform of size `n`:
//! // sample `x` at index `j`, weighted for output bin `k`.
//! fn dft_term(x: vec2f, j: u32, k: u32, n: u32) -> vec2f {
//!     // `j * k` may wrap past 2^32; for a power-of-two `n` that leaves the
//!     // twiddle factor unchanged.
//!     let twiddle = complex_conj(complex_root_of_unity(j * k, n));
//!     return complex_mul(x, twiddle);
//! }
//! ```

import fisher::math::consts::pi;
import fisher::math::float::sign::copysign_f32;
import fisher::math::float::stable::{hypot_f32, log1p_f32};
import fisher::math::integer::division::div_floor_u32;

// The smallest normal `f32`, 2^-126.
const min_normal = 1.1754943508222875e-38;

// 1 / sqrt(2), the components of the root of unity at an odd multiple of π/4.
const sqrt_half = 0.70710678118654752440084436210484903;

/// Returns the complex conjugate of `z`, `vec2f(z.x, -z.y)`.
@must_use public fn complex_conj(z: vec2f) -> vec2f {
    return vec2f(z.x, -z.y);
}

/// Returns the complex product `a * b`.
///
/// Requires components no larger than about 9e18 in magnitude, so that every
/// product and sum stays finite.
///
/// Each component of the result is within a few ULP of the larger of its two
/// products. When those products nearly cancel, the relative error of that
/// component can be large.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing
/// the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn complex_mul(a: vec2f, b: vec2f) -> vec2f {
    return vec2f(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x);
}

/// Returns the complex quotient `a / b`.
///
/// Avoids the overflow and underflow of the textbook formula, which divides by
/// |b|²: dividing by values near 1e20 or 1e-20 works.
///
/// Requires nonzero `b`, components of `a` below 2^126 (about 8.5e37) in
/// magnitude, and a quotient whose components are finite.
///
/// Each component of the result is within a few ULP of |a| / |b| of the exact
/// value when the larger component magnitude of `a` is zero or at least 2^-100
/// (about 7.9e-31), and that of `b` is at least 2^-100. Below that, underflow
/// can add error.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace a
/// division with a reciprocal multiply, changing the last bits of the result.
/// See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn complex_div(a: vec2f, b: vec2f) -> vec2f {
    // Divide through by the larger component of `b`, so the ratio of the
    // smaller to the larger is at most 1 in magnitude (Smith's algorithm).
    let swap = abs(b.y) > abs(b.x);
    let larger = select(b.x, b.y, swap);
    let smaller = select(b.y, b.x, swap);
    let ratio = smaller / larger;
    let scaled_denominator = larger + smaller * ratio;

    // With the components of `a` swapped to match, both cases share one
    // formula; the imaginary part changes sign when `b`'s were swapped.
    let p = select(a, a.yx, swap);
    let real = (p.x + p.y * ratio) / scaled_denominator;
    let imaginary = (p.y - p.x * ratio) / scaled_denominator;
    return vec2f(real, select(imaginary, -imaginary, swap));
}

/// Returns the complex reciprocal `1 / z`.
///
/// Requires `z` whose larger component magnitude is from 2^-100 to 2^126,
/// about 7.9e-31 to 8.5e37. Each component of the result is within a few ULP
/// of 1 / |z| of the exact value.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace a
/// division with a reciprocal multiply, changing the last bits of the result.
/// See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn complex_recip(z: vec2f) -> vec2f {
    return complex_div(vec2f(1.0, 0.0), z);
}

/// Returns |z|, the distance of `z` from zero.
///
/// Unlike `length(z)`, avoids overflow and underflow from squaring very large
/// or very small components. This is `hypot_f32(z.x, z.y)` from
/// `fisher::math::float::stable`; its requirements, accuracy and known issue
/// apply.
@must_use public fn complex_abs(z: vec2f) -> f32 {
    return hypot_f32(z.x, z.y);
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
/// The bound holds when the larger component magnitude is at least 2^-126,
/// about 1.2e-38. Below that the result is 0.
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
    let reduced = atan(min(ax, ay) / select(1.0, larger, usable));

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
/// A negative `r` points the opposite way. Requires an `angle` from -π to π
/// for the accuracy bound: each component is within about 2^-11 times |r| of
/// the exact value, from WGSL's bound for `sin` and `cos`. Most GPUs are far
/// more accurate.
@must_use public fn complex_from_polar(r: f32, angle: f32) -> vec2f {
    return r * complex_from_angle(angle);
}

/// Returns the complex number for `z` as a 2×2 real matrix, with columns
/// `(z.x, z.y)` and `(-z.y, z.x)`.
///
/// Multiplying the matrix by a `vec2f` gives the same result as
/// `complex_mul(z, v)`, and multiplying two such matrices matches the complex
/// product. For a unit `z` the matrix is the rotation by `complex_arg(z)`.
@must_use public fn complex_to_mat2(z: vec2f) -> mat2x2f {
    return mat2x2f(
            z,
            vec2f(-z.y, z.x),
        );
}

/// Returns `e` raised to the complex power `z`: `exp(z.x)` times the unit
/// complex number at `z.y` radians.
///
/// Requires `z.x` no larger than 88, so that `exp(z.x)` stays finite. For
/// `z.y` from -π to π, each component is within about 2^-10 times `exp(z.x)`
/// of the exact value, from WGSL's bounds for `exp`, `sin` and `cos`; outside
/// that range there is no bound. Most GPUs are far more accurate.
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
/// The imaginary part has the accuracy of `complex_arg`. For |z| from 0.5 to 2,
/// the real part's error is at most about 2^-20; when `z.x` is at least 1 it
/// also stays within a relative error of about 2^-19, so a tiny real part, as
/// for `z` just outside the unit circle, keeps its leading digits. For other
/// |z| the real part's relative error is at most about 2^-19.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, so the documented
/// accuracy is not guaranteed. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn complex_log(z: vec2f) -> vec2f {
    let magnitude = complex_abs(z);

    // Near the unit circle, `log(|z|)` loses the digits of a result close to
    // zero. Take half of `log1p(|z|² - 1)` instead, with `|z|² - 1` formed as
    // `(x - 1)(x + 1) + y²`. Clamp the inputs to keep this finite even when its
    // result is not selected.
    let near = clamp(z, vec2f(-2.0), vec2f(2.0));
    let x_minus_one = near.x - 1.0;
    let x_plus_one = near.x + 1.0;
    let squared_minus_one = x_minus_one * x_plus_one + near.y * near.y;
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
/// Requires |z| below about 3.4e38. When the larger component magnitude of `z`
/// is zero or at least 2^-124 (about 4.7e-38), each component is within a
/// relative error of about 2^-19 of the magnitude of the result.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic, so the documented
/// accuracy is not guaranteed. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn complex_sqrt(z: vec2f) -> vec2f {
    // `t` is the larger component of the root, in magnitude: the real part for
    // `z.x >= 0`, otherwise the imaginary part. Halving each term before adding
    // keeps the sum finite.
    let t = sqrt(0.5 * abs(z.x) + 0.5 * complex_abs(z));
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
/// domain of `complex_log`, and a result no larger than about 1.6e38 in
/// magnitude.
///
/// The error grows with |p|: relative to |z|^p, each component is within about
/// 2^-10 plus |p| times the absolute error of `complex_log(z)`. The bound
/// requires |p · complex_arg(z)| to be at most π. Most GPUs are far more
/// accurate.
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

/// Returns the complex products of two pairs at once: `a.xy * b.xy` in `xy`
/// and `a.zw * b.zw` in `zw`.
///
/// Each half has the requirements and accuracy of `complex_mul`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the products and sums, changing
/// the last bits of the result. See
/// [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn complex_pair_mul(a: vec4f, b: vec4f) -> vec4f {
    // Both real parts, then both imaginary parts.
    let real = a.xz * b.xz - a.yw * b.yw;
    let imaginary = a.xz * b.yw + a.yw * b.xz;
    return vec4f(real.x, imaginary.x, real.y, imaginary.y);
}

/// Returns the complex conjugates of a pair: `vec4f(z.x, -z.y, z.z, -z.w)`.
@must_use public fn complex_pair_conj(z: vec4f) -> vec4f {
    return vec4f(z.x, -z.y, z.z, -z.w);
}

/// Returns the `n`th root of unity raised to the power `k`: the unit complex
/// number at angle 2π·k/n radians.
///
/// A forward Fourier transform multiplies by the conjugate,
/// `complex_conj(complex_root_of_unity(k, n))`.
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
    let quarter = octant / 2u;
    let turned_once = select(in_quarter, vec2f(-in_quarter.y, in_quarter.x), (quarter & 1u) == 1u);
    return select(turned_once, -turned_once, quarter >= 2u);
}
