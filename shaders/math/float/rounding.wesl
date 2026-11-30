// Generated from src/shaders/math/float/rounding.wesl.j2. Do not edit.
//! Round values to integers or evenly spaced multiples, such as grid positions.
//!
//! `round_half_away` chooses the nearest integer and rounds halfway values away
//! from zero. For a spacing of `step`, `floor_to_multiple` rounds down,
//! `ceil_to_multiple` rounds up, and `round_to_multiple` chooses the nearest
//! multiple. Vector variants round each component separately, using its
//! corresponding component of `step`.
//!
//! A multiple of `step` means an integer times the stored `f32` value of `step`,
//! calculated as a real number without floating-point rounding. When the
//! multiples on either side of `value` can be stored exactly, the result is
//! exact, and nearest rounding sends halfway values away from zero. This covers
//! power-of-two steps and integer steps whose multiples have magnitude below
//! 2^24. Many multiples of a decimal step such as `0.1` cannot be stored exactly.
//! In those cases, results have a bounded error, and inputs close to a multiple
//! or a halfway point can round to either neighbour. Each function documents
//! these bounds and its supported inputs.

// The smallest positive normal `f32` is 2^-126. Nonzero values with smaller
// magnitudes are called subnormals; the multiple-rounding functions treat them
// as zero.
const min_normal = 1.1754943508222875e-38;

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

// Why the `*_to_multiple` contracts hold for every evaluation WGSL permits.
// Let `m(k)` be the real number `k * step`, before floating-point rounding.
// Let `K` be the integer for which `m(K) <= value < m(K + 1)`: these are the
// two multiples surrounding the input.
//
// First, bound the error in the step count. The domain requires
// `|value / step| <= 2^21`, so the quotient's magnitude is below 2^22.
// Here one ULP (the spacing between neighbouring floating-point values) is at
// most 0.25. WGSL's division error of at most 2.5 ULP is therefore at most
// 0.625. Rounding the quotient down can only give `K - 1`, `K`, or `K + 1`.
// The count and its neighbours are integers with magnitude below 2^22, so
// conversion to `f32` loses no precision; multiplying each by `step` rounds once.
//
// Next, consider exactly representable neighbouring multiples. If `m(K)` and
// `m(K + 1)` can be stored exactly, their products have the same value under
// every permitted evaluation: rounding up, rounding down, or combining the
// multiplication with a following subtraction. Comparisons therefore select
// exactly `m(K)` and `m(K + 1)`. The other products are a whole step away from
// the input, too far away for their rounding errors to change a comparison.
//
// For nearest rounding, Sterbenz's lemma says that subtraction is exact when
// its operands are within a factor of two of each other. Both distances are
// then exact, so the comparison chooses the nearer multiple and detects an
// exact tie. This covers every case except an input less than half a step
// from zero. In that case, the distance to zero is the input's own magnitude
// and is exact. The other distance is more than half a step. Half a step is
// representable, so rounding that distance cannot reduce it to the first.
//
// Finally, consider products that cannot be stored exactly. WGSL permits
// either `f32` adjacent to the real product, giving an error of less than one
// ULP from `m(k)`. One ULP at `m(k)` is at most `2^-23 * |m(k)|`. Every multiple
// that can be returned satisfies `|m(k)| <= |value| + 2 * step`, giving the
// bound `E = 2^-23 * (|value| + 2 * step)`. A product's rounding error can
// change its comparison with the input only within one ULP of that multiple.
//
// In nearest rounding, each computed distance has less than `E` of error from
// the product. The subtraction adds less than one ULP of the distance. The
// distance is at most `step + E`, and `E` is below `step`, so that ULP is below
// `2^-23 * 2 * step`, which is at most `E`. Combining the multiplication with
// the subtraction leaves only this second error. Each distance is therefore
// off by less than `2 * E`, and the difference between the two distances by
// less than `4 * E`. That difference is twice the input's offset
// from the halfway point, so the choice can change only within `2 * E` of
// that point. The contract allows `4 * E` to leave a margin.

/// Rounds `value` down to a multiple of `step`, component by component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126
/// inclusive, in each component. The distance from zero, `|value|`, must be at
/// most 2^21 (`2097152`) times `step`, and `|value| + 3 * step` must be finite.
/// NaN and infinity are outside the supported input domain. Results beyond
/// 2^21 steps from zero are unspecified.
///
/// A `value` with magnitude below 2^-126 (a subnormal value) is treated as zero.
/// A zero result may have either sign.
///
/// If the multiples of `step` on either side of `value` can both be stored
/// exactly in `f32`, returns exactly the greatest multiple at or below
/// `value`. A `value` that is such a multiple is returned unchanged.
///
/// Otherwise, the result is within `E = 2^-23 * (|value| + 2 * step)` of a
/// multiple of `step`. This error allowance grows with the distance from zero
/// and is just over a quarter of `step` at 2^21 steps from zero.
/// The multiple is the greatest one at or below `value`, except that an input
/// within `E` of a multiple may round to that multiple or the one below it.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math enabled,
/// an optimization mode that can change rounding. Division by `step` may become
/// multiplication by its reciprocal (`1 / step`), and arithmetic may be recombined.
/// Near a multiple of `step` or halfway between two multiples, these changes can
/// produce a result one multiple away from the documented result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family floor_to_multiple
/// @variant type=f32
@must_use public fn floor_to_multiple_f32(value: f32, step: f32) -> f32 {
    // Replace subnormal inputs with zero before rounding. This gives the same
    // result whether the implementation preserves subnormals or clears them.
    let input = select(value, 0.0, abs(value) < f32(min_normal));

    // Division can leave the step count slightly too high or too low. After
    // rounding it down, check nearby products to correct a one-step error.
    // WGSL permits 2.5 ULP of division error; the derivation below shows why
    // checking one step in each direction is enough.
    //
    // The step count is the number of steps from zero, stored as an `i32`
    // or integer vector. Each neighbouring count is converted to `f32` before
    // one multiplication by `step`. This prevents the compiler from rewriting
    // the product as `count * step + step`, which rounds twice and can change
    // the result. For supported inputs, all these counts have magnitude below
    // 2^22, so conversion to `f32` loses no precision. Outside that domain,
    // float-to-integer conversion clamps to the integer range and integer
    // arithmetic wraps on overflow; results there are unspecified anyway.
    let count = i32(floor(input / step));
    let at = f32(count) * step;
    let below = f32(count - 1) * step;
    let above = f32(count + 1) * step;
    let too_high = at > input;
    let too_low = above <= input;

    // Select the lower candidate using the computed products.
    let lower = select(select(at, above, too_low), below, too_high);

    return lower;
}

/// Rounds `value` down to a multiple of `step`, component by component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126
/// inclusive, in each component. The distance from zero, `|value|`, must be at
/// most 2^21 (`2097152`) times `step`, and `|value| + 3 * step` must be finite.
/// NaN and infinity are outside the supported input domain. Results beyond
/// 2^21 steps from zero are unspecified.
///
/// A `value` with magnitude below 2^-126 (a subnormal value) is treated as zero.
/// A zero result may have either sign.
///
/// If the multiples of `step` on either side of `value` can both be stored
/// exactly in `f32`, returns exactly the greatest multiple at or below
/// `value`. A `value` that is such a multiple is returned unchanged.
///
/// Otherwise, the result is within `E = 2^-23 * (|value| + 2 * step)` of a
/// multiple of `step`. This error allowance grows with the distance from zero
/// and is just over a quarter of `step` at 2^21 steps from zero.
/// The multiple is the greatest one at or below `value`, except that an input
/// within `E` of a multiple may round to that multiple or the one below it.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math enabled,
/// an optimization mode that can change rounding. Division by `step` may become
/// multiplication by its reciprocal (`1 / step`), and arithmetic may be recombined.
/// Near a multiple of `step` or halfway between two multiples, these changes can
/// produce a result one multiple away from the documented result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family floor_to_multiple
/// @variant type=vec2f
@must_use public fn floor_to_multiple_vec2f(value: vec2f, step: vec2f) -> vec2f {
    // Replace subnormal inputs with zero before rounding. This gives the same
    // result whether the implementation preserves subnormals or clears them.
    let input = select(value, vec2f(0.0), abs(value) < vec2f(min_normal));

    // Division can leave the step count slightly too high or too low. After
    // rounding it down, check nearby products to correct a one-step error.
    // WGSL permits 2.5 ULP of division error; the derivation below shows why
    // checking one step in each direction is enough.
    //
    // The step count is the number of steps from zero, stored as an `i32`
    // or integer vector. Each neighbouring count is converted to `f32` before
    // one multiplication by `step`. This prevents the compiler from rewriting
    // the product as `count * step + step`, which rounds twice and can change
    // the result. For supported inputs, all these counts have magnitude below
    // 2^22, so conversion to `f32` loses no precision. Outside that domain,
    // float-to-integer conversion clamps to the integer range and integer
    // arithmetic wraps on overflow; results there are unspecified anyway.
    let count = vec2i(floor(input / step));
    let at = vec2f(count) * step;
    let below = vec2f(count - 1) * step;
    let above = vec2f(count + 1) * step;
    let too_high = at > input;
    let too_low = above <= input;

    // Select the lower candidate using the computed products.
    let lower = select(select(at, above, too_low), below, too_high);

    return lower;
}

/// Rounds `value` down to a multiple of `step`, component by component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126
/// inclusive, in each component. The distance from zero, `|value|`, must be at
/// most 2^21 (`2097152`) times `step`, and `|value| + 3 * step` must be finite.
/// NaN and infinity are outside the supported input domain. Results beyond
/// 2^21 steps from zero are unspecified.
///
/// A `value` with magnitude below 2^-126 (a subnormal value) is treated as zero.
/// A zero result may have either sign.
///
/// If the multiples of `step` on either side of `value` can both be stored
/// exactly in `f32`, returns exactly the greatest multiple at or below
/// `value`. A `value` that is such a multiple is returned unchanged.
///
/// Otherwise, the result is within `E = 2^-23 * (|value| + 2 * step)` of a
/// multiple of `step`. This error allowance grows with the distance from zero
/// and is just over a quarter of `step` at 2^21 steps from zero.
/// The multiple is the greatest one at or below `value`, except that an input
/// within `E` of a multiple may round to that multiple or the one below it.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math enabled,
/// an optimization mode that can change rounding. Division by `step` may become
/// multiplication by its reciprocal (`1 / step`), and arithmetic may be recombined.
/// Near a multiple of `step` or halfway between two multiples, these changes can
/// produce a result one multiple away from the documented result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family floor_to_multiple
/// @variant type=vec3f
@must_use public fn floor_to_multiple_vec3f(value: vec3f, step: vec3f) -> vec3f {
    // Replace subnormal inputs with zero before rounding. This gives the same
    // result whether the implementation preserves subnormals or clears them.
    let input = select(value, vec3f(0.0), abs(value) < vec3f(min_normal));

    // Division can leave the step count slightly too high or too low. After
    // rounding it down, check nearby products to correct a one-step error.
    // WGSL permits 2.5 ULP of division error; the derivation below shows why
    // checking one step in each direction is enough.
    //
    // The step count is the number of steps from zero, stored as an `i32`
    // or integer vector. Each neighbouring count is converted to `f32` before
    // one multiplication by `step`. This prevents the compiler from rewriting
    // the product as `count * step + step`, which rounds twice and can change
    // the result. For supported inputs, all these counts have magnitude below
    // 2^22, so conversion to `f32` loses no precision. Outside that domain,
    // float-to-integer conversion clamps to the integer range and integer
    // arithmetic wraps on overflow; results there are unspecified anyway.
    let count = vec3i(floor(input / step));
    let at = vec3f(count) * step;
    let below = vec3f(count - 1) * step;
    let above = vec3f(count + 1) * step;
    let too_high = at > input;
    let too_low = above <= input;

    // Select the lower candidate using the computed products.
    let lower = select(select(at, above, too_low), below, too_high);

    return lower;
}

/// Rounds `value` down to a multiple of `step`, component by component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126
/// inclusive, in each component. The distance from zero, `|value|`, must be at
/// most 2^21 (`2097152`) times `step`, and `|value| + 3 * step` must be finite.
/// NaN and infinity are outside the supported input domain. Results beyond
/// 2^21 steps from zero are unspecified.
///
/// A `value` with magnitude below 2^-126 (a subnormal value) is treated as zero.
/// A zero result may have either sign.
///
/// If the multiples of `step` on either side of `value` can both be stored
/// exactly in `f32`, returns exactly the greatest multiple at or below
/// `value`. A `value` that is such a multiple is returned unchanged.
///
/// Otherwise, the result is within `E = 2^-23 * (|value| + 2 * step)` of a
/// multiple of `step`. This error allowance grows with the distance from zero
/// and is just over a quarter of `step` at 2^21 steps from zero.
/// The multiple is the greatest one at or below `value`, except that an input
/// within `E` of a multiple may round to that multiple or the one below it.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math enabled,
/// an optimization mode that can change rounding. Division by `step` may become
/// multiplication by its reciprocal (`1 / step`), and arithmetic may be recombined.
/// Near a multiple of `step` or halfway between two multiples, these changes can
/// produce a result one multiple away from the documented result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family floor_to_multiple
/// @variant type=vec4f
@must_use public fn floor_to_multiple_vec4f(value: vec4f, step: vec4f) -> vec4f {
    // Replace subnormal inputs with zero before rounding. This gives the same
    // result whether the implementation preserves subnormals or clears them.
    let input = select(value, vec4f(0.0), abs(value) < vec4f(min_normal));

    // Division can leave the step count slightly too high or too low. After
    // rounding it down, check nearby products to correct a one-step error.
    // WGSL permits 2.5 ULP of division error; the derivation below shows why
    // checking one step in each direction is enough.
    //
    // The step count is the number of steps from zero, stored as an `i32`
    // or integer vector. Each neighbouring count is converted to `f32` before
    // one multiplication by `step`. This prevents the compiler from rewriting
    // the product as `count * step + step`, which rounds twice and can change
    // the result. For supported inputs, all these counts have magnitude below
    // 2^22, so conversion to `f32` loses no precision. Outside that domain,
    // float-to-integer conversion clamps to the integer range and integer
    // arithmetic wraps on overflow; results there are unspecified anyway.
    let count = vec4i(floor(input / step));
    let at = vec4f(count) * step;
    let below = vec4f(count - 1) * step;
    let above = vec4f(count + 1) * step;
    let too_high = at > input;
    let too_low = above <= input;

    // Select the lower candidate using the computed products.
    let lower = select(select(at, above, too_low), below, too_high);

    return lower;
}

/// Rounds `value` up to a multiple of `step`, component by component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126
/// inclusive, in each component. The distance from zero, `|value|`, must be at
/// most 2^21 (`2097152`) times `step`, and `|value| + 3 * step` must be finite.
/// NaN and infinity are outside the supported input domain. Results beyond
/// 2^21 steps from zero are unspecified.
///
/// A `value` with magnitude below 2^-126 (a subnormal value) is treated as zero.
/// A zero result may have either sign.
///
/// If the multiples of `step` on either side of `value` can both be stored
/// exactly in `f32`, returns exactly the least multiple at or above `value`.
/// A `value` that is such a multiple is returned unchanged.
///
/// Otherwise, the result is within `E = 2^-23 * (|value| + 2 * step)` of a
/// multiple of `step`. This error allowance grows with the distance from zero
/// and is just over a quarter of `step` at 2^21 steps from zero.
/// The multiple is the least one at or above `value`, except that an input
/// within `E` of a multiple may round to that multiple or the one above it.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math enabled,
/// an optimization mode that can change rounding. Division by `step` may become
/// multiplication by its reciprocal (`1 / step`), and arithmetic may be recombined.
/// Near a multiple of `step` or halfway between two multiples, these changes can
/// produce a result one multiple away from the documented result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family ceil_to_multiple
/// @variant type=f32
@must_use public fn ceil_to_multiple_f32(value: f32, step: f32) -> f32 {
    // Replace subnormal inputs with zero before rounding. This gives the same
    // result whether the implementation preserves subnormals or clears them.
    let input = select(value, 0.0, abs(value) < f32(min_normal));

    // Division can leave the step count slightly too high or too low. After
    // rounding it down, check nearby products to correct a one-step error.
    // WGSL permits 2.5 ULP of division error; the derivation below shows why
    // checking one step in each direction is enough.
    //
    // The step count is the number of steps from zero, stored as an `i32`
    // or integer vector. Each neighbouring count is converted to `f32` before
    // one multiplication by `step`. This prevents the compiler from rewriting
    // the product as `count * step + step`, which rounds twice and can change
    // the result. For supported inputs, all these counts have magnitude below
    // 2^22, so conversion to `f32` loses no precision. Outside that domain,
    // float-to-integer conversion clamps to the integer range and integer
    // arithmetic wraps on overflow; results there are unspecified anyway.
    let count = i32(floor(input / step));
    let at = f32(count) * step;
    let below = f32(count - 1) * step;
    let above = f32(count + 1) * step;
    let too_high = at > input;
    let too_low = above <= input;

    // Select the lower candidate using the computed products.
    let lower = select(select(at, above, too_low), below, too_high);

    // Select the product one step above the lower candidate.
    let above_twice = f32(count + 2) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    return select(upper, lower, lower == input);
}

/// Rounds `value` up to a multiple of `step`, component by component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126
/// inclusive, in each component. The distance from zero, `|value|`, must be at
/// most 2^21 (`2097152`) times `step`, and `|value| + 3 * step` must be finite.
/// NaN and infinity are outside the supported input domain. Results beyond
/// 2^21 steps from zero are unspecified.
///
/// A `value` with magnitude below 2^-126 (a subnormal value) is treated as zero.
/// A zero result may have either sign.
///
/// If the multiples of `step` on either side of `value` can both be stored
/// exactly in `f32`, returns exactly the least multiple at or above `value`.
/// A `value` that is such a multiple is returned unchanged.
///
/// Otherwise, the result is within `E = 2^-23 * (|value| + 2 * step)` of a
/// multiple of `step`. This error allowance grows with the distance from zero
/// and is just over a quarter of `step` at 2^21 steps from zero.
/// The multiple is the least one at or above `value`, except that an input
/// within `E` of a multiple may round to that multiple or the one above it.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math enabled,
/// an optimization mode that can change rounding. Division by `step` may become
/// multiplication by its reciprocal (`1 / step`), and arithmetic may be recombined.
/// Near a multiple of `step` or halfway between two multiples, these changes can
/// produce a result one multiple away from the documented result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family ceil_to_multiple
/// @variant type=vec2f
@must_use public fn ceil_to_multiple_vec2f(value: vec2f, step: vec2f) -> vec2f {
    // Replace subnormal inputs with zero before rounding. This gives the same
    // result whether the implementation preserves subnormals or clears them.
    let input = select(value, vec2f(0.0), abs(value) < vec2f(min_normal));

    // Division can leave the step count slightly too high or too low. After
    // rounding it down, check nearby products to correct a one-step error.
    // WGSL permits 2.5 ULP of division error; the derivation below shows why
    // checking one step in each direction is enough.
    //
    // The step count is the number of steps from zero, stored as an `i32`
    // or integer vector. Each neighbouring count is converted to `f32` before
    // one multiplication by `step`. This prevents the compiler from rewriting
    // the product as `count * step + step`, which rounds twice and can change
    // the result. For supported inputs, all these counts have magnitude below
    // 2^22, so conversion to `f32` loses no precision. Outside that domain,
    // float-to-integer conversion clamps to the integer range and integer
    // arithmetic wraps on overflow; results there are unspecified anyway.
    let count = vec2i(floor(input / step));
    let at = vec2f(count) * step;
    let below = vec2f(count - 1) * step;
    let above = vec2f(count + 1) * step;
    let too_high = at > input;
    let too_low = above <= input;

    // Select the lower candidate using the computed products.
    let lower = select(select(at, above, too_low), below, too_high);

    // Select the product one step above the lower candidate.
    let above_twice = vec2f(count + 2) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    return select(upper, lower, lower == input);
}

/// Rounds `value` up to a multiple of `step`, component by component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126
/// inclusive, in each component. The distance from zero, `|value|`, must be at
/// most 2^21 (`2097152`) times `step`, and `|value| + 3 * step` must be finite.
/// NaN and infinity are outside the supported input domain. Results beyond
/// 2^21 steps from zero are unspecified.
///
/// A `value` with magnitude below 2^-126 (a subnormal value) is treated as zero.
/// A zero result may have either sign.
///
/// If the multiples of `step` on either side of `value` can both be stored
/// exactly in `f32`, returns exactly the least multiple at or above `value`.
/// A `value` that is such a multiple is returned unchanged.
///
/// Otherwise, the result is within `E = 2^-23 * (|value| + 2 * step)` of a
/// multiple of `step`. This error allowance grows with the distance from zero
/// and is just over a quarter of `step` at 2^21 steps from zero.
/// The multiple is the least one at or above `value`, except that an input
/// within `E` of a multiple may round to that multiple or the one above it.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math enabled,
/// an optimization mode that can change rounding. Division by `step` may become
/// multiplication by its reciprocal (`1 / step`), and arithmetic may be recombined.
/// Near a multiple of `step` or halfway between two multiples, these changes can
/// produce a result one multiple away from the documented result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family ceil_to_multiple
/// @variant type=vec3f
@must_use public fn ceil_to_multiple_vec3f(value: vec3f, step: vec3f) -> vec3f {
    // Replace subnormal inputs with zero before rounding. This gives the same
    // result whether the implementation preserves subnormals or clears them.
    let input = select(value, vec3f(0.0), abs(value) < vec3f(min_normal));

    // Division can leave the step count slightly too high or too low. After
    // rounding it down, check nearby products to correct a one-step error.
    // WGSL permits 2.5 ULP of division error; the derivation below shows why
    // checking one step in each direction is enough.
    //
    // The step count is the number of steps from zero, stored as an `i32`
    // or integer vector. Each neighbouring count is converted to `f32` before
    // one multiplication by `step`. This prevents the compiler from rewriting
    // the product as `count * step + step`, which rounds twice and can change
    // the result. For supported inputs, all these counts have magnitude below
    // 2^22, so conversion to `f32` loses no precision. Outside that domain,
    // float-to-integer conversion clamps to the integer range and integer
    // arithmetic wraps on overflow; results there are unspecified anyway.
    let count = vec3i(floor(input / step));
    let at = vec3f(count) * step;
    let below = vec3f(count - 1) * step;
    let above = vec3f(count + 1) * step;
    let too_high = at > input;
    let too_low = above <= input;

    // Select the lower candidate using the computed products.
    let lower = select(select(at, above, too_low), below, too_high);

    // Select the product one step above the lower candidate.
    let above_twice = vec3f(count + 2) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    return select(upper, lower, lower == input);
}

/// Rounds `value` up to a multiple of `step`, component by component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-126 to 2^126
/// inclusive, in each component. The distance from zero, `|value|`, must be at
/// most 2^21 (`2097152`) times `step`, and `|value| + 3 * step` must be finite.
/// NaN and infinity are outside the supported input domain. Results beyond
/// 2^21 steps from zero are unspecified.
///
/// A `value` with magnitude below 2^-126 (a subnormal value) is treated as zero.
/// A zero result may have either sign.
///
/// If the multiples of `step` on either side of `value` can both be stored
/// exactly in `f32`, returns exactly the least multiple at or above `value`.
/// A `value` that is such a multiple is returned unchanged.
///
/// Otherwise, the result is within `E = 2^-23 * (|value| + 2 * step)` of a
/// multiple of `step`. This error allowance grows with the distance from zero
/// and is just over a quarter of `step` at 2^21 steps from zero.
/// The multiple is the least one at or above `value`, except that an input
/// within `E` of a multiple may round to that multiple or the one above it.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math enabled,
/// an optimization mode that can change rounding. Division by `step` may become
/// multiplication by its reciprocal (`1 / step`), and arithmetic may be recombined.
/// Near a multiple of `step` or halfway between two multiples, these changes can
/// produce a result one multiple away from the documented result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family ceil_to_multiple
/// @variant type=vec4f
@must_use public fn ceil_to_multiple_vec4f(value: vec4f, step: vec4f) -> vec4f {
    // Replace subnormal inputs with zero before rounding. This gives the same
    // result whether the implementation preserves subnormals or clears them.
    let input = select(value, vec4f(0.0), abs(value) < vec4f(min_normal));

    // Division can leave the step count slightly too high or too low. After
    // rounding it down, check nearby products to correct a one-step error.
    // WGSL permits 2.5 ULP of division error; the derivation below shows why
    // checking one step in each direction is enough.
    //
    // The step count is the number of steps from zero, stored as an `i32`
    // or integer vector. Each neighbouring count is converted to `f32` before
    // one multiplication by `step`. This prevents the compiler from rewriting
    // the product as `count * step + step`, which rounds twice and can change
    // the result. For supported inputs, all these counts have magnitude below
    // 2^22, so conversion to `f32` loses no precision. Outside that domain,
    // float-to-integer conversion clamps to the integer range and integer
    // arithmetic wraps on overflow; results there are unspecified anyway.
    let count = vec4i(floor(input / step));
    let at = vec4f(count) * step;
    let below = vec4f(count - 1) * step;
    let above = vec4f(count + 1) * step;
    let too_high = at > input;
    let too_low = above <= input;

    // Select the lower candidate using the computed products.
    let lower = select(select(at, above, too_low), below, too_high);

    // Select the product one step above the lower candidate.
    let above_twice = vec4f(count + 2) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    return select(upper, lower, lower == input);
}

/// Rounds `value` to the nearest multiple of `step`, component by component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-102 to 2^126
/// inclusive, in each component. The distance from zero, `|value|`, must be at
/// most 2^21 (`2097152`) times `step`, and `|value| + 3 * step` must be finite.
/// NaN and infinity are outside the supported input domain. Results beyond
/// 2^21 steps from zero are unspecified.
///
/// A `value` with magnitude below 2^-126 (a subnormal value) is treated as zero.
/// A zero result may have either sign.
///
/// If the multiples of `step` on either side of `value` can both be stored
/// exactly in `f32`, returns exactly the nearer multiple. Exact halfway values
/// round away from zero: with `step` equal to `10`, `25` becomes `30`, and `-25`
/// becomes `-30`. A `value` that is such a multiple is returned unchanged.
///
/// Otherwise, the result is within `E = 2^-23 * (|value| + 2 * step)` of a
/// multiple of `step`. This error allowance grows with the distance from zero
/// and is just over a quarter of `step` at 2^21 steps from zero.
/// The multiple is the nearest one to `value`, except that an input within
/// `4 * E` of a halfway point may round to either neighbouring multiple.
/// An exact halfway value is not guaranteed to round away from zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math enabled,
/// an optimization mode that can change rounding. Division by `step` may become
/// multiplication by its reciprocal (`1 / step`), and arithmetic may be recombined.
/// Near a multiple of `step` or halfway between two multiples, these changes can
/// produce a result one multiple away from the documented result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family round_to_multiple
/// @variant type=f32
@must_use public fn round_to_multiple_f32(value: f32, step: f32) -> f32 {
    // Replace subnormal inputs with zero before rounding. This gives the same
    // result whether the implementation preserves subnormals or clears them.
    let input = select(value, 0.0, abs(value) < f32(min_normal));

    // Division can leave the step count slightly too high or too low. After
    // rounding it down, check nearby products to correct a one-step error.
    // WGSL permits 2.5 ULP of division error; the derivation below shows why
    // checking one step in each direction is enough.
    //
    // The step count is the number of steps from zero, stored as an `i32`
    // or integer vector. Each neighbouring count is converted to `f32` before
    // one multiplication by `step`. This prevents the compiler from rewriting
    // the product as `count * step + step`, which rounds twice and can change
    // the result. For supported inputs, all these counts have magnitude below
    // 2^22, so conversion to `f32` loses no precision. Outside that domain,
    // float-to-integer conversion clamps to the integer range and integer
    // arithmetic wraps on overflow; results there are unspecified anyway.
    let count = i32(floor(input / step));
    let at = f32(count) * step;
    let below = f32(count - 1) * step;
    let above = f32(count + 1) * step;
    let too_high = at > input;
    let too_low = above <= input;

    // Select the lower candidate using the computed products.
    let lower = select(select(at, above, too_low), below, too_high);

    // Select the product one step above the lower candidate.
    let above_twice = f32(count + 2) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    // Choose the candidate with the smaller computed distance. If the
    // distances compare equal, choose the candidate farther from zero.
    let to_lower = input - lower;
    let to_upper = upper - input;
    let away_from_zero = select(upper, lower, input < 0.0);
    return select(select(away_from_zero, upper, to_upper < to_lower), lower, to_lower < to_upper);
}

/// Rounds `value` to the nearest multiple of `step`, component by component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-102 to 2^126
/// inclusive, in each component. The distance from zero, `|value|`, must be at
/// most 2^21 (`2097152`) times `step`, and `|value| + 3 * step` must be finite.
/// NaN and infinity are outside the supported input domain. Results beyond
/// 2^21 steps from zero are unspecified.
///
/// A `value` with magnitude below 2^-126 (a subnormal value) is treated as zero.
/// A zero result may have either sign.
///
/// If the multiples of `step` on either side of `value` can both be stored
/// exactly in `f32`, returns exactly the nearer multiple. Exact halfway values
/// round away from zero: with `step` equal to `10`, `25` becomes `30`, and `-25`
/// becomes `-30`. A `value` that is such a multiple is returned unchanged.
///
/// Otherwise, the result is within `E = 2^-23 * (|value| + 2 * step)` of a
/// multiple of `step`. This error allowance grows with the distance from zero
/// and is just over a quarter of `step` at 2^21 steps from zero.
/// The multiple is the nearest one to `value`, except that an input within
/// `4 * E` of a halfway point may round to either neighbouring multiple.
/// An exact halfway value is not guaranteed to round away from zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math enabled,
/// an optimization mode that can change rounding. Division by `step` may become
/// multiplication by its reciprocal (`1 / step`), and arithmetic may be recombined.
/// Near a multiple of `step` or halfway between two multiples, these changes can
/// produce a result one multiple away from the documented result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family round_to_multiple
/// @variant type=vec2f
@must_use public fn round_to_multiple_vec2f(value: vec2f, step: vec2f) -> vec2f {
    // Replace subnormal inputs with zero before rounding. This gives the same
    // result whether the implementation preserves subnormals or clears them.
    let input = select(value, vec2f(0.0), abs(value) < vec2f(min_normal));

    // Division can leave the step count slightly too high or too low. After
    // rounding it down, check nearby products to correct a one-step error.
    // WGSL permits 2.5 ULP of division error; the derivation below shows why
    // checking one step in each direction is enough.
    //
    // The step count is the number of steps from zero, stored as an `i32`
    // or integer vector. Each neighbouring count is converted to `f32` before
    // one multiplication by `step`. This prevents the compiler from rewriting
    // the product as `count * step + step`, which rounds twice and can change
    // the result. For supported inputs, all these counts have magnitude below
    // 2^22, so conversion to `f32` loses no precision. Outside that domain,
    // float-to-integer conversion clamps to the integer range and integer
    // arithmetic wraps on overflow; results there are unspecified anyway.
    let count = vec2i(floor(input / step));
    let at = vec2f(count) * step;
    let below = vec2f(count - 1) * step;
    let above = vec2f(count + 1) * step;
    let too_high = at > input;
    let too_low = above <= input;

    // Select the lower candidate using the computed products.
    let lower = select(select(at, above, too_low), below, too_high);

    // Select the product one step above the lower candidate.
    let above_twice = vec2f(count + 2) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    // Choose the candidate with the smaller computed distance. If the
    // distances compare equal, choose the candidate farther from zero.
    let to_lower = input - lower;
    let to_upper = upper - input;
    let away_from_zero = select(upper, lower, input < vec2f(0.0));
    return select(select(away_from_zero, upper, to_upper < to_lower), lower, to_lower < to_upper);
}

/// Rounds `value` to the nearest multiple of `step`, component by component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-102 to 2^126
/// inclusive, in each component. The distance from zero, `|value|`, must be at
/// most 2^21 (`2097152`) times `step`, and `|value| + 3 * step` must be finite.
/// NaN and infinity are outside the supported input domain. Results beyond
/// 2^21 steps from zero are unspecified.
///
/// A `value` with magnitude below 2^-126 (a subnormal value) is treated as zero.
/// A zero result may have either sign.
///
/// If the multiples of `step` on either side of `value` can both be stored
/// exactly in `f32`, returns exactly the nearer multiple. Exact halfway values
/// round away from zero: with `step` equal to `10`, `25` becomes `30`, and `-25`
/// becomes `-30`. A `value` that is such a multiple is returned unchanged.
///
/// Otherwise, the result is within `E = 2^-23 * (|value| + 2 * step)` of a
/// multiple of `step`. This error allowance grows with the distance from zero
/// and is just over a quarter of `step` at 2^21 steps from zero.
/// The multiple is the nearest one to `value`, except that an input within
/// `4 * E` of a halfway point may round to either neighbouring multiple.
/// An exact halfway value is not guaranteed to round away from zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math enabled,
/// an optimization mode that can change rounding. Division by `step` may become
/// multiplication by its reciprocal (`1 / step`), and arithmetic may be recombined.
/// Near a multiple of `step` or halfway between two multiples, these changes can
/// produce a result one multiple away from the documented result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family round_to_multiple
/// @variant type=vec3f
@must_use public fn round_to_multiple_vec3f(value: vec3f, step: vec3f) -> vec3f {
    // Replace subnormal inputs with zero before rounding. This gives the same
    // result whether the implementation preserves subnormals or clears them.
    let input = select(value, vec3f(0.0), abs(value) < vec3f(min_normal));

    // Division can leave the step count slightly too high or too low. After
    // rounding it down, check nearby products to correct a one-step error.
    // WGSL permits 2.5 ULP of division error; the derivation below shows why
    // checking one step in each direction is enough.
    //
    // The step count is the number of steps from zero, stored as an `i32`
    // or integer vector. Each neighbouring count is converted to `f32` before
    // one multiplication by `step`. This prevents the compiler from rewriting
    // the product as `count * step + step`, which rounds twice and can change
    // the result. For supported inputs, all these counts have magnitude below
    // 2^22, so conversion to `f32` loses no precision. Outside that domain,
    // float-to-integer conversion clamps to the integer range and integer
    // arithmetic wraps on overflow; results there are unspecified anyway.
    let count = vec3i(floor(input / step));
    let at = vec3f(count) * step;
    let below = vec3f(count - 1) * step;
    let above = vec3f(count + 1) * step;
    let too_high = at > input;
    let too_low = above <= input;

    // Select the lower candidate using the computed products.
    let lower = select(select(at, above, too_low), below, too_high);

    // Select the product one step above the lower candidate.
    let above_twice = vec3f(count + 2) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    // Choose the candidate with the smaller computed distance. If the
    // distances compare equal, choose the candidate farther from zero.
    let to_lower = input - lower;
    let to_upper = upper - input;
    let away_from_zero = select(upper, lower, input < vec3f(0.0));
    return select(select(away_from_zero, upper, to_upper < to_lower), lower, to_lower < to_upper);
}

/// Rounds `value` to the nearest multiple of `step`, component by component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires a finite `value` and a positive `step` from 2^-102 to 2^126
/// inclusive, in each component. The distance from zero, `|value|`, must be at
/// most 2^21 (`2097152`) times `step`, and `|value| + 3 * step` must be finite.
/// NaN and infinity are outside the supported input domain. Results beyond
/// 2^21 steps from zero are unspecified.
///
/// A `value` with magnitude below 2^-126 (a subnormal value) is treated as zero.
/// A zero result may have either sign.
///
/// If the multiples of `step` on either side of `value` can both be stored
/// exactly in `f32`, returns exactly the nearer multiple. Exact halfway values
/// round away from zero: with `step` equal to `10`, `25` becomes `30`, and `-25`
/// becomes `-30`. A `value` that is such a multiple is returned unchanged.
///
/// Otherwise, the result is within `E = 2^-23 * (|value| + 2 * step)` of a
/// multiple of `step`. This error allowance grows with the distance from zero
/// and is just over a quarter of `step` at 2^21 steps from zero.
/// The multiple is the nearest one to `value`, except that an input within
/// `4 * E` of a halfway point may round to either neighbouring multiple.
/// An exact halfway value is not guaranteed to round away from zero.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math enabled,
/// an optimization mode that can change rounding. Division by `step` may become
/// multiplication by its reciprocal (`1 / step`), and arithmetic may be recombined.
/// Near a multiple of `step` or halfway between two multiples, these changes can
/// produce a result one multiple away from the documented result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family round_to_multiple
/// @variant type=vec4f
@must_use public fn round_to_multiple_vec4f(value: vec4f, step: vec4f) -> vec4f {
    // Replace subnormal inputs with zero before rounding. This gives the same
    // result whether the implementation preserves subnormals or clears them.
    let input = select(value, vec4f(0.0), abs(value) < vec4f(min_normal));

    // Division can leave the step count slightly too high or too low. After
    // rounding it down, check nearby products to correct a one-step error.
    // WGSL permits 2.5 ULP of division error; the derivation below shows why
    // checking one step in each direction is enough.
    //
    // The step count is the number of steps from zero, stored as an `i32`
    // or integer vector. Each neighbouring count is converted to `f32` before
    // one multiplication by `step`. This prevents the compiler from rewriting
    // the product as `count * step + step`, which rounds twice and can change
    // the result. For supported inputs, all these counts have magnitude below
    // 2^22, so conversion to `f32` loses no precision. Outside that domain,
    // float-to-integer conversion clamps to the integer range and integer
    // arithmetic wraps on overflow; results there are unspecified anyway.
    let count = vec4i(floor(input / step));
    let at = vec4f(count) * step;
    let below = vec4f(count - 1) * step;
    let above = vec4f(count + 1) * step;
    let too_high = at > input;
    let too_low = above <= input;

    // Select the lower candidate using the computed products.
    let lower = select(select(at, above, too_low), below, too_high);

    // Select the product one step above the lower candidate.
    let above_twice = vec4f(count + 2) * step;
    let upper = select(select(above, above_twice, too_low), at, too_high);

    // Choose the candidate with the smaller computed distance. If the
    // distances compare equal, choose the candidate farther from zero.
    let to_lower = input - lower;
    let to_upper = upper - input;
    let away_from_zero = select(upper, lower, input < vec4f(0.0));
    return select(select(away_from_zero, upper, to_upper < to_lower), lower, to_lower < to_upper);
}
