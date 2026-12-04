// Generated from src/shaders/geom/disc.wesl.j2. Do not edit.
//! Test whether discs overlap or contain points, using exact integer grid
//! coordinates.
//!
//! A disc is a filled circle, specified by its centre and radius. It can
//! represent an object's footprint when placing objects without overlap.
//! `discs_overlap_grid_i32` tests two footprints; `disc_contains_point_grid_i32`
//! tests whether a point lies strictly inside one. These tests exclude
//! touching discs and points on the edge.
//!
//! To handle contact separately, use `discs_gap_sign_grid_i32` to distinguish
//! overlap, touching, and separation, or `disc_point_side_grid_i32` to
//! distinguish points inside, on, and outside the edge.
//!
//! Results are exact across the full input ranges. Measure integer positions
//! and radii in the same grid units. All callers making shared placement
//! decisions must use the same origin and scale; see
//! `nibe_gpu::geom::predicates` for guidance on converting positions to a grid.
//!
//! **Choosing which object to keep.** A placement algorithm can consider
//! candidates in priority order, keeping each unless it overlaps an earlier
//! candidate already kept. When doing this in parallel rounds, give every
//! pair of different candidates a clear order. Unresolved ties can cause
//! overlapping candidates to both be kept or both be rejected.
//!
//! For example, compare `rank / weight` with `cmp_ratio_u32` from
//! `nibe_gpu::math::integer::order`, giving the smaller ratio priority. Break
//! equal ratios by comparing cell coordinates with `cmp_lexicographic_vec2i`
//! or `cmp_lexicographic_vec3i` from the same module. These
//! compare `x` first, then later coordinates until they find a difference.
//! Cells resolve every tie if each holds at most one candidate. Otherwise,
//! also compare a unique value such as the candidate’s index within its cell.
//!
//! This example assumes at most one candidate per cell. It checks whether
//! `b` has priority over `a` and overlaps it; the caller still tracks which
//! candidates have been kept. A weight of `0` sorts after nonzero weights;
//! two zero weights tie on ratio and are ordered by cell.
//!
//! ```wesl
//! import nibe_gpu::geom::disc::discs_overlap_grid_i32;
//! import nibe_gpu::math::integer::order::{cmp_lexicographic_vec2i, cmp_ratio_u32};
//!
//! struct Candidate {
//!     centre: vec2i,
//!     radius: u32,
//!     rank: u32,
//!     weight: u32,
//!     cell: vec2i,
//! }
//!
//! // Returns `-1` when `a` has priority, `1` when `b` has priority, or `0`
//! // when both the ratios and cells match.
//! fn cmp_candidates(a: Candidate, b: Candidate) -> i32 {
//!     let order = cmp_ratio_u32(a.rank, a.weight, b.rank, b.weight);
//!     return select(cmp_lexicographic_vec2i(a.cell, b.cell), order, order != 0i);
//! }
//!
//! // Returns whether `b` would block `a` if `b` is kept.
//! fn blocks(a: Candidate, b: Candidate) -> bool {
//!     let b_first = cmp_candidates(b, a) < 0i;
//!     return b_first && discs_overlap_grid_i32(a.centre, a.radius, b.centre, b.radius);
//! }
//! ```

// Provenance: original Nibe code, using exact integer arithmetic.

import nibe_gpu::math::integer::arith::abs_diff_vec2i;
import nibe_gpu::math::integer::wide::{
    add_carry_u32,
    add_i128,
    mul_wide_u32,
    mul_wide_u64,
    sign_i128,
    sub_i128
};

/// Returns `-1` when two discs overlap, `0` when they just touch, or `1`
/// when they are separated by a positive gap.
///
/// The gap is the distance between the centres, `centre_a` and `centre_b`,
/// minus the sum of the radii, `radius_a` and `radius_b`. Only its sign is
/// returned: a negative gap means overlap.
/// Use `discs_gap_sign_grid_i32(...) <= 0i` to include touching discs, or
/// `discs_overlap_grid_i32` to exclude them.
/// Two discs of radius `0` at the same centre touch.
///
/// Measure centres and radii in the same units. The result is exact for every
/// input, including centres at opposite ends of the `i32` range and radii
/// whose sum exceeds the `u32` range.
///
@must_use
public fn discs_gap_sign_grid_i32(
    centre_a: vec2i,
    radius_a: u32,
    centre_b: vec2i,
    radius_b: u32,
) -> i32 {
    // Each coordinate difference is below \\(2^{32}\\),
    // so use wide arithmetic for the squared distance, which can need 65 bits.
    let offset = abs_diff_vec2i(centre_a, centre_b);
    let dx2 = mul_wide_u32(offset.x, offset.x);
    let dy2 = mul_wide_u32(offset.y, offset.y);
    let distance2 = add_i128(vec4u(dx2, 0u, 0u), vec4u(dy2, 0u, 0u));

    // Keep the carry from adding the radii: their sum is below \\(2^{33}\\),
    // and its square is below \\(2^{66}\\).
    let reach = add_carry_u32(radius_a, radius_b, 0u);
    let reach2 = mul_wide_u64(reach, reach);

    // Squaring preserves the comparison because distance and reach are
    // nonnegative. Their squared difference fits in 128 bits.
    return sign_i128(sub_i128(distance2, reach2));
}

/// Returns whether two discs overlap, excluding discs that only touch.
///
/// Returns `true` only when the distance between `centre_a` and `centre_b`
/// is less than `radius_a + radius_b`.
///
/// Two discs of radius `0` never overlap. A radius of `0` represents a
/// point, which overlaps a larger disc only when strictly inside it.
///
/// Measure centres and radii in the same units. The result is exact for every
/// input. Use `discs_gap_sign_grid_i32` to distinguish touching discs from
/// discs with a gap between them.
///
/// To check whether two points are closer than a distance `d`, use
/// `disc_contains_point_grid_i32` with radius `d`.
///
@must_use
public fn discs_overlap_grid_i32(
    centre_a: vec2i,
    radius_a: u32,
    centre_b: vec2i,
    radius_b: u32,
) -> bool {
    return discs_gap_sign_grid_i32(centre_a, radius_a, centre_b, radius_b) < 0i;
}

/// Returns `-1` if `point` is strictly inside the disc with the given
/// `centre` and `radius`, `0` if it is on the edge, or `1` if it is outside.
///
/// Use `disc_point_side_grid_i32(...) <= 0i` to count the edge as covered, or
/// `disc_contains_point_grid_i32` to exclude the edge. With a radius of `0`,
/// the centre is on the edge and every other point is outside.
///
/// Measure positions and radius in the same units. The result is exact for
/// every input.
///
@must_use public fn disc_point_side_grid_i32(centre: vec2i, radius: u32, point: vec2i) -> i32 {
    return discs_gap_sign_grid_i32(centre, radius, point, 0u);
}

/// Returns whether `point` is strictly inside the disc with the given
/// `centre` and `radius`.
///
/// Measure positions and radius in the same units. Returns `false` for
/// points on the edge. A radius of `0` returns `false` for every point,
/// including the centre. Use `disc_point_side_grid_i32` to distinguish points
/// on the edge from points outside.
///
/// The result is exact for every input.
///
@must_use public fn disc_contains_point_grid_i32(centre: vec2i, radius: u32, point: vec2i) -> bool {
    return disc_point_side_grid_i32(centre, radius, point) < 0i;
}
