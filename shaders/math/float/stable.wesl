// Generated from src/shaders/math/float/stable.wesl.j2. Do not edit.
//! Accurate alternatives to common floating-point formulas.
//!
//! - `hypot` computes `sqrt(x * x + y * y)`, the length of a right triangle's
//!   [hypotenuse](https://en.wikipedia.org/wiki/Hypotenuse), even when squaring the inputs directly would overflow or lose
//!   tiny values.
//! - `log1p` computes `log(1 + x)` and `expm1` computes `exp(x) - 1`. Both
//!   preserve accuracy near zero, where the direct formulas can lose most or all
//!   [meaningful digits](https://en.wikipedia.org/wiki/Catastrophic_cancellation).
//! - `sigmoid` computes the [logistic function](https://en.wikipedia.org/wiki/Logistic_function) `1 / (1 + exp(-x))`, and
//!   `sigmoid_derivative` its slope, without overflowing `exp` for inputs of
//!   any size.
//!
//! Vector variants process each component separately.
//!
//! The error bounds account for the rounding allowed by WGSL's `f32` rules and
//! hold when the implementation evaluates operations in the order written in the
//! source. WGSL allows implementations to reassociate (reorder) operations, even
//! across `let` declarations and function calls, so a backend using fast math
//! optimizations may not meet these bounds. Metal through wgpu is a known case; see
//! [known issues](../known_issues.md#fast-math-on-metal).

// `hypot` scales large inputs down and small inputs up before squaring them.
// These thresholds and scale factors are exact powers of two in `f32`:
// 2^60, 2^-38, 2^90, and 2^-90, respectively.
const hypot_large: f32 = 1152921504606846976.0;
const hypot_small: f32 = 0.00000000000363797880709171295166015625;
const hypot_scale_up: f32 = 1237940039285380274899124224.0;
const hypot_scale_down: f32 =
    0.000000000000000000000000000807793566946316088741610050849573099185363389551639556884765625;

// For inputs with magnitude at most 2^-21, `log1p` and `expm1` return `x`
// unchanged. The relative error is about half the input's magnitude, below
// 2^-21 here. This also keeps tiny normal inputs from being rounded below the
// normal range by further arithmetic.
const stable_tiny: f32 = 0.000000476837158203125;

// For `x > 2^24`, `log1p` uses `log(x)` instead of `log(1 + x)`. This changes
// the value by less than `1 / x`, below 2^-28 of the result, and avoids
// overflowing `1 + x` at the largest `f32`.
const log1p_large: f32 = 16777216.0;

// `sigmoid` and `sigmoid_derivative` evaluate `exp(-min(|x|, 87))`. Capping
// the argument keeps WGSL's `exp` error allowance, `3 + 2 * |x|` ULP, small.
// It also keeps `exp`'s result positive and normal, at most about 1:
// `exp(-87)` is about 1.65e-38, well above 2^-126, so it is never flushed to
// zero and every result stays non-negative. Beyond the cap, both true results
// are below 2^-125.
const sigmoid_exp_cap: f32 = 87.0;

/// Returns `sqrt(x * x + y * y)`, the length of a right triangle's hypotenuse
/// for side lengths `|x|` and `|y|`.
///
/// Scaling the inputs avoids overflow and loss of accuracy from squaring very
/// large or very small values directly. Input signs do not affect the result.
///
/// Requires finite inputs whose true result is at most 3.4e38, slightly below
/// the largest `f32` value.
///
/// When each input is zero or a normal `f32`, the relative error is at most
/// 2^-20 (about one part in a million) when the implementation evaluates the
/// operations in the order written in the source. Two zero inputs return exactly zero.
/// The result is never smaller than the larger of `|x|` and `|y|` when that
/// value is normal.
///
/// Nonzero values smaller in magnitude than the normal `f32` range are called
/// [subnormals](https://en.wikipedia.org/wiki/Subnormal_number). A subnormal input may be used as given or treated as zero. If
/// the other input is normal, the error bound applies to the calculation with
/// whichever value was used. If both inputs are subnormal or zero, there is no
/// error bound and the result may be zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family hypot
/// @variant type=f32
@must_use public fn hypot_f32(x: f32, y: f32) -> f32 {
    let ax = abs(x);
    let ay = abs(y);
    let largest = max(ax, ay);

    // Scale both inputs together to keep their squares in a useful range.
    // The smaller square may still underflow if its contribution is negligible.
    let is_large = largest > f32(hypot_large);
    let is_small = largest < f32(hypot_small);
    let scale = select(select(1.0, f32(hypot_scale_up), is_small), f32(hypot_scale_down), is_large);
    let unscale = select(
            select(1.0, f32(hypot_scale_down), is_small),
            f32(hypot_scale_up),
            is_large,
        );

    // Separate `let` declarations keep scaling before squaring, subject to the
    // compiler-reordering assumption described in the module introduction.
    let scaled_x = ax * scale;
    let scaled_y = ay * scale;
    let sum_of_squares = scaled_x * scaled_x + scaled_y * scaled_y;
    let scaled_result = sqrt(sum_of_squares);
    let result = scaled_result * unscale;

    // Keep the hypotenuse at least as long as its longer side, even after
    // rounding. A normal side length therefore keeps the result normal too.
    let at_least_largest = max(result, largest);

    // Return exact zero for zero inputs without relying on `sqrt(0)` accuracy.
    return select(at_least_largest, 0.0, largest == 0.0);
}

/// Returns `sqrt(x * x + y * y)`, the length of a right triangle's hypotenuse
/// for side lengths `|x|` and `|y|`.
///
/// Works on each component separately.
///
/// Scaling the inputs avoids overflow and loss of accuracy from squaring very
/// large or very small values directly. Input signs do not affect the result.
///
/// Requires finite inputs whose true result is at most 3.4e38, slightly below
/// the largest `f32` value.
///
/// When each input is zero or a normal `f32`, the relative error is at most
/// 2^-20 (about one part in a million) when the implementation evaluates the
/// operations in the order written in the source. Two zero inputs return exactly zero.
/// The result is never smaller than the larger of `|x|` and `|y|` when that
/// value is normal.
///
/// Nonzero values smaller in magnitude than the normal `f32` range are called
/// [subnormals](https://en.wikipedia.org/wiki/Subnormal_number). A subnormal input may be used as given or treated as zero. If
/// the other input is normal, the error bound applies to the calculation with
/// whichever value was used. If both inputs are subnormal or zero, there is no
/// error bound and the result may be zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family hypot
/// @variant type=vec2f
@must_use public fn hypot_vec2f(x: vec2f, y: vec2f) -> vec2f {
    let ax = abs(x);
    let ay = abs(y);
    let largest = max(ax, ay);

    // Scale both inputs together to keep their squares in a useful range.
    // The smaller square may still underflow if its contribution is negligible.
    let is_large = largest > vec2f(hypot_large);
    let is_small = largest < vec2f(hypot_small);
    let scale = select(
            select(vec2f(1.0), vec2f(hypot_scale_up), is_small),
            vec2f(hypot_scale_down),
            is_large,
        );
    let unscale = select(
            select(vec2f(1.0), vec2f(hypot_scale_down), is_small),
            vec2f(hypot_scale_up),
            is_large,
        );

    // Separate `let` declarations keep scaling before squaring, subject to the
    // compiler-reordering assumption described in the module introduction.
    let scaled_x = ax * scale;
    let scaled_y = ay * scale;
    let sum_of_squares = scaled_x * scaled_x + scaled_y * scaled_y;
    let scaled_result = sqrt(sum_of_squares);
    let result = scaled_result * unscale;

    // Keep the hypotenuse at least as long as its longer side, even after
    // rounding. A normal side length therefore keeps the result normal too.
    let at_least_largest = max(result, largest);

    // Return exact zero for zero inputs without relying on `sqrt(0)` accuracy.
    return select(at_least_largest, vec2f(0.0), largest == vec2f(0.0));
}

/// Returns `sqrt(x * x + y * y)`, the length of a right triangle's hypotenuse
/// for side lengths `|x|` and `|y|`.
///
/// Works on each component separately.
///
/// Scaling the inputs avoids overflow and loss of accuracy from squaring very
/// large or very small values directly. Input signs do not affect the result.
///
/// Requires finite inputs whose true result is at most 3.4e38, slightly below
/// the largest `f32` value.
///
/// When each input is zero or a normal `f32`, the relative error is at most
/// 2^-20 (about one part in a million) when the implementation evaluates the
/// operations in the order written in the source. Two zero inputs return exactly zero.
/// The result is never smaller than the larger of `|x|` and `|y|` when that
/// value is normal.
///
/// Nonzero values smaller in magnitude than the normal `f32` range are called
/// [subnormals](https://en.wikipedia.org/wiki/Subnormal_number). A subnormal input may be used as given or treated as zero. If
/// the other input is normal, the error bound applies to the calculation with
/// whichever value was used. If both inputs are subnormal or zero, there is no
/// error bound and the result may be zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family hypot
/// @variant type=vec3f
@must_use public fn hypot_vec3f(x: vec3f, y: vec3f) -> vec3f {
    let ax = abs(x);
    let ay = abs(y);
    let largest = max(ax, ay);

    // Scale both inputs together to keep their squares in a useful range.
    // The smaller square may still underflow if its contribution is negligible.
    let is_large = largest > vec3f(hypot_large);
    let is_small = largest < vec3f(hypot_small);
    let scale = select(
            select(vec3f(1.0), vec3f(hypot_scale_up), is_small),
            vec3f(hypot_scale_down),
            is_large,
        );
    let unscale = select(
            select(vec3f(1.0), vec3f(hypot_scale_down), is_small),
            vec3f(hypot_scale_up),
            is_large,
        );

    // Separate `let` declarations keep scaling before squaring, subject to the
    // compiler-reordering assumption described in the module introduction.
    let scaled_x = ax * scale;
    let scaled_y = ay * scale;
    let sum_of_squares = scaled_x * scaled_x + scaled_y * scaled_y;
    let scaled_result = sqrt(sum_of_squares);
    let result = scaled_result * unscale;

    // Keep the hypotenuse at least as long as its longer side, even after
    // rounding. A normal side length therefore keeps the result normal too.
    let at_least_largest = max(result, largest);

    // Return exact zero for zero inputs without relying on `sqrt(0)` accuracy.
    return select(at_least_largest, vec3f(0.0), largest == vec3f(0.0));
}

/// Returns `sqrt(x * x + y * y)`, the length of a right triangle's hypotenuse
/// for side lengths `|x|` and `|y|`.
///
/// Works on each component separately.
///
/// Scaling the inputs avoids overflow and loss of accuracy from squaring very
/// large or very small values directly. Input signs do not affect the result.
///
/// Requires finite inputs whose true result is at most 3.4e38, slightly below
/// the largest `f32` value.
///
/// When each input is zero or a normal `f32`, the relative error is at most
/// 2^-20 (about one part in a million) when the implementation evaluates the
/// operations in the order written in the source. Two zero inputs return exactly zero.
/// The result is never smaller than the larger of `|x|` and `|y|` when that
/// value is normal.
///
/// Nonzero values smaller in magnitude than the normal `f32` range are called
/// [subnormals](https://en.wikipedia.org/wiki/Subnormal_number). A subnormal input may be used as given or treated as zero. If
/// the other input is normal, the error bound applies to the calculation with
/// whichever value was used. If both inputs are subnormal or zero, there is no
/// error bound and the result may be zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family hypot
/// @variant type=vec4f
@must_use public fn hypot_vec4f(x: vec4f, y: vec4f) -> vec4f {
    let ax = abs(x);
    let ay = abs(y);
    let largest = max(ax, ay);

    // Scale both inputs together to keep their squares in a useful range.
    // The smaller square may still underflow if its contribution is negligible.
    let is_large = largest > vec4f(hypot_large);
    let is_small = largest < vec4f(hypot_small);
    let scale = select(
            select(vec4f(1.0), vec4f(hypot_scale_up), is_small),
            vec4f(hypot_scale_down),
            is_large,
        );
    let unscale = select(
            select(vec4f(1.0), vec4f(hypot_scale_down), is_small),
            vec4f(hypot_scale_up),
            is_large,
        );

    // Separate `let` declarations keep scaling before squaring, subject to the
    // compiler-reordering assumption described in the module introduction.
    let scaled_x = ax * scale;
    let scaled_y = ay * scale;
    let sum_of_squares = scaled_x * scaled_x + scaled_y * scaled_y;
    let scaled_result = sqrt(sum_of_squares);
    let result = scaled_result * unscale;

    // Keep the hypotenuse at least as long as its longer side, even after
    // rounding. A normal side length therefore keeps the result normal too.
    let at_least_largest = max(result, largest);

    // Return exact zero for zero inputs without relying on `sqrt(0)` accuracy.
    return select(at_least_largest, vec4f(0.0), largest == vec4f(0.0));
}

/// Returns the natural logarithm (base `e`) of `1 + x`.
///
/// Preserves accuracy near zero, where adding `x` to `1` can round away most or
/// all of `x`, making a direct call to `log(1.0 + x)` inaccurate.
///
/// Requires `x > -1`.
///
/// For normal `x`, the relative error is at most 2^-20, about 8 [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) (steps
/// between nearby representable values), when the implementation evaluates the
/// operations in the order written in the source. The result is exactly zero for zero
/// input. WGSL may flush subnormals, values below the normal `f32` range, to zero.
/// For subnormal `x`, the result is either within the same error bound or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family log1p
/// @variant type=f32
@must_use public fn log1p_f32(x: f32) -> f32 {
    // Near zero, approximate the logarithm with a sum of powers of `s`.
    // Clamp this calculation's input to keep it finite even for components
    // whose final result comes from the direct formula.
    let near = clamp(x, f32(-0.5), f32(1.25));
    let denominator = 2.0 + near;
    let s = near / denominator;
    let z = s * s;

    // `tail` collects the higher powers that refine the approximation.
    let tail_poly = 2.0 / 3.0
        + z
        * (2.0 / 5.0
            + z
            * (2.0 / 7.0
                + z * (2.0 / 9.0 + z * (2.0 / 11.0 + z * (2.0 / 13.0 + z * (2.0 / 15.0))))));
    let tail = z * tail_poly;

    // Apply the approximation as a correction to `near`, preserving accuracy
    // when the correction is much smaller than the input.
    let correction_factor = near - tail;
    let correction = s * correction_factor;
    let series = near - correction;

    // Use `log(1 + x)` where it is accurate enough, and `log(x)` for very
    // large inputs. Cap the addition's input to prevent overflow even when
    // its result is not selected.
    let capped = min(x, f32(log1p_large));
    let one_plus_x = 1.0 + capped;
    let log_argument = select(one_plus_x, x, x > f32(log1p_large));
    let direct = log(log_argument);
    let general = select(series, direct, (x < f32(-0.5)) | (x > f32(1.25)));

    // Return tiny inputs unchanged to preserve accuracy near zero.
    return select(general, x, abs(x) <= f32(stable_tiny));
}

/// Returns the natural logarithm (base `e`) of `1 + x`.
///
/// Works on each component separately.
///
/// Preserves accuracy near zero, where adding `x` to `1` can round away most or
/// all of `x`, making a direct call to `log(1.0 + x)` inaccurate.
///
/// Requires `x > -1`.
///
/// For normal `x`, the relative error is at most 2^-20, about 8 [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) (steps
/// between nearby representable values), when the implementation evaluates the
/// operations in the order written in the source. The result is exactly zero for zero
/// input. WGSL may flush subnormals, values below the normal `f32` range, to zero.
/// For subnormal `x`, the result is either within the same error bound or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family log1p
/// @variant type=vec2f
@must_use public fn log1p_vec2f(x: vec2f) -> vec2f {
    // Near zero, approximate the logarithm with a sum of powers of `s`.
    // Clamp this calculation's input to keep it finite even for components
    // whose final result comes from the direct formula.
    let near = clamp(x, vec2f(-0.5), vec2f(1.25));
    let denominator = 2.0 + near;
    let s = near / denominator;
    let z = s * s;

    // `tail` collects the higher powers that refine the approximation.
    let tail_poly = 2.0 / 3.0
        + z
        * (2.0 / 5.0
            + z
            * (2.0 / 7.0
                + z * (2.0 / 9.0 + z * (2.0 / 11.0 + z * (2.0 / 13.0 + z * (2.0 / 15.0))))));
    let tail = z * tail_poly;

    // Apply the approximation as a correction to `near`, preserving accuracy
    // when the correction is much smaller than the input.
    let correction_factor = near - tail;
    let correction = s * correction_factor;
    let series = near - correction;

    // Use `log(1 + x)` where it is accurate enough, and `log(x)` for very
    // large inputs. Cap the addition's input to prevent overflow even when
    // its result is not selected.
    let capped = min(x, vec2f(log1p_large));
    let one_plus_x = 1.0 + capped;
    let log_argument = select(one_plus_x, x, x > vec2f(log1p_large));
    let direct = log(log_argument);
    let general = select(series, direct, (x < vec2f(-0.5)) | (x > vec2f(1.25)));

    // Return tiny inputs unchanged to preserve accuracy near zero.
    return select(general, x, abs(x) <= vec2f(stable_tiny));
}

/// Returns the natural logarithm (base `e`) of `1 + x`.
///
/// Works on each component separately.
///
/// Preserves accuracy near zero, where adding `x` to `1` can round away most or
/// all of `x`, making a direct call to `log(1.0 + x)` inaccurate.
///
/// Requires `x > -1`.
///
/// For normal `x`, the relative error is at most 2^-20, about 8 [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) (steps
/// between nearby representable values), when the implementation evaluates the
/// operations in the order written in the source. The result is exactly zero for zero
/// input. WGSL may flush subnormals, values below the normal `f32` range, to zero.
/// For subnormal `x`, the result is either within the same error bound or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family log1p
/// @variant type=vec3f
@must_use public fn log1p_vec3f(x: vec3f) -> vec3f {
    // Near zero, approximate the logarithm with a sum of powers of `s`.
    // Clamp this calculation's input to keep it finite even for components
    // whose final result comes from the direct formula.
    let near = clamp(x, vec3f(-0.5), vec3f(1.25));
    let denominator = 2.0 + near;
    let s = near / denominator;
    let z = s * s;

    // `tail` collects the higher powers that refine the approximation.
    let tail_poly = 2.0 / 3.0
        + z
        * (2.0 / 5.0
            + z
            * (2.0 / 7.0
                + z * (2.0 / 9.0 + z * (2.0 / 11.0 + z * (2.0 / 13.0 + z * (2.0 / 15.0))))));
    let tail = z * tail_poly;

    // Apply the approximation as a correction to `near`, preserving accuracy
    // when the correction is much smaller than the input.
    let correction_factor = near - tail;
    let correction = s * correction_factor;
    let series = near - correction;

    // Use `log(1 + x)` where it is accurate enough, and `log(x)` for very
    // large inputs. Cap the addition's input to prevent overflow even when
    // its result is not selected.
    let capped = min(x, vec3f(log1p_large));
    let one_plus_x = 1.0 + capped;
    let log_argument = select(one_plus_x, x, x > vec3f(log1p_large));
    let direct = log(log_argument);
    let general = select(series, direct, (x < vec3f(-0.5)) | (x > vec3f(1.25)));

    // Return tiny inputs unchanged to preserve accuracy near zero.
    return select(general, x, abs(x) <= vec3f(stable_tiny));
}

/// Returns the natural logarithm (base `e`) of `1 + x`.
///
/// Works on each component separately.
///
/// Preserves accuracy near zero, where adding `x` to `1` can round away most or
/// all of `x`, making a direct call to `log(1.0 + x)` inaccurate.
///
/// Requires `x > -1`.
///
/// For normal `x`, the relative error is at most 2^-20, about 8 [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) (steps
/// between nearby representable values), when the implementation evaluates the
/// operations in the order written in the source. The result is exactly zero for zero
/// input. WGSL may flush subnormals, values below the normal `f32` range, to zero.
/// For subnormal `x`, the result is either within the same error bound or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family log1p
/// @variant type=vec4f
@must_use public fn log1p_vec4f(x: vec4f) -> vec4f {
    // Near zero, approximate the logarithm with a sum of powers of `s`.
    // Clamp this calculation's input to keep it finite even for components
    // whose final result comes from the direct formula.
    let near = clamp(x, vec4f(-0.5), vec4f(1.25));
    let denominator = 2.0 + near;
    let s = near / denominator;
    let z = s * s;

    // `tail` collects the higher powers that refine the approximation.
    let tail_poly = 2.0 / 3.0
        + z
        * (2.0 / 5.0
            + z
            * (2.0 / 7.0
                + z * (2.0 / 9.0 + z * (2.0 / 11.0 + z * (2.0 / 13.0 + z * (2.0 / 15.0))))));
    let tail = z * tail_poly;

    // Apply the approximation as a correction to `near`, preserving accuracy
    // when the correction is much smaller than the input.
    let correction_factor = near - tail;
    let correction = s * correction_factor;
    let series = near - correction;

    // Use `log(1 + x)` where it is accurate enough, and `log(x)` for very
    // large inputs. Cap the addition's input to prevent overflow even when
    // its result is not selected.
    let capped = min(x, vec4f(log1p_large));
    let one_plus_x = 1.0 + capped;
    let log_argument = select(one_plus_x, x, x > vec4f(log1p_large));
    let direct = log(log_argument);
    let general = select(series, direct, (x < vec4f(-0.5)) | (x > vec4f(1.25)));

    // Return tiny inputs unchanged to preserve accuracy near zero.
    return select(general, x, abs(x) <= vec4f(stable_tiny));
}

/// Returns `exp(x) - 1`, where `exp(x)` means `e` raised to the power `x`.
///
/// Preserves accuracy near zero, where `exp(x)` is close to `1` and subtracting
/// `1` can leave a result dominated by rounding error.
///
/// Requires finite `x` with `x <= 88` to keep `exp(x)` within the finite `f32`
/// range.
///
/// For normal `x` with `|x| <= 0.5`, the relative error is at most 2^-20, about
/// 8 ULP (steps between nearby representable values). For `|x| > 0.5`, the result
/// uses WGSL's `exp(x)` minus one. Its absolute error is at most `3 + 2 * |x|` ULP
/// of `exp(x)` plus one ULP of the result. Both bounds hold when the implementation
/// evaluates the operations in the order written in the source. Zero input returns
/// exactly zero.
/// WGSL may flush subnormals, values below the normal `f32` range, to zero.
/// For subnormal `x`, the result is either within the relative error bound or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family expm1
/// @variant type=f32
@must_use public fn expm1_f32(x: f32) -> f32 {
    // Near zero, approximate the result with a sum of powers of the input.
    // Clamp this calculation's input to keep it finite even for components
    // whose final result comes from the direct formula.
    let near = clamp(x, f32(-0.5), f32(0.5));

    // Add the higher-power terms as a correction to `near`, preserving
    // accuracy when the correction is much smaller than the input.
    let tail_poly = 1.0 / 2.0
        + near
        * (1.0 / 6.0
            + near
            * (1.0 / 24.0
                + near
                * (1.0 / 120.0
                    + near
                    * (1.0 / 720.0
                        + near
                        * (1.0 / 5040.0 + near * (1.0 / 40320.0 + near * (1.0 / 362880.0)))))));
    let square = near * near;
    let tail = square * tail_poly;
    let series = near + tail;

    // Away from zero, the direct formula retains enough accuracy.
    let exponential = exp(x);
    let direct = exponential - 1.0;
    let general = select(series, direct, abs(x) > f32(0.5));

    // Return tiny inputs unchanged to preserve accuracy near zero.
    return select(general, x, abs(x) <= f32(stable_tiny));
}

/// Returns `exp(x) - 1`, where `exp(x)` means `e` raised to the power `x`.
///
/// Works on each component separately.
///
/// Preserves accuracy near zero, where `exp(x)` is close to `1` and subtracting
/// `1` can leave a result dominated by rounding error.
///
/// Requires finite `x` with `x <= 88` to keep `exp(x)` within the finite `f32`
/// range.
///
/// For normal `x` with `|x| <= 0.5`, the relative error is at most 2^-20, about
/// 8 ULP (steps between nearby representable values). For `|x| > 0.5`, the result
/// uses WGSL's `exp(x)` minus one. Its absolute error is at most `3 + 2 * |x|` ULP
/// of `exp(x)` plus one ULP of the result. Both bounds hold when the implementation
/// evaluates the operations in the order written in the source. Zero input returns
/// exactly zero.
/// WGSL may flush subnormals, values below the normal `f32` range, to zero.
/// For subnormal `x`, the result is either within the relative error bound or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family expm1
/// @variant type=vec2f
@must_use public fn expm1_vec2f(x: vec2f) -> vec2f {
    // Near zero, approximate the result with a sum of powers of the input.
    // Clamp this calculation's input to keep it finite even for components
    // whose final result comes from the direct formula.
    let near = clamp(x, vec2f(-0.5), vec2f(0.5));

    // Add the higher-power terms as a correction to `near`, preserving
    // accuracy when the correction is much smaller than the input.
    let tail_poly = 1.0 / 2.0
        + near
        * (1.0 / 6.0
            + near
            * (1.0 / 24.0
                + near
                * (1.0 / 120.0
                    + near
                    * (1.0 / 720.0
                        + near
                        * (1.0 / 5040.0 + near * (1.0 / 40320.0 + near * (1.0 / 362880.0)))))));
    let square = near * near;
    let tail = square * tail_poly;
    let series = near + tail;

    // Away from zero, the direct formula retains enough accuracy.
    let exponential = exp(x);
    let direct = exponential - 1.0;
    let general = select(series, direct, abs(x) > vec2f(0.5));

    // Return tiny inputs unchanged to preserve accuracy near zero.
    return select(general, x, abs(x) <= vec2f(stable_tiny));
}

/// Returns `exp(x) - 1`, where `exp(x)` means `e` raised to the power `x`.
///
/// Works on each component separately.
///
/// Preserves accuracy near zero, where `exp(x)` is close to `1` and subtracting
/// `1` can leave a result dominated by rounding error.
///
/// Requires finite `x` with `x <= 88` to keep `exp(x)` within the finite `f32`
/// range.
///
/// For normal `x` with `|x| <= 0.5`, the relative error is at most 2^-20, about
/// 8 ULP (steps between nearby representable values). For `|x| > 0.5`, the result
/// uses WGSL's `exp(x)` minus one. Its absolute error is at most `3 + 2 * |x|` ULP
/// of `exp(x)` plus one ULP of the result. Both bounds hold when the implementation
/// evaluates the operations in the order written in the source. Zero input returns
/// exactly zero.
/// WGSL may flush subnormals, values below the normal `f32` range, to zero.
/// For subnormal `x`, the result is either within the relative error bound or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family expm1
/// @variant type=vec3f
@must_use public fn expm1_vec3f(x: vec3f) -> vec3f {
    // Near zero, approximate the result with a sum of powers of the input.
    // Clamp this calculation's input to keep it finite even for components
    // whose final result comes from the direct formula.
    let near = clamp(x, vec3f(-0.5), vec3f(0.5));

    // Add the higher-power terms as a correction to `near`, preserving
    // accuracy when the correction is much smaller than the input.
    let tail_poly = 1.0 / 2.0
        + near
        * (1.0 / 6.0
            + near
            * (1.0 / 24.0
                + near
                * (1.0 / 120.0
                    + near
                    * (1.0 / 720.0
                        + near
                        * (1.0 / 5040.0 + near * (1.0 / 40320.0 + near * (1.0 / 362880.0)))))));
    let square = near * near;
    let tail = square * tail_poly;
    let series = near + tail;

    // Away from zero, the direct formula retains enough accuracy.
    let exponential = exp(x);
    let direct = exponential - 1.0;
    let general = select(series, direct, abs(x) > vec3f(0.5));

    // Return tiny inputs unchanged to preserve accuracy near zero.
    return select(general, x, abs(x) <= vec3f(stable_tiny));
}

/// Returns `exp(x) - 1`, where `exp(x)` means `e` raised to the power `x`.
///
/// Works on each component separately.
///
/// Preserves accuracy near zero, where `exp(x)` is close to `1` and subtracting
/// `1` can leave a result dominated by rounding error.
///
/// Requires finite `x` with `x <= 88` to keep `exp(x)` within the finite `f32`
/// range.
///
/// For normal `x` with `|x| <= 0.5`, the relative error is at most 2^-20, about
/// 8 ULP (steps between nearby representable values). For `|x| > 0.5`, the result
/// uses WGSL's `exp(x)` minus one. Its absolute error is at most `3 + 2 * |x|` ULP
/// of `exp(x)` plus one ULP of the result. Both bounds hold when the implementation
/// evaluates the operations in the order written in the source. Zero input returns
/// exactly zero.
/// WGSL may flush subnormals, values below the normal `f32` range, to zero.
/// For subnormal `x`, the result is either within the relative error bound or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family expm1
/// @variant type=vec4f
@must_use public fn expm1_vec4f(x: vec4f) -> vec4f {
    // Near zero, approximate the result with a sum of powers of the input.
    // Clamp this calculation's input to keep it finite even for components
    // whose final result comes from the direct formula.
    let near = clamp(x, vec4f(-0.5), vec4f(0.5));

    // Add the higher-power terms as a correction to `near`, preserving
    // accuracy when the correction is much smaller than the input.
    let tail_poly = 1.0 / 2.0
        + near
        * (1.0 / 6.0
            + near
            * (1.0 / 24.0
                + near
                * (1.0 / 120.0
                    + near
                    * (1.0 / 720.0
                        + near
                        * (1.0 / 5040.0 + near * (1.0 / 40320.0 + near * (1.0 / 362880.0)))))));
    let square = near * near;
    let tail = square * tail_poly;
    let series = near + tail;

    // Away from zero, the direct formula retains enough accuracy.
    let exponential = exp(x);
    let direct = exponential - 1.0;
    let general = select(series, direct, abs(x) > vec4f(0.5));

    // Return tiny inputs unchanged to preserve accuracy near zero.
    return select(general, x, abs(x) <= vec4f(stable_tiny));
}

/// Returns the logistic sigmoid `1 / (1 + exp(-x))`, which rises smoothly
/// from `0` toward `1` and passes through `0.5` at zero.
///
/// Large inputs of either sign are safe: unlike the direct formula, no
/// intermediate value overflows. For a curve with steepness `k` and midpoint
/// `m`, pass `k * (x - m)`.
///
/// The result is never less than `0`. Accuracy, when the implementation
/// evaluates the operations in the order written in the source:
///
/// - For `x >= 0`, the absolute error is at most 2^-20 (about one millionth).
/// - For `-87 <= x < 0`, the relative error is at most
///   `(12 + 2 * |x|) * 2^-23`.
/// - For `x < -87`, the result is between `0` and 2^-125 (about 2.4e-38), as
///   is the true result. It may be a normal value, a subnormal value or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bounds above are not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family sigmoid
/// @variant type=f32
@must_use public fn sigmoid_f32(x: f32) -> f32 {
    // `decay` is `exp(-min(|x|, 87))`: positive, normal and at most about 1.
    // `exp` never sees a positive argument, so no intermediate overflows.
    let decay = exp(-min(abs(x), f32(sigmoid_exp_cap)));
    let denominator = 1.0 + decay;

    // `1 / (1 + exp(-x))` for `x >= 0`, and the equal form
    // `exp(x) / (1 + exp(x))` for `x < 0`.
    let numerator = select(decay, 1.0, x >= 0.0);
    return numerator / denominator;
}

/// Returns the logistic sigmoid `1 / (1 + exp(-x))`, which rises smoothly
/// from `0` toward `1` and passes through `0.5` at zero.
///
/// Works on each component separately.
///
/// Large inputs of either sign are safe: unlike the direct formula, no
/// intermediate value overflows. For a curve with steepness `k` and midpoint
/// `m`, pass `k * (x - m)`.
///
/// The result is never less than `0`. Accuracy, when the implementation
/// evaluates the operations in the order written in the source:
///
/// - For `x >= 0`, the absolute error is at most 2^-20 (about one millionth).
/// - For `-87 <= x < 0`, the relative error is at most
///   `(12 + 2 * |x|) * 2^-23`.
/// - For `x < -87`, the result is between `0` and 2^-125 (about 2.4e-38), as
///   is the true result. It may be a normal value, a subnormal value or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bounds above are not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family sigmoid
/// @variant type=vec2f
@must_use public fn sigmoid_vec2f(x: vec2f) -> vec2f {
    // `decay` is `exp(-min(|x|, 87))`: positive, normal and at most about 1.
    // `exp` never sees a positive argument, so no intermediate overflows.
    let decay = exp(-min(abs(x), vec2f(sigmoid_exp_cap)));
    let denominator = 1.0 + decay;

    // `1 / (1 + exp(-x))` for `x >= 0`, and the equal form
    // `exp(x) / (1 + exp(x))` for `x < 0`.
    let numerator = select(decay, vec2f(1.0), x >= vec2f(0.0));
    return numerator / denominator;
}

/// Returns the logistic sigmoid `1 / (1 + exp(-x))`, which rises smoothly
/// from `0` toward `1` and passes through `0.5` at zero.
///
/// Works on each component separately.
///
/// Large inputs of either sign are safe: unlike the direct formula, no
/// intermediate value overflows. For a curve with steepness `k` and midpoint
/// `m`, pass `k * (x - m)`.
///
/// The result is never less than `0`. Accuracy, when the implementation
/// evaluates the operations in the order written in the source:
///
/// - For `x >= 0`, the absolute error is at most 2^-20 (about one millionth).
/// - For `-87 <= x < 0`, the relative error is at most
///   `(12 + 2 * |x|) * 2^-23`.
/// - For `x < -87`, the result is between `0` and 2^-125 (about 2.4e-38), as
///   is the true result. It may be a normal value, a subnormal value or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bounds above are not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family sigmoid
/// @variant type=vec3f
@must_use public fn sigmoid_vec3f(x: vec3f) -> vec3f {
    // `decay` is `exp(-min(|x|, 87))`: positive, normal and at most about 1.
    // `exp` never sees a positive argument, so no intermediate overflows.
    let decay = exp(-min(abs(x), vec3f(sigmoid_exp_cap)));
    let denominator = 1.0 + decay;

    // `1 / (1 + exp(-x))` for `x >= 0`, and the equal form
    // `exp(x) / (1 + exp(x))` for `x < 0`.
    let numerator = select(decay, vec3f(1.0), x >= vec3f(0.0));
    return numerator / denominator;
}

/// Returns the logistic sigmoid `1 / (1 + exp(-x))`, which rises smoothly
/// from `0` toward `1` and passes through `0.5` at zero.
///
/// Works on each component separately.
///
/// Large inputs of either sign are safe: unlike the direct formula, no
/// intermediate value overflows. For a curve with steepness `k` and midpoint
/// `m`, pass `k * (x - m)`.
///
/// The result is never less than `0`. Accuracy, when the implementation
/// evaluates the operations in the order written in the source:
///
/// - For `x >= 0`, the absolute error is at most 2^-20 (about one millionth).
/// - For `-87 <= x < 0`, the relative error is at most
///   `(12 + 2 * |x|) * 2^-23`.
/// - For `x < -87`, the result is between `0` and 2^-125 (about 2.4e-38), as
///   is the true result. It may be a normal value, a subnormal value or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bounds above are not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family sigmoid
/// @variant type=vec4f
@must_use public fn sigmoid_vec4f(x: vec4f) -> vec4f {
    // `decay` is `exp(-min(|x|, 87))`: positive, normal and at most about 1.
    // `exp` never sees a positive argument, so no intermediate overflows.
    let decay = exp(-min(abs(x), vec4f(sigmoid_exp_cap)));
    let denominator = 1.0 + decay;

    // `1 / (1 + exp(-x))` for `x >= 0`, and the equal form
    // `exp(x) / (1 + exp(x))` for `x < 0`.
    let numerator = select(decay, vec4f(1.0), x >= vec4f(0.0));
    return numerator / denominator;
}

/// Returns the slope of `sigmoid` at `x`, equal to
/// `sigmoid(x) * (1 - sigmoid(x))`. It peaks at `0.25` when `x` is zero and
/// falls toward `0` on both sides.
///
/// Pass the same `x` you pass to `sigmoid`, not its result. For steepness `k`
/// and midpoint `m`, the slope of `sigmoid(k * (x - m))` with respect to `x`
/// is `k * sigmoid_derivative(k * (x - m))`.
///
/// Large inputs of either sign are safe: no intermediate value overflows.
///
/// The result is never less than `0`. Accuracy, when the implementation
/// evaluates the operations in the order written in the source:
///
/// - For `|x| <= 87`, the relative error is at most `(16 + 2 * |x|) * 2^-23`.
/// - For `|x| > 87`, the result is between `0` and 2^-125 (about 2.4e-38), as
///   is the true result. It may be a normal value, a subnormal value or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family sigmoid_derivative
/// @variant type=f32
@must_use public fn sigmoid_derivative_f32(x: f32) -> f32 {
    // With `decay = exp(-|x|)`, the slope is `decay / (1 + decay)^2` for
    // either sign of `x`. This keeps relative accuracy in both tails. The
    // argument is capped as in `sigmoid`.
    let decay = exp(-min(abs(x), f32(sigmoid_exp_cap)));
    let denominator = 1.0 + decay;
    return decay / (denominator * denominator);
}

/// Returns the slope of `sigmoid` at `x`, equal to
/// `sigmoid(x) * (1 - sigmoid(x))`. It peaks at `0.25` when `x` is zero and
/// falls toward `0` on both sides.
///
/// Works on each component separately.
///
/// Pass the same `x` you pass to `sigmoid`, not its result. For steepness `k`
/// and midpoint `m`, the slope of `sigmoid(k * (x - m))` with respect to `x`
/// is `k * sigmoid_derivative(k * (x - m))`.
///
/// Large inputs of either sign are safe: no intermediate value overflows.
///
/// The result is never less than `0`. Accuracy, when the implementation
/// evaluates the operations in the order written in the source:
///
/// - For `|x| <= 87`, the relative error is at most `(16 + 2 * |x|) * 2^-23`.
/// - For `|x| > 87`, the result is between `0` and 2^-125 (about 2.4e-38), as
///   is the true result. It may be a normal value, a subnormal value or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family sigmoid_derivative
/// @variant type=vec2f
@must_use public fn sigmoid_derivative_vec2f(x: vec2f) -> vec2f {
    // With `decay = exp(-|x|)`, the slope is `decay / (1 + decay)^2` for
    // either sign of `x`. This keeps relative accuracy in both tails. The
    // argument is capped as in `sigmoid`.
    let decay = exp(-min(abs(x), vec2f(sigmoid_exp_cap)));
    let denominator = 1.0 + decay;
    return decay / (denominator * denominator);
}

/// Returns the slope of `sigmoid` at `x`, equal to
/// `sigmoid(x) * (1 - sigmoid(x))`. It peaks at `0.25` when `x` is zero and
/// falls toward `0` on both sides.
///
/// Works on each component separately.
///
/// Pass the same `x` you pass to `sigmoid`, not its result. For steepness `k`
/// and midpoint `m`, the slope of `sigmoid(k * (x - m))` with respect to `x`
/// is `k * sigmoid_derivative(k * (x - m))`.
///
/// Large inputs of either sign are safe: no intermediate value overflows.
///
/// The result is never less than `0`. Accuracy, when the implementation
/// evaluates the operations in the order written in the source:
///
/// - For `|x| <= 87`, the relative error is at most `(16 + 2 * |x|) * 2^-23`.
/// - For `|x| > 87`, the result is between `0` and 2^-125 (about 2.4e-38), as
///   is the true result. It may be a normal value, a subnormal value or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family sigmoid_derivative
/// @variant type=vec3f
@must_use public fn sigmoid_derivative_vec3f(x: vec3f) -> vec3f {
    // With `decay = exp(-|x|)`, the slope is `decay / (1 + decay)^2` for
    // either sign of `x`. This keeps relative accuracy in both tails. The
    // argument is capped as in `sigmoid`.
    let decay = exp(-min(abs(x), vec3f(sigmoid_exp_cap)));
    let denominator = 1.0 + decay;
    return decay / (denominator * denominator);
}

/// Returns the slope of `sigmoid` at `x`, equal to
/// `sigmoid(x) * (1 - sigmoid(x))`. It peaks at `0.25` when `x` is zero and
/// falls toward `0` on both sides.
///
/// Works on each component separately.
///
/// Pass the same `x` you pass to `sigmoid`, not its result. For steepness `k`
/// and midpoint `m`, the slope of `sigmoid(k * (x - m))` with respect to `x`
/// is `k * sigmoid_derivative(k * (x - m))`.
///
/// Large inputs of either sign are safe: no intermediate value overflows.
///
/// The result is never less than `0`. Accuracy, when the implementation
/// evaluates the operations in the order written in the source:
///
/// - For `|x| <= 87`, the relative error is at most `(16 + 2 * |x|) * 2^-23`.
/// - For `|x| > 87`, the result is between `0` and 2^-125 (about 2.4e-38), as
///   is the true result. It may be a normal value, a subnormal value or zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, allowing the compiler to reorder this function's arithmetic or combine
/// it with arithmetic in the code that calls it. This function's tests pass on
/// that backend, but the error bound above is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family sigmoid_derivative
/// @variant type=vec4f
@must_use public fn sigmoid_derivative_vec4f(x: vec4f) -> vec4f {
    // With `decay = exp(-|x|)`, the slope is `decay / (1 + decay)^2` for
    // either sign of `x`. This keeps relative accuracy in both tails. The
    // argument is capped as in `sigmoid`.
    let decay = exp(-min(abs(x), vec4f(sigmoid_exp_cap)));
    let denominator = 1.0 + decay;
    return decay / (denominator * denominator);
}
