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
//! import nibe::bits::interleave::deinterleave_3d;
//! import nibe::spatial::morton::morton_code_3d;
//!
//! // `low` and `high` bound every point, for example from a min/max reduction.
//! let code = morton_code_3d(point, low, high);
//!
//! // After sorting by `code`, recover the point's grid cell, 0 to 1023 per axis.
//! let cell = deinterleave_3d(code);
//! ```

// Provenance: original Nibe code replacing MOPMesh's `morton_cell` and
// `morton_code_30`, built on `grid_cell` and `bits::interleave`.

import nibe::bits::interleave::{interleave_2d, interleave_3d};
import nibe::spatial::grid::{grid_cell_2d, grid_cell_3d};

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
/// Requires:
///
/// - Finite `point`, `low`, and `high`, with `low <= high` in every component.
/// - Each component of `high - low` either zero or from 2^-102 to 2^107.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, and the compiler may replace the division with multiplication by
/// a reciprocal or reorder the arithmetic. The one-cell rounding bound is not
/// guaranteed there. The results at and beyond `low` and `high`, and on flat
/// axes, are not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family morton_code
/// @variant type=vec2f
@must_use public fn morton_code_2d(point: vec2f, low: vec2f, high: vec2f) -> u32 {
    return interleave_2d(grid_cell_2d(point, low, high, 65536u));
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
/// Requires:
///
/// - Finite `point`, `low`, and `high`, with `low <= high` in every component.
/// - Each component of `high - low` either zero or from 2^-102 to 2^107.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, and the compiler may replace the division with multiplication by
/// a reciprocal or reorder the arithmetic. The one-cell rounding bound is not
/// guaranteed there. The results at and beyond `low` and `high`, and on flat
/// axes, are not affected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family morton_code
/// @variant type=vec3f
@must_use public fn morton_code_3d(point: vec3f, low: vec3f, high: vec3f) -> u32 {
    return interleave_3d(grid_cell_3d(point, low, high, 1024u));
}
