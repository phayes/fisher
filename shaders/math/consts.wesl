// Generated from src/shaders/math/consts.wesl.j2. Do not edit.
//! Mathematical constants: `pi`, `tau`, `golden_ratio`, `golden_angle`,
//! `euler_gamma`, `e`, `sqrt_2`, `sqrt_3`, `frac_1_sqrt_2`, `log2_10`, `log2_e`,
//! `log10_2`, `log10_e`, `ln_2`, and `ln_10`, plus `below_pi_f32`.
//!
//! Each constant except `below_pi_f32`, which is an `f32`, is an untyped (abstract) float written to more digits than
//! `f32` holds. It takes the type of the expression it is used in, so `2.0 * pi`
//! is evaluated at full precision when the shader is compiled, and `pi * x`
//! with an `f32` `x` uses the `f32` nearest to π. Write `f32(pi)` to name that `f32`
//! value directly.

/// Archimedes' constant (π)
public const pi = 3.14159265358979323846264338327950288;

/// The largest `f32` below π, about 3.14159250 (bits `0x40490fda`).
///
/// Unlike `f32(pi)`, which rounds up past π, scaling a value in [-1, 1] by this
/// constant keeps the angle within [-π, π], the range where WGSL bounds the
/// error of `cos` and `sin`.
public const below_pi_f32: f32 = 3.1415925025939941;

/// The full circle constant (τ)
///
/// Equal to 2π.
public const tau = 6.28318530717958647692528676655900577;

/// The [golden ratio](https://en.wikipedia.org/wiki/Golden_ratio) (φ)
public const golden_ratio = 1.618033988749894848204586834365638118;

/// The [golden angle](https://en.wikipedia.org/wiki/Golden_angle), in [radians](https://en.wikipedia.org/wiki/Radian)
///
/// Equal to π(3 − √5), about 137.5°. It is the smaller of the two arcs that
/// divide a full turn in the golden ratio.
public const golden_angle = 2.399963229728653322231555506633613853;

/// The Euler-Mascheroni constant (γ)
public const euler_gamma = 0.577215664901532860606512090082402431;

/// Euler's number (e)
public const e = 2.7182818284590452353602874713526625;

/// √2
public const sqrt_2 = 1.414213562373095048801688724209698079;

/// √3
public const sqrt_3 = 1.732050807568877293527446341505872367;

/// 1/√2
///
/// Equal to √2/2.
public const frac_1_sqrt_2 = 0.707106781186547524400844362104849039;

/// log<sub>2</sub>(10)
public const log2_10 = 3.32192809488736234787031942948939018;

/// log<sub>2</sub>(e)
public const log2_e = 1.44269504088896340735992468100189214;

/// log<sub>10</sub>(2)
public const log10_2 = 0.301029995663981195213738894724493027;

/// log<sub>10</sub>(e)
public const log10_e = 0.434294481903251827651128918916605082;

/// ln(2)
public const ln_2 = 0.693147180559945309417232121458176568;

/// ln(10)
public const ln_10 = 2.30258509299404568401799145468436421;
