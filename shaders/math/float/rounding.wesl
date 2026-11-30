// Generated from src/shaders/math/float/rounding.wesl.j2. Do not edit.
//! Round values to integers or to evenly spaced steps, such as a grid spacing.
//!
//! `round_half_away` rounds to the nearest integer, with halfway values rounded
//! away from zero. `floor_to_multiple` rounds down to a multiple of `step`,
//! `ceil_to_multiple` rounds up, and `round_to_multiple` chooses the nearest
//! multiple, with halfway values rounded away from zero. Vector variants apply
//! the operation to each component, using the corresponding component of `step`.
//!
//! A multiple means the `f32` product `k * step` for an integer `k`. This is the
//! true multiple when the product is exactly representable. Otherwise, rounding
//! during multiplication affects which values count as multiples. For example, the
//! stored value of `0.9` is slightly below the product `9 * 0.1`, so rounding it
//! down to a multiple of `0.1` gives `0.8`. The function contracts give the input
//! limits within which the results are exact.

/// Returns the nearest integer to `value`, component by component. Exact
/// halfway values round away from zero: `2.5` becomes `3`, and `-2.5` becomes
/// `-3`. WGSL's `round` instead chooses the even integer at a tie.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite input. NaN and infinity are outside the supported input
/// domain.
///
/// The result is exact for every finite input. Values with magnitude at least
/// 2^23 (`8388608`) are already integers and are returned unchanged. A zero
/// result may have either sign.
///
/// @family round_half_away
/// @variant type=f32
@must_use public fn round_half_away_f32(value: f32) -> f32 {
    // Remove the fractional part, then add a step away from zero if that
    // fraction has magnitude at least one half. The subtraction is exact.
    let whole = trunc(value);
    return whole + trunc(2.0 * (value - whole));
}

/// Returns the nearest integer to `value`, component by component. Exact
/// halfway values round away from zero: `2.5` becomes `3`, and `-2.5` becomes
/// `-3`. WGSL's `round` instead chooses the even integer at a tie.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite input. NaN and infinity are outside the supported input
/// domain.
///
/// The result is exact for every finite input. Values with magnitude at least
/// 2^23 (`8388608`) are already integers and are returned unchanged. A zero
/// result may have either sign.
///
/// @family round_half_away
/// @variant type=vec2f
@must_use public fn round_half_away_vec2f(value: vec2f) -> vec2f {
    // Remove the fractional part, then add a step away from zero if that
    // fraction has magnitude at least one half. The subtraction is exact.
    let whole = trunc(value);
    return whole + trunc(2.0 * (value - whole));
}

/// Returns the nearest integer to `value`, component by component. Exact
/// halfway values round away from zero: `2.5` becomes `3`, and `-2.5` becomes
/// `-3`. WGSL's `round` instead chooses the even integer at a tie.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite input. NaN and infinity are outside the supported input
/// domain.
///
/// The result is exact for every finite input. Values with magnitude at least
/// 2^23 (`8388608`) are already integers and are returned unchanged. A zero
/// result may have either sign.
///
/// @family round_half_away
/// @variant type=vec3f
@must_use public fn round_half_away_vec3f(value: vec3f) -> vec3f {
    // Remove the fractional part, then add a step away from zero if that
    // fraction has magnitude at least one half. The subtraction is exact.
    let whole = trunc(value);
    return whole + trunc(2.0 * (value - whole));
}

/// Returns the nearest integer to `value`, component by component. Exact
/// halfway values round away from zero: `2.5` becomes `3`, and `-2.5` becomes
/// `-3`. WGSL's `round` instead chooses the even integer at a tie.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite input. NaN and infinity are outside the supported input
/// domain.
///
/// The result is exact for every finite input. Values with magnitude at least
/// 2^23 (`8388608`) are already integers and are returned unchanged. A zero
/// result may have either sign.
///
/// @family round_half_away
/// @variant type=vec4f
@must_use public fn round_half_away_vec4f(value: vec4f) -> vec4f {
    // Remove the fractional part, then add a step away from zero if that
    // fraction has magnitude at least one half. The subtraction is exact.
    let whole = trunc(value);
    return whole + trunc(2.0 * (value - whole));
}

/// Rounds `value` down to the greatest multiple of `step` at or below it,
/// component by component. The result never exceeds `value`. A value that is
/// already a multiple is returned unchanged.
///
/// A multiple means the `f32` product `k * step` for an integer `k`. It is the
/// true multiple when that product is exactly representable.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126,
/// inclusive, in every component. `|value|` must be at most 2^21 (`2097152`)
/// times `step`, and `|value| + 3 * step` must be finite. NaN and infinity are
/// outside the supported input domain.
///
/// Results are exact within this domain. Beyond 2^21 steps from zero, the result
/// is unspecified. A subnormal `value` (a nonzero value smaller in magnitude than the
/// smallest normal positive number) may be treated as zero. A zero result may
/// have either sign.
///
/// @family floor_to_multiple
/// @variant type=f32
@must_use public fn floor_to_multiple_f32(value: f32, step: f32) -> f32 {
    // Division and product rounding can put the estimated index one step too
    // high or too low. Compare nearby products with `value` to correct it.
    let quotient = floor(value / step);
    let at = quotient * step;
    let below = (quotient - 1.0) * step;
    let above = (quotient + 1.0) * step;
    let too_high = at > value;
    let too_low = above <= value;

    // Choose the greatest multiple at or below `value`.
    let lower = select(select(at, above, too_low), below, too_high);

    return lower;
}

/// Rounds `value` down to the greatest multiple of `step` at or below it,
/// component by component. The result never exceeds `value`. A value that is
/// already a multiple is returned unchanged.
///
/// A multiple means the `f32` product `k * step` for an integer `k`. It is the
/// true multiple when that product is exactly representable.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126,
/// inclusive, in every component. `|value|` must be at most 2^21 (`2097152`)
/// times `step`, and `|value| + 3 * step` must be finite. NaN and infinity are
/// outside the supported input domain.
///
/// Results are exact within this domain. Beyond 2^21 steps from zero, the result
/// is unspecified. A subnormal `value` (a nonzero value smaller in magnitude than the
/// smallest normal positive number) may be treated as zero. A zero result may
/// have either sign.
///
/// @family floor_to_multiple
/// @variant type=vec2f
@must_use public fn floor_to_multiple_vec2f(value: vec2f, step: vec2f) -> vec2f {
    // Division and product rounding can put the estimated index one step too
    // high or too low. Compare nearby products with `value` to correct it.
    let quotient = floor(value / step);
    let at = quotient * step;
    let below = (quotient - 1.0) * step;
    let above = (quotient + 1.0) * step;
    let too_high = at > value;
    let too_low = above <= value;

    // Choose the greatest multiple at or below `value`.
    let lower = select(select(at, above, too_low), below, too_high);

    return lower;
}

/// Rounds `value` down to the greatest multiple of `step` at or below it,
/// component by component. The result never exceeds `value`. A value that is
/// already a multiple is returned unchanged.
///
/// A multiple means the `f32` product `k * step` for an integer `k`. It is the
/// true multiple when that product is exactly representable.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126,
/// inclusive, in every component. `|value|` must be at most 2^21 (`2097152`)
/// times `step`, and `|value| + 3 * step` must be finite. NaN and infinity are
/// outside the supported input domain.
///
/// Results are exact within this domain. Beyond 2^21 steps from zero, the result
/// is unspecified. A subnormal `value` (a nonzero value smaller in magnitude than the
/// smallest normal positive number) may be treated as zero. A zero result may
/// have either sign.
///
/// @family floor_to_multiple
/// @variant type=vec3f
@must_use public fn floor_to_multiple_vec3f(value: vec3f, step: vec3f) -> vec3f {
    // Division and product rounding can put the estimated index one step too
    // high or too low. Compare nearby products with `value` to correct it.
    let quotient = floor(value / step);
    let at = quotient * step;
    let below = (quotient - 1.0) * step;
    let above = (quotient + 1.0) * step;
    let too_high = at > value;
    let too_low = above <= value;

    // Choose the greatest multiple at or below `value`.
    let lower = select(select(at, above, too_low), below, too_high);

    return lower;
}

/// Rounds `value` down to the greatest multiple of `step` at or below it,
/// component by component. The result never exceeds `value`. A value that is
/// already a multiple is returned unchanged.
///
/// A multiple means the `f32` product `k * step` for an integer `k`. It is the
/// true multiple when that product is exactly representable.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126,
/// inclusive, in every component. `|value|` must be at most 2^21 (`2097152`)
/// times `step`, and `|value| + 3 * step` must be finite. NaN and infinity are
/// outside the supported input domain.
///
/// Results are exact within this domain. Beyond 2^21 steps from zero, the result
/// is unspecified. A subnormal `value` (a nonzero value smaller in magnitude than the
/// smallest normal positive number) may be treated as zero. A zero result may
/// have either sign.
///
/// @family floor_to_multiple
/// @variant type=vec4f
@must_use public fn floor_to_multiple_vec4f(value: vec4f, step: vec4f) -> vec4f {
    // Division and product rounding can put the estimated index one step too
    // high or too low. Compare nearby products with `value` to correct it.
    let quotient = floor(value / step);
    let at = quotient * step;
    let below = (quotient - 1.0) * step;
    let above = (quotient + 1.0) * step;
    let too_high = at > value;
    let too_low = above <= value;

    // Choose the greatest multiple at or below `value`.
    let lower = select(select(at, above, too_low), below, too_high);

    return lower;
}

/// Rounds `value` up to the least multiple of `step` at or above it,
/// component by component. The result is never less than `value`. A value that
/// is already a multiple is returned unchanged.
///
/// A multiple means the `f32` product `k * step` for an integer `k`. It is the
/// true multiple when that product is exactly representable.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126,
/// inclusive, in every component. `|value|` must be at most 2^21 (`2097152`)
/// times `step`, and `|value| + 3 * step` must be finite. NaN and infinity are
/// outside the supported input domain.
///
/// Results are exact within this domain. Beyond 2^21 steps from zero, the result
/// is unspecified. A subnormal `value` (a nonzero value smaller in magnitude than the
/// smallest normal positive number) may be treated as zero. A zero result may
/// have either sign.
///
/// @family ceil_to_multiple
/// @variant type=f32
@must_use public fn ceil_to_multiple_f32(value: f32, step: f32) -> f32 {
    // Division and product rounding can put the estimated index one step too
    // high or too low. Compare nearby products with `value` to correct it.
    let quotient = floor(value / step);
    let at = quotient * step;
    let below = (quotient - 1.0) * step;
    let above = (quotient + 1.0) * step;
    let too_high = at > value;
    let too_low = above <= value;

    // Choose the greatest multiple at or below `value`.
    let lower = select(select(at, above, too_low), below, too_high);

    // Choose the next multiple above `value`.
    let above_twice = (quotient + 2.0) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    return select(upper, lower, lower == value);
}

/// Rounds `value` up to the least multiple of `step` at or above it,
/// component by component. The result is never less than `value`. A value that
/// is already a multiple is returned unchanged.
///
/// A multiple means the `f32` product `k * step` for an integer `k`. It is the
/// true multiple when that product is exactly representable.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126,
/// inclusive, in every component. `|value|` must be at most 2^21 (`2097152`)
/// times `step`, and `|value| + 3 * step` must be finite. NaN and infinity are
/// outside the supported input domain.
///
/// Results are exact within this domain. Beyond 2^21 steps from zero, the result
/// is unspecified. A subnormal `value` (a nonzero value smaller in magnitude than the
/// smallest normal positive number) may be treated as zero. A zero result may
/// have either sign.
///
/// @family ceil_to_multiple
/// @variant type=vec2f
@must_use public fn ceil_to_multiple_vec2f(value: vec2f, step: vec2f) -> vec2f {
    // Division and product rounding can put the estimated index one step too
    // high or too low. Compare nearby products with `value` to correct it.
    let quotient = floor(value / step);
    let at = quotient * step;
    let below = (quotient - 1.0) * step;
    let above = (quotient + 1.0) * step;
    let too_high = at > value;
    let too_low = above <= value;

    // Choose the greatest multiple at or below `value`.
    let lower = select(select(at, above, too_low), below, too_high);

    // Choose the next multiple above `value`.
    let above_twice = (quotient + 2.0) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    return select(upper, lower, lower == value);
}

/// Rounds `value` up to the least multiple of `step` at or above it,
/// component by component. The result is never less than `value`. A value that
/// is already a multiple is returned unchanged.
///
/// A multiple means the `f32` product `k * step` for an integer `k`. It is the
/// true multiple when that product is exactly representable.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126,
/// inclusive, in every component. `|value|` must be at most 2^21 (`2097152`)
/// times `step`, and `|value| + 3 * step` must be finite. NaN and infinity are
/// outside the supported input domain.
///
/// Results are exact within this domain. Beyond 2^21 steps from zero, the result
/// is unspecified. A subnormal `value` (a nonzero value smaller in magnitude than the
/// smallest normal positive number) may be treated as zero. A zero result may
/// have either sign.
///
/// @family ceil_to_multiple
/// @variant type=vec3f
@must_use public fn ceil_to_multiple_vec3f(value: vec3f, step: vec3f) -> vec3f {
    // Division and product rounding can put the estimated index one step too
    // high or too low. Compare nearby products with `value` to correct it.
    let quotient = floor(value / step);
    let at = quotient * step;
    let below = (quotient - 1.0) * step;
    let above = (quotient + 1.0) * step;
    let too_high = at > value;
    let too_low = above <= value;

    // Choose the greatest multiple at or below `value`.
    let lower = select(select(at, above, too_low), below, too_high);

    // Choose the next multiple above `value`.
    let above_twice = (quotient + 2.0) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    return select(upper, lower, lower == value);
}

/// Rounds `value` up to the least multiple of `step` at or above it,
/// component by component. The result is never less than `value`. A value that
/// is already a multiple is returned unchanged.
///
/// A multiple means the `f32` product `k * step` for an integer `k`. It is the
/// true multiple when that product is exactly representable.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126,
/// inclusive, in every component. `|value|` must be at most 2^21 (`2097152`)
/// times `step`, and `|value| + 3 * step` must be finite. NaN and infinity are
/// outside the supported input domain.
///
/// Results are exact within this domain. Beyond 2^21 steps from zero, the result
/// is unspecified. A subnormal `value` (a nonzero value smaller in magnitude than the
/// smallest normal positive number) may be treated as zero. A zero result may
/// have either sign.
///
/// @family ceil_to_multiple
/// @variant type=vec4f
@must_use public fn ceil_to_multiple_vec4f(value: vec4f, step: vec4f) -> vec4f {
    // Division and product rounding can put the estimated index one step too
    // high or too low. Compare nearby products with `value` to correct it.
    let quotient = floor(value / step);
    let at = quotient * step;
    let below = (quotient - 1.0) * step;
    let above = (quotient + 1.0) * step;
    let too_high = at > value;
    let too_low = above <= value;

    // Choose the greatest multiple at or below `value`.
    let lower = select(select(at, above, too_low), below, too_high);

    // Choose the next multiple above `value`.
    let above_twice = (quotient + 2.0) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    return select(upper, lower, lower == value);
}

/// Returns the nearest multiple of `step` to `value`, component by component.
/// Exact halfway values round away from zero: with `step` equal to `10`, `25`
/// becomes `30`, and `-25` becomes `-30`. A value that is already a multiple is
/// returned unchanged.
///
/// A multiple means the `f32` product `k * step` for an integer `k`. It is the
/// true multiple when that product is exactly representable. A halfway value
/// is exactly the same distance from the two neighbouring products; these
/// products determine the rounding even when `step` is not exactly representable.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-102 to 2^126,
/// inclusive, in every component. `|value|` must be at most 2^21 (`2097152`)
/// times `step`, and `|value| + 3 * step` must be finite. NaN and infinity are
/// outside the supported input domain.
///
/// Results are exact within this domain. Beyond 2^21 steps from zero, the result
/// is unspecified. A subnormal `value` (a nonzero value smaller in magnitude than the
/// smallest normal positive number) may be treated as zero. A zero result may
/// have either sign.
///
/// @family round_to_multiple
/// @variant type=f32
@must_use public fn round_to_multiple_f32(value: f32, step: f32) -> f32 {
    // Division and product rounding can put the estimated index one step too
    // high or too low. Compare nearby products with `value` to correct it.
    let quotient = floor(value / step);
    let at = quotient * step;
    let below = (quotient - 1.0) * step;
    let above = (quotient + 1.0) * step;
    let too_high = at > value;
    let too_low = above <= value;

    // Choose the greatest multiple at or below `value`.
    let lower = select(select(at, above, too_low), below, too_high);

    // Choose the next multiple above `value`.
    let above_twice = (quotient + 2.0) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    // Compare distances to the neighbouring products. When the distances are
    // close enough to tie, both are exact, so exact halfway cases are detected.
    let to_lower = value - lower;
    let to_upper = upper - value;
    let away_from_zero = select(upper, lower, value < 0.0);
    return select(select(away_from_zero, upper, to_upper < to_lower), lower, to_lower < to_upper);
}

/// Returns the nearest multiple of `step` to `value`, component by component.
/// Exact halfway values round away from zero: with `step` equal to `10`, `25`
/// becomes `30`, and `-25` becomes `-30`. A value that is already a multiple is
/// returned unchanged.
///
/// A multiple means the `f32` product `k * step` for an integer `k`. It is the
/// true multiple when that product is exactly representable. A halfway value
/// is exactly the same distance from the two neighbouring products; these
/// products determine the rounding even when `step` is not exactly representable.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-102 to 2^126,
/// inclusive, in every component. `|value|` must be at most 2^21 (`2097152`)
/// times `step`, and `|value| + 3 * step` must be finite. NaN and infinity are
/// outside the supported input domain.
///
/// Results are exact within this domain. Beyond 2^21 steps from zero, the result
/// is unspecified. A subnormal `value` (a nonzero value smaller in magnitude than the
/// smallest normal positive number) may be treated as zero. A zero result may
/// have either sign.
///
/// @family round_to_multiple
/// @variant type=vec2f
@must_use public fn round_to_multiple_vec2f(value: vec2f, step: vec2f) -> vec2f {
    // Division and product rounding can put the estimated index one step too
    // high or too low. Compare nearby products with `value` to correct it.
    let quotient = floor(value / step);
    let at = quotient * step;
    let below = (quotient - 1.0) * step;
    let above = (quotient + 1.0) * step;
    let too_high = at > value;
    let too_low = above <= value;

    // Choose the greatest multiple at or below `value`.
    let lower = select(select(at, above, too_low), below, too_high);

    // Choose the next multiple above `value`.
    let above_twice = (quotient + 2.0) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    // Compare distances to the neighbouring products. When the distances are
    // close enough to tie, both are exact, so exact halfway cases are detected.
    let to_lower = value - lower;
    let to_upper = upper - value;
    let away_from_zero = select(upper, lower, value < vec2f(0.0));
    return select(select(away_from_zero, upper, to_upper < to_lower), lower, to_lower < to_upper);
}

/// Returns the nearest multiple of `step` to `value`, component by component.
/// Exact halfway values round away from zero: with `step` equal to `10`, `25`
/// becomes `30`, and `-25` becomes `-30`. A value that is already a multiple is
/// returned unchanged.
///
/// A multiple means the `f32` product `k * step` for an integer `k`. It is the
/// true multiple when that product is exactly representable. A halfway value
/// is exactly the same distance from the two neighbouring products; these
/// products determine the rounding even when `step` is not exactly representable.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-102 to 2^126,
/// inclusive, in every component. `|value|` must be at most 2^21 (`2097152`)
/// times `step`, and `|value| + 3 * step` must be finite. NaN and infinity are
/// outside the supported input domain.
///
/// Results are exact within this domain. Beyond 2^21 steps from zero, the result
/// is unspecified. A subnormal `value` (a nonzero value smaller in magnitude than the
/// smallest normal positive number) may be treated as zero. A zero result may
/// have either sign.
///
/// @family round_to_multiple
/// @variant type=vec3f
@must_use public fn round_to_multiple_vec3f(value: vec3f, step: vec3f) -> vec3f {
    // Division and product rounding can put the estimated index one step too
    // high or too low. Compare nearby products with `value` to correct it.
    let quotient = floor(value / step);
    let at = quotient * step;
    let below = (quotient - 1.0) * step;
    let above = (quotient + 1.0) * step;
    let too_high = at > value;
    let too_low = above <= value;

    // Choose the greatest multiple at or below `value`.
    let lower = select(select(at, above, too_low), below, too_high);

    // Choose the next multiple above `value`.
    let above_twice = (quotient + 2.0) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    // Compare distances to the neighbouring products. When the distances are
    // close enough to tie, both are exact, so exact halfway cases are detected.
    let to_lower = value - lower;
    let to_upper = upper - value;
    let away_from_zero = select(upper, lower, value < vec3f(0.0));
    return select(select(away_from_zero, upper, to_upper < to_lower), lower, to_lower < to_upper);
}

/// Returns the nearest multiple of `step` to `value`, component by component.
/// Exact halfway values round away from zero: with `step` equal to `10`, `25`
/// becomes `30`, and `-25` becomes `-30`. A value that is already a multiple is
/// returned unchanged.
///
/// A multiple means the `f32` product `k * step` for an integer `k`. It is the
/// true multiple when that product is exactly representable. A halfway value
/// is exactly the same distance from the two neighbouring products; these
/// products determine the rounding even when `step` is not exactly representable.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-102 to 2^126,
/// inclusive, in every component. `|value|` must be at most 2^21 (`2097152`)
/// times `step`, and `|value| + 3 * step` must be finite. NaN and infinity are
/// outside the supported input domain.
///
/// Results are exact within this domain. Beyond 2^21 steps from zero, the result
/// is unspecified. A subnormal `value` (a nonzero value smaller in magnitude than the
/// smallest normal positive number) may be treated as zero. A zero result may
/// have either sign.
///
/// @family round_to_multiple
/// @variant type=vec4f
@must_use public fn round_to_multiple_vec4f(value: vec4f, step: vec4f) -> vec4f {
    // Division and product rounding can put the estimated index one step too
    // high or too low. Compare nearby products with `value` to correct it.
    let quotient = floor(value / step);
    let at = quotient * step;
    let below = (quotient - 1.0) * step;
    let above = (quotient + 1.0) * step;
    let too_high = at > value;
    let too_low = above <= value;

    // Choose the greatest multiple at or below `value`.
    let lower = select(select(at, above, too_low), below, too_high);

    // Choose the next multiple above `value`.
    let above_twice = (quotient + 2.0) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    // Compare distances to the neighbouring products. When the distances are
    // close enough to tie, both are exact, so exact halfway cases are detected.
    let to_lower = value - lower;
    let to_upper = upper - value;
    let away_from_zero = select(upper, lower, value < vec4f(0.0));
    return select(select(away_from_zero, upper, to_upper < to_lower), lower, to_lower < to_upper);
}
