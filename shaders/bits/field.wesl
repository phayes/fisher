// Generated from src/shaders/bits/field.wesl.j2. Do not edit.
//! Reorder bytes and bits, count whether set bits are odd or even, and select or
//! remove the lowest set bit in unsigned integers.
//!
//! A set bit is a bit whose value is `1`. The lowest bit is the rightmost bit in
//! binary notation, also called the least significant bit.
//!
//! `swap_bytes` reverses byte order; `reverse_low_bits` reverses a chosen number
//! of bits starting at the lowest bit. `parity` reports whether the number of set
//! bits is odd or even. `isolate_lowest_set` keeps only the lowest set bit, while
//! `clear_lowest_set` removes it, which is useful when processing set bits in turn.
//!
//! Every function works on `u32` and vectors of `u32`. Vector variants operate
//! on each component separately; `reverse_low_bits` takes a matching vector of
//! bit counts so each component can use a different count.

import fisher::bits::mask::low_mask_u32;

import fisher::bits::mask::low_mask_vec2u;

import fisher::bits::mask::low_mask_vec3u;

import fisher::bits::mask::low_mask_vec4u;

/// Returns `value` with its four bytes in reverse order. Each byte is a group of
/// eight bits; the order of bits within each byte stays the same. For example,
/// `0x12345678` returns `0x78563412`. Use this to swap between little-endian and
/// big-endian byte order when reading or writing data.
/// Vectors reverse the byte order of each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family swap_bytes
/// @variant type=u32
@must_use public fn swap_bytes_u32(value: u32) -> u32 {
    let outer = (value << 24u) | (value >> 24u);
    let inner_up = (value << 8u) & 16711680u;
    let inner_down = (value >> 8u) & 65280u;
    return outer | inner_up | inner_down;
}

/// Returns `value` with its four bytes in reverse order. Each byte is a group of
/// eight bits; the order of bits within each byte stays the same. For example,
/// `0x12345678` returns `0x78563412`. Use this to swap between little-endian and
/// big-endian byte order when reading or writing data.
/// Vectors reverse the byte order of each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family swap_bytes
/// @variant type=vec2u
@must_use public fn swap_bytes_vec2u(value: vec2u) -> vec2u {
    let outer = (value << vec2u(24u)) | (value >> vec2u(24u));
    let inner_up = (value << vec2u(8u)) & vec2u(16711680u);
    let inner_down = (value >> vec2u(8u)) & vec2u(65280u);
    return outer | inner_up | inner_down;
}

/// Returns `value` with its four bytes in reverse order. Each byte is a group of
/// eight bits; the order of bits within each byte stays the same. For example,
/// `0x12345678` returns `0x78563412`. Use this to swap between little-endian and
/// big-endian byte order when reading or writing data.
/// Vectors reverse the byte order of each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family swap_bytes
/// @variant type=vec3u
@must_use public fn swap_bytes_vec3u(value: vec3u) -> vec3u {
    let outer = (value << vec3u(24u)) | (value >> vec3u(24u));
    let inner_up = (value << vec3u(8u)) & vec3u(16711680u);
    let inner_down = (value >> vec3u(8u)) & vec3u(65280u);
    return outer | inner_up | inner_down;
}

/// Returns `value` with its four bytes in reverse order. Each byte is a group of
/// eight bits; the order of bits within each byte stays the same. For example,
/// `0x12345678` returns `0x78563412`. Use this to swap between little-endian and
/// big-endian byte order when reading or writing data.
/// Vectors reverse the byte order of each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family swap_bytes
/// @variant type=vec4u
@must_use public fn swap_bytes_vec4u(value: vec4u) -> vec4u {
    let outer = (value << vec4u(24u)) | (value >> vec4u(24u));
    let inner_up = (value << vec4u(8u)) & vec4u(16711680u);
    let inner_down = (value >> vec4u(8u)) & vec4u(65280u);
    return outer | inner_up | inner_down;
}

/// Returns `value` with its lowest `count` bits in reverse order. Bit positions
/// start at `0` for the rightmost bit. Bits at position `count` and above are
/// unchanged. For example, `value = 0xA6` (binary `1010_0110`) with `count = 3`
/// returns `0xA3` (binary `1010_0011`): the lowest three bits change from `110`
/// to `011`.
/// Vectors reverse each component using the matching component of `count`.
///
/// For a fast Fourier transform that uses bit-reversed ordering of `2^count`
/// elements, pass an element's index as `value` to get its reordered index.
/// An index below `2^count` maps to another index below `2^count`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value` and `count`. A count of `0` or `1` returns `value`
/// unchanged. A count of `32` or more reverses all 32 bits.
///
/// @family reverse_low_bits
/// @variant type=u32
@must_use public fn reverse_low_bits_u32(value: u32, count: u32) -> u32 {
    // Reverse all bits, then shift the chosen bits back to the lowest positions.
    // Keep the shift below 32; for a zero count, the mask below discards the result.
    let width = min(count, 32u);
    let reversed = reverseBits(value) >> ((32u - width) & 31u);

    // Replace only the chosen low bits, preserving all higher bits from `value`.
    let field = low_mask_u32(width);
    return (value & ~field) | (reversed & field);
}

/// Returns `value` with its lowest `count` bits in reverse order. Bit positions
/// start at `0` for the rightmost bit. Bits at position `count` and above are
/// unchanged. For example, `value = 0xA6` (binary `1010_0110`) with `count = 3`
/// returns `0xA3` (binary `1010_0011`): the lowest three bits change from `110`
/// to `011`.
/// Vectors reverse each component using the matching component of `count`.
///
/// For a fast Fourier transform that uses bit-reversed ordering of `2^count`
/// elements, pass an element's index as `value` to get its reordered index.
/// An index below `2^count` maps to another index below `2^count`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value` and `count`. A count of `0` or `1` returns `value`
/// unchanged. A count of `32` or more reverses all 32 bits.
///
/// @family reverse_low_bits
/// @variant type=vec2u
@must_use public fn reverse_low_bits_vec2u(value: vec2u, count: vec2u) -> vec2u {
    // Reverse all bits, then shift the chosen bits back to the lowest positions.
    // Keep the shift below 32; for a zero count, the mask below discards the result.
    let width = min(count, vec2u(32u));
    let reversed = reverseBits(value) >> ((vec2u(32u) - width) & vec2u(31u));

    // Replace only the chosen low bits, preserving all higher bits from `value`.
    let field = low_mask_vec2u(width);
    return (value & ~field) | (reversed & field);
}

/// Returns `value` with its lowest `count` bits in reverse order. Bit positions
/// start at `0` for the rightmost bit. Bits at position `count` and above are
/// unchanged. For example, `value = 0xA6` (binary `1010_0110`) with `count = 3`
/// returns `0xA3` (binary `1010_0011`): the lowest three bits change from `110`
/// to `011`.
/// Vectors reverse each component using the matching component of `count`.
///
/// For a fast Fourier transform that uses bit-reversed ordering of `2^count`
/// elements, pass an element's index as `value` to get its reordered index.
/// An index below `2^count` maps to another index below `2^count`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value` and `count`. A count of `0` or `1` returns `value`
/// unchanged. A count of `32` or more reverses all 32 bits.
///
/// @family reverse_low_bits
/// @variant type=vec3u
@must_use public fn reverse_low_bits_vec3u(value: vec3u, count: vec3u) -> vec3u {
    // Reverse all bits, then shift the chosen bits back to the lowest positions.
    // Keep the shift below 32; for a zero count, the mask below discards the result.
    let width = min(count, vec3u(32u));
    let reversed = reverseBits(value) >> ((vec3u(32u) - width) & vec3u(31u));

    // Replace only the chosen low bits, preserving all higher bits from `value`.
    let field = low_mask_vec3u(width);
    return (value & ~field) | (reversed & field);
}

/// Returns `value` with its lowest `count` bits in reverse order. Bit positions
/// start at `0` for the rightmost bit. Bits at position `count` and above are
/// unchanged. For example, `value = 0xA6` (binary `1010_0110`) with `count = 3`
/// returns `0xA3` (binary `1010_0011`): the lowest three bits change from `110`
/// to `011`.
/// Vectors reverse each component using the matching component of `count`.
///
/// For a fast Fourier transform that uses bit-reversed ordering of `2^count`
/// elements, pass an element's index as `value` to get its reordered index.
/// An index below `2^count` maps to another index below `2^count`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value` and `count`. A count of `0` or `1` returns `value`
/// unchanged. A count of `32` or more reverses all 32 bits.
///
/// @family reverse_low_bits
/// @variant type=vec4u
@must_use public fn reverse_low_bits_vec4u(value: vec4u, count: vec4u) -> vec4u {
    // Reverse all bits, then shift the chosen bits back to the lowest positions.
    // Keep the shift below 32; for a zero count, the mask below discards the result.
    let width = min(count, vec4u(32u));
    let reversed = reverseBits(value) >> ((vec4u(32u) - width) & vec4u(31u));

    // Replace only the chosen low bits, preserving all higher bits from `value`.
    let field = low_mask_vec4u(width);
    return (value & ~field) | (reversed & field);
}

/// Returns `1` if `value` contains an odd number of `1` bits, or `0` if it contains
/// an even number. This odd-or-even result is called parity. For example, `0x7`
/// (binary `111`) returns `1`, while `0x3` (binary `11`) and `0` both return `0`.
/// Vectors return a separate parity result for each component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family parity
/// @variant type=u32
@must_use public fn parity_u32(value: u32) -> u32 {
    return countOneBits(value) & 1u;
}

/// Returns `1` if `value` contains an odd number of `1` bits, or `0` if it contains
/// an even number. This odd-or-even result is called parity. For example, `0x7`
/// (binary `111`) returns `1`, while `0x3` (binary `11`) and `0` both return `0`.
/// Vectors return a separate parity result for each component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family parity
/// @variant type=vec2u
@must_use public fn parity_vec2u(value: vec2u) -> vec2u {
    return countOneBits(value) & vec2u(1u);
}

/// Returns `1` if `value` contains an odd number of `1` bits, or `0` if it contains
/// an even number. This odd-or-even result is called parity. For example, `0x7`
/// (binary `111`) returns `1`, while `0x3` (binary `11`) and `0` both return `0`.
/// Vectors return a separate parity result for each component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family parity
/// @variant type=vec3u
@must_use public fn parity_vec3u(value: vec3u) -> vec3u {
    return countOneBits(value) & vec3u(1u);
}

/// Returns `1` if `value` contains an odd number of `1` bits, or `0` if it contains
/// an even number. This odd-or-even result is called parity. For example, `0x7`
/// (binary `111`) returns `1`, while `0x3` (binary `11`) and `0` both return `0`.
/// Vectors return a separate parity result for each component.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family parity
/// @variant type=vec4u
@must_use public fn parity_vec4u(value: vec4u) -> vec4u {
    return countOneBits(value) & vec4u(1u);
}

/// Returns `value` with only its rightmost `1` bit kept; all other bits become
/// `0`. For example, `0x58` (binary `0101_1000`) returns `0x08` (binary `0000_1000`).
/// Returns `0` when `value` is `0`.
/// Vectors keep the lowest set bit of each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family isolate_lowest_set
/// @variant type=u32
@must_use public fn isolate_lowest_set_u32(value: u32) -> u32 {
    // Inverting the bits and adding one leaves only the lowest set bit in common
    // with `value`. For zero, the addition wraps to zero.
    return value & (~value + 1u);
}

/// Returns `value` with only its rightmost `1` bit kept; all other bits become
/// `0`. For example, `0x58` (binary `0101_1000`) returns `0x08` (binary `0000_1000`).
/// Returns `0` when `value` is `0`.
/// Vectors keep the lowest set bit of each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family isolate_lowest_set
/// @variant type=vec2u
@must_use public fn isolate_lowest_set_vec2u(value: vec2u) -> vec2u {
    // Inverting the bits and adding one leaves only the lowest set bit in common
    // with `value`. For zero, the addition wraps to zero.
    return value & (~value + vec2u(1u));
}

/// Returns `value` with only its rightmost `1` bit kept; all other bits become
/// `0`. For example, `0x58` (binary `0101_1000`) returns `0x08` (binary `0000_1000`).
/// Returns `0` when `value` is `0`.
/// Vectors keep the lowest set bit of each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family isolate_lowest_set
/// @variant type=vec3u
@must_use public fn isolate_lowest_set_vec3u(value: vec3u) -> vec3u {
    // Inverting the bits and adding one leaves only the lowest set bit in common
    // with `value`. For zero, the addition wraps to zero.
    return value & (~value + vec3u(1u));
}

/// Returns `value` with only its rightmost `1` bit kept; all other bits become
/// `0`. For example, `0x58` (binary `0101_1000`) returns `0x08` (binary `0000_1000`).
/// Returns `0` when `value` is `0`.
/// Vectors keep the lowest set bit of each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family isolate_lowest_set
/// @variant type=vec4u
@must_use public fn isolate_lowest_set_vec4u(value: vec4u) -> vec4u {
    // Inverting the bits and adding one leaves only the lowest set bit in common
    // with `value`. For zero, the addition wraps to zero.
    return value & (~value + vec4u(1u));
}

/// Returns `value` with its rightmost `1` bit changed to `0`, leaving all other
/// bits unchanged. For example, `0x58` (binary `0101_1000`) returns `0x50`
/// (binary `0101_0000`). Returns `0` when `value` is `0` or has only one `1` bit.
/// Vectors clear the lowest set bit of each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family clear_lowest_set
/// @variant type=u32
@must_use public fn clear_lowest_set_u32(value: u32) -> u32 {
    // Subtracting one clears the lowest set bit and sets the bits below it.
    // AND with `value` removes those new bits. For zero, the result is still zero.
    return value & (value - 1u);
}

/// Returns `value` with its rightmost `1` bit changed to `0`, leaving all other
/// bits unchanged. For example, `0x58` (binary `0101_1000`) returns `0x50`
/// (binary `0101_0000`). Returns `0` when `value` is `0` or has only one `1` bit.
/// Vectors clear the lowest set bit of each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family clear_lowest_set
/// @variant type=vec2u
@must_use public fn clear_lowest_set_vec2u(value: vec2u) -> vec2u {
    // Subtracting one clears the lowest set bit and sets the bits below it.
    // AND with `value` removes those new bits. For zero, the result is still zero.
    return value & (value - vec2u(1u));
}

/// Returns `value` with its rightmost `1` bit changed to `0`, leaving all other
/// bits unchanged. For example, `0x58` (binary `0101_1000`) returns `0x50`
/// (binary `0101_0000`). Returns `0` when `value` is `0` or has only one `1` bit.
/// Vectors clear the lowest set bit of each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family clear_lowest_set
/// @variant type=vec3u
@must_use public fn clear_lowest_set_vec3u(value: vec3u) -> vec3u {
    // Subtracting one clears the lowest set bit and sets the bits below it.
    // AND with `value` removes those new bits. For zero, the result is still zero.
    return value & (value - vec3u(1u));
}

/// Returns `value` with its rightmost `1` bit changed to `0`, leaving all other
/// bits unchanged. For example, `0x58` (binary `0101_1000`) returns `0x50`
/// (binary `0101_0000`). Returns `0` when `value` is `0` or has only one `1` bit.
/// Vectors clear the lowest set bit of each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Accepts any `value`.
///
/// @family clear_lowest_set
/// @variant type=vec4u
@must_use public fn clear_lowest_set_vec4u(value: vec4u) -> vec4u {
    // Subtracting one clears the lowest set bit and sets the bits below it.
    // AND with `value` removes those new bits. For zero, the result is still zero.
    return value & (value - vec4u(1u));
}
