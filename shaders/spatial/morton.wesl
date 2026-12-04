// Generated from src/shaders/spatial/morton.wesl.j2. Do not edit.
//! Morton ([Z-order](https://en.wikipedia.org/wiki/Z-order_curve)) codes for points in a bounding box.
//!
//! A Morton code gives a point a numeric key. Points close together in space
//! tend to have keys close in value. Sorting points by their codes puts nearby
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
//! ## 64-bit codes
//!
//! Use `morton_code_3d_64` when the `1024` cells per axis of a 3D `u32`
//! code are too coarse. It divides the box into `2097152` ($`2^{21}`$) cells
//! per axis. Use `deinterleave_3d_64` to recover a point's cell coordinates.
//!
//! Each code is stored in two `u32` words as `vec2u(low word, high word)`.
//! WGSL has no 64-bit integer type. This layout matches `bits::interleave`
//! and `math::integer::wide`.
//!
//! - To sort codes, compare the high words first, then the low words. Treat
//!   both as unsigned. For two 32-bit sorting passes, sort by the low word
//!   first, then use a stable sort by the high word to preserve ties' order.
//! - To compare codes, use `math::integer::wide::cmp_u64`. Comparing the low
//!   words first does not give numeric order.
//! - To build a tree over sorted codes, use `spatial::lbvh` with
//!   `lbvh_common_prefix_64` instead of `lbvh_common_prefix`.
//!
//! The 64-bit encoders and hierarchical helpers have names ending in
//! `_3d_64`. The box-query helpers support only 32-bit codes.
//!
//! ```wesl
//! import nibe_gpu::bits::interleave::deinterleave_3d_64;
//! import nibe_gpu::spatial::morton::morton_code_3d_64;
//!
//! // Use the same bounding box, `low` to `high`, for all points.
//! let code = morton_code_3d_64(point, low, high);
//!
//! // Recover cell coordinates from `0` to `2097151` on each axis.
//! let cell = deinterleave_3d_64(code);
//! ```
//!
//! ## Hierarchical cells
//!
//! Use hierarchical cells to search groups of nearby points in a sorted array
//! of Morton codes. Level `0` covers the whole grid. Each next level halves
//! every cell along each axis, making four smaller cells in 2D or eight in 3D.
//! For 32-bit codes, the finest level is `16` in 2D and `10` in 3D.
//! For 64-bit 3D codes, it is `21`. This nesting forms a quadtree in 2D
//! or an octree in 3D.
//!
//! - `morton_common_level_2d`, `morton_common_level_3d`, and
//!   `morton_common_level_3d_64` find the smallest cell shared by two codes
//!   and return its level.
//! - `morton_cell_range_2d`, `morton_cell_range_3d`, and
//!   `morton_cell_range_3d_64` return a cell's first and last codes, both
//!   included. Pass a code inside the cell and the level to search.
//!
//! All codes in a cell are consecutive, so its entries are together in a
//! sorted array. To search a query box, find the smallest cell containing its
//! lowest and highest corner cells. That cell contains all the query's cells,
//! but can also contain cells outside the query. Use
//! `nibe_gpu::collections::search` to find its entries, then check their
//! positions against the query box. The lower bound of the first code starts
//! the candidate range; the upper bound of the last code ends it.
//!
//! For 64-bit codes, use `collections::search::sorted_search_step` with
//! `math::integer::wide::cmp_u64`. At each step, load `key` at the search
//! probe index. Pass `cmp_u64(key, first) < 0` to find the first entry at
//! least as large as `first`. Pass `cmp_u64(key, last) <= 0` to find the
//! first entry greater than `last`. This includes duplicate endpoint codes.
//!
//! For a box query using 64-bit codes, call `grid_cell_range_3d` with
//! `2097152` cells per axis. Encode its `low` and `high` cell coordinates
//! with `interleave_3d_64` to get the first and last codes to search.
//!
//! ## Box queries on codes
//!
//! Use these helpers to find grid cells inside a box using their Morton codes.
//! Pass `low` and `high` as the codes of the box's lowest and highest corner
//! cells. Both corners and all cells on the boundary are included. `low` and
//! `high` are also the smallest and largest codes in the box. Codes between
//! them can also represent cells outside the box, especially when the box is
//! long and thin.
//!
//! - `morton_in_box_2d` and `morton_in_box_3d` test whether a code's cell is in the box.
//! - `morton_next_in_box_2d` and `morton_next_in_box_3d` find the smallest
//!   code in the box strictly greater than a given code. `morton_prev_in_box_2d`
//!   and `morton_prev_in_box_3d` find the largest code strictly less than it.
//!   If no such code exists, they return the input code; the 3D variants
//!   clear bits `30` and `31` in the result.
//! - `morton_add_2d`, `morton_add_3d`, `morton_sub_2d`, and `morton_sub_3d`
//!   move a cell by an offset along each axis. Pass the offset as a Morton code.
//!
//! When scanning sorted codes, use the next code in the box to skip entries
//! outside it. This example counts points in the grid cells covered by a 2D
//! query box. For an exact point count, also check the original positions
//! against the query bounds.
//!
//! ```wesl
//! import nibe_gpu::bits::interleave::interleave_2d;
//! import nibe_gpu::collections::search::{
//!     sorted_search_begin,
//!     sorted_search_done,
//!     sorted_search_lower_step_u32,
//!     sorted_search_probe,
//!     sorted_search_result,
//! };
//! import nibe_gpu::spatial::grid::grid_cell_range_2d;
//! import nibe_gpu::spatial::morton::{morton_in_box_2d, morton_next_in_box_2d};
//!
//! // Store `count` codes in ascending order, all encoded with `morton_code_2d`
//! // using the same bounding box, `low` to `high`.
//! @group(0) @binding(0) var<storage, read> keys: array<u32>;
//!
//! // Returns the first index from `start` to `count - 1` whose key is at
//! // least `value`. Returns `count` if no key qualifies.
//! fn first_not_below(start: u32, count: u32, value: u32) -> u32 {
//!     var search = sorted_search_begin(start, count);
//!     while (!sorted_search_done(search)) {
//!         let at = sorted_search_probe(search);
//!         search = sorted_search_lower_step_u32(search, keys[at], value);
//!     }
//!     return sorted_search_result(search);
//! }
//!
//! fn count_in_box(query_low: vec2f, query_high: vec2f, low: vec2f, high: vec2f, count: u32) -> u32 {
//!     // Use the same grid resolution as the stored codes: 65536 cells per axis.
//!     let cells = grid_cell_range_2d(query_low, query_high, low, high, 65536u);
//!     let first = interleave_2d(cells.low);
//!     let last = interleave_2d(cells.high);
//!
//!     var found = 0u;
//!     var i = first_not_below(0u, count, first);
//!     while (i < count && keys[i] <= last) {
//!         if (morton_in_box_2d(keys[i], first, last)) {
//!             found++;
//!             i++;
//!         } else {
//!             // Skip to the next possible match. One exists because this key
//!             // is outside the box and below its highest corner code, `last`.
//!             let next = morton_next_in_box_2d(keys[i], first, last);
//!             i = first_not_below(i + 1u, count, next);
//!         }
//!     }
//!     return found;
//! }
//! ```
//!
//! For shifted codes, use the same shifted copy for the stored codes and
//! the query's corner codes.
//!
//! ## Shifted codes
//!
//! Even a small query box can cross a boundary between large cells, forcing
//! a search to include many unwanted points. Keeping several sorted copies
//! of the points with different grid offsets can give the query a smaller
//! containing cell in one copy. `morton_code_shifted_2d`,
//! `morton_code_shifted_3d`, and `morton_code_shifted_3d_64` encode a point
//! for copy `shift` of `shift_count`:
//!
//! - First divide the box into `morton_shifted_cells_2d` (`32768`),
//!   `morton_shifted_cells_3d` (`512`), or `morton_shifted_cells_3d_64`
//!   (`1048576`) cells per axis, respectively. Each count is half that used
//!   by the matching unshifted encoder: `morton_code_2d`, `morton_code_3d`,
//!   or `morton_code_3d_64`.
//! - Add the same offset to every cell coordinate: `shift` times the cell
//!   count per axis, divided by `shift_count` and rounded down.
//! - Encode the moved cell in a grid with twice as many cells per axis,
//!   leaving room for the offset. Level `0` covers this larger grid.
//!
//! Copy `0` has no offset. Use the hierarchical helpers within each copy,
//! keeping the bounding box, `shift`, and `shift_count` the same for the
//! points and the query.
//!
//! Choose `shift_count` from `1` to `4096` for 64-bit shifted codes, or
//! from `1` to `65536` for 32-bit shifted codes.
//!
//! How small a cell some copy finds depends on the query's size. Take the
//! query's cells from `grid_cell_range_2d` or `grid_cell_range_3d` with the
//! matching `morton_shifted_cells_` constant as the cells per axis, and
//! let `span` be the largest `high - low` over the axes. If:
//!
//! - `shift_count` is odd and larger than the number of dimensions, and
//! - `span` is less than `floor(W / shift_count)`, where `W` is the width in
//!   cells at level `L`, from `1` through the finest level. For 32-bit codes,
//!   $`W = 2^{16 - L}`$ in 2D and $`W = 2^{10 - L}`$ in 3D. For 64-bit
//!   3D codes, $`W = 2^{21 - L}`$,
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

import nibe_gpu::bits::interleave::{interleave_2d, interleave_3d, interleave_3d_64};
import nibe_gpu::bits::mask::{low_mask_u32, low_mask_vec2u, low_mask_vec3u};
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

/// Grid resolution for 64-bit shifted codes: `1048576` ($`2^{20}`$) cells
/// per axis before the offset is added.
///
/// Pass this as `cells_per_axis` to `grid_cell_3d` or `grid_cell_range_3d`
/// when preparing cells for `morton_code_shifted_cell_3d_64`.
/// `morton_code_shifted_3d_64` uses this count automatically.
public const morton_shifted_cells_3d_64: u32 = 1048576u;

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

// Each mask selects one coordinate's bits: `x`, `y` in order.
const morton_axis_masks_2d = vec2u(0x55555555u, 0xAAAAAAAAu);

/// Returns whether `code` represents a cell inside the box, including its boundary.
/// The codes `low` and `high` identify the lowest and highest corner cells.
///
/// Returns `true` when the cell `deinterleave_2d(code)` is at or
/// above `deinterleave_2d(low)` and at or below
/// `deinterleave_2d(high)` on every axis. Returns `false` if the
/// low corner is above the high corner on any axis.
///
/// Use the same grid for the box corners and `code`. To encode the corners,
/// interleave the `low` and `high` cells from `grid_cell_range_2d`.
/// For shifted codes, use `morton_code_shifted_cell_2d` with the same shift.
///
/// @family morton_in_box
/// @variant type=vec2u
@must_use public fn morton_in_box_2d(code: u32, low: u32, high: u32) -> bool {
    // Compare each coordinate separately by keeping only its bits.
    // Their numeric order is the same as the decoded coordinate's order.
    let masks = morton_axis_masks_2d;
    let axes = vec2u(code) & masks;
    return all(axes >= (vec2u(low) & masks)) && all(axes <= (vec2u(high) & masks));
}

/// Returns the smallest code in the box that is strictly greater than `code`.
/// The codes `low` and `high` identify the lowest and highest corner cells.
///
/// `low` and `high` are the smallest and largest codes in the box.
/// In a sorted array, search for the first entry at least as large as the
/// result to skip the gap before the next possible match.
/// The input `code` may be inside or outside the box.
///
/// Returns `low` for any `code` below `low`. Returns `code` if no greater
/// code exists in the box: exactly when `code >= high`.
///
/// Requires the low corner's coordinates to be at or below the high corner's
/// on every axis, as for a nonempty box in `morton_in_box_2d`.
/// Encode both corners in the same grid as `code`.
///
/// @family morton_next_in_box
/// @variant type=vec2u
@must_use public fn morton_next_in_box_2d(code: u32, low: u32, high: u32) -> u32 {
    // Stop at the highest corner code; no larger code can be in the box.
    let current = code & 0xFFFFFFFFu;
    if current >= (high & 0xFFFFFFFFu) {
        return current;
    }

    // Try the next integer code. For coordinates outside the box, record
    // the bits that differ from the exceeded bound. If none are outside,
    // this code is the answer.
    let successor = current + 1u;
    let masks = morton_axis_masks_2d;
    let axes = vec2u(successor) & masks;
    let low_axes = vec2u(low) & masks;
    let high_axes = vec2u(high) & masks;
    let from_high = vec2u(successor ^ high) & masks;
    let from_low = vec2u(successor ^ low) & masks;
    let leaving = select(vec2u(0u), from_high, axes > high_axes)
        | select(vec2u(0u), from_low, axes < low_axes);
    let leave = leaving.x | leaving.y;
    if leave == 0u {
        return successor;
    }

    // Find the lowest zero bit we can set to bring the code back into the box
    // without exceeding the high corner. It must be at or above the highest
    // recorded bit, since every code sharing the bits above that one is outside
    // the box. Keep higher bits, clear lower bits, then raise each coordinate
    // to at least the low corner's coordinate.
    let raisable = select(
            vec2u(0u),
            masks & low_mask_vec2u(firstLeadingBit(from_high) + 1u),
            axes < high_axes,
        );
    let candidates = (raisable.x | raisable.y) & ~successor & ~low_mask_u32(firstLeadingBit(leave));
    let bit = firstTrailingBit(candidates);
    let prefix = (successor & ~low_mask_u32(bit + 1u)) | (1u << bit);
    let result = max(vec2u(prefix) & masks, low_axes);
    return result.x | result.y;
}

/// Returns the largest code in the box that is strictly less than `code`.
/// The codes `low` and `high` identify the lowest and highest corner cells.
///
/// `low` and `high` are the smallest and largest codes in the box.
/// Use this when scanning from larger codes to smaller ones. It also bounds
/// a search from the other side: when a divide-and-conquer search over
/// sorted codes reaches a code outside the box, only entries up to this
/// result can match to its left, and only entries from
/// `morton_next_in_box_2d` onwards to its right.
/// The input `code` may be inside or outside the box.
///
/// Returns `high` for any `code` above `high`. Returns `code` if no smaller
/// code exists in the box: exactly when `code <= low`.
///
/// Requires the low corner's coordinates to be at or below the high corner's
/// on every axis, as for a nonempty box in `morton_in_box_2d`.
/// Encode both corners in the same grid as `code`.
///
/// @family morton_prev_in_box
/// @variant type=vec2u
@must_use public fn morton_prev_in_box_2d(code: u32, low: u32, high: u32) -> u32 {
    // Stop at the lowest corner code; no smaller code can be in the box.
    let current = code & 0xFFFFFFFFu;
    if current <= (low & 0xFFFFFFFFu) {
        return current;
    }

    // Try the previous integer code. For coordinates outside the box, record
    // the bits that differ from the exceeded bound. If none are outside,
    // this code is the answer.
    let predecessor = current - 1u;
    let masks = morton_axis_masks_2d;
    let axes = vec2u(predecessor) & masks;
    let low_axes = vec2u(low) & masks;
    let high_axes = vec2u(high) & masks;
    let from_high = vec2u(predecessor ^ high) & masks;
    let from_low = vec2u(predecessor ^ low) & masks;
    let leaving = select(vec2u(0u), from_high, axes > high_axes)
        | select(vec2u(0u), from_low, axes < low_axes);
    let leave = leaving.x | leaving.y;
    if leave == 0u {
        return predecessor;
    }

    // Find the lowest set bit we can clear to bring the code back into the box
    // without falling below the low corner. It must be at or above the highest
    // recorded bit, since every code sharing the bits above that one is outside
    // the box. Keep higher bits, set lower bits, then lower each coordinate
    // to at most the high corner's coordinate.
    let lowerable = select(
            vec2u(0u),
            masks & low_mask_vec2u(firstLeadingBit(from_low) + 1u),
            axes > low_axes,
        );
    let candidates = (lowerable.x | lowerable.y) & predecessor
        & ~low_mask_u32(firstLeadingBit(leave));
    let bit = firstTrailingBit(candidates);
    let prefix = (predecessor & ~low_mask_u32(bit + 1u)) | low_mask_u32(bit);
    let result = min(vec2u(prefix) & masks, high_axes);
    return result.x | result.y;
}

/// Returns the code after moving a cell by the encoded offset along each axis.
/// The resulting cell is `deinterleave_2d(code) + deinterleave_2d(offset)`,
/// with each coordinate wrapped as described below.
///
/// Each coordinate wraps modulo 65536 independently: moving past the
/// last cell wraps to the start without changing any other coordinate.
/// To move in the negative direction, use `morton_sub_2d`.
///
/// Pass `offset` as cell counts along each axis, encoded with `interleave_2d`.
/// For example, `interleave_2d(vec2u(1u, 0u))` moves one
/// cell along `x`.
///
/// @family morton_add
/// @variant type=vec2u
@must_use public fn morton_add_2d(code: u32, offset: u32) -> u32 {
    // Set the bits between each coordinate's bits so carries pass through
    // those gaps. Keep only that coordinate's sum bits afterward.
    let masks = morton_axis_masks_2d;
    let sums = ((vec2u(code) | ~masks) + (vec2u(offset) & masks)) & masks;
    return sums.x | sums.y;
}

/// Returns the code after moving a cell back by the encoded offset along each axis.
/// The resulting cell is `deinterleave_2d(code) - deinterleave_2d(offset)`,
/// with each coordinate wrapped as described below.
///
/// Each coordinate wraps modulo 65536 independently: moving below
/// zero wraps to the end without changing any other coordinate.
///
/// Pass `offset` as cell counts along each axis, encoded with `interleave_2d`.
///
/// @family morton_sub
/// @variant type=vec2u
@must_use public fn morton_sub_2d(code: u32, offset: u32) -> u32 {
    // Clear the bits between each coordinate's bits so borrows pass through
    // those gaps. Keep only that coordinate's difference bits afterward.
    let masks = morton_axis_masks_2d;
    let differences = ((vec2u(code) & masks) - (vec2u(offset) & masks)) & masks;
    return differences.x | differences.y;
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

// Each mask selects one coordinate's bits: `x`, `y`, `z` in order.
const morton_axis_masks_3d = vec3u(0x09249249u, 0x12492492u, 0x24924924u);

/// Returns whether `code` represents a cell inside the box, including its boundary.
/// The codes `low` and `high` identify the lowest and highest corner cells.
///
/// Returns `true` when the cell `deinterleave_3d(code)` is at or
/// above `deinterleave_3d(low)` and at or below
/// `deinterleave_3d(high)` on every axis. Returns `false` if the
/// low corner is above the high corner on any axis.
///
/// Bits `30` and `31` of every input are ignored.
///
/// Use the same grid for the box corners and `code`. To encode the corners,
/// interleave the `low` and `high` cells from `grid_cell_range_3d`.
/// For shifted codes, use `morton_code_shifted_cell_3d` with the same shift.
///
/// @family morton_in_box
/// @variant type=vec3u
@must_use public fn morton_in_box_3d(code: u32, low: u32, high: u32) -> bool {
    // Compare each coordinate separately by keeping only its bits.
    // Their numeric order is the same as the decoded coordinate's order.
    let masks = morton_axis_masks_3d;
    let axes = vec3u(code) & masks;
    return all(axes >= (vec3u(low) & masks)) && all(axes <= (vec3u(high) & masks));
}

/// Returns the smallest code in the box that is strictly greater than `code`.
/// The codes `low` and `high` identify the lowest and highest corner cells.
///
/// `low` and `high` are the smallest and largest codes in the box.
/// In a sorted array, search for the first entry at least as large as the
/// result to skip the gap before the next possible match.
/// The input `code` may be inside or outside the box.
///
/// Returns `low` for any `code` below `low`. Returns `code` if no greater
/// code exists in the box: exactly when `code >= high`.
///
/// Bits `30` and `31` of all inputs are ignored. Both bits are zero in the
/// result, even when no matching code exists.
///
/// Requires the low corner's coordinates to be at or below the high corner's
/// on every axis, as for a nonempty box in `morton_in_box_3d`.
/// Encode both corners in the same grid as `code`.
///
/// @family morton_next_in_box
/// @variant type=vec3u
@must_use public fn morton_next_in_box_3d(code: u32, low: u32, high: u32) -> u32 {
    // Stop at the highest corner code; no larger code can be in the box.
    let current = code & 0x3FFFFFFFu;
    if current >= (high & 0x3FFFFFFFu) {
        return current;
    }

    // Try the next integer code. For coordinates outside the box, record
    // the bits that differ from the exceeded bound. If none are outside,
    // this code is the answer.
    let successor = current + 1u;
    let masks = morton_axis_masks_3d;
    let axes = vec3u(successor) & masks;
    let low_axes = vec3u(low) & masks;
    let high_axes = vec3u(high) & masks;
    let from_high = vec3u(successor ^ high) & masks;
    let from_low = vec3u(successor ^ low) & masks;
    let leaving = select(vec3u(0u), from_high, axes > high_axes)
        | select(vec3u(0u), from_low, axes < low_axes);
    let leave = leaving.x | leaving.y | leaving.z;
    if leave == 0u {
        return successor;
    }

    // Find the lowest zero bit we can set to bring the code back into the box
    // without exceeding the high corner. It must be at or above the highest
    // recorded bit, since every code sharing the bits above that one is outside
    // the box. Keep higher bits, clear lower bits, then raise each coordinate
    // to at least the low corner's coordinate.
    let raisable = select(
            vec3u(0u),
            masks & low_mask_vec3u(firstLeadingBit(from_high) + 1u),
            axes < high_axes,
        );
    let candidates = (raisable.x | raisable.y | raisable.z) & ~successor
        & ~low_mask_u32(firstLeadingBit(leave));
    let bit = firstTrailingBit(candidates);
    let prefix = (successor & ~low_mask_u32(bit + 1u)) | (1u << bit);
    let result = max(vec3u(prefix) & masks, low_axes);
    return result.x | result.y | result.z;
}

/// Returns the largest code in the box that is strictly less than `code`.
/// The codes `low` and `high` identify the lowest and highest corner cells.
///
/// `low` and `high` are the smallest and largest codes in the box.
/// Use this when scanning from larger codes to smaller ones. It also bounds
/// a search from the other side: when a divide-and-conquer search over
/// sorted codes reaches a code outside the box, only entries up to this
/// result can match to its left, and only entries from
/// `morton_next_in_box_3d` onwards to its right.
/// The input `code` may be inside or outside the box.
///
/// Returns `high` for any `code` above `high`. Returns `code` if no smaller
/// code exists in the box: exactly when `code <= low`.
///
/// Bits `30` and `31` of all inputs are ignored. Both bits are zero in the
/// result, even when no matching code exists.
///
/// Requires the low corner's coordinates to be at or below the high corner's
/// on every axis, as for a nonempty box in `morton_in_box_3d`.
/// Encode both corners in the same grid as `code`.
///
/// @family morton_prev_in_box
/// @variant type=vec3u
@must_use public fn morton_prev_in_box_3d(code: u32, low: u32, high: u32) -> u32 {
    // Stop at the lowest corner code; no smaller code can be in the box.
    let current = code & 0x3FFFFFFFu;
    if current <= (low & 0x3FFFFFFFu) {
        return current;
    }

    // Try the previous integer code. For coordinates outside the box, record
    // the bits that differ from the exceeded bound. If none are outside,
    // this code is the answer.
    let predecessor = current - 1u;
    let masks = morton_axis_masks_3d;
    let axes = vec3u(predecessor) & masks;
    let low_axes = vec3u(low) & masks;
    let high_axes = vec3u(high) & masks;
    let from_high = vec3u(predecessor ^ high) & masks;
    let from_low = vec3u(predecessor ^ low) & masks;
    let leaving = select(vec3u(0u), from_high, axes > high_axes)
        | select(vec3u(0u), from_low, axes < low_axes);
    let leave = leaving.x | leaving.y | leaving.z;
    if leave == 0u {
        return predecessor;
    }

    // Find the lowest set bit we can clear to bring the code back into the box
    // without falling below the low corner. It must be at or above the highest
    // recorded bit, since every code sharing the bits above that one is outside
    // the box. Keep higher bits, set lower bits, then lower each coordinate
    // to at most the high corner's coordinate.
    let lowerable = select(
            vec3u(0u),
            masks & low_mask_vec3u(firstLeadingBit(from_low) + 1u),
            axes > low_axes,
        );
    let candidates = (lowerable.x | lowerable.y | lowerable.z) & predecessor
        & ~low_mask_u32(firstLeadingBit(leave));
    let bit = firstTrailingBit(candidates);
    let prefix = (predecessor & ~low_mask_u32(bit + 1u)) | low_mask_u32(bit);
    let result = min(vec3u(prefix) & masks, high_axes);
    return result.x | result.y | result.z;
}

/// Returns the code after moving a cell by the encoded offset along each axis.
/// The resulting cell is `deinterleave_3d(code) + deinterleave_3d(offset)`,
/// with each coordinate wrapped as described below.
///
/// Each coordinate wraps modulo 1024 independently: moving past the
/// last cell wraps to the start without changing any other coordinate.
/// To move in the negative direction, use `morton_sub_3d`.
///
/// Bits `30` and `31` are ignored in both inputs and always zero in the result.
///
/// Pass `offset` as cell counts along each axis, encoded with `interleave_3d`.
/// For example, `interleave_3d(vec3u(1u, 0u, 0u))` moves one
/// cell along `x`.
///
/// @family morton_add
/// @variant type=vec3u
@must_use public fn morton_add_3d(code: u32, offset: u32) -> u32 {
    // Set the bits between each coordinate's bits so carries pass through
    // those gaps. Keep only that coordinate's sum bits afterward.
    let masks = morton_axis_masks_3d;
    let sums = ((vec3u(code) | ~masks) + (vec3u(offset) & masks)) & masks;
    return sums.x | sums.y | sums.z;
}

/// Returns the code after moving a cell back by the encoded offset along each axis.
/// The resulting cell is `deinterleave_3d(code) - deinterleave_3d(offset)`,
/// with each coordinate wrapped as described below.
///
/// Each coordinate wraps modulo 1024 independently: moving below
/// zero wraps to the end without changing any other coordinate.
///
/// Bits `30` and `31` are ignored in both inputs and always zero in the result.
///
/// Pass `offset` as cell counts along each axis, encoded with `interleave_3d`.
///
/// @family morton_sub
/// @variant type=vec3u
@must_use public fn morton_sub_3d(code: u32, offset: u32) -> u32 {
    // Clear the bits between each coordinate's bits so borrows pass through
    // those gaps. Keep only that coordinate's difference bits afterward.
    let masks = morton_axis_masks_3d;
    let differences = ((vec3u(code) & masks) - (vec3u(offset) & masks)) & masks;
    return differences.x | differences.y | differences.z;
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

// Keeps the 63 Morton bits and clears unused bit `63`.
// The low word comes first in this `vec2u` mask.
const morton_used_mask_3d_64 = vec2u(0xFFFFFFFFu, 0x7FFFFFFFu);

/// Returns a 64-bit Morton code for `point` in the box from `low` to `high`.
///
/// Each axis has `2097152` ($`2^{21}`$) cells. The code interleaves the cell
/// coordinates with `interleave_3d_64`, with `x` in the least significant bit.
/// Use `deinterleave_3d_64` to recover the cell coordinates.
///
/// The result is `vec2u(low word, high word)`, with the code in bits `0`
/// through `62` and bit `63` zero. Compare codes with
/// `math::integer::wide::cmp_u64`, which compares the high words first.
///
/// Cell selection follows `grid_cell_3d` with `2097152` cells per axis;
/// see that function for rounding limits and handling of box boundaries
/// and small boxes. Flat axes contribute zero bits.
///
/// Requires `low <= high` on every axis.
///
/// `f32` positions lose precision farther from the origin. Beyond about four
/// box widths in magnitude, consecutive representable positions can be more
/// than one cell apart, leaving some cells empty. To use every cell, keep
/// positions near the origin, for example relative to the box centre.
///
/// Known issue: on Metal through wgpu, fast math can exceed the rounding
/// limits of `grid_cell_3d` near cell boundaries. Results at or beyond `low`
/// and `high`, and on flat axes, are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family morton_code_64
/// @variant type=vec3f
@must_use public fn morton_code_3d_64(point: vec3f, low: vec3f, high: vec3f) -> vec2u {
    return interleave_3d_64(grid_cell_3d(point, low, high, 2097152u));
}

/// Returns the level of the smallest grid cell shared by codes `a` and `b`.
///
/// Pass each 64-bit code as `vec2u(low word, high word)`.
/// The returned level is from `0` to `21`, inclusive:
///
/// - Level `0` covers the whole grid.
/// - Each next level halves the cell width on every axis.
/// - Level `21` holds one code and is returned when the codes are equal.
///
/// Bit `63` is ignored, including for equality.
/// Encode both inputs with the same bounding box. For shifted codes,
/// also use the same `shift` and `shift_count`.
///
/// @family morton_common_level_64
/// @variant type=vec3u
@must_use public fn morton_common_level_3d_64(a: vec2u, b: vec2u) -> u32 {
    // Find the highest bit where the codes differ, ignoring bit `63`.
    // Each level uses three bits, so discard whole groups of three until
    // only the shared prefix remains.
    let differ = (a ^ b) & morton_used_mask_3d_64;
    let differing_bits = select(
            32u - countLeadingZeros(differ.x),
            64u - countLeadingZeros(differ.y),
            differ.y != 0u,
        );
    return 21u - (differing_bits + 2u) / 3u;
}

/// Returns the first and last codes in the cell containing `code` at `level`.
/// Both endpoints are included. Pass `code` as `vec2u(low word, high word)`.
/// The result's `xy` holds the first code; `zw` holds the last in the same layout.
///
/// - Level `0` covers the whole grid: `vec2u(0u, 0u)` through
///   `vec2u(0xFFFFFFFFu, 0x7FFFFFFFu)`.
/// - Level `21` returns a single code. Larger levels are treated as `21`.
/// - Bit `63` of the input is ignored and is zero in both endpoints.
///
/// To find all entries in a sorted array, search for the first entry at least
/// as large as the first code and the first entry greater than the last code.
/// Compare codes with `math::integer::wide::cmp_u64`. These bounds include
/// all duplicates of either endpoint.
///
/// @family morton_cell_range_64
/// @variant type=vec3u
@must_use public fn morton_cell_range_3d_64(code: vec2u, level: u32) -> vec4u {
    // The high bits identify the cell; the remaining bits vary within it.
    // Mask those varying bits across both words, up to 63 bits in total.
    // Clearing them gives the first code; setting them gives the last.
    let free_bits = 3u * (21u - min(level, 21u));
    let below = low_mask_vec2u(vec2u(free_bits, max(free_bits, 32u) - 32u));
    let first = code & morton_used_mask_3d_64 & ~below;
    return vec4u(first, first | below);
}

/// Returns a 64-bit Morton code for `cell` in shifted grid copy `shift`.
/// Use `morton_code_shifted_3d_64` to encode a point directly.
///
/// Prepare `cell` with `grid_cell_3d` or `grid_cell_range_3d`, using
/// `morton_shifted_cells_3d_64` (`1048576`) cells per axis.
/// `shift_count` is the number of copies; `shift` selects one, starting at `0`.
/// Each coordinate gets the offset `shift * 1048576 / shift_count`, rounded
/// down. Copy `0` leaves the cell coordinates unchanged.
///
/// The result is `vec2u(low word, high word)`, using bits `0` to `62`.
/// Bit `63` is always zero. The input grid has half the resolution of
/// `morton_code_3d_64`, so copy `0` also uses a different grid from that encoder.
///
/// Requires:
///
/// - Every component of `cell` below `1048576`.
/// - `shift_count` from `1` to `4096`, inclusive.
/// - `shift` below `shift_count`.
///
/// @family morton_code_shifted_cell_64
/// @variant type=vec3u
@must_use
public fn morton_code_shifted_cell_3d_64(cell: vec3u, shift: u32, shift_count: u32) -> vec2u {
    // With `shift < 4096`, the offset calculation cannot overflow `u32`.
    // Each coordinate and the offset are below 1048576, so their sum fits
    // in the 21 bits available for each axis.
    let offset = shift * 1048576u / shift_count;
    return interleave_3d_64(cell + vec3u(offset));
}

/// Returns a 64-bit Morton code for `point` in shifted grid copy `shift`.
///
/// The box from `low` to `high` has `1048576` cells per axis.
/// `shift_count` is the number of copies; `shift` selects one, starting at `0`.
/// The point's cell is offset and encoded by `morton_code_shifted_cell_3d_64`.
/// Use the same box, `shift`, and `shift_count` for codes compared or searched
/// together.
///
/// Before the offset, the cell is `grid_cell_3d(point, low, high, 1048576u)`:
///
/// - Points at or outside the box bounds map to edge cells.
/// - Flat axes map to cell `0`.
/// - Rounding near a boundary can move a point into a neighbouring cell,
///   but no further.
///
/// For a query box, find its corner cells with `grid_cell_range_3d`, using
/// `morton_shifted_cells_3d_64` cells per axis. Encode those cells with
/// `morton_code_shifted_cell_3d_64`.
///
/// Requires:
///
/// - `low <= high` on every axis.
/// - `shift_count` from `1` to `4096`, inclusive.
/// - `shift` below `shift_count`.
///
/// Known issue: on Metal through wgpu, fast math can move a point more
/// than one cell near a boundary, so the one-cell bound is not guaranteed.
/// Results at and beyond `low` and `high`, and on flat axes, are unaffected.
/// See [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family morton_code_shifted_64
/// @variant type=vec3f
@must_use
public fn morton_code_shifted_3d_64(
    point: vec3f,
    low: vec3f,
    high: vec3f,
    shift: u32,
    shift_count: u32,
) -> vec2u {
    let cell = grid_cell_3d(point, low, high, morton_shifted_cells_3d_64);
    return morton_code_shifted_cell_3d_64(cell, shift, shift_count);
}
