// Generated from src/shaders/bits/interleave.wesl.j2. Do not edit.
//! Combine two or three unsigned components by alternating their bits, or
//! separate a combined value back into its components.
//!
//! Starting at bit `0` (the least significant bit), the combined value takes
//! one bit from `x`, then `y`, then `z` for three components, and repeats.
//! `interleave_2d` packs 16 bits per component into a `u32`; `interleave_3d`
//! packs 10. The matching `deinterleave` functions recover those bits.
//! Higher input bits are ignored, so there is no need to clear them first.
//! The `spread_bits` and `compact_bits` helpers handle one component at a time.
//!
//! **64-bit values**
//!
//! Use `interleave_2d_64` to keep all 32 bits of each component, or
//! `interleave_3d_64` to keep 21 bits per component. Their matching
//! `deinterleave` functions recover the retained bits.
//!
//! WGSL has no 64-bit integer type. These functions represent a 64-bit value
//! as `vec2u(low word, high word)`, matching `math::integer::wide`.
//! Each word holds 32 bits: `x` holds bits `0` to `31`, and `y` holds bits
//! `32` to `63`. These two words store the combined value, not the original
//! coordinate components.
//!
//! Compare these values with `math::integer::wide::cmp_u64`, which checks
//! the high word first. `cmp_lexicographic_vec2u` checks the low word first
//! and can give the wrong numerical order.
//! For sorting in two 32-bit passes, sort by the low word first, then by the
//! high word. The second sort must be stable: it must preserve the order of
//! values whose high words are equal.

// Provenance: original Nibe code using shifts and masks to move bits between
// the documented input and output positions.

/// Returns the low 16 bits of `value` with a zero between each pair of bits.
/// Bit `i` moves to bit `2 * i`: for example, `0x3` becomes `0x5`.
///
/// Uses input bits `0` to `15`; bits `16` to `31` are ignored and need not be
/// zero. Only even output bits (`0`, `2`, ..., `30`) can be set.
/// This places the bits at component `x`'s positions in a two-component value,
/// where `x` owns the least significant bit and `y` owns the next bit.
@must_use public fn spread_bits_2d(value: u32) -> u32 {
    // Discard unused input bits, then shift and mask to leave one zero between bits.
    var bits = value & 0x0000FFFFu;
    bits = (bits | (bits << 8u)) & 0x00FF00FFu;
    bits = (bits | (bits << 4u)) & 0x0F0F0F0Fu;
    bits = (bits | (bits << 2u)) & 0x33333333u;
    bits = (bits | (bits << 1u)) & 0x55555555u;
    return bits;
}

/// Returns the even bits of `value` packed into the low 16 bits.
/// Bit `2 * i` moves to bit `i`: for example, `0x5` becomes `0x3`.
///
/// Uses input bits `0`, `2`, ..., `30`; odd bits are ignored and need not be
/// zero. Only output bits `0` to `15` can be set.
/// These are component `x`'s bits in a two-component value, where `x` owns the
/// least significant bit and `y` owns the next bit.
///
/// Compacting a value returned by `spread_bits_2d` recovers the original low
/// 16 bits. Spreading a compacted value preserves only the original even bits.
@must_use public fn compact_bits_2d(value: u32) -> u32 {
    // Keep the even input bits, then shift and mask to bring them together.
    var bits = value & 0x55555555u;
    bits = (bits | (bits >> 1u)) & 0x33333333u;
    bits = (bits | (bits >> 2u)) & 0x0F0F0F0Fu;
    bits = (bits | (bits >> 4u)) & 0x00FF00FFu;
    bits = (bits | (bits >> 8u)) & 0x0000FFFFu;
    return bits;
}

/// Returns the low 10 bits of `value` with two zeros between each pair of bits.
/// Bit `i` moves to bit `3 * i`: for example, `0x3` becomes `0x9`.
///
/// Uses input bits `0` to `9`; bits `10` to `31` are ignored and need not be
/// zero. Only output bits `0`, `3`, ..., `27` can be set.
/// This places the bits at component `x`'s positions in a three-component value,
/// where `x` owns the least significant bit, followed by `y`, then `z`.
@must_use public fn spread_bits_3d(value: u32) -> u32 {
    // Discard unused input bits, then shift and mask to leave two zeros between bits.
    var bits = value & 0x000003FFu;
    bits = (bits | (bits << 16u)) & 0x030000FFu;
    bits = (bits | (bits << 8u)) & 0x0300F00Fu;
    bits = (bits | (bits << 4u)) & 0x030C30C3u;
    bits = (bits | (bits << 2u)) & 0x09249249u;
    return bits;
}

/// Returns bits `0`, `3`, ..., `27` of `value` packed into the low 10 bits.
/// Bit `3 * i` moves to bit `i`: for example, `0x9` becomes `0x3`.
///
/// Uses only those ten input bits; all others, including bits `30` and `31`,
/// are ignored and need not be zero. Only output bits `0` to `9` can be set.
/// These are component `x`'s bits in a three-component value, where `x` owns the
/// least significant bit, followed by `y`, then `z`.
///
/// Compacting a value returned by `spread_bits_3d` recovers the original low
/// 10 bits. Spreading a compacted value preserves only the original bits
/// `0`, `3`, ..., `27`.
@must_use public fn compact_bits_3d(value: u32) -> u32 {
    // Keep input bits `0`, `3`, ..., `27`, then shift and mask to bring them together.
    var bits = value & 0x09249249u;
    bits = (bits | (bits >> 2u)) & 0x030C30C3u;
    bits = (bits | (bits >> 4u)) & 0x0300F00Fu;
    bits = (bits | (bits >> 8u)) & 0x030000FFu;
    bits = (bits | (bits >> 16u)) & 0x000003FFu;
    return bits;
}

/// Returns a `u32` containing alternating bits from `value.x` and `value.y`.
/// Component `x` owns the least significant bit, followed by `y`: bit `i` of
/// `x` becomes output bit `2 * i`, and bit `i` of `y` becomes bit `2 * i + 1`.
/// For example, `vec2u(3u, 5u)` becomes `0x27`.
///
/// Uses bits `0` to `15` of each component; bits `16` to `31` are ignored and
/// need not be zero. Any of the 32 output bits can be set.
///
/// @family interleave
/// @variant type=vec2u
@must_use public fn interleave_2d(value: vec2u) -> u32 {
    return spread_bits_2d(value.x) | (spread_bits_2d(value.y) << 1u);
}

/// Returns a `u32` containing alternating bits from `value.x`, `value.y`,
/// and `value.z`. Component `x` owns the least significant bit, followed by `y`,
/// then `z`: bit `i` of each component becomes output bit `3 * i`, `3 * i + 1`,
/// and `3 * i + 2`, respectively. For example, `vec3u(3u, 5u, 6u)` becomes `0x1AB`.
///
/// Uses bits `0` to `9` of each component; bits `10` to `31` are ignored and
/// need not be zero. Only output bits `0` to `29` can be set; bits `30` and `31`
/// are always zero.
///
/// @family interleave
/// @variant type=vec3u
@must_use public fn interleave_3d(value: vec3u) -> u32 {
    return spread_bits_3d(value.x) | (spread_bits_3d(value.y) << 1u)
        | (spread_bits_3d(value.z) << 2u);
}

/// Returns two components by separating the alternating bits of `value`.
/// Component `x` takes the least significant bit, followed by `y`: input bit
/// `2 * i` becomes bit `i` of `x`, and input bit `2 * i + 1` becomes bit `i`
/// of `y`. For example, `0x27` becomes `vec2u(3u, 5u)`.
///
/// Uses all 32 input bits; none are ignored or required to be zero.
/// Only bits `0` to `15` of each output component can be set.
///
/// Deinterleaving a value returned by `interleave_2d` recovers the low 16 bits
/// of each original component. Interleaving this function's result recovers
/// `value` unchanged.
///
/// @family deinterleave
/// @variant type=vec2u
@must_use public fn deinterleave_2d(value: u32) -> vec2u {
    return vec2u(compact_bits_2d(value), compact_bits_2d(value >> 1u));
}

/// Returns three components by separating the alternating bits of `value`.
/// Component `x` takes the least significant bit, followed by `y`, then `z`:
/// input bits `3 * i`, `3 * i + 1`, and `3 * i + 2` become bit `i` of `x`, `y`,
/// and `z`, respectively. For example, `0x1AB` becomes `vec3u(3u, 5u, 6u)`.
///
/// Uses input bits `0` to `29`; bits `30` and `31` are ignored and need not be
/// zero. Only bits `0` to `9` of each output component can be set.
///
/// Deinterleaving a value returned by `interleave_3d` recovers the low 10 bits
/// of each original component. Interleaving this function's result recovers
/// only bits `0` to `29` of `value`.
///
/// @family deinterleave
/// @variant type=vec3u
@must_use public fn deinterleave_3d(value: u32) -> vec3u {
    return vec3u(
            compact_bits_3d(value),
            compact_bits_3d(value >> 1u),
            compact_bits_3d(value >> 2u),
        );
}

// Shifts `vec2u(low word, high word)` left, carrying bits into the high word.
// `amount` must be from `1` to `31`; bits past position `63` are discarded.
fn shift_left_64(value: vec2u, amount: u32) -> vec2u {
    return vec2u(value.x << amount, (value.y << amount) | (value.x >> (32u - amount)));
}

// Shifts `vec2u(low word, high word)` right, carrying bits into the low word.
// `amount` must be from `1` to `31`; bits past position `0` are discarded.
fn shift_right_64(value: vec2u, amount: u32) -> vec2u {
    return vec2u((value.x >> amount) | (value.y << (32u - amount)), value.y >> amount);
}

/// Returns a 64-bit value with one zero between each of the 32 bits of `value`.
/// Bit `i` moves to bit `2 * i`, leaving the odd bits zero. For example,
/// `0x3` becomes `vec2u(0x5u, 0u)`.
///
/// The result is `vec2u(low word, high word)`. Only bits `0`, `2`, ..., `62`
/// can be set. These are the positions used for `x` by `interleave_2d_64`.
/// Use `compact_bits_2d_64` to recover `value`.
@must_use public fn spread_bits_2d_64(value: u32) -> vec2u {
    // Spread each 16-bit half into its own 32-bit word.
    return vec2u(spread_bits_2d(value), spread_bits_2d(value >> 16u));
}

/// Returns the even bits of a 64-bit `value` packed into a `u32`.
/// Pass `value` as `vec2u(low word, high word)`. Input bits `0`, `2`, ..., `62`
/// become output bits `0` to `31`, in order. Odd input bits are ignored.
/// For example, `vec2u(0x5u, 0u)` becomes `0x3`.
///
/// This extracts the `x` component of an `interleave_2d_64` result.
/// It also reverses `spread_bits_2d_64`, recovering all 32 original bits.
@must_use public fn compact_bits_2d_64(value: vec2u) -> u32 {
    // Pack 16 even bits from each word, then join the two halves.
    return compact_bits_2d(value.x) | (compact_bits_2d(value.y) << 16u);
}

/// Returns a 64-bit value with two zeros between each of the low 21 bits
/// of `value`. Bit `i` moves to bit `3 * i`; all other output bits are zero.
/// For example, `0x3` becomes `vec2u(0x9u, 0u)`.
///
/// Input bits `21` to `31` are ignored. The result is
/// `vec2u(low word, high word)`, with only bits `0`, `3`, ..., `60` used.
/// These are the positions used for `x` by `interleave_3d_64`.
/// Use `compact_bits_3d_64` to recover the original low 21 bits.
@must_use public fn spread_bits_3d_64(value: u32) -> vec2u {
    // The low word holds 11 input bits, spaced three positions apart.
    // `spread_bits_3d` handles ten; place input bit `10` at bit `30` separately.
    let low = spread_bits_3d(value) | ((value & 0x400u) << 20u);

    // Place input bits `11` to `20` at high-word bits `1`, `4`, ..., `28`
    // (bits `33`, `36`, ..., `60` of the full value).
    let high = spread_bits_3d(value >> 11u) << 1u;
    return vec2u(low, high);
}

/// Returns bits `0`, `3`, ..., `60` of a 64-bit `value` packed into a `u32`.
/// Pass `value` as `vec2u(low word, high word)`. The selected bits become
/// output bits `0` to `20`, in order; higher output bits are zero.
/// All other input bits, including bits `61` to `63`, are ignored.
/// For example, `vec2u(0x9u, 0u)` becomes `0x3`.
///
/// This extracts the `x` component of an `interleave_3d_64` result.
/// It also reverses `spread_bits_3d_64`, recovering the original low 21 bits.
@must_use public fn compact_bits_3d_64(value: vec2u) -> u32 {
    // Recover 11 bits from the low word. `compact_bits_3d` handles ten;
    // move low-word bit `30` to output bit `10` separately.
    let low = compact_bits_3d(value.x) | ((value.x >> 20u) & 0x400u);

    // Pack high-word bits `1`, `4`, ..., `28` above the first 11 output bits.
    let high = compact_bits_3d(value.y >> 1u) << 11u;
    return low | high;
}

/// Returns a 64-bit value containing alternating bits from `value.x` and
/// `value.y`. All 32 bits of each component are kept: bit `i` of `x` becomes
/// bit `2 * i`, and bit `i` of `y` becomes bit `2 * i + 1`.
///
/// The result is `vec2u(low word, high word)`, and any of its 64 bits can be
/// set. For example, `vec2u(3u, 5u)` becomes `vec2u(0x27u, 0u)`.
/// Use `deinterleave_2d_64` to recover both original components.
///
/// @family interleave_64
/// @variant type=vec2u
@must_use public fn interleave_2d_64(value: vec2u) -> vec2u {
    // Interleave the low halves into one word and the high halves into another.
    return vec2u(interleave_2d(value), interleave_2d(value >> vec2u(16u)));
}

/// Returns a 64-bit value containing alternating bits from `value.x`,
/// `value.y`, and `value.z`. Bit `i` of each component becomes bit `3 * i`,
/// `3 * i + 1`, and `3 * i + 2`, respectively.
///
/// Only the low 21 bits of each component are kept; bits `21` to `31` are
/// ignored. The result is `vec2u(low word, high word)`. Bits `0` to `62`
/// can be set, and bit `63` is always zero.
/// For example, `vec3u(3u, 5u, 6u)` becomes `vec2u(0x1ABu, 0u)`.
/// Use `deinterleave_3d_64` to recover the low 21 bits of each component.
///
/// @family interleave_64
/// @variant type=vec3u
@must_use public fn interleave_3d_64(value: vec3u) -> vec2u {
    let x_bits = spread_bits_3d_64(value.x);
    let y_bits = shift_left_64(spread_bits_3d_64(value.y), 1u);
    let z_bits = shift_left_64(spread_bits_3d_64(value.z), 2u);
    return x_bits | y_bits | z_bits;
}

/// Returns two 32-bit components by separating the alternating bits of a
/// 64-bit `value`. Pass `value` as `vec2u(low word, high word)`.
/// Input bit `2 * i` becomes bit `i` of `x`, and input bit `2 * i + 1`
/// becomes bit `i` of `y`. All 64 input bits are used.
/// For example, `vec2u(0x27u, 0u)` becomes `vec2u(3u, 5u)`.
///
/// This reverses `interleave_2d_64`, recovering both original components.
/// Calling `interleave_2d_64` on this result recovers `value` unchanged.
///
/// @family deinterleave_64
/// @variant type=vec2u
@must_use public fn deinterleave_2d_64(value: vec2u) -> vec2u {
    // Recover each component's low and high halves from the corresponding words.
    return deinterleave_2d(value.x) | (deinterleave_2d(value.y) << vec2u(16u));
}

/// Returns three 21-bit components by separating the alternating bits of a
/// 64-bit `value`. Pass `value` as `vec2u(low word, high word)`.
/// Input bits `3 * i`, `3 * i + 1`, and `3 * i + 2` become bit `i` of `x`,
/// `y`, and `z`, respectively. Input bit `63` is ignored, and bits `21`
/// to `31` of each output component are zero.
/// For example, `vec2u(0x1ABu, 0u)` becomes `vec3u(3u, 5u, 6u)`.
///
/// This reverses `interleave_3d_64`, recovering the low 21 bits of each
/// original component. Calling `interleave_3d_64` on this result recovers
/// bits `0` to `62` of `value`, with bit `63` cleared.
///
/// @family deinterleave_64
/// @variant type=vec3u
@must_use public fn deinterleave_3d_64(value: vec2u) -> vec3u {
    return vec3u(
            compact_bits_3d_64(value),
            compact_bits_3d_64(shift_right_64(value, 1u)),
            compact_bits_3d_64(shift_right_64(value, 2u)),
        );
}
