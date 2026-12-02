// Generated from src/shaders/spatial/neighbourhood.wesl.j2. Do not edit.
//! Visit the cells around a query point, for neighbour searches on a uniform
//! grid.
//!
//! Points are first binned into cells with a function from
//! `nibe::spatial::grid`. To find the points near a query, visit the cells
//! that might hold them, then check each point's actual distance. There are
//! two ways to choose the cells:
//!
//! - **Any radius:** pass the box around the query sphere, `query - radius` to
//!   `query + radius`, to `unbounded_grid_cell_range_3d` (or
//!   `grid_cell_range_3d` for a bounded grid) and loop over the range.
//! - **A fixed block:** visit the query's cell and its neighbours, using
//!   `neighbour_offset_2d` for the 9 cells of a 3x3 block or
//!   `neighbour_offset_3d` for the 27 cells of a 3x3x3 block. On an unbounded
//!   grid this finds every point within `radius` when
//!   `radius + (m + cell_size) * 2^-20 <= cell_size`, where `m` is the largest
//!   coordinate magnitude of the query and the points. Use the same
//!   `cell_size` on every axis, and no [subnormal](https://en.wikipedia.org/wiki/Subnormal_number) coordinates: each must be
//!   zero or at least 2^-126 in magnitude.
//!
//! ```wesl
//! import nibe::spatial::grid::{unbounded_grid_cell_3d, unbounded_grid_cell_range_3d};
//! import nibe::spatial::neighbourhood::neighbour_offset_3d;
//!
//! // Your storage: check the points stored for `cell`, for example found
//! // through a spatial hash (`nibe::spatial::hash`).
//! fn visit_cell(cell: vec3i, query: vec3f, radius: f32) {
//!     // Look up the cell's points and keep those within `radius` of `query`.
//! }
//!
//! // Visits every cell the box around the query sphere touches.
//! fn search(query: vec3f, radius: f32, cell_size: f32) {
//!     let range = unbounded_grid_cell_range_3d(query - radius, query + radius, vec3f(cell_size));
//!     for (var z = range.first.z; z <= range.last.z; z++) {
//!         for (var y = range.first.y; y <= range.last.y; y++) {
//!             for (var x = range.first.x; x <= range.last.x; x++) {
//!                 visit_cell(vec3i(x, y, z), query, radius);
//!             }
//!         }
//!     }
//! }
//!
//! // Visits the 27 cells around the query's cell. `cell_size` must be a
//! // little larger than `radius`, as described above.
//! fn search_block(query: vec3f, radius: f32, cell_size: f32) {
//!     let center = unbounded_grid_cell_3d(query, vec3f(cell_size));
//!     for (var k = 0u; k < 27u; k++) {
//!         visit_cell(center + neighbour_offset_3d(k), query, radius);
//!     }
//! }
//! ```
//!
//! Known issue: on Metal through wgpu, fast math may compute the binning
//! division as a reciprocal multiply, so the block search condition above is
//! not guaranteed there. See
//! [known issues](../known_issues.md#fast-math-on-metal).

// Provenance: original Nibe code.
//
// The block condition: binning `x / cell_size` is one division, within 2.5
// ULP, so under 2.5 * 2^-23 relative error even with directed rounding. Two
// points' computed positions can then differ by at most
// `radius / cell_size + m * 2^-20 / cell_size`, plus a flushed subnormal
// quotient, which the `cell_size * 2^-20` term covers. Subnormal inputs are
// excluded: flushing one can move it a whole cell. At most 1 keeps their
// cells adjacent.

/// Returns the `k`-th cell offset of a 3x3 block, each component from `-1` to
/// `1`, with `x` changing fastest: `k = 0` is `(-1, -1)`, `k = 4` is `(0, 0)`,
/// and `k = 8` is `(1, 1)`.
///
/// Requires `k` below `9`.
///
@must_use public fn neighbour_offset_2d(k: u32) -> vec2i {
    return vec2i(i32(k % 3u), i32(k / 3u)) - vec2i(1i);
}

/// Returns the `k`-th cell offset of a 3x3x3 block, each component from `-1`
/// to `1`, with `x` changing fastest, then `y`: `k = 0` is `(-1, -1, -1)`,
/// `k = 13` is `(0, 0, 0)`, and `k = 26` is `(1, 1, 1)`.
///
/// Requires `k` below `27`.
///
@must_use public fn neighbour_offset_3d(k: u32) -> vec3i {
    return vec3i(i32(k % 3u), i32((k / 3u) % 3u), i32(k / 9u)) - vec3i(1i);
}
