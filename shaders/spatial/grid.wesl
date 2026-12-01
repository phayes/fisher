// Generated from src/shaders/spatial/grid.wesl.j2. Do not edit.
//! Find which cell of a uniform grid contains a point.
//!
//! The grid covers an axis-aligned box from `low` to `high` and divides each
//! axis into `cells_per_axis` equal cells. `grid_cell_2d` and `grid_cell_3d`
//! return the cell's coordinates, from `0` at `low` to `cells_per_axis - 1` at
//! `high`. Points outside the box map to the nearest cell on its edge.
//!
//! `unbounded_grid_cell_2d` and `unbounded_grid_cell_3d` instead divide all of
//! space into cells of a fixed size and return signed cell coordinates. Hash
//! those cells with `fisher::spatial::hash` to store data only for occupied
//! cells.
//!
//! To store per-cell data in a flat array, pass the cell to `flatten_2d` or
//! `flatten_3d` in `fisher::memory::index`. To turn a point into a single
//! sortable key, use `morton_code_2d` or `morton_code_3d` in
//! `fisher::spatial::morton`.

// Provenance: original Fisher code. The mapping follows MOPMesh's
// `morton_cell` (scale the offset from `low` by the extent, then by the cell
// count) with explicit handling for flat axes and the last cell.

/// Returns the cell containing `point` in a grid over the box from `low` to
/// `high`, with `cells_per_axis` cells along each axis.
///
/// Each component is `floor(cells_per_axis * (point - low) / (high - low))`,
/// evaluated in `f32`:
///
/// - Each cell includes its lower boundary. Rounding can move a point near a
///   cell boundary into the neighbouring cell, but never further.
/// - A point on or above `high` is in the last cell, `cells_per_axis - 1`.
/// - A point on or below `low` is in cell `0`.
/// - A flat axis, where `low` equals `high`, maps every point to cell `0`,
///   including points on or above `high`.
/// - A small box is not enlarged: every nonzero extent in the supported range
///   is used as given.
///
/// Requires:
///
/// - `cells_per_axis` from `1` to `1048576` (2^20).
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
/// @family grid_cell
/// @variant type=vec2f
@must_use
public fn grid_cell_2d(point: vec2f, low: vec2f, high: vec2f, cells_per_axis: u32) -> vec2u {
    // Divide by one on flat axes so the division never sees zero.
    let extent = high - low;
    let has_extent = extent > vec2f(0.0);
    let divisor = select(vec2f(1.0), extent, has_extent);

    // Scale the in-box offset to cell units. The extent limits keep every
    // order WGSL may evaluate this product and quotient in finite. A subnormal
    // intermediate only arises for offsets that map to cell 0 either way.
    // Clamp in integers, because rounding just below `high` can give exactly
    // `cells_per_axis`.
    let inside = clamp(point, low, high);
    let scaled = (inside - low) / divisor * f32(cells_per_axis);
    let last = vec2u(cells_per_axis - 1u);
    let cell = min(vec2u(scaled), last);

    // Division error may leave `high` short of the last cell, so place it
    // there directly. Flat axes, where `inside` also equals `high`, get cell 0.
    let with_high = select(cell, last, inside >= high);
    return select(vec2u(0u), with_high, has_extent);
}

/// Returns the cell containing `point` in a grid over the box from `low` to
/// `high`, with `cells_per_axis` cells along each axis.
///
/// Each component is `floor(cells_per_axis * (point - low) / (high - low))`,
/// evaluated in `f32`:
///
/// - Each cell includes its lower boundary. Rounding can move a point near a
///   cell boundary into the neighbouring cell, but never further.
/// - A point on or above `high` is in the last cell, `cells_per_axis - 1`.
/// - A point on or below `low` is in cell `0`.
/// - A flat axis, where `low` equals `high`, maps every point to cell `0`,
///   including points on or above `high`.
/// - A small box is not enlarged: every nonzero extent in the supported range
///   is used as given.
///
/// Requires:
///
/// - `cells_per_axis` from `1` to `1048576` (2^20).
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
/// @family grid_cell
/// @variant type=vec3f
@must_use
public fn grid_cell_3d(point: vec3f, low: vec3f, high: vec3f, cells_per_axis: u32) -> vec3u {
    // Divide by one on flat axes so the division never sees zero.
    let extent = high - low;
    let has_extent = extent > vec3f(0.0);
    let divisor = select(vec3f(1.0), extent, has_extent);

    // Scale the in-box offset to cell units. The extent limits keep every
    // order WGSL may evaluate this product and quotient in finite. A subnormal
    // intermediate only arises for offsets that map to cell 0 either way.
    // Clamp in integers, because rounding just below `high` can give exactly
    // `cells_per_axis`.
    let inside = clamp(point, low, high);
    let scaled = (inside - low) / divisor * f32(cells_per_axis);
    let last = vec3u(cells_per_axis - 1u);
    let cell = min(vec3u(scaled), last);

    // Division error may leave `high` short of the last cell, so place it
    // there directly. Flat axes, where `inside` also equals `high`, get cell 0.
    let with_high = select(cell, last, inside >= high);
    return select(vec3u(0u), with_high, has_extent);
}

/// Returns the cell containing `point` in an unbounded grid of cells of size
/// `cell_size`, where cell `0` starts at the origin on every axis.
///
/// Each component is `floor(point / cell_size)`, evaluated in `f32`, so points
/// below the origin get negative cells: `-0.5` with a cell size of `1` is in
/// cell `-1`. To place the grid elsewhere, subtract its origin from `point`
/// first.
///
/// Each cell includes its lower boundary. Rounding can move a point near a
/// cell boundary, including the origin, into the neighbouring cell, but never
/// further.
///
/// Requires:
///
/// - Each component of `cell_size` from 2^-126 to 2^126.
/// - Finite `point`, with `point / cell_size` from -2^21 to 2^21 (2097152) in
///   every component. The cell is then from `-2097152` to `2097152`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, and the compiler may replace the division with multiplication by
/// a reciprocal. The one-cell rounding bound is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family unbounded_grid_cell
/// @variant type=vec2f
@must_use public fn unbounded_grid_cell_2d(point: vec2f, cell_size: vec2f) -> vec2i {
    return vec2i(floor(point / cell_size));
}

/// Returns the cell containing `point` in an unbounded grid of cells of size
/// `cell_size`, where cell `0` starts at the origin on every axis.
///
/// Each component is `floor(point / cell_size)`, evaluated in `f32`, so points
/// below the origin get negative cells: `-0.5` with a cell size of `1` is in
/// cell `-1`. To place the grid elsewhere, subtract its origin from `point`
/// first.
///
/// Each cell includes its lower boundary. Rounding can move a point near a
/// cell boundary, including the origin, into the neighbouring cell, but never
/// further.
///
/// Requires:
///
/// - Each component of `cell_size` from 2^-126 to 2^126.
/// - Finite `point`, with `point / cell_size` from -2^21 to 2^21 (2097152) in
///   every component. The cell is then from `-2097152` to `2097152`.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled, and the compiler may replace the division with multiplication by
/// a reciprocal. The one-cell rounding bound is not guaranteed there. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family unbounded_grid_cell
/// @variant type=vec3f
@must_use public fn unbounded_grid_cell_3d(point: vec3f, cell_size: vec3f) -> vec3i {
    return vec3i(floor(point / cell_size));
}
