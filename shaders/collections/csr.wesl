// Generated from src/shaders/collections/csr.wesl.j2. Do not edit.
//! Rows of a [compressed sparse row](https://en.wikipedia.org/wiki/Sparse_matrix#Compressed_sparse_row_%28CSR,_CRS_or_Yale_format%29) (CSR) structure stored in buffers you own.
//!
//! A CSR structure stores many variable-length rows, such as each vertex's
//! neighbours, back to back in one entry array. A second array of row offsets
//! says where each row starts: row `i` covers entries `offsets[i]` up to, but
//! not including, `offsets[i + 1]`. You declare both buffers and do the loads;
//! a `CsrRow` holds one row's range of entry indices.
//!
//! - `csr_row_from_offsets`: the row between two offsets you loaded.
//! - `csr_row_from_count`: the row from a start and an entry count.
//! - `csr_row_length`: the number of entries in a row.
//!
//! This example sums one row's entries:
//!
//! ```wesl
//! import nibe::collections::csr::csr_row_from_offsets;
//!
//! @group(0) @binding(0) var<storage, read> offsets: array<u32>;
//! @group(0) @binding(1) var<storage, read> entries: array<u32>;
//!
//! fn row_sum(i: u32) -> u32 {
//!     let row = csr_row_from_offsets(0u, vec2u(offsets[i], offsets[i + 1u]));
//!     var sum = 0u;
//!     for (var e = row.start; e < row.end; e++) {
//!         sum += entries[e];
//!     }
//!     return sum;
//! }
//! ```
//!
//! See [storage the caller owns](../contributing/contracts.md#storage-the-caller-owns)
//! for what each side is responsible for.

/// One row of a CSR structure: the half-open range of entry indices from
/// `start` up to, but not including, `end`.
///
/// Requires `start <= end`. An empty row has `start == end`.
public struct CsrRow {
    /// Index of the row's first entry.
    start: u32,
    /// Index one past the row's last entry.
    end: u32,
}

/// Returns the row between two row offsets you loaded, such as
/// `vec2u(offsets[i], offsets[i + 1])`.
///
/// `first_entry` is the buffer index of entry `0`; both offsets are counted
/// from it. Pass `0` when the entries have a buffer of their own, or the
/// position after the offsets when both share one buffer.
///
/// Requires `offsets.x <= offsets.y` and `first_entry + offsets.y` to fit in
/// `u32`.
@must_use public fn csr_row_from_offsets(first_entry: u32, offsets: vec2u) -> CsrRow {
    return CsrRow(first_entry + offsets.x, first_entry + offsets.y);
}

/// Returns the row of `count` entries beginning at entry index `start`.
///
/// Requires `start + count` to fit in `u32`.
@must_use public fn csr_row_from_count(start: u32, count: u32) -> CsrRow {
    return CsrRow(start, start + count);
}

/// Returns the number of entries in `row`.
///
/// Requires `row.start <= row.end`.
@must_use public fn csr_row_length(row: CsrRow) -> u32 {
    return row.end - row.start;
}
