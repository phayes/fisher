// Generated from src/shaders/bits/interleave.wesl.j2. Do not edit.
//! Combine two or three unsigned components in one `u32` by alternating their
//! bits, or split the combined value back into its components.
//!
//! `interleave_2d` uses 16 bits per component; `interleave_3d` uses 10.
//! The matching `deinterleave` functions recover those bits. The `spread_bits`
//! and `compact_bits` helpers move one component's bits apart or together.
//!
//! Bit position `0` is the least significant bit. Component `x` owns this bit,
//! followed by `y`, then `z` when there are three components. This order repeats
//! for each successive bit of the components. Unused input bits are ignored;
//! callers do not need to clear them first.

// Provenance: original Fisher code using shifts and masks to move bits between
// the documented input and output positions.

/// Returns the low 16 bits of `value` with a zero between each pair of bits.
/// Bit `i` moves to bit `2 * i`: for example, `0x3` becomes `0x5`.
///
/// Uses input bits `0` to `15`; bits `16` to `31` are ignored and need not be
/// zero. Only even output bits (`0`, `2`, ..., `30`) can be set.
/// This places the bits at component `x`'s positions in a two-component value,
/// where `x` owns the least significant bit and `y` owns the next bit.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
/// Invocation-local; available in all shader stages. Uses no shared resources.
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
