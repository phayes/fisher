// Generated from src/shaders/collections/bitset.wesl.j2. Do not edit.
//! Index math for bitsets stored as `u32` words in a buffer you own.
//!
//! Bit `i` of a bitset lives in word `i / 32`, at bit position `i % 32` of that
//! word. A bitset of `n` bits needs `bitset_word_count(n)` words. You declare
//! the buffer and do every load, store and atomic yourself:
//!
//! - `bitset_word_index`: the buffer index of the word holding a bit.
//! - `bitset_mask`: that bit's mask within its word.
//! - `bitset_test`: whether a bit is set in a word you loaded.
//! - `bitset_word_count`: how many words a bitset needs.
//!
//! This example sets a bit with `atomicOr` and reports whether this call was
//! the one that set it. `atomicAnd(&words[at], ~mask)` clears a bit the same way.
//!
//! ```wesl
//! import fisher::collections::bitset::{bitset_mask, bitset_test, bitset_word_index};
//!
//! @group(0) @binding(0) var<storage, read_write> words: array<atomic<u32>>;
//!
//! // Sets bit `bit` of the bitset starting at word `first`. Returns true if
//! // the bit was clear before.
//! fn claim_bit(first: u32, bit: u32) -> bool {
//!     let before = atomicOr(&words[bitset_word_index(first, bit)], bitset_mask(bit));
//!     return !bitset_test(before, bit);
//! }
//! ```
//!
//! See [storage the caller owns](../contributing/contracts.md#storage-the-caller-owns)
//! for what each side is responsible for.

/// Returns the buffer index of the word that holds bit `bit`, for a bitset
/// whose first word is at index `first_word`.
///
/// Requires `first_word + bit / 32` to fit in `u32`.
@must_use public fn bitset_word_index(first_word: u32, bit: u32) -> u32 {
    return first_word + (bit >> 5u);
}

/// Returns the mask of bit `bit` within its word: `1u << (bit % 32)`.
///
/// Use it with `atomicOr` to set the bit, or `atomicAnd` with its complement
/// to clear it.
@must_use public fn bitset_mask(bit: u32) -> u32 {
    return 1u << (bit & 31u);
}

/// Returns whether bit `bit` is set in `word`, the word you loaded from
/// `bitset_word_index(first_word, bit)`.
///
/// Only `bit % 32` is used to pick the bit; the bitset's length is not checked.
@must_use public fn bitset_test(word: u32, bit: u32) -> bool {
    return (word & bitset_mask(bit)) != 0u;
}

/// Returns the number of words a bitset of `bits` bits needs: `bits / 32`,
/// rounded up.
///
/// Accepts every `u32`; `bits = 4294967295` returns `134217728`.
@must_use public fn bitset_word_count(bits: u32) -> u32 {
    // Round up without forming `bits + 31`, which could overflow.
    return (bits >> 5u) + select(0u, 1u, (bits & 31u) != 0u);
}
