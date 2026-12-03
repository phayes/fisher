// Generated from src/shaders/collections/search.wesl.j2. Do not edit.
//! Find insertion positions in sorted keys with [binary search](https://en.wikipedia.org/wiki/Binary_search).
//! The caller stores the keys and loads one key at each requested index.
//!
//! Search keys sorted from smallest to largest, from `start` up to but not
//! including `end`. For a search value `v`, choose either insertion position:
//!
//! - The **lower bound** is the index of the first key greater than or equal
//!   to `v`, before any equal keys: \\( \text{key}[i - 1] < v \le \text{key}[i] \\).
//! - The **upper bound** is the index of the first key greater than `v`, after
//!   any equal keys: \\( \text{key}[i - 1] \le v < \text{key}[i] \\).
//!
//! Both return an index `i`, not a key. If no key qualifies, they return `end`;
//! an empty range returns `start`. The result is always in `[start, end]`.
//! In the inequalities, imagine \\( \text{key}[\text{start} - 1] \\) is
//! \\( -\infty \\) and \\( \text{key}[\text{end}] \\) is \\( +\infty \\).
//! These imaginary keys do not need storage and are never loaded.
//!
//! Store one key per logical index. Keys may be array elements or fields in
//! larger records; the caller maps each index to a load. Keep the search state
//! in a local variable and use this loop:
//!
//! 1. Call `sorted_search_begin(start, end)` with `start <= end`.
//! 2. While `sorted_search_done` is false, load the key at
//!    `sorted_search_probe` and replace the state with the result of
//!    `sorted_search_lower_step` or `sorted_search_upper_step`. Use
//!    `sorted_search_step` to supply a comparison for another ordering.
//! 3. Call `sorted_search_result` to get the insertion position.
//!
//! Each probe requests a key index in `[start, end)`. Provide readable keys
//! throughout that range. For `count = end - start`, every search takes exactly
//! `sorted_search_probe_count(count)` probes: zero for an empty range, otherwise
//! \\( \lceil \log_2 \text{count} \rceil + 1 \\), with a maximum of 33.
//! The count does not depend on the keys or search value, so a `for` loop with
//! that many steps can replace the `while` loop. Invocations searching equally
//! long ranges take the same number of steps.
//! Even with unsorted keys, probes stay in `[start, end)`, the result stays in
//! `[start, end]`, and the probe count is unchanged. The result may not be a
//! valid insertion position in that case.
//!
//! To check whether `v` is present, find its lower bound. First check that the
//! result is less than `end`; only then load the key at that index and compare
//! it with `v`. An equal key means `v` is present.
//!
//! For repeated searches over the same keys, you can skip earlier keys when
//! each search value is at least the previous one. Keep using the same bound
//! (lower or upper), and pass the previous result as `start` to
//! `sorted_search_begin`, with the same `end`.
//!
//! This example finds the row containing an entry in a sparse matrix stored
//! in [CSR format](https://en.wikipedia.org/wiki/Sparse_matrix#Compressed_sparse_row_%28CSR,_CRS_or_Yale_format%29).
//! The entries for each row are stored together, and `offsets[i]` is the index
//! of the first entry in row `i`. Offsets are non-decreasing and start at zero.
//! The row containing `entry` is just before the upper bound of `entry` in
//! these offsets. Empty rows share an offset with the next row and are skipped.
//!
//! ```wesl
//! import nibe_gpu::collections::search::{
//!     sorted_search_begin,
//!     sorted_search_done,
//!     sorted_search_probe,
//!     sorted_search_result,
//!     sorted_search_upper_step_u32,
//! };
//!
//! @group(0) @binding(0) var<storage, read> offsets: array<u32>;
//!
//! // Returns the row containing `entry`. Requires at least one row,
//! // at least `row_count` offsets, and `entry` below the total entry count.
//! fn row_of_entry(entry: u32, row_count: u32) -> u32 {
//!     var search = sorted_search_begin(0u, row_count);
//!     while (!sorted_search_done(search)) {
//!         let at = sorted_search_probe(search);
//!         search = sorted_search_upper_step_u32(search, offsets[at], entry);
//!     }
//!     return sorted_search_result(search) - 1u;
//! }
//! ```
//!
//! For weighted sampling, store the running total through each item's weight.
//! Pick a value in \\( [0, \text{total}) \\) and find its upper bound: the first
//! item whose running total exceeds the pick. Zero-weight items are skipped.
//! If rounding lets the pick reach the total, the result can be `end`; check
//! for that before loading an item.
//!
//! The helpers do not access storage. The caller performs every load and must
//! keep the keys unchanged during the search. Make earlier writes visible
//! before searching, for example by writing the keys in an earlier dispatch.

// Provenance: original Nibe implementation of binary search.

/// State for a search over a range of key indices.
/// Create it with `sorted_search_begin`, save the state returned by each step,
/// and read the completed result with `sorted_search_result`. Use these
/// functions instead of reading or changing the fields directly.
public struct SortedSearch {
    // Start of the remaining search window; the result when finished.
    base: u32,

    // Number of keys in the remaining window. Zero marks a finished search.
    size: u32,
}

/// Returns the initial state for searching key indices from `start` up to,
/// but not including, `end`.
///
/// Requires `start <= end`. An empty range is already finished and returns
/// `start` as its result.
///
@must_use public fn sorted_search_begin(start: u32, end: u32) -> SortedSearch {
    return SortedSearch(start, end - start);
}

/// Returns the exact number of probes needed to search `count` keys.
/// Pass `end - start` for a range created with `sorted_search_begin`.
/// The count is `0` for an empty range, otherwise
/// \\( \lceil \log_2 \text{count} \rceil + 1 \\), and never exceeds `33`.
///
/// After this many steps, `sorted_search_done` is `true`, regardless of the
/// keys or comparison results.
///
@must_use public fn sorted_search_probe_count(count: u32) -> u32 {
    return select(33u - countLeadingZeros(count - 1u), 0u, count == 0u);
}

/// Returns `true` when `search` is finished and its result is ready to use.
///
@must_use public fn sorted_search_done(search: SortedSearch) -> bool {
    return search.size == 0u;
}

/// Returns the index of the key to load for the next step. The index is at
/// least the original `start` and less than the original `end`.
///
/// Requires `sorted_search_done(search)` to be `false`.
///
@must_use public fn sorted_search_probe(search: SortedSearch) -> u32 {
    return search.base + search.size / 2u;
}

/// Returns the next search state after comparing the key at
/// `sorted_search_probe(search)`. Pass `before = true` to place the boundary
/// after that key, or `false` to place it at or before that key.
///
/// Use this for custom comparisons, such as descending order or keys with
/// multiple fields. The comparison must be `true` for an initial part of the
/// range and `false` for the rest. The completed result is the first `false`
/// index, or `end` if every comparison is `true`.
///
/// Requires `sorted_search_done(search)` to be `false`.
///
@must_use public fn sorted_search_step(search: SortedSearch, before: bool) -> SortedSearch {
    let half = search.size / 2u;
    if search.size > 1u {
        // Move the window right if the boundary is after the probe.
        // Both choices keep `size - half` keys, giving a fixed probe count.
        return SortedSearch(select(search.base, search.base + half, before), search.size - half);
    }
    // With one key left, the comparison chooses its index or the next index.
    return SortedSearch(select(search.base, search.base + 1u, before), 0u);
}

/// Returns the insertion index after the search finishes.
/// The index is between the original `start` and `end`, inclusive. If it is
/// `end`, no key qualifies; do not use that index to load a key.
///
/// To find the last key less than or equal to `value`, use an upper-bound
/// search. If its result is greater than `start`, subtract one to get that
/// key's index. Otherwise, no such key exists in the range.
///
/// Requires `sorted_search_done(search)` to be `true`.
///
@must_use public fn sorted_search_result(search: SortedSearch) -> u32 {
    return search.base;
}

/// Returns the next state of a search for the first key greater than or equal
/// to `value`. Pass the key loaded at `sorted_search_probe(search)` as `key`.
/// The completed search returns `end` if no key qualifies.
///
/// Requires an unfinished search and keys sorted from smallest to largest,
/// with duplicates allowed. Use the same `value` throughout the search.
///
/// @family sorted_search_lower_step
/// @variant type=u32
@must_use
public fn sorted_search_lower_step_u32(search: SortedSearch, key: u32, value: u32) -> SortedSearch {
    return sorted_search_step(search, key < value);
}

/// Returns the next state of a search for the first key greater than `value`.
/// Pass the key loaded at `sorted_search_probe(search)` as `key`.
/// The completed search returns `end` if no key qualifies.
///
/// Requires an unfinished search and keys sorted from smallest to largest,
/// with duplicates allowed. Use the same `value` throughout the search.
///
/// @family sorted_search_upper_step
/// @variant type=u32
@must_use
public fn sorted_search_upper_step_u32(search: SortedSearch, key: u32, value: u32) -> SortedSearch {
    return sorted_search_step(search, key <= value);
}

/// Returns the next state of a search for the first key greater than or equal
/// to `value`. Pass the key loaded at `sorted_search_probe(search)` as `key`.
/// The completed search returns `end` if no key qualifies.
///
/// Requires an unfinished search and keys sorted from smallest to largest,
/// with duplicates allowed. Use the same `value` throughout the search.
///
/// @family sorted_search_lower_step
/// @variant type=i32
@must_use
public fn sorted_search_lower_step_i32(search: SortedSearch, key: i32, value: i32) -> SortedSearch {
    return sorted_search_step(search, key < value);
}

/// Returns the next state of a search for the first key greater than `value`.
/// Pass the key loaded at `sorted_search_probe(search)` as `key`.
/// The completed search returns `end` if no key qualifies.
///
/// Requires an unfinished search and keys sorted from smallest to largest,
/// with duplicates allowed. Use the same `value` throughout the search.
///
/// @family sorted_search_upper_step
/// @variant type=i32
@must_use
public fn sorted_search_upper_step_i32(search: SortedSearch, key: i32, value: i32) -> SortedSearch {
    return sorted_search_step(search, key <= value);
}

/// Returns the next state of a search for the first key greater than or equal
/// to `value`. Pass the key loaded at `sorted_search_probe(search)` as `key`.
/// The completed search returns `end` if no key qualifies.
///
/// Requires an unfinished search and keys sorted from smallest to largest,
/// with duplicates allowed. Use the same `value` throughout the search.
///
/// Positive and negative zero compare equal. Very small (subnormal) keys
/// or search values may be treated as zero in comparisons.
///
/// Do not pass NaN (not-a-number) as a key or as `value`. If either is NaN,
/// probes still stay in `[start, end)` and take the same number of steps.
/// The result stays in `[start, end]`, but is not a reliable insertion position.
///
/// @family sorted_search_lower_step
/// @variant type=f32
@must_use
public fn sorted_search_lower_step_f32(search: SortedSearch, key: f32, value: f32) -> SortedSearch {
    return sorted_search_step(search, key < value);
}

/// Returns the next state of a search for the first key greater than `value`.
/// Pass the key loaded at `sorted_search_probe(search)` as `key`.
/// The completed search returns `end` if no key qualifies.
///
/// Requires an unfinished search and keys sorted from smallest to largest,
/// with duplicates allowed. Use the same `value` throughout the search.
///
/// Positive and negative zero compare equal. Very small (subnormal) keys
/// or search values may be treated as zero in comparisons.
///
/// Do not pass NaN (not-a-number) as a key or as `value`. If either is NaN,
/// probes still stay in `[start, end)` and take the same number of steps.
/// The result stays in `[start, end]`, but is not a reliable insertion position.
///
/// @family sorted_search_upper_step
/// @variant type=f32
@must_use
public fn sorted_search_upper_step_f32(search: SortedSearch, key: f32, value: f32) -> SortedSearch {
    return sorted_search_step(search, key <= value);
}
