// Generated from src/shaders/bits/mask.wesl.j2. Do not edit.
//! Bit masks, rotation, and alignment for unsigned integers.
//!
//! `low_mask` builds a mask of the lowest `n` bits. `rotate_left` and `rotate_right`
//! rotate bits, moving the bits shifted out of one end back in at the other.
//! `align_down` and `align_up` round a value to a multiple of any nonzero
//! alignment; `align_down_pow2` and `align_up_pow2` do the same faster when the
//! alignment is a power of two.
//!
//! Every function works on `u32` and on vectors of `u32`. Vector variants take a
//! vector for every argument and treat each component separately, so each lane
//! can use a different bit count, rotation amount, or alignment.

/// Returns a mask with the lowest `n` bits set and all other bits clear.
/// For example, `n = 4` returns `0xF`; `n = 0` returns `0`; `n = 32` returns `0xFFFFFFFF`.
/// Vectors build a separate mask for each component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `n`; values of `n` above 32 also return `0xFFFFFFFF`.
///
/// @family low_mask
/// @variant type=u32
@must_use public fn low_mask_u32(n: u32) -> u32 {
    // Shifting by 32 or more is not a portable way to get zero, so keep the
    // shift amount below 32 and choose all ones separately for `n >= 32`.
    let partial = (1u << (n & 31u)) - 1u;
    return select(partial, 4294967295u, n >= 32u);
}

/// Returns a mask with the lowest `n` bits set and all other bits clear.
/// For example, `n = 4` returns `0xF`; `n = 0` returns `0`; `n = 32` returns `0xFFFFFFFF`.
/// Vectors build a separate mask for each component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `n`; values of `n` above 32 also return `0xFFFFFFFF`.
///
/// @family low_mask
/// @variant type=vec2u
@must_use public fn low_mask_vec2u(n: vec2u) -> vec2u {
    // Shifting by 32 or more is not a portable way to get zero, so keep the
    // shift amount below 32 and choose all ones separately for `n >= 32`.
    let partial = (vec2u(1u) << (n & vec2u(31u))) - vec2u(1u);
    return select(partial, vec2u(4294967295u), n >= vec2u(32u));
}

/// Returns a mask with the lowest `n` bits set and all other bits clear.
/// For example, `n = 4` returns `0xF`; `n = 0` returns `0`; `n = 32` returns `0xFFFFFFFF`.
/// Vectors build a separate mask for each component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `n`; values of `n` above 32 also return `0xFFFFFFFF`.
///
/// @family low_mask
/// @variant type=vec3u
@must_use public fn low_mask_vec3u(n: vec3u) -> vec3u {
    // Shifting by 32 or more is not a portable way to get zero, so keep the
    // shift amount below 32 and choose all ones separately for `n >= 32`.
    let partial = (vec3u(1u) << (n & vec3u(31u))) - vec3u(1u);
    return select(partial, vec3u(4294967295u), n >= vec3u(32u));
}

/// Returns a mask with the lowest `n` bits set and all other bits clear.
/// For example, `n = 4` returns `0xF`; `n = 0` returns `0`; `n = 32` returns `0xFFFFFFFF`.
/// Vectors build a separate mask for each component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `n`; values of `n` above 32 also return `0xFFFFFFFF`.
///
/// @family low_mask
/// @variant type=vec4u
@must_use public fn low_mask_vec4u(n: vec4u) -> vec4u {
    // Shifting by 32 or more is not a portable way to get zero, so keep the
    // shift amount below 32 and choose all ones separately for `n >= 32`.
    let partial = (vec4u(1u) << (n & vec4u(31u))) - vec4u(1u);
    return select(partial, vec4u(4294967295u), n >= vec4u(32u));
}

/// Rotates the bits of `value` left (toward the most significant bit) by `amount`.
/// Bits shifted out at the top reappear at the bottom. For example, rotating
/// `0x80000001` left by `1` returns `0x00000003`.
/// Vectors rotate each component by the matching component of `amount`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `amount`. Rotation repeats every 32 bits, so an amount of `32` or
/// more rotates by `amount % 32`; amounts `0` and `32` return `value` unchanged.
///
/// @family rotate_left
/// @variant type=u32
@must_use public fn rotate_left_u32(value: u32, amount: u32) -> u32 {
    // Both shift amounts stay in `0..=31`. When `amount % 32` is `0`, both are `0` and
    // the result is `value | value`.
    let left = amount & 31u;
    let right = (32u - amount) & 31u;
    return (value << left) | (value >> right);
}

/// Rotates the bits of `value` left (toward the most significant bit) by `amount`.
/// Bits shifted out at the top reappear at the bottom. For example, rotating
/// `0x80000001` left by `1` returns `0x00000003`.
/// Vectors rotate each component by the matching component of `amount`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `amount`. Rotation repeats every 32 bits, so an amount of `32` or
/// more rotates by `amount % 32`; amounts `0` and `32` return `value` unchanged.
///
/// @family rotate_left
/// @variant type=vec2u
@must_use public fn rotate_left_vec2u(value: vec2u, amount: vec2u) -> vec2u {
    // Both shift amounts stay in `0..=31`. When `amount % 32` is `0`, both are `0` and
    // the result is `value | value`.
    let left = amount & vec2u(31u);
    let right = (vec2u(32u) - amount) & vec2u(31u);
    return (value << left) | (value >> right);
}

/// Rotates the bits of `value` left (toward the most significant bit) by `amount`.
/// Bits shifted out at the top reappear at the bottom. For example, rotating
/// `0x80000001` left by `1` returns `0x00000003`.
/// Vectors rotate each component by the matching component of `amount`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `amount`. Rotation repeats every 32 bits, so an amount of `32` or
/// more rotates by `amount % 32`; amounts `0` and `32` return `value` unchanged.
///
/// @family rotate_left
/// @variant type=vec3u
@must_use public fn rotate_left_vec3u(value: vec3u, amount: vec3u) -> vec3u {
    // Both shift amounts stay in `0..=31`. When `amount % 32` is `0`, both are `0` and
    // the result is `value | value`.
    let left = amount & vec3u(31u);
    let right = (vec3u(32u) - amount) & vec3u(31u);
    return (value << left) | (value >> right);
}

/// Rotates the bits of `value` left (toward the most significant bit) by `amount`.
/// Bits shifted out at the top reappear at the bottom. For example, rotating
/// `0x80000001` left by `1` returns `0x00000003`.
/// Vectors rotate each component by the matching component of `amount`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `amount`. Rotation repeats every 32 bits, so an amount of `32` or
/// more rotates by `amount % 32`; amounts `0` and `32` return `value` unchanged.
///
/// @family rotate_left
/// @variant type=vec4u
@must_use public fn rotate_left_vec4u(value: vec4u, amount: vec4u) -> vec4u {
    // Both shift amounts stay in `0..=31`. When `amount % 32` is `0`, both are `0` and
    // the result is `value | value`.
    let left = amount & vec4u(31u);
    let right = (vec4u(32u) - amount) & vec4u(31u);
    return (value << left) | (value >> right);
}

/// Rotates the bits of `value` right (toward the least significant bit) by `amount`.
/// Bits shifted out at the bottom reappear at the top. For example, rotating
/// `0x80000001` right by `1` returns `0xC0000000`.
/// Vectors rotate each component by the matching component of `amount`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `amount`. Rotation repeats every 32 bits, so an amount of `32` or
/// more rotates by `amount % 32`; amounts `0` and `32` return `value` unchanged.
///
/// @family rotate_right
/// @variant type=u32
@must_use public fn rotate_right_u32(value: u32, amount: u32) -> u32 {
    // Both shift amounts stay in `0..=31`. When `amount % 32` is `0`, both are `0` and
    // the result is `value | value`.
    let right = amount & 31u;
    let left = (32u - amount) & 31u;
    return (value >> right) | (value << left);
}

/// Rotates the bits of `value` right (toward the least significant bit) by `amount`.
/// Bits shifted out at the bottom reappear at the top. For example, rotating
/// `0x80000001` right by `1` returns `0xC0000000`.
/// Vectors rotate each component by the matching component of `amount`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `amount`. Rotation repeats every 32 bits, so an amount of `32` or
/// more rotates by `amount % 32`; amounts `0` and `32` return `value` unchanged.
///
/// @family rotate_right
/// @variant type=vec2u
@must_use public fn rotate_right_vec2u(value: vec2u, amount: vec2u) -> vec2u {
    // Both shift amounts stay in `0..=31`. When `amount % 32` is `0`, both are `0` and
    // the result is `value | value`.
    let right = amount & vec2u(31u);
    let left = (vec2u(32u) - amount) & vec2u(31u);
    return (value >> right) | (value << left);
}

/// Rotates the bits of `value` right (toward the least significant bit) by `amount`.
/// Bits shifted out at the bottom reappear at the top. For example, rotating
/// `0x80000001` right by `1` returns `0xC0000000`.
/// Vectors rotate each component by the matching component of `amount`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `amount`. Rotation repeats every 32 bits, so an amount of `32` or
/// more rotates by `amount % 32`; amounts `0` and `32` return `value` unchanged.
///
/// @family rotate_right
/// @variant type=vec3u
@must_use public fn rotate_right_vec3u(value: vec3u, amount: vec3u) -> vec3u {
    // Both shift amounts stay in `0..=31`. When `amount % 32` is `0`, both are `0` and
    // the result is `value | value`.
    let right = amount & vec3u(31u);
    let left = (vec3u(32u) - amount) & vec3u(31u);
    return (value >> right) | (value << left);
}

/// Rotates the bits of `value` right (toward the least significant bit) by `amount`.
/// Bits shifted out at the bottom reappear at the top. For example, rotating
/// `0x80000001` right by `1` returns `0xC0000000`.
/// Vectors rotate each component by the matching component of `amount`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `amount`. Rotation repeats every 32 bits, so an amount of `32` or
/// more rotates by `amount % 32`; amounts `0` and `32` return `value` unchanged.
///
/// @family rotate_right
/// @variant type=vec4u
@must_use public fn rotate_right_vec4u(value: vec4u, amount: vec4u) -> vec4u {
    // Both shift amounts stay in `0..=31`. When `amount % 32` is `0`, both are `0` and
    // the result is `value | value`.
    let right = amount & vec4u(31u);
    let left = (vec4u(32u) - amount) & vec4u(31u);
    return (value >> right) | (value << left);
}

/// Rounds `value` down to the nearest multiple of `alignment`, which must be a
/// power of two. For example, `value` `13` with `alignment` `4` returns `12`.
/// Values that are already multiples are returned unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be a power of two (`1`, `2`, `4`, up to
/// `2147483648`). Other alignments, including `0`, give meaningless results; this
/// is not checked. Use `align_down` for alignments that are not powers of two.
///
/// @family align_down_pow2
/// @variant type=u32
@must_use public fn align_down_pow2_u32(value: u32, alignment: u32) -> u32 {
    return value & ~(alignment - 1u);
}

/// Rounds `value` down to the nearest multiple of `alignment`, which must be a
/// power of two. For example, `value` `13` with `alignment` `4` returns `12`.
/// Values that are already multiples are returned unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be a power of two (`1`, `2`, `4`, up to
/// `2147483648`). Other alignments, including `0`, give meaningless results; this
/// is not checked. Use `align_down` for alignments that are not powers of two.
///
/// @family align_down_pow2
/// @variant type=vec2u
@must_use public fn align_down_pow2_vec2u(value: vec2u, alignment: vec2u) -> vec2u {
    return value & ~(alignment - vec2u(1u));
}

/// Rounds `value` down to the nearest multiple of `alignment`, which must be a
/// power of two. For example, `value` `13` with `alignment` `4` returns `12`.
/// Values that are already multiples are returned unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be a power of two (`1`, `2`, `4`, up to
/// `2147483648`). Other alignments, including `0`, give meaningless results; this
/// is not checked. Use `align_down` for alignments that are not powers of two.
///
/// @family align_down_pow2
/// @variant type=vec3u
@must_use public fn align_down_pow2_vec3u(value: vec3u, alignment: vec3u) -> vec3u {
    return value & ~(alignment - vec3u(1u));
}

/// Rounds `value` down to the nearest multiple of `alignment`, which must be a
/// power of two. For example, `value` `13` with `alignment` `4` returns `12`.
/// Values that are already multiples are returned unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be a power of two (`1`, `2`, `4`, up to
/// `2147483648`). Other alignments, including `0`, give meaningless results; this
/// is not checked. Use `align_down` for alignments that are not powers of two.
///
/// @family align_down_pow2
/// @variant type=vec4u
@must_use public fn align_down_pow2_vec4u(value: vec4u, alignment: vec4u) -> vec4u {
    return value & ~(alignment - vec4u(1u));
}

/// Rounds `value` up to the nearest multiple of `alignment`, which must be a
/// power of two. For example, `value` `13` with `alignment` `4` returns `16`.
/// Values that are already multiples are returned unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be a power of two (`1`, `2`, `4`, up to
/// `2147483648`). Other alignments, including `0`, give meaningless results; this
/// is not checked. Use `align_up` for alignments that are not powers of two.
///
/// When the rounded value would exceed `4294967295`, the result wraps around to
/// `0`. This happens only for values above the largest aligned value,
/// `4294967296 - alignment`. A result smaller than `value` signals this overflow.
///
/// @family align_up_pow2
/// @variant type=u32
@must_use public fn align_up_pow2_u32(value: u32, alignment: u32) -> u32 {
    // The sum can wrap, but `alignment` divides 2^32, so masking the wrapped sum
    // still gives the true rounded value modulo 2^32.
    let low_bits = alignment - 1u;
    return (value + low_bits) & ~low_bits;
}

/// Rounds `value` up to the nearest multiple of `alignment`, which must be a
/// power of two. For example, `value` `13` with `alignment` `4` returns `16`.
/// Values that are already multiples are returned unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be a power of two (`1`, `2`, `4`, up to
/// `2147483648`). Other alignments, including `0`, give meaningless results; this
/// is not checked. Use `align_up` for alignments that are not powers of two.
///
/// When the rounded value would exceed `4294967295`, the result wraps around to
/// `0`. This happens only for values above the largest aligned value,
/// `4294967296 - alignment`. A result smaller than `value` signals this overflow.
///
/// @family align_up_pow2
/// @variant type=vec2u
@must_use public fn align_up_pow2_vec2u(value: vec2u, alignment: vec2u) -> vec2u {
    // The sum can wrap, but `alignment` divides 2^32, so masking the wrapped sum
    // still gives the true rounded value modulo 2^32.
    let low_bits = alignment - vec2u(1u);
    return (value + low_bits) & ~low_bits;
}

/// Rounds `value` up to the nearest multiple of `alignment`, which must be a
/// power of two. For example, `value` `13` with `alignment` `4` returns `16`.
/// Values that are already multiples are returned unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be a power of two (`1`, `2`, `4`, up to
/// `2147483648`). Other alignments, including `0`, give meaningless results; this
/// is not checked. Use `align_up` for alignments that are not powers of two.
///
/// When the rounded value would exceed `4294967295`, the result wraps around to
/// `0`. This happens only for values above the largest aligned value,
/// `4294967296 - alignment`. A result smaller than `value` signals this overflow.
///
/// @family align_up_pow2
/// @variant type=vec3u
@must_use public fn align_up_pow2_vec3u(value: vec3u, alignment: vec3u) -> vec3u {
    // The sum can wrap, but `alignment` divides 2^32, so masking the wrapped sum
    // still gives the true rounded value modulo 2^32.
    let low_bits = alignment - vec3u(1u);
    return (value + low_bits) & ~low_bits;
}

/// Rounds `value` up to the nearest multiple of `alignment`, which must be a
/// power of two. For example, `value` `13` with `alignment` `4` returns `16`.
/// Values that are already multiples are returned unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be a power of two (`1`, `2`, `4`, up to
/// `2147483648`). Other alignments, including `0`, give meaningless results; this
/// is not checked. Use `align_up` for alignments that are not powers of two.
///
/// When the rounded value would exceed `4294967295`, the result wraps around to
/// `0`. This happens only for values above the largest aligned value,
/// `4294967296 - alignment`. A result smaller than `value` signals this overflow.
///
/// @family align_up_pow2
/// @variant type=vec4u
@must_use public fn align_up_pow2_vec4u(value: vec4u, alignment: vec4u) -> vec4u {
    // The sum can wrap, but `alignment` divides 2^32, so masking the wrapped sum
    // still gives the true rounded value modulo 2^32.
    let low_bits = alignment - vec4u(1u);
    return (value + low_bits) & ~low_bits;
}

/// Rounds `value` down to the nearest multiple of `alignment`. For example, `value`
/// `13` with `alignment` `5` returns `10`. Values that are already multiples are
/// returned unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be nonzero. Uses an integer
/// remainder; `align_down_pow2` is cheaper when the alignment is a power of two.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` remainder (the amount left
/// over after division). This function returns a wrong result when `value` is a
/// constant from `4294967168` to `4294967294` and `alignment` is known only
/// when the shader runs. `align_down_pow2` is not affected. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family align_down
/// @variant type=u32
@must_use public fn align_down_u32(value: u32, alignment: u32) -> u32 {
    return value - value % alignment;
}

/// Rounds `value` down to the nearest multiple of `alignment`. For example, `value`
/// `13` with `alignment` `5` returns `10`. Values that are already multiples are
/// returned unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be nonzero. Uses an integer
/// remainder; `align_down_pow2` is cheaper when the alignment is a power of two.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` remainder (the amount left
/// over after division). This function returns a wrong result when `value` is a
/// constant from `4294967168` to `4294967294` and `alignment` is known only
/// when the shader runs. `align_down_pow2` is not affected. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family align_down
/// @variant type=vec2u
@must_use public fn align_down_vec2u(value: vec2u, alignment: vec2u) -> vec2u {
    return value - value % alignment;
}

/// Rounds `value` down to the nearest multiple of `alignment`. For example, `value`
/// `13` with `alignment` `5` returns `10`. Values that are already multiples are
/// returned unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be nonzero. Uses an integer
/// remainder; `align_down_pow2` is cheaper when the alignment is a power of two.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` remainder (the amount left
/// over after division). This function returns a wrong result when `value` is a
/// constant from `4294967168` to `4294967294` and `alignment` is known only
/// when the shader runs. `align_down_pow2` is not affected. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family align_down
/// @variant type=vec3u
@must_use public fn align_down_vec3u(value: vec3u, alignment: vec3u) -> vec3u {
    return value - value % alignment;
}

/// Rounds `value` down to the nearest multiple of `alignment`. For example, `value`
/// `13` with `alignment` `5` returns `10`. Values that are already multiples are
/// returned unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be nonzero. Uses an integer
/// remainder; `align_down_pow2` is cheaper when the alignment is a power of two.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` remainder (the amount left
/// over after division). This function returns a wrong result when `value` is a
/// constant from `4294967168` to `4294967294` and `alignment` is known only
/// when the shader runs. `align_down_pow2` is not affected. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family align_down
/// @variant type=vec4u
@must_use public fn align_down_vec4u(value: vec4u, alignment: vec4u) -> vec4u {
    return value - value % alignment;
}

/// Rounds `value` up to the nearest multiple of `alignment`. For example, `value` `13`
/// with `alignment` `5` returns `15`. Values that are already multiples are returned
/// unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be nonzero. Uses an integer
/// remainder; `align_up_pow2` is cheaper when the alignment is a power of two.
///
/// When the rounded value would exceed `4294967295`, the result wraps modulo
/// 2^32, giving a small value less than `alignment`. This happens only for values
/// above the largest multiple of `alignment` that fits in `u32`. A result smaller
/// than `value` signals this overflow.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` remainder (the amount left
/// over after division). This function returns a wrong result when `value` is a
/// constant from `4294967168` to `4294967294` and `alignment` is known only
/// when the shader runs. `align_up_pow2` is not affected. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family align_up
/// @variant type=u32
@must_use public fn align_up_u32(value: u32, alignment: u32) -> u32 {
    // Add only the distance to the next multiple. Unlike the usual
    // `(value + alignment - 1) / alignment * alignment`, nothing wraps unless the
    // rounded result itself is too large.
    let remainder = value % alignment;
    return select(value + (alignment - remainder), value, remainder == 0u);
}

/// Rounds `value` up to the nearest multiple of `alignment`. For example, `value` `13`
/// with `alignment` `5` returns `15`. Values that are already multiples are returned
/// unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be nonzero. Uses an integer
/// remainder; `align_up_pow2` is cheaper when the alignment is a power of two.
///
/// When the rounded value would exceed `4294967295`, the result wraps modulo
/// 2^32, giving a small value less than `alignment`. This happens only for values
/// above the largest multiple of `alignment` that fits in `u32`. A result smaller
/// than `value` signals this overflow.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` remainder (the amount left
/// over after division). This function returns a wrong result when `value` is a
/// constant from `4294967168` to `4294967294` and `alignment` is known only
/// when the shader runs. `align_up_pow2` is not affected. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family align_up
/// @variant type=vec2u
@must_use public fn align_up_vec2u(value: vec2u, alignment: vec2u) -> vec2u {
    // Add only the distance to the next multiple. Unlike the usual
    // `(value + alignment - 1) / alignment * alignment`, nothing wraps unless the
    // rounded result itself is too large.
    let remainder = value % alignment;
    return select(value + (alignment - remainder), value, remainder == vec2u(0u));
}

/// Rounds `value` up to the nearest multiple of `alignment`. For example, `value` `13`
/// with `alignment` `5` returns `15`. Values that are already multiples are returned
/// unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be nonzero. Uses an integer
/// remainder; `align_up_pow2` is cheaper when the alignment is a power of two.
///
/// When the rounded value would exceed `4294967295`, the result wraps modulo
/// 2^32, giving a small value less than `alignment`. This happens only for values
/// above the largest multiple of `alignment` that fits in `u32`. A result smaller
/// than `value` signals this overflow.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` remainder (the amount left
/// over after division). This function returns a wrong result when `value` is a
/// constant from `4294967168` to `4294967294` and `alignment` is known only
/// when the shader runs. `align_up_pow2` is not affected. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family align_up
/// @variant type=vec3u
@must_use public fn align_up_vec3u(value: vec3u, alignment: vec3u) -> vec3u {
    // Add only the distance to the next multiple. Unlike the usual
    // `(value + alignment - 1) / alignment * alignment`, nothing wraps unless the
    // rounded result itself is too large.
    let remainder = value % alignment;
    return select(value + (alignment - remainder), value, remainder == vec3u(0u));
}

/// Rounds `value` up to the nearest multiple of `alignment`. For example, `value` `13`
/// with `alignment` `5` returns `15`. Values that are already multiples are returned
/// unchanged.
/// Vectors round each component to the matching component of `alignment`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of `alignment` to be nonzero. Uses an integer
/// remainder; `align_up_pow2` is cheaper when the alignment is a power of two.
///
/// When the rounded value would exceed `4294967295`, the result wraps modulo
/// 2^32, giving a small value less than `alignment`. This happens only for values
/// above the largest multiple of `alignment` that fits in `u32`. A result smaller
/// than `value` signals this overflow.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` remainder (the amount left
/// over after division). This function returns a wrong result when `value` is a
/// constant from `4294967168` to `4294967294` and `alignment` is known only
/// when the shader runs. `align_up_pow2` is not affected. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family align_up
/// @variant type=vec4u
@must_use public fn align_up_vec4u(value: vec4u, alignment: vec4u) -> vec4u {
    // Add only the distance to the next multiple. Unlike the usual
    // `(value + alignment - 1) / alignment * alignment`, nothing wraps unless the
    // rounded result itself is too large.
    let remainder = value % alignment;
    return select(value + (alignment - remainder), value, remainder == vec4u(0u));
}
