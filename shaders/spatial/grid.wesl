// Generated from src/shaders/spatial/grid.wesl.j2. Do not edit.
//! Find which cell of a [uniform grid](https://en.wikipedia.org/wiki/Regular_grid) contains a point, or which cells a box
//! touches.
//!
//! The grid covers an [axis-aligned box](https://en.wikipedia.org/wiki/Minimum_bounding_box#Axis-aligned_minimum_bounding_box) from `low` to `high` and divides each
//! axis into `cells_per_axis` equal cells. `grid_cell_2d` and `grid_cell_3d`
//! return the cell's coordinates, from `0` at `low` to `cells_per_axis - 1` at
//! `high`. Points outside the box map to the nearest cell on its edge.
//!
//! `unbounded_grid_cell_2d` and `unbounded_grid_cell_3d` instead divide all of
//! space into cells of a fixed size and return signed cell coordinates. Hash
//! those cells with `nibe::spatial::hash` to store data only for occupied
//! cells.
//!
//! `grid_cell_range_2d`, `grid_cell_range_3d`, and their `unbounded_` versions
//! return the block of cells a query box touches, for example to find the
//! points near a query. See `nibe::spatial::neighbourhood` for an example.
//!
//! To store per-cell data in a flat array, pass the cell to `flatten_2d` or
//! `flatten_3d` in `nibe::memory::index`. To turn a point into a single
//! sortable key, use `morton_code_2d` or `morton_code_3d` in
//! `nibe::spatial::morton`.
//!
//! To group points by cell within one workgroup, count each point's flattened
//! cell with the accumulating steps of `nibe::compute::workgroup::histogram`,
//! then fill each cell's list with its `_claim` step; that module's example
//! builds such lists. This fits grids of up to 256 cells, or up to
//! `WORKGROUP_SIZE` cells with the `histogram_lanes` steps.

// Provenance: original Nibe code. The bounded mapping follows MOPMesh's
// `morton_cell` (scale the offset from `low` by the extent, then by the cell
// count) with explicit handling for flat axes and the last cell.
//
// Error bounds, in units of 2^-23 times a position `p` in cells. WGSL allows
// directed rounding, so each correctly rounded operation may be off by one
// ULP (1), and a division by 2.5 ULP (2.5). Second-order terms are far below
// the margins here.
//
// - Bounded scaling, `(clamp(point, low, high) - low) / extent * n`: two
//   subtractions, a division, and a multiply, 5.5 in any order WGSL may
//   choose (every regrouping keeps the same four operations). At 2^20 cells
//   that is under 0.69 of a cell, so a point moves at most one cell.
// - Unbounded scaling, `point / cell_size`: one division, 2.5. Within 2^21
//   cells of the origin that is under 0.63 of a cell.
//
// A cell range must cover the query edge's own error, the error of any point
// binned beside it (whose position is at most `p + 1`), and the rounding of
// the padding expression `edge - (edge + 1) * allowance`. That expression
// rounds at most twice even if reassociated to
// `edge * (1 - allowance) - allowance` (1 - allowance is exact), so 2:
// - bounded: 5.5 p + 5.5 (p + 1) + 2 p = 13 p + 5.5, under the padding
//   2^-19 * (p + 1) = 16 (p + 1).
// - unbounded: 2.5 p + 2.5 (p + 1) + 2 p = 7 p + 2.5, under the padding
//   2^-20 * (p + 1) = 8 (p + 1).

// 2^-19, the bounded cell range's padding per cell of position.
const bounded_range_allowance = 1.9073486328125e-6;

// 2^-20, the unbounded cell range's padding per cell of position.
const unbounded_range_allowance = 9.5367431640625e-7;

// Returns `point`, clamped to the box, as a position in cell units from `low`.
// Flat axes give zero without dividing by zero. Requires the `grid_cell` domain.
fn scaled_position_2d(point: vec2f, low: vec2f, high: vec2f, cells_per_axis: u32) -> vec2f {
    let extent = high - low;
    let divisor = select(vec2f(1.0), extent, extent > vec2f(0.0));

    // The extent limits keep every order WGSL may evaluate this product and
    // quotient in finite. A subnormal intermediate only arises for offsets
    // that map to cell 0 either way.
    return (clamp(point, low, high) - low) / divisor * f32(cells_per_axis);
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
/// @variant type=vec2f
@must_use
public fn grid_cell_2d(point: vec2f, low: vec2f, high: vec2f, cells_per_axis: u32) -> vec2u {
    // Clamp in integers, because rounding just below `high` can give exactly
    // `cells_per_axis`.
    let scaled = scaled_position_2d(point, low, high, cells_per_axis);
    let last = vec2u(cells_per_axis - 1u);
    let cell = min(vec2u(scaled), last);

    // Division error may leave `high` short of the last cell, so place it
    // there directly. Flat axes, where `point` may also reach `high`, get cell 0.
    let with_high = select(cell, last, point >= high);
    return select(vec2u(0u), with_high, high - low > vec2f(0.0));
}

/// An inclusive block of grid cells: every cell from `first` to `last` in
/// each component.
/// @family CellRange
/// @variant type=vec2u
public struct CellRange_vec2u {
    /// The lowest cell in each component.
    first: vec2u,

    /// The highest cell in each component, never below `first`.
    last: vec2u,
}

/// Returns the cells of the grid used by `grid_cell_2d` that the
/// query box from `query_low` to `query_high` touches.
///
/// For every point in the closed query box, `grid_cell_2d` with the
/// same `low`, `high`, and `cells_per_axis` returns a cell in the range:
///
/// - The range can have one extra cell on a side where a query edge lies
///   within rounding error of a cell boundary, or up to three when that edge
///   is beyond cell 2^19 (524288).
/// - Parts of the query box outside the grid clamp to its edge cells, so a
///   query box entirely outside the grid gives the nearest edge cells.
/// - A flat axis gives cell `0` only.
///
/// Requires:
///
/// - `query_low <= query_high` in every component, with finite query corners.
/// - The `grid_cell_2d` domain for the other parameters.
/// - No subnormal coordinates: every component of the query corners, `low`,
///   `high`, and the binned points is zero or at least 2^-126 in magnitude.
///
/// Known issue: on Metal through wgpu, fast math may compute the division
/// as a reciprocal multiply or reorder the arithmetic, so the range is not
/// guaranteed to include every cell near its edges. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family grid_cell_range
/// @variant type=vec2f
@must_use
public fn grid_cell_range_2d(
    query_low: vec2f,
    query_high: vec2f,
    low: vec2f,
    high: vec2f,
    cells_per_axis: u32,
) -> CellRange_vec2u {
    // Widen each scaled edge by its rounding allowance before flooring.
    let edge_low = scaled_position_2d(query_low, low, high, cells_per_axis);
    let edge_high = scaled_position_2d(query_high, low, high, cells_per_axis);
    // Keep the position non-negative: WGSL saturates the conversion to `u32`,
    // but Naga's GLSL output converts with a plain `uint()`, which is
    // undefined for negative values.
    let first_position = max(edge_low - (edge_low + 1.0) * bounded_range_allowance, vec2f(0.0));
    let last_position = edge_high + (edge_high + 1.0) * bounded_range_allowance;

    // Clamp to the grid, then send flat axes to cell 0. At `high` the padded
    // position exceeds `cells_per_axis`, so the clamp gives the last cell.
    let last_cell = vec2u(cells_per_axis - 1u);
    let first = min(vec2u(first_position), last_cell);
    let last = min(vec2u(last_position), last_cell);
    let has_extent = high - low > vec2f(0.0);
    return CellRange_vec2u(
            select(vec2u(0u), first, has_extent),
            select(vec2u(0u), last, has_extent),
        );
}

// Returns `point`, clamped to the box, as a position in cell units from `low`.
// Flat axes give zero without dividing by zero. Requires the `grid_cell` domain.
fn scaled_position_3d(point: vec3f, low: vec3f, high: vec3f, cells_per_axis: u32) -> vec3f {
    let extent = high - low;
    let divisor = select(vec3f(1.0), extent, extent > vec3f(0.0));

    // The extent limits keep every order WGSL may evaluate this product and
    // quotient in finite. A subnormal intermediate only arises for offsets
    // that map to cell 0 either way.
    return (clamp(point, low, high) - low) / divisor * f32(cells_per_axis);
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
    // Clamp in integers, because rounding just below `high` can give exactly
    // `cells_per_axis`.
    let scaled = scaled_position_3d(point, low, high, cells_per_axis);
    let last = vec3u(cells_per_axis - 1u);
    let cell = min(vec3u(scaled), last);

    // Division error may leave `high` short of the last cell, so place it
    // there directly. Flat axes, where `point` may also reach `high`, get cell 0.
    let with_high = select(cell, last, point >= high);
    return select(vec3u(0u), with_high, high - low > vec3f(0.0));
}

/// An inclusive block of grid cells: every cell from `first` to `last` in
/// each component.
/// @family CellRange
/// @variant type=vec3u
public struct CellRange_vec3u {
    /// The lowest cell in each component.
    first: vec3u,

    /// The highest cell in each component, never below `first`.
    last: vec3u,
}

/// Returns the cells of the grid used by `grid_cell_3d` that the
/// query box from `query_low` to `query_high` touches.
///
/// For every point in the closed query box, `grid_cell_3d` with the
/// same `low`, `high`, and `cells_per_axis` returns a cell in the range:
///
/// - The range can have one extra cell on a side where a query edge lies
///   within rounding error of a cell boundary, or up to three when that edge
///   is beyond cell 2^19 (524288).
/// - Parts of the query box outside the grid clamp to its edge cells, so a
///   query box entirely outside the grid gives the nearest edge cells.
/// - A flat axis gives cell `0` only.
///
/// Requires:
///
/// - `query_low <= query_high` in every component, with finite query corners.
/// - The `grid_cell_3d` domain for the other parameters.
/// - No subnormal coordinates: every component of the query corners, `low`,
///   `high`, and the binned points is zero or at least 2^-126 in magnitude.
///
/// Known issue: on Metal through wgpu, fast math may compute the division
/// as a reciprocal multiply or reorder the arithmetic, so the range is not
/// guaranteed to include every cell near its edges. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family grid_cell_range
/// @variant type=vec3f
@must_use
public fn grid_cell_range_3d(
    query_low: vec3f,
    query_high: vec3f,
    low: vec3f,
    high: vec3f,
    cells_per_axis: u32,
) -> CellRange_vec3u {
    // Widen each scaled edge by its rounding allowance before flooring.
    let edge_low = scaled_position_3d(query_low, low, high, cells_per_axis);
    let edge_high = scaled_position_3d(query_high, low, high, cells_per_axis);
    // Keep the position non-negative: WGSL saturates the conversion to `u32`,
    // but Naga's GLSL output converts with a plain `uint()`, which is
    // undefined for negative values.
    let first_position = max(edge_low - (edge_low + 1.0) * bounded_range_allowance, vec3f(0.0));
    let last_position = edge_high + (edge_high + 1.0) * bounded_range_allowance;

    // Clamp to the grid, then send flat axes to cell 0. At `high` the padded
    // position exceeds `cells_per_axis`, so the clamp gives the last cell.
    let last_cell = vec3u(cells_per_axis - 1u);
    let first = min(vec3u(first_position), last_cell);
    let last = min(vec3u(last_position), last_cell);
    let has_extent = high - low > vec3f(0.0);
    return CellRange_vec3u(
            select(vec3u(0u), first, has_extent),
            select(vec3u(0u), last, has_extent),
        );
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
///   every component. The cell is then from `-2097153` to `2097152`.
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

/// An inclusive block of signed grid cells: every cell from `first` to `last`
/// in each component.
/// @family CellRange
/// @variant type=vec2i
public struct CellRange_vec2i {
    /// The lowest cell in each component.
    first: vec2i,

    /// The highest cell in each component, never below `first`.
    last: vec2i,
}

/// Returns the cells of the grid used by `unbounded_grid_cell_2d`
/// that the query box from `query_low` to `query_high` touches.
///
/// For every point in the closed query box, `unbounded_grid_cell_2d`
/// with the same `cell_size` returns a cell in the range. The range can have
/// one extra cell on a side where a query edge lies within rounding error of a
/// cell boundary, or up to three when that edge is over 2^20 cells from the
/// origin.
///
/// Requires:
///
/// - `query_low <= query_high` in every component.
/// - Both query corners in the `unbounded_grid_cell_2d` domain.
/// - No subnormal coordinates: every component of the query corners and the
///   binned points is zero or at least 2^-126 in magnitude.
///
/// Known issue: on Metal through wgpu, fast math may compute the division
/// as a reciprocal multiply, so the range is not guaranteed to include every
/// cell near its edges. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family unbounded_grid_cell_range
/// @variant type=vec2f
@must_use
public fn unbounded_grid_cell_range_2d(
    query_low: vec2f,
    query_high: vec2f,
    cell_size: vec2f,
) -> CellRange_vec2i {
    // Widen each scaled edge by its rounding allowance before flooring.
    let edge_low = query_low / cell_size;
    let edge_high = query_high / cell_size;
    let first = floor(edge_low - (abs(edge_low) + 1.0) * unbounded_range_allowance);
    let last = floor(edge_high + (abs(edge_high) + 1.0) * unbounded_range_allowance);
    return CellRange_vec2i(vec2i(first), vec2i(last));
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
///   every component. The cell is then from `-2097153` to `2097152`.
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

/// An inclusive block of signed grid cells: every cell from `first` to `last`
/// in each component.
/// @family CellRange
/// @variant type=vec3i
public struct CellRange_vec3i {
    /// The lowest cell in each component.
    first: vec3i,

    /// The highest cell in each component, never below `first`.
    last: vec3i,
}

/// Returns the cells of the grid used by `unbounded_grid_cell_3d`
/// that the query box from `query_low` to `query_high` touches.
///
/// For every point in the closed query box, `unbounded_grid_cell_3d`
/// with the same `cell_size` returns a cell in the range. The range can have
/// one extra cell on a side where a query edge lies within rounding error of a
/// cell boundary, or up to three when that edge is over 2^20 cells from the
/// origin.
///
/// Requires:
///
/// - `query_low <= query_high` in every component.
/// - Both query corners in the `unbounded_grid_cell_3d` domain.
/// - No subnormal coordinates: every component of the query corners and the
///   binned points is zero or at least 2^-126 in magnitude.
///
/// Known issue: on Metal through wgpu, fast math may compute the division
/// as a reciprocal multiply, so the range is not guaranteed to include every
/// cell near its edges. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family unbounded_grid_cell_range
/// @variant type=vec3f
@must_use
public fn unbounded_grid_cell_range_3d(
    query_low: vec3f,
    query_high: vec3f,
    cell_size: vec3f,
) -> CellRange_vec3i {
    // Widen each scaled edge by its rounding allowance before flooring.
    let edge_low = query_low / cell_size;
    let edge_high = query_high / cell_size;
    let first = floor(edge_low - (abs(edge_low) + 1.0) * unbounded_range_allowance);
    let last = floor(edge_high + (abs(edge_high) + 1.0) * unbounded_range_allowance);
    return CellRange_vec3i(vec3i(first), vec3i(last));
}
