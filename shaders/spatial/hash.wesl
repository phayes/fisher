// Generated from src/shaders/spatial/hash.wesl.j2. Do not edit.
//! Hash grid cells, including cells with negative coordinates, for spatial
//! hashing.
//!
//! A [spatial hash](https://en.wikipedia.org/wiki/Glossary_of_computer_graphics#spatial_hashing) stores data only for occupied cells of an unbounded grid:
//! find a point's cell with `unbounded_grid_cell_2d` or `unbounded_grid_cell_3d`
//! from `nibe_gpu::spatial::grid`, then hash the cell to find where its data lives.
//!
//! - `cell_hash_2d` and `cell_hash_3d` return a `u32` hash of a cell. Use it as
//!   the key and starting point in a `nibe_gpu::collections::hash_probe` table.
//! - `cell_bucket_2d` and `cell_bucket_3d` return one of any number of
//!   buckets, for example to sort points by bucket.
//!
//! Different cells can share a hash or a bucket. Treat what you find there as
//! candidates and check each one, for example by its distance to the query.
//!
//! This example counts points by cell hash, in a `hash_probe` table of
//! two-word entries: a hash, then its count. Cells that share a hash share a
//! count, so a count is an upper bound for each of its cells. Fill the key
//! words with `probe_empty_key` and the counts with `0` first.
//!
//! ```wesl
//! import nibe_gpu::collections::hash_probe::{
//!     probe_empty_key,
//!     probe_entry_offset,
//!     probe_first,
//!     probe_next,
//! };
//! import nibe_gpu::spatial::grid::unbounded_grid_cell_3d;
//! import nibe_gpu::spatial::hash::cell_hash_3d;
//!
//! @group(0) @binding(0) var<storage, read_write> table: array<atomic<u32>>;
//!
//! // Adds one to the count for the hash of the cell containing `point`.
//! // Returns false if the table is full.
//! fn count_point(capacity: u32, point: vec3f, cell_size: f32) -> bool {
//!     let cell = unbounded_grid_cell_3d(point, vec3f(cell_size));
//!     // The two largest hashes are `hash_probe`'s reserved keys; fold them
//!     // into the value below them.
//!     let key = min(cell_hash_3d(cell), 0xfffffffdu);
//!     var slot = probe_first(key, capacity);
//!     var probes = 0u;
//!     while (probes < capacity) {
//!         let at = probe_entry_offset(0u, slot, 2u);
//!         let claim = atomicCompareExchangeWeak(&table[at], probe_empty_key, key);
//!         if (claim.exchanged || claim.old_value == key) {
//!             atomicAdd(&table[at + 1u], 1u);
//!             return true;
//!         }
//!         // A weak exchange can fail spuriously: retry the same entry.
//!         if (claim.old_value != probe_empty_key) {
//!             slot = probe_next(slot, capacity);
//!             probes++;
//!         }
//!     }
//!     return false;
//! }
//! ```

// Provenance: original Nibe code composing `nibe_gpu::hash::vector` and
// `nibe_gpu::math::integer::wide`.

import nibe_gpu::hash::vector::{hash_vec2u, hash_vec3u};
import nibe_gpu::math::integer::wide::mul_hi_u32;

/// Returns a `u32` hash of the grid cell `cell`.
///
/// The result is `hash_vec2u` from `nibe_gpu::hash::vector` applied to the
/// bits of `cell`, so negative coordinates hash like any others. Every
/// device gives the same result. Changing one coordinate always changes the
/// hash, but distinct cells can still share a hash.
///
/// @family cell_hash
/// @variant type=vec2i
@must_use public fn cell_hash_2d(cell: vec2i) -> u32 {
    return hash_vec2u(bitcast<vec2u>(cell));
}

/// Returns which of `bucket_count` buckets the grid cell `cell` falls in,
/// from `0` to `bucket_count - 1`.
///
/// Buckets come from the high bits of `cell_hash_2d(cell)`, so any
/// `bucket_count` spreads cells evenly, not only powers of two. A
/// `hash_probe` table picks its first entry from the low bits instead, so
/// don't mix the two: pass `cell_hash_2d(cell)` to `probe_first`.
///
/// Requires `bucket_count` of at least `1`.
///
/// @family cell_bucket
/// @variant type=vec2i
@must_use public fn cell_bucket_2d(cell: vec2i, bucket_count: u32) -> u32 {
    // The high word of hash * bucket_count is below bucket_count.
    return mul_hi_u32(cell_hash_2d(cell), bucket_count);
}

/// Returns a `u32` hash of the grid cell `cell`.
///
/// The result is `hash_vec3u` from `nibe_gpu::hash::vector` applied to the
/// bits of `cell`, so negative coordinates hash like any others. Every
/// device gives the same result. Changing one coordinate always changes the
/// hash, but distinct cells can still share a hash.
///
/// @family cell_hash
/// @variant type=vec3i
@must_use public fn cell_hash_3d(cell: vec3i) -> u32 {
    return hash_vec3u(bitcast<vec3u>(cell));
}

/// Returns which of `bucket_count` buckets the grid cell `cell` falls in,
/// from `0` to `bucket_count - 1`.
///
/// Buckets come from the high bits of `cell_hash_3d(cell)`, so any
/// `bucket_count` spreads cells evenly, not only powers of two. A
/// `hash_probe` table picks its first entry from the low bits instead, so
/// don't mix the two: pass `cell_hash_3d(cell)` to `probe_first`.
///
/// Requires `bucket_count` of at least `1`.
///
/// @family cell_bucket
/// @variant type=vec3i
@must_use public fn cell_bucket_3d(cell: vec3i, bucket_count: u32) -> u32 {
    // The high word of hash * bucket_count is below bucket_count.
    return mul_hi_u32(cell_hash_3d(cell), bucket_count);
}
