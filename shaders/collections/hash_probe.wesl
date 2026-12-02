// Generated from src/shaders/collections/hash_probe.wesl.j2. Do not edit.
//! Probe sequences and entry offsets for [open-addressing](https://en.wikipedia.org/wiki/Open_addressing) [hash tables](https://en.wikipedia.org/wiki/Hash_table) stored in a
//! buffer you own.
//!
//! An open-addressing table is an array of `capacity` entries, where
//! `capacity` is a power of two. Each entry takes `words_per_entry` consecutive
//! `u32` words, and its first word holds the key. A key's search starts at
//! `probe_first(hash, capacity)` and moves one entry forward with
//! `probe_next`, wrapping from the last entry to entry `0` ([linear probing](https://en.wikipedia.org/wiki/Linear_probing)).
//! You declare the buffer and do every load, store and atomic yourself:
//!
//! - `probe_first`: the entry where a key's search starts.
//! - `probe_next`: the entry after a given one.
//! - `probe_entry_offset`: the buffer index of an entry's first word.
//! - `probe_empty_key` and `probe_erased_key`: key values that mark entries
//!   that hold no key.
//!
//! Hash keys with `lowbias32_u32` from `nibe::hash::integer` unless you have
//! a reason to choose another hash. Only the hash's low bits pick the first
//! entry. Every search and insert on one table must use the same hash.
//!
//! Fill a new table's key words with `probe_empty_key`. Keys must not equal
//! either sentinel.
//!
//! This example stores two-word entries: a key, then its value. `find` stops
//! at the first empty entry and steps over erased ones. `insert` claims an
//! empty entry with a [compare-exchange](https://en.wikipedia.org/wiki/Compare-and-swap), so any number of invocations may
//! insert at once and each key is added once. It never reuses erased entries:
//! two concurrent inserts of the same key could then claim two different
//! entries.
//!
//! ```wesl
//! import nibe::collections::hash_probe::{
//!     probe_empty_key,
//!     probe_entry_offset,
//!     probe_first,
//!     probe_next,
//! };
//! import nibe::hash::integer::lowbias32_u32;
//!
//! @group(0) @binding(0) var<storage, read_write> table: array<atomic<u32>>;
//!
//! const not_found = 0xffffffffu;
//!
//! // Returns the value stored for `key`, or `not_found`.
//! fn find(offset: u32, capacity: u32, key: u32) -> u32 {
//!     var slot = probe_first(lowbias32_u32(key), capacity);
//!     for (var probes = 0u; probes < capacity; probes++) {
//!         let at = probe_entry_offset(offset, slot, 2u);
//!         let stored = atomicLoad(&table[at]);
//!         if (stored == key) { return atomicLoad(&table[at + 1u]); }
//!         if (stored == probe_empty_key) { break; }
//!         slot = probe_next(slot, capacity);
//!     }
//!     return not_found;
//! }
//!
//! // Adds `key` with `value` unless it is already present. Returns false if
//! // the key was present or the table is full. `value` must differ from
//! // `not_found`, or `find` can't tell it from a missing key.
//! fn insert(offset: u32, capacity: u32, key: u32, value: u32) -> bool {
//!     var slot = probe_first(lowbias32_u32(key), capacity);
//!     var probes = 0u;
//!     while (probes < capacity) {
//!         let at = probe_entry_offset(offset, slot, 2u);
//!         let stored = atomicLoad(&table[at]);
//!         if (stored == key) { return false; }
//!         if (stored == probe_empty_key) {
//!             let claim = atomicCompareExchangeWeak(&table[at], probe_empty_key, key);
//!             if (claim.exchanged) {
//!                 atomicStore(&table[at + 1u], value);
//!                 return true;
//!             }
//!             // A weak exchange can fail spuriously: retry the same entry.
//!             if (claim.old_value == probe_empty_key) { continue; }
//!             if (claim.old_value == key) { return false; }
//!         }
//!         slot = probe_next(slot, capacity);
//!         probes++;
//!     }
//!     return false;
//! }
//! ```
//!
//! Storing the value after claiming the key does not make the value visible
//! to other invocations: a `find` in the same dispatch can see the key before
//! its value. Read values after a `storageBarrier` (same workgroup) or in a
//! later dispatch.
//!
//! See [storage the caller owns](../contributing/contracts.md#storage-the-caller-owns)
//! for what each side is responsible for.

/// Key value of an entry that has never held a key. Searches stop at it.
public const probe_empty_key: u32 = 0xffffffffu;

/// Key value of an entry whose key was erased. Searches continue past it.
///
/// To erase a key, store this value in its key word. Erased entries stay in
/// use until you rebuild the table.
public const probe_erased_key: u32 = 0xfffffffeu;

/// Returns the entry where the search for a key with hash `hash` starts:
/// the low bits of `hash`, `hash % capacity`.
///
/// Requires `capacity`, the table's entry count, to be a power of two from
/// `1` to `2147483648`.
@must_use public fn probe_first(hash: u32, capacity: u32) -> u32 {
    return hash & (capacity - 1u);
}

/// Returns the entry after `slot`: `slot + 1`, or `0` after the last entry.
///
/// Requires `capacity` to be a power of two from `1` to `2147483648`, and
/// `slot < capacity`. Starting from `probe_first`, `capacity - 1` calls visit
/// every other entry once.
@must_use public fn probe_next(slot: u32, capacity: u32) -> u32 {
    return (slot + 1u) & (capacity - 1u);
}

/// Returns the buffer index of the first word of entry `slot`, in a table
/// whose entry `0` starts at buffer index `table_offset` and whose entries
/// take `words_per_entry` words each.
///
/// Requires `table_offset + slot * words_per_entry` to fit in `u32`.
@must_use public fn probe_entry_offset(table_offset: u32, slot: u32, words_per_entry: u32) -> u32 {
    return table_offset + slot * words_per_entry;
}
