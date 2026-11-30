// Generated from src/shaders/bits/power_of_two.wesl.j2. Do not edit.
//! Power-of-two tests and rounding: `is_power_of_two`, `next_power_of_two`,
//! `floor_log2`, and `ceil_log2`.
//!
//! Use these to size buffers and textures, pick mip or tree levels, or check
//! that a configured size meets a power-of-two requirement. Vector variants
//! work on each component separately.
//!
//! How each function treats the edge cases for `u32`:
//!
//! | `value` | `is_power_of_two` | `next_power_of_two` | `floor_log2` | `ceil_log2` |
//! |---|---|---|---|---|
//! | `0` | `false` | `1` | precondition | precondition |
//! | `1` | `true` | `1` | `0` | `0` |
//! | 2^31 | `true` | 2^31 | `31` | `31` |
//! | above 2^31 | `false` | `0` (doesn't fit) | `31` | `32` |
//!
//! The `i32` variants accept the same calls on signed values. Negative values and
//! zero are never powers of two, and their next power of two is `1`. Because 2^31
//! doesn't fit in `i32`, `next_power_of_two` returns `0` for values above 2^30. The
//! logarithms require a positive value.

/// Returns `true` when `value` is a power of two (`1`, `2`, `4`, and so on): a positive
/// value with exactly one bit set. Zero is not a power of two.
/// Returns `bool` for a scalar; vectors check each component separately and
/// return a vector of `bool`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value.
///
/// Zero and negative values, including `-2147483648`, return `false`.
///
/// @family is_power_of_two
/// @variant type=i32
@must_use public fn is_power_of_two_i32(value: i32) -> bool {
    // The minimum value also has exactly one bit set, so exclude it with the
    // sign check.
    return (value > 0i) & (countOneBits(value) == 1i);
}

/// Returns `true` when `value` is a power of two (`1`, `2`, `4`, and so on): a positive
/// value with exactly one bit set. Zero is not a power of two.
/// Returns `bool` for a scalar; vectors check each component separately and
/// return a vector of `bool`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value.
///
/// @family is_power_of_two
/// @variant type=u32
@must_use public fn is_power_of_two_u32(value: u32) -> bool {
    return countOneBits(value) == 1u;
}

/// Returns `true` when `value` is a power of two (`1`, `2`, `4`, and so on): a positive
/// value with exactly one bit set. Zero is not a power of two.
/// Returns `bool` for a scalar; vectors check each component separately and
/// return a vector of `bool`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value.
///
/// Zero and negative values, including `-2147483648`, return `false`.
///
/// @family is_power_of_two
/// @variant type=vec2i
@must_use public fn is_power_of_two_vec2i(value: vec2i) -> vec2<bool> {
    // The minimum value also has exactly one bit set, so exclude it with the
    // sign check.
    return (value > vec2i(0i)) & (countOneBits(value) == vec2i(1i));
}

/// Returns `true` when `value` is a power of two (`1`, `2`, `4`, and so on): a positive
/// value with exactly one bit set. Zero is not a power of two.
/// Returns `bool` for a scalar; vectors check each component separately and
/// return a vector of `bool`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value.
///
/// @family is_power_of_two
/// @variant type=vec2u
@must_use public fn is_power_of_two_vec2u(value: vec2u) -> vec2<bool> {
    return countOneBits(value) == vec2u(1u);
}

/// Returns `true` when `value` is a power of two (`1`, `2`, `4`, and so on): a positive
/// value with exactly one bit set. Zero is not a power of two.
/// Returns `bool` for a scalar; vectors check each component separately and
/// return a vector of `bool`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value.
///
/// Zero and negative values, including `-2147483648`, return `false`.
///
/// @family is_power_of_two
/// @variant type=vec3i
@must_use public fn is_power_of_two_vec3i(value: vec3i) -> vec3<bool> {
    // The minimum value also has exactly one bit set, so exclude it with the
    // sign check.
    return (value > vec3i(0i)) & (countOneBits(value) == vec3i(1i));
}

/// Returns `true` when `value` is a power of two (`1`, `2`, `4`, and so on): a positive
/// value with exactly one bit set. Zero is not a power of two.
/// Returns `bool` for a scalar; vectors check each component separately and
/// return a vector of `bool`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value.
///
/// @family is_power_of_two
/// @variant type=vec3u
@must_use public fn is_power_of_two_vec3u(value: vec3u) -> vec3<bool> {
    return countOneBits(value) == vec3u(1u);
}

/// Returns `true` when `value` is a power of two (`1`, `2`, `4`, and so on): a positive
/// value with exactly one bit set. Zero is not a power of two.
/// Returns `bool` for a scalar; vectors check each component separately and
/// return a vector of `bool`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value.
///
/// Zero and negative values, including `-2147483648`, return `false`.
///
/// @family is_power_of_two
/// @variant type=vec4i
@must_use public fn is_power_of_two_vec4i(value: vec4i) -> vec4<bool> {
    // The minimum value also has exactly one bit set, so exclude it with the
    // sign check.
    return (value > vec4i(0i)) & (countOneBits(value) == vec4i(1i));
}

/// Returns `true` when `value` is a power of two (`1`, `2`, `4`, and so on): a positive
/// value with exactly one bit set. Zero is not a power of two.
/// Returns `bool` for a scalar; vectors check each component separately and
/// return a vector of `bool`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value.
///
/// @family is_power_of_two
/// @variant type=vec4u
@must_use public fn is_power_of_two_vec4u(value: vec4u) -> vec4<bool> {
    return countOneBits(value) == vec4u(1u);
}

/// Returns the smallest power of two that is greater than or equal to `value`.
/// Vectors round each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value. Returns `0` when the result doesn't fit in the type, so
/// check for `0` if inputs can be that large.
///
/// Values of `1` or less, including zero and negative values, return `1`.
/// Values above 2^30 = `1073741824` return `0`, because 2^31 doesn't fit in `i32`.
///
/// @family next_power_of_two
/// @variant type=i32
@must_use public fn next_power_of_two_i32(value: i32) -> i32 {
    // For `value >= 2`, the exponent is the bit width minus the leading zeros of
    // `value - 1`. It reaches the bit width when `value - 1` wraps or the result
    // doesn't fit, so mask the shift amount into range; the `select`s below
    // replace those results.

    let exponent = u32(32i - countLeadingZeros(value - 1i));

    let power = 1i << (exponent & 31u);
    let at_most_one = value <= 1i;
    let too_large = value > 1073741824i;
    return select(select(power, 1i, at_most_one), 0i, too_large);
}

/// Returns the smallest power of two that is greater than or equal to `value`.
/// Vectors round each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value. Returns `0` when the result doesn't fit in the type, so
/// check for `0` if inputs can be that large.
///
/// Zero returns `1`. Values above 2^31 = `2147483648` return `0`, because 2^32
/// doesn't fit in `u32`.
///
/// @family next_power_of_two
/// @variant type=u32
@must_use public fn next_power_of_two_u32(value: u32) -> u32 {
    // For `value >= 2`, the exponent is the bit width minus the leading zeros of
    // `value - 1`. It reaches the bit width when `value - 1` wraps or the result
    // doesn't fit, so mask the shift amount into range; the `select`s below
    // replace those results.

    let exponent = 32u - countLeadingZeros(value - 1u);

    let power = 1u << (exponent & 31u);
    let at_most_one = value <= 1u;
    let too_large = value > 2147483648u;
    return select(select(power, 1u, at_most_one), 0u, too_large);
}

/// Returns the smallest power of two that is greater than or equal to `value`.
/// Vectors round each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value. Returns `0` when the result doesn't fit in the type, so
/// check for `0` if inputs can be that large.
///
/// Values of `1` or less, including zero and negative values, return `1`.
/// Values above 2^30 = `1073741824` return `0`, because 2^31 doesn't fit in `i32`.
///
/// @family next_power_of_two
/// @variant type=vec2i
@must_use public fn next_power_of_two_vec2i(value: vec2i) -> vec2i {
    // For `value >= 2`, the exponent is the bit width minus the leading zeros of
    // `value - 1`. It reaches the bit width when `value - 1` wraps or the result
    // doesn't fit, so mask the shift amount into range; the `select`s below
    // replace those results.

    let exponent = vec2u(vec2i(32i) - countLeadingZeros(value - vec2i(1i)));

    let power = vec2i(1i) << (exponent & vec2u(31u));
    let at_most_one = value <= vec2i(1i);
    let too_large = value > vec2i(1073741824i);
    return select(select(power, vec2i(1i), at_most_one), vec2i(0i), too_large);
}

/// Returns the smallest power of two that is greater than or equal to `value`.
/// Vectors round each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value. Returns `0` when the result doesn't fit in the type, so
/// check for `0` if inputs can be that large.
///
/// Zero returns `1`. Values above 2^31 = `2147483648` return `0`, because 2^32
/// doesn't fit in `u32`.
///
/// @family next_power_of_two
/// @variant type=vec2u
@must_use public fn next_power_of_two_vec2u(value: vec2u) -> vec2u {
    // For `value >= 2`, the exponent is the bit width minus the leading zeros of
    // `value - 1`. It reaches the bit width when `value - 1` wraps or the result
    // doesn't fit, so mask the shift amount into range; the `select`s below
    // replace those results.

    let exponent = vec2u(32u) - countLeadingZeros(value - vec2u(1u));

    let power = vec2u(1u) << (exponent & vec2u(31u));
    let at_most_one = value <= vec2u(1u);
    let too_large = value > vec2u(2147483648u);
    return select(select(power, vec2u(1u), at_most_one), vec2u(0u), too_large);
}

/// Returns the smallest power of two that is greater than or equal to `value`.
/// Vectors round each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value. Returns `0` when the result doesn't fit in the type, so
/// check for `0` if inputs can be that large.
///
/// Values of `1` or less, including zero and negative values, return `1`.
/// Values above 2^30 = `1073741824` return `0`, because 2^31 doesn't fit in `i32`.
///
/// @family next_power_of_two
/// @variant type=vec3i
@must_use public fn next_power_of_two_vec3i(value: vec3i) -> vec3i {
    // For `value >= 2`, the exponent is the bit width minus the leading zeros of
    // `value - 1`. It reaches the bit width when `value - 1` wraps or the result
    // doesn't fit, so mask the shift amount into range; the `select`s below
    // replace those results.

    let exponent = vec3u(vec3i(32i) - countLeadingZeros(value - vec3i(1i)));

    let power = vec3i(1i) << (exponent & vec3u(31u));
    let at_most_one = value <= vec3i(1i);
    let too_large = value > vec3i(1073741824i);
    return select(select(power, vec3i(1i), at_most_one), vec3i(0i), too_large);
}

/// Returns the smallest power of two that is greater than or equal to `value`.
/// Vectors round each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value. Returns `0` when the result doesn't fit in the type, so
/// check for `0` if inputs can be that large.
///
/// Zero returns `1`. Values above 2^31 = `2147483648` return `0`, because 2^32
/// doesn't fit in `u32`.
///
/// @family next_power_of_two
/// @variant type=vec3u
@must_use public fn next_power_of_two_vec3u(value: vec3u) -> vec3u {
    // For `value >= 2`, the exponent is the bit width minus the leading zeros of
    // `value - 1`. It reaches the bit width when `value - 1` wraps or the result
    // doesn't fit, so mask the shift amount into range; the `select`s below
    // replace those results.

    let exponent = vec3u(32u) - countLeadingZeros(value - vec3u(1u));

    let power = vec3u(1u) << (exponent & vec3u(31u));
    let at_most_one = value <= vec3u(1u);
    let too_large = value > vec3u(2147483648u);
    return select(select(power, vec3u(1u), at_most_one), vec3u(0u), too_large);
}

/// Returns the smallest power of two that is greater than or equal to `value`.
/// Vectors round each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value. Returns `0` when the result doesn't fit in the type, so
/// check for `0` if inputs can be that large.
///
/// Values of `1` or less, including zero and negative values, return `1`.
/// Values above 2^30 = `1073741824` return `0`, because 2^31 doesn't fit in `i32`.
///
/// @family next_power_of_two
/// @variant type=vec4i
@must_use public fn next_power_of_two_vec4i(value: vec4i) -> vec4i {
    // For `value >= 2`, the exponent is the bit width minus the leading zeros of
    // `value - 1`. It reaches the bit width when `value - 1` wraps or the result
    // doesn't fit, so mask the shift amount into range; the `select`s below
    // replace those results.

    let exponent = vec4u(vec4i(32i) - countLeadingZeros(value - vec4i(1i)));

    let power = vec4i(1i) << (exponent & vec4u(31u));
    let at_most_one = value <= vec4i(1i);
    let too_large = value > vec4i(1073741824i);
    return select(select(power, vec4i(1i), at_most_one), vec4i(0i), too_large);
}

/// Returns the smallest power of two that is greater than or equal to `value`.
/// Vectors round each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts every value. Returns `0` when the result doesn't fit in the type, so
/// check for `0` if inputs can be that large.
///
/// Zero returns `1`. Values above 2^31 = `2147483648` return `0`, because 2^32
/// doesn't fit in `u32`.
///
/// @family next_power_of_two
/// @variant type=vec4u
@must_use public fn next_power_of_two_vec4u(value: vec4u) -> vec4u {
    // For `value >= 2`, the exponent is the bit width minus the leading zeros of
    // `value - 1`. It reaches the bit width when `value - 1` wraps or the result
    // doesn't fit, so mask the shift amount into range; the `select`s below
    // replace those results.

    let exponent = vec4u(32u) - countLeadingZeros(value - vec4u(1u));

    let power = vec4u(1u) << (exponent & vec4u(31u));
    let at_most_one = value <= vec4u(1u);
    let too_large = value > vec4u(2147483648u);
    return select(select(power, vec4u(1u), at_most_one), vec4u(0u), too_large);
}

/// Returns `floor(log2(value))`: the position of the highest set bit, counting
/// from `0` for the lowest bit. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be positive. Results range from `0` to `30`.
/// The result for zero or a negative value is unspecified.
///
/// @family floor_log2
/// @variant type=i32
@must_use public fn floor_log2_i32(value: i32) -> i32 {
    return firstLeadingBit(value);
}

/// Returns `floor(log2(value))`: the position of the highest set bit, counting
/// from `0` for the lowest bit. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be nonzero. Results range from `0` to `31`.
/// The result for zero is unspecified.
///
/// @family floor_log2
/// @variant type=u32
@must_use public fn floor_log2_u32(value: u32) -> u32 {
    return firstLeadingBit(value);
}

/// Returns `floor(log2(value))`: the position of the highest set bit, counting
/// from `0` for the lowest bit. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be positive. Results range from `0` to `30`.
/// The result for zero or a negative value is unspecified.
///
/// @family floor_log2
/// @variant type=vec2i
@must_use public fn floor_log2_vec2i(value: vec2i) -> vec2i {
    return firstLeadingBit(value);
}

/// Returns `floor(log2(value))`: the position of the highest set bit, counting
/// from `0` for the lowest bit. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be nonzero. Results range from `0` to `31`.
/// The result for zero is unspecified.
///
/// @family floor_log2
/// @variant type=vec2u
@must_use public fn floor_log2_vec2u(value: vec2u) -> vec2u {
    return firstLeadingBit(value);
}

/// Returns `floor(log2(value))`: the position of the highest set bit, counting
/// from `0` for the lowest bit. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be positive. Results range from `0` to `30`.
/// The result for zero or a negative value is unspecified.
///
/// @family floor_log2
/// @variant type=vec3i
@must_use public fn floor_log2_vec3i(value: vec3i) -> vec3i {
    return firstLeadingBit(value);
}

/// Returns `floor(log2(value))`: the position of the highest set bit, counting
/// from `0` for the lowest bit. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be nonzero. Results range from `0` to `31`.
/// The result for zero is unspecified.
///
/// @family floor_log2
/// @variant type=vec3u
@must_use public fn floor_log2_vec3u(value: vec3u) -> vec3u {
    return firstLeadingBit(value);
}

/// Returns `floor(log2(value))`: the position of the highest set bit, counting
/// from `0` for the lowest bit. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be positive. Results range from `0` to `30`.
/// The result for zero or a negative value is unspecified.
///
/// @family floor_log2
/// @variant type=vec4i
@must_use public fn floor_log2_vec4i(value: vec4i) -> vec4i {
    return firstLeadingBit(value);
}

/// Returns `floor(log2(value))`: the position of the highest set bit, counting
/// from `0` for the lowest bit. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be nonzero. Results range from `0` to `31`.
/// The result for zero is unspecified.
///
/// @family floor_log2
/// @variant type=vec4u
@must_use public fn floor_log2_vec4u(value: vec4u) -> vec4u {
    return firstLeadingBit(value);
}

/// Returns `ceil(log2(value))`: the exponent of the smallest power of two that is
/// greater than or equal to `value`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be positive. Results range from `0` to `31`.
/// The result for zero or a negative value is unspecified.
///
/// @family ceil_log2
/// @variant type=i32
@must_use public fn ceil_log2_i32(value: i32) -> i32 {
    // The bit length of `value - 1` is `ceil(log2(value))` for every `value >= 1`:
    // subtracting one moves an exact power of two down a bit and leaves any
    // other value's highest set bit in place.
    return 32i - countLeadingZeros(value - 1i);
}

/// Returns `ceil(log2(value))`: the exponent of the smallest power of two that is
/// greater than or equal to `value`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be nonzero. Results range from `0` to `32`;
/// values above 2^31 = `2147483648` return `32`.
/// The result for zero is unspecified.
///
/// @family ceil_log2
/// @variant type=u32
@must_use public fn ceil_log2_u32(value: u32) -> u32 {
    // The bit length of `value - 1` is `ceil(log2(value))` for every `value >= 1`:
    // subtracting one moves an exact power of two down a bit and leaves any
    // other value's highest set bit in place.
    return 32u - countLeadingZeros(value - 1u);
}

/// Returns `ceil(log2(value))`: the exponent of the smallest power of two that is
/// greater than or equal to `value`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be positive. Results range from `0` to `31`.
/// The result for zero or a negative value is unspecified.
///
/// @family ceil_log2
/// @variant type=vec2i
@must_use public fn ceil_log2_vec2i(value: vec2i) -> vec2i {
    // The bit length of `value - 1` is `ceil(log2(value))` for every `value >= 1`:
    // subtracting one moves an exact power of two down a bit and leaves any
    // other value's highest set bit in place.
    return vec2i(32i) - countLeadingZeros(value - vec2i(1i));
}

/// Returns `ceil(log2(value))`: the exponent of the smallest power of two that is
/// greater than or equal to `value`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be nonzero. Results range from `0` to `32`;
/// values above 2^31 = `2147483648` return `32`.
/// The result for zero is unspecified.
///
/// @family ceil_log2
/// @variant type=vec2u
@must_use public fn ceil_log2_vec2u(value: vec2u) -> vec2u {
    // The bit length of `value - 1` is `ceil(log2(value))` for every `value >= 1`:
    // subtracting one moves an exact power of two down a bit and leaves any
    // other value's highest set bit in place.
    return vec2u(32u) - countLeadingZeros(value - vec2u(1u));
}

/// Returns `ceil(log2(value))`: the exponent of the smallest power of two that is
/// greater than or equal to `value`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be positive. Results range from `0` to `31`.
/// The result for zero or a negative value is unspecified.
///
/// @family ceil_log2
/// @variant type=vec3i
@must_use public fn ceil_log2_vec3i(value: vec3i) -> vec3i {
    // The bit length of `value - 1` is `ceil(log2(value))` for every `value >= 1`:
    // subtracting one moves an exact power of two down a bit and leaves any
    // other value's highest set bit in place.
    return vec3i(32i) - countLeadingZeros(value - vec3i(1i));
}

/// Returns `ceil(log2(value))`: the exponent of the smallest power of two that is
/// greater than or equal to `value`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be nonzero. Results range from `0` to `32`;
/// values above 2^31 = `2147483648` return `32`.
/// The result for zero is unspecified.
///
/// @family ceil_log2
/// @variant type=vec3u
@must_use public fn ceil_log2_vec3u(value: vec3u) -> vec3u {
    // The bit length of `value - 1` is `ceil(log2(value))` for every `value >= 1`:
    // subtracting one moves an exact power of two down a bit and leaves any
    // other value's highest set bit in place.
    return vec3u(32u) - countLeadingZeros(value - vec3u(1u));
}

/// Returns `ceil(log2(value))`: the exponent of the smallest power of two that is
/// greater than or equal to `value`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be positive. Results range from `0` to `31`.
/// The result for zero or a negative value is unspecified.
///
/// @family ceil_log2
/// @variant type=vec4i
@must_use public fn ceil_log2_vec4i(value: vec4i) -> vec4i {
    // The bit length of `value - 1` is `ceil(log2(value))` for every `value >= 1`:
    // subtracting one moves an exact power of two down a bit and leaves any
    // other value's highest set bit in place.
    return vec4i(32i) - countLeadingZeros(value - vec4i(1i));
}

/// Returns `ceil(log2(value))`: the exponent of the smallest power of two that is
/// greater than or equal to `value`. Vectors work on each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `value` to be nonzero. Results range from `0` to `32`;
/// values above 2^31 = `2147483648` return `32`.
/// The result for zero is unspecified.
///
/// @family ceil_log2
/// @variant type=vec4u
@must_use public fn ceil_log2_vec4u(value: vec4u) -> vec4u {
    // The bit length of `value - 1` is `ceil(log2(value))` for every `value >= 1`:
    // subtracting one moves an exact power of two down a bit and leaves any
    // other value's highest set bit in place.
    return vec4u(32u) - countLeadingZeros(value - vec4u(1u));
}
