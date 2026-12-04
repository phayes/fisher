// Generated from src/shaders/spatial/morton.wesl.j2. Do not edit.
//! Morton ([Z-order](https://en.wikipedia.org/wiki/Z-order_curve)) codes for points in a bounding box.
//!
//! A Morton code turns a point into one `u32` so that points close together in
//! space tend to get close codes. Sorting points by their codes puts nearby
//! points next to each other, which is a common first step when building a
//! [bounding volume hierarchy](https://en.wikipedia.org/wiki/Bounding_volume_hierarchy) or grouping work spatially.
//!
//! `morton_code_2d` and `morton_code_3d` find the point's cell in the finest
//! grid that fits in a `u32` code, then interleave the cell's coordinates with
//! `bits::interleave`. `deinterleave_2d` and `deinterleave_3d` recover the cell.
//!
//! ```wesl
//! import nibe_gpu::bits::interleave::deinterleave_3d;
//! import nibe_gpu::spatial::morton::morton_code_3d;
//!
//! // `low` and `high` bound every point, for example from a min/max reduction.
//! let code = morton_code_3d(point, low, high);
//!
//! // After sorting by `code`, recover the point's grid cell, 0 to 1023 per axis.
//! let cell = deinterleave_3d(code);
//! ```
//!
//! ## Hierarchical cells
//!
//! Use hierarchical cells to search groups of nearby points in a sorted array
//! of Morton codes. Level `0` covers the whole grid. Each next level halves
//! every cell along each axis, making four smaller cells in 2D or eight in 3D.
//! The finest cells are at level `16` in 2D and `10` in 3D. This nesting forms
//! a quadtree in 2D or an octree in 3D.
//!
//! - `morton_common_level_2d` and `morton_common_level_3d` find the level of
//!   the smallest cell containing two codes.
//! - `morton_cell_range_2d` and `morton_cell_range_3d` give the first and last
//!   code in the cell containing a code at a chosen level. Both ends are included.
//!
//! All codes in a cell are consecutive, so its entries are together in a
//! sorted array. To search a query box, find the smallest cell containing its
//! lowest and highest corner cells. That cell contains all the query's cells,
//! but can also contain cells outside the query. Use
//! `nibe_gpu::collections::search` to find its entries, then check their
//! positions against the query box. The lower bound of the first code starts
//! the candidate range; the upper bound of the last code ends it.
//!
//! ## Shifted codes
//!
//! Even a small query box can cross a boundary between large cells, forcing
//! a search to include many unwanted points. Keeping several sorted copies
//! of the points with different grid offsets can give the query a smaller
//! containing cell in one copy. `morton_code_shifted_2d` and
//! `morton_code_shifted_3d` encode a point for copy `shift` of `shift_count`:
//!
//! - First divide the box into `morton_shifted_cells_2d` (`32768`) or
//!   `morton_shifted_cells_3d` (`512`) cells per axis. This is half the
//!   resolution of `morton_code_2d` or `morton_code_3d`.
//! - Add the same offset to every cell coordinate: `shift` times the cell
//!   count per axis, divided by `shift_count` and rounded down.
//! - Encode the moved cell in a grid with twice as many cells per axis,
//!   leaving room for the offset. Level `0` covers this larger grid.
//!
//! Copy `0` has no offset. Use the hierarchical helpers within each copy,
//! keeping the bounding box, `shift`, and `shift_count` the same for the
//! points and the query.
//!
//! How small a cell some copy finds depends on the query's size. Take the
//! query's cells from `grid_cell_range_2d` or `grid_cell_range_3d` with
//! `morton_shifted_cells_2d` or `morton_shifted_cells_3d` cells per axis, and
//! let `span` be the largest `high - low` over the axes. If:
//!
//! - `shift_count` is odd and larger than the number of dimensions, and
//! - `span` is less than `floor(W / shift_count)`, where `W` is the width in
//!   cells of a level `L` from `1` up, `2^(16 - L)` in 2D or `2^(10 - L)` in 3D,
//!
//! then at least one copy gives the query's corner codes a common level of
//! `L` or deeper. The smallest counts that qualify are `3` in 2D and `5` in 3D.
//! A larger odd count works too, but needs a smaller query for the same
//! level, and the condition can never hold when `shift_count` exceeds `W`.
//!
//! This example selects candidates for a 2D query using three sorted copies.
//! Keep the point associated with each key so the returned candidates can be
//! checked against the query box.
//!
//! ```wesl
//! import nibe_gpu::collections::search::{
//!     sorted_search_begin,
//!     sorted_search_done,
//!     sorted_search_lower_step_u32,
//!     sorted_search_probe,
//!     sorted_search_result,
//!     sorted_search_upper_step_u32,
//! };
//! import nibe_gpu::spatial::grid::grid_cell_range_2d;
//! import nibe_gpu::spatial::morton::{
//!     morton_cell_range_2d,
//!     morton_code_shifted_cell_2d,
//!     morton_common_level_2d,
//!     morton_shifted_cells_2d,
//! };
//!
//! // Three consecutive blocks of `count` keys, encoded with shifts `0`, `1`,
//! // and `2` of `3` using the same `low` and `high`. Sort each block separately.
//! @group(0) @binding(0) var<storage, read> keys: array<u32>;
//!
//! // Returns candidate indices in `keys`, including the start but not the end.
//! // Check each candidate point against the box from `query_low` to `query_high`.
//! // Requires ordered box bounds, at least `3 * count` keys, and `count` small
//! // enough that `3 * count` fits in a `u32`.
//! fn candidates(query_low: vec2f, query_high: vec2f, low: vec2f, high: vec2f, count: u32) -> vec2u {
//!     // Find the query's corner cells before applying any offset.
//!     let cells = grid_cell_range_2d(query_low, query_high, low, high, morton_shifted_cells_2d);
//!
//!     // Choose the copy with the smallest cell containing both corners.
//!     var best_shift = 0u;
//!     var best_level = 0u;
//!     for (var shift = 0u; shift < 3u; shift++) {
//!         let first = morton_code_shifted_cell_2d(cells.low, shift, 3u);
//!         let last = morton_code_shifted_cell_2d(cells.high, shift, 3u);
//!         let level = morton_common_level_2d(first, last);
//!         if (level > best_level) {
//!             best_shift = shift;
//!             best_level = level;
//!         }
//!     }
//!     let code = morton_code_shifted_cell_2d(cells.low, best_shift, 3u);
//!     let range = morton_cell_range_2d(code, best_level);
//!
//!     // Search only the chosen copy. Include both ends of the code range.
//!     let start = best_shift * count;
//!     var lower = sorted_search_begin(start, start + count);
//!     while (!sorted_search_done(lower)) {
//!         let at = sorted_search_probe(lower);
//!         lower = sorted_search_lower_step_u32(lower, keys[at], range.x);
//!     }
//!     var upper = sorted_search_begin(start, start + count);
//!     while (!sorted_search_done(upper)) {
//!         let at = sorted_search_probe(upper);
//!         upper = sorted_search_upper_step_u32(upper, keys[at], range.y);
//!     }
//!     return vec2u(sorted_search_result(lower), sorted_search_result(upper));
//! }
//! ```

// Original Nibe implementations. The point encoders replace MOPMesh's
// `morton_cell` and `morton_code_30` using Nibe's `grid_cell` and
// `bits::interleave`; the hierarchical and shifted helpers are also original.

import nibe_gpu::bits::interleave::{interleave_2d, interleave_3d};
import nibe_gpu::bits::mask::low_mask_u32;
import nibe_gpu::spatial::grid::{grid_cell_2d, grid_cell_3d};

/// Number of cells per axis before applying a shift: `32768`.
///
/// Pass this to `grid_cell_2d` or `grid_cell_range_2d` as `cells_per_axis`
/// to obtain cells for `morton_code_shifted_cell_2d`. The point encoder
/// `morton_code_shifted_2d` uses this count automatically.
public const morton_shifted_cells_2d: u32 = 32768u;

/// Number of cells per axis before applying a shift: `512`.
///
/// Pass this to `grid_cell_3d` or `grid_cell_range_3d` as `cells_per_axis`
/// to obtain cells for `morton_code_shifted_cell_3d`. The point encoder
/// `morton_code_shifted_3d` uses this count automatically.
public const morton_shifted_cells_3d: u32 = 512u;

/// Returns the Morton code of `point` in the box from `low` to `high`.
///
/// The box is divided into 65536 cells along each axis. The code
/// interleaves the bits of the cell `grid_cell_2d(point, low, high, 65536u)`
/// as `interleave_2d` does, with `x` in the least significant bit.
/// It uses all 32 bits. Use `deinterleave_2d` to recover the cell.
///
/// The cell follows `grid_cell_2d`:
///
/// - Rounding can move a point near a cell boundary into the neighbouring
///   cell, but never further.
/// - A point on or above `high` is in the last cell, and a point on or below
///   `low` is in cell `0`.
/// - A flat axis, where `low` equals `high`, contributes zero bits, including
///   for points on or above `high`.
/// - A small box is not enlarged: every nonzero extent in the supported range
///   is used as given.
///
/// Requires `low <= high` in every component.
///
/// Known issue: on Metal through wgpu, fast math can move a point near a cell
/// boundary further than one cell, so the one-cell rounding bound is not
/// guaranteed. The results at and beyond `low` and `high`, and on flat axes,
/// are not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family morton_code
/// @variant type=vec2f
@must_use public fn morton_code_2d(point: vec2f, low: vec2f, high: vec2f) -> u32 {
    return interleave_2d(grid_cell_2d(point, low, high, 65536u));
}

/// Returns the level of the smallest grid cell containing both `a` and `b`.
///
/// The result is from `0` to `16`, inclusive. Level `0` covers
/// the whole grid. Each next level halves the cells along every axis;
/// level `16` contains just one code and is returned for equal codes.
///
/// Encode both inputs using the same bounding box. For shifted codes, also
/// use the same `shift` and `shift_count` for both inputs.
///
/// @family morton_common_level
/// @variant type=vec2u
@must_use public fn morton_common_level_2d(a: u32, b: u32) -> u32 {
    // The highest differing bit determines how many fine levels to discard.
    // Round up to discard a whole group of 2 bits per level.
    let differing_bits = 32u - countLeadingZeros((a ^ b) & 0xFFFFFFFFu);
    return 16u - (differing_bits + 1u) / 2u;
}

/// Returns the inclusive range of codes in the cell containing `code` at
/// `level`: `x` is the first code and `y` is the last.
///
/// Level `0` returns the whole grid, from `0` to `0xFFFFFFFF`.
/// Level `16` returns a single code. Larger levels are treated
/// as `16`.
///
/// In an array sorted by code, use the lower bound of `x` and the upper bound
/// of `y` to find all entries in the cell. The helpers in
/// `nibe_gpu::collections::search` provide these searches. The entries found
/// include every copy of a code that appears more than once.
///
/// @family morton_cell_range
/// @variant type=vec2u
@must_use public fn morton_cell_range_2d(code: u32, level: u32) -> vec2u {
    // Keep the bits that identify the cell. Clear the remaining low bits
    // for the first code, and set them for the last.
    let free_bits = 2u * (16u - min(level, 16u));
    let below = low_mask_u32(free_bits);
    let first = code & 0xFFFFFFFFu & ~below;
    return vec2u(first, first | below);
}

/// Returns the Morton code of `cell` in shifted grid copy `shift`.
/// Use `morton_code_shifted_2d` to encode a point directly.
///
/// Obtain `cell` from `grid_cell_2d` or `grid_cell_range_2d`
/// using `morton_shifted_cells_2d` (`32768`) cells per
/// axis. `shift_count` is the number of copies, and `shift` selects one.
/// The offset added to each coordinate is `shift * 32768 / shift_count`,
/// rounded down. Shift `0` leaves the cell coordinates unchanged.
///
/// The result uses all 32 bits. The input grid has half as many cells
/// per axis as `morton_code_2d`, so even shift `0` is not a
/// substitute for that encoder.
///
/// Requires:
///
/// - Every component of `cell` below 32768.
/// - `shift_count` from `1` to `65536`.
/// - `shift` below `shift_count`.
///
/// @family morton_code_shifted_cell
/// @variant type=vec2u
@must_use public fn morton_code_shifted_cell_2d(cell: vec2u, shift: u32, shift_count: u32) -> u32 {
    // Both the cell coordinate and offset are below 32768,
    // so their sum fits in the 16 bits available per axis.
    let offset = shift * 32768u / shift_count;
    return interleave_2d(cell + vec2u(offset));
}

/// Returns the Morton code of `point` in shifted grid copy `shift`.
///
/// The box from `low` to `high` is divided into `32768` cells
/// per axis. The point's cell is then offset and encoded by
/// `morton_code_shifted_cell_2d`, using copy `shift` of `shift_count`.
/// Use the same box, `shift`, and `shift_count` for codes that will be
/// compared or searched together.
///
/// Before the offset, cell selection follows `morton_code_2d` at
/// this lower resolution: points at or outside the box bounds map to edge
/// cells, and flat axes map to cell `0`. Rounding near a boundary can move a
/// point into a neighbouring cell, but no further. To encode a query box's
/// corner cells, use `grid_cell_range_2d` with
/// `morton_shifted_cells_2d` cells per axis, then encode those cells
/// with `morton_code_shifted_cell_2d`.
///
/// Requires:
///
/// - `low <= high` in every component.
/// - `shift_count` from `1` to `65536`.
/// - `shift` below `shift_count`.
///
/// Known issue: on Metal through wgpu, fast math can move a point near a cell
/// boundary further than one cell, so the one-cell rounding bound is not
/// guaranteed. The results at and beyond `low` and `high`, and on flat axes,
/// are not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family morton_code_shifted
/// @variant type=vec2f
@must_use
public fn morton_code_shifted_2d(
    point: vec2f,
    low: vec2f,
    high: vec2f,
    shift: u32,
    shift_count: u32,
) -> u32 {
    let cell = grid_cell_2d(point, low, high, morton_shifted_cells_2d);
    return morton_code_shifted_cell_2d(cell, shift, shift_count);
}

/// Returns the Morton code of `point` in the box from `low` to `high`.
///
/// The box is divided into 1024 cells along each axis. The code
/// interleaves the bits of the cell `grid_cell_3d(point, low, high, 1024u)`
/// as `interleave_3d` does, with `x` in the least significant bit.
/// It uses bits `0` to `29`; bits `30` and `31` are always zero. Use `deinterleave_3d` to recover the cell.
///
/// The cell follows `grid_cell_3d`:
///
/// - Rounding can move a point near a cell boundary into the neighbouring
///   cell, but never further.
/// - A point on or above `high` is in the last cell, and a point on or below
///   `low` is in cell `0`.
/// - A flat axis, where `low` equals `high`, contributes zero bits, including
///   for points on or above `high`.
/// - A small box is not enlarged: every nonzero extent in the supported range
///   is used as given.
///
/// Requires `low <= high` in every component.
///
/// Known issue: on Metal through wgpu, fast math can move a point near a cell
/// boundary further than one cell, so the one-cell rounding bound is not
/// guaranteed. The results at and beyond `low` and `high`, and on flat axes,
/// are not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family morton_code
/// @variant type=vec3f
@must_use public fn morton_code_3d(point: vec3f, low: vec3f, high: vec3f) -> u32 {
    return interleave_3d(grid_cell_3d(point, low, high, 1024u));
}

/// Returns the level of the smallest grid cell containing both `a` and `b`.
///
/// The result is from `0` to `10`, inclusive. Level `0` covers
/// the whole grid. Each next level halves the cells along every axis;
/// level `10` contains just one code and is returned for equal codes.
///
/// Bits `30` and `31` are ignored, including when comparing codes for equality.
///
/// Encode both inputs using the same bounding box. For shifted codes, also
/// use the same `shift` and `shift_count` for both inputs.
///
/// @family morton_common_level
/// @variant type=vec3u
@must_use public fn morton_common_level_3d(a: u32, b: u32) -> u32 {
    // The highest differing bit determines how many fine levels to discard.
    // Round up to discard a whole group of 3 bits per level.
    let differing_bits = 32u - countLeadingZeros((a ^ b) & 0x3FFFFFFFu);
    return 10u - (differing_bits + 2u) / 3u;
}

/// Returns the inclusive range of codes in the cell containing `code` at
/// `level`: `x` is the first code and `y` is the last.
///
/// Level `0` returns the whole grid, from `0` to `0x3FFFFFFF`.
/// Level `10` returns a single code. Larger levels are treated
/// as `10`.
///
/// Bits `30` and `31` of `code` are ignored and are zero in both endpoints.
///
/// In an array sorted by code, use the lower bound of `x` and the upper bound
/// of `y` to find all entries in the cell. The helpers in
/// `nibe_gpu::collections::search` provide these searches. The entries found
/// include every copy of a code that appears more than once.
///
/// @family morton_cell_range
/// @variant type=vec3u
@must_use public fn morton_cell_range_3d(code: u32, level: u32) -> vec2u {
    // Keep the bits that identify the cell. Clear the remaining low bits
    // for the first code, and set them for the last.
    let free_bits = 3u * (10u - min(level, 10u));
    let below = low_mask_u32(free_bits);
    let first = code & 0x3FFFFFFFu & ~below;
    return vec2u(first, first | below);
}

/// Returns the Morton code of `cell` in shifted grid copy `shift`.
/// Use `morton_code_shifted_3d` to encode a point directly.
///
/// Obtain `cell` from `grid_cell_3d` or `grid_cell_range_3d`
/// using `morton_shifted_cells_3d` (`512`) cells per
/// axis. `shift_count` is the number of copies, and `shift` selects one.
/// The offset added to each coordinate is `shift * 512 / shift_count`,
/// rounded down. Shift `0` leaves the cell coordinates unchanged.
///
/// The result uses bits `0` to `29`; bits `30` and `31` are always zero. The input grid has half as many cells
/// per axis as `morton_code_3d`, so even shift `0` is not a
/// substitute for that encoder.
///
/// Requires:
///
/// - Every component of `cell` below 512.
/// - `shift_count` from `1` to `65536`.
/// - `shift` below `shift_count`.
///
/// @family morton_code_shifted_cell
/// @variant type=vec3u
@must_use public fn morton_code_shifted_cell_3d(cell: vec3u, shift: u32, shift_count: u32) -> u32 {
    // Both the cell coordinate and offset are below 512,
    // so their sum fits in the 10 bits available per axis.
    let offset = shift * 512u / shift_count;
    return interleave_3d(cell + vec3u(offset));
}

/// Returns the Morton code of `point` in shifted grid copy `shift`.
///
/// The box from `low` to `high` is divided into `512` cells
/// per axis. The point's cell is then offset and encoded by
/// `morton_code_shifted_cell_3d`, using copy `shift` of `shift_count`.
/// Use the same box, `shift`, and `shift_count` for codes that will be
/// compared or searched together.
///
/// Before the offset, cell selection follows `morton_code_3d` at
/// this lower resolution: points at or outside the box bounds map to edge
/// cells, and flat axes map to cell `0`. Rounding near a boundary can move a
/// point into a neighbouring cell, but no further. To encode a query box's
/// corner cells, use `grid_cell_range_3d` with
/// `morton_shifted_cells_3d` cells per axis, then encode those cells
/// with `morton_code_shifted_cell_3d`.
///
/// Requires:
///
/// - `low <= high` in every component.
/// - `shift_count` from `1` to `65536`.
/// - `shift` below `shift_count`.
///
/// Known issue: on Metal through wgpu, fast math can move a point near a cell
/// boundary further than one cell, so the one-cell rounding bound is not
/// guaranteed. The results at and beyond `low` and `high`, and on flat axes,
/// are not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family morton_code_shifted
/// @variant type=vec3f
@must_use
public fn morton_code_shifted_3d(
    point: vec3f,
    low: vec3f,
    high: vec3f,
    shift: u32,
    shift_count: u32,
) -> u32 {
    let cell = grid_cell_3d(point, low, high, morton_shifted_cells_3d);
    return morton_code_shifted_cell_3d(cell, shift, shift_count);
}
