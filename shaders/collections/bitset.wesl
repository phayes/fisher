// Generated from src/shaders/collections/bitset.wesl.j2. Do not edit.
//! Index math for [bitsets](https://en.wikipedia.org/wiki/Bit_array) stored as `u32` words in a buffer you own.
//!
//! Bit `i` of a bitset lives in word `i / 32`, at bit position `i % 32` of that
//! word. A bitset of `n` bits needs `bitset_word_count(n)` words. You declare
//! the buffer and do every load, store and atomic yourself:
//!
//! - `bitset_word_index`: the buffer index of the word holding a bit.
//! - `bitset_mask`: that bit's [mask](https://en.wikipedia.org/wiki/Mask_%28computing%29) within its word.
//! - `bitset_test`: whether a bit is set in a word you loaded.
//! - `bitset_first_clear`: the lowest clear bit in a word you loaded.
//! - `bitset_word_count`: how many words a bitset needs.
//!
//! This example sets a bit with `atomicOr` and reports whether this call was
//! the one that set it. `atomicAnd(&words[at], ~mask)` clears a bit the same way.
//! It also claims any free bit in one word, retrying when another invocation
//! takes the same bit first.
//!
//! ```wesl
//! import nibe::collections::bitset::{
//!     bitset_first_clear, bitset_mask, bitset_test, bitset_word_index,
//! };
//!
//! @group(0) @binding(0) var<storage, read_write> words: array<atomic<u32>>;
//!
//! // Sets bit `bit` of the bitset starting at word `first`. Returns true if
//! // the bit was clear before.
//! fn claim_bit(first: u32, bit: u32) -> bool {
//!     let before = atomicOr(&words[bitset_word_index(first, bit)], bitset_mask(bit));
//!     return !bitset_test(before, bit);
//! }
//!
//! // Sets a clear bit in word `at` and returns its position in that word,
//! // or 32 if every bit is already set.
//! fn claim_free_bit(at: u32) -> u32 {
//!     loop {
//!         let position = bitset_first_clear(atomicLoad(&words[at]));
//!         if position == 32u {
//!             return 32u;
//!         }
//!         let mask = bitset_mask(position);
//!         if (atomicOr(&words[at], mask) & mask) == 0u {
//!             return position;
//!         }
//!     }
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

/// Returns the position (`0` to `31`) of the lowest clear bit in `word`, or
/// `32` when every bit is set.
///
/// To turn a position in word `w` of the bitset (counting from its first word)
/// into a bit index, use `w * 32 + position`; check it against the bitset's
/// length, since the last word can have unused bits. To claim the bit, call
/// `atomicOr` with `bitset_mask(position)` and keep it only if the returned
/// word had that bit clear.
@must_use public fn bitset_first_clear(word: u32) -> u32 {
    return countTrailingZeros(~word);
}

/// Returns the number of words a bitset of `bits` bits needs: `bits / 32`,
/// rounded up.
///
/// Doesn't overflow: `bits = 4294967295` returns `134217728`.
@must_use public fn bitset_word_count(bits: u32) -> u32 {
    // Round up without forming `bits + 31`, which could overflow.
    return (bits >> 5u) + select(0u, 1u, (bits & 31u) != 0u);
}
