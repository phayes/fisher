// Generated from src/shaders/spatial/spacing.wesl.j2. Do not edit.
//! Checks for keeping placed objects apart and choosing which candidate gets
//! space first, using exact integer comparisons.
//!
//! Represent each object's footprint as a disc: a filled circle with a centre
//! and radius. Use `discs_overlap_i32` to check whether two footprints overlap,
//! or `disc_contains_point_i32` to check whether a footprint covers a point.
//! Touching discs don't overlap, and points on a disc's edge aren't covered.
//! Use `discs_gap_sign_i32` to distinguish overlap, touching, and separation.
//! Use `disc_point_side_i32` to distinguish points inside, on, or outside
//! a disc's edge.
//!
//! When candidates compete for space, `cmp_rank_ratio` puts the smaller
//! rank-to-weight ratio first. The `cmp_rank_ratio_cell_2d` and
//! `cmp_rank_ratio_cell_3d` functions use grid coordinates to break ratio ties.
//!
//! All comparisons are exact for every input. Use integer positions and radii
//! measured in the same grid units, with a shared origin and scale wherever
//! placement decisions must agree. See `nibe_gpu::geom::predicates` for
//! guidance on converting positions to an integer grid.
//!
//! This example checks whether candidate `b` comes before `a` and overlaps it.
//! The caller decides which candidates to keep.
//!
//! ```wesl
//! import nibe_gpu::spatial::spacing::{cmp_rank_ratio_cell_2d, discs_overlap_i32};
//!
//! struct Candidate {
//!     centre: vec2i,
//!     radius: u32,
//!     rank: u32,
//!     weight: u32,
//!     cell: vec2i,
//! }
//!
//! // Returns whether `b` has priority over `a` and their footprints overlap.
//! fn blocks(a: Candidate, b: Candidate) -> bool {
//!     let b_first = cmp_rank_ratio_cell_2d(b.rank, b.weight, b.cell, a.rank, a.weight, a.cell) < 0i;
//!     return b_first && discs_overlap_i32(a.centre, a.radius, b.centre, b.radius);
//! }
//! ```

// Original Nibe implementation using the integer helpers in
// `nibe_gpu::math::integer::arith` and `nibe_gpu::math::integer::wide`.

import nibe_gpu::math::integer::arith::abs_diff_vec2i;
import nibe_gpu::math::integer::wide::{
    add_carry_u32,
    add_i128,
    cmp_u64,
    mul_wide_u32,
    mul_wide_u64,
    sign_i128,
    sub_i128
};

/// Returns `-1` if two discs overlap, `0` if they touch, or `1` if they
/// are apart.
///
/// The gap is the distance between `centre_a` and `centre_b` minus the sum
/// of `radius_a` and `radius_b`. A negative gap means overlap.
/// Use `discs_gap_sign_i32(...) <= 0i` to include touching discs, or
/// `discs_overlap_i32` to exclude them.
/// Two discs of radius `0` at the same centre touch.
///
/// Measure centres and radii in the same units. The result is exact for every
/// input, including centres at opposite ends of the `i32` range and radii
/// whose sum exceeds the `u32` range.
///
@must_use
public fn discs_gap_sign_i32(
    centre_a: vec2i,
    radius_a: u32,
    centre_b: vec2i,
    radius_b: u32,
) -> i32 {
    // Keep the squared distance exact: each offset is below \\(2^{32}\\),
    // but the sum of squares can need 65 bits.
    let offset = abs_diff_vec2i(centre_a, centre_b);
    let dx2 = mul_wide_u32(offset.x, offset.x);
    let dy2 = mul_wide_u32(offset.y, offset.y);
    let distance2 = add_i128(vec4u(dx2, 0u, 0u), vec4u(dy2, 0u, 0u));

    // Preserve the carry when adding radii. Their sum is below \\(2^{33}\\),
    // and its square is below \\(2^{66}\\).
    let reach = add_carry_u32(radius_a, radius_b, 0u);
    let reach2 = mul_wide_u64(reach, reach);

    // Comparing squared distances gives the same overlap, touch, or apart
    // result without a square root. The difference fits in 128 bits.
    return sign_i128(sub_i128(distance2, reach2));
}

/// Returns whether two discs overlap, excluding discs that only touch.
///
/// Overlap means the distance between `centre_a` and `centre_b` is strictly
/// less than the sum of `radius_a` and `radius_b`. Discs that only touch
/// don't overlap.
///
/// Two discs of radius `0` never overlap. A disc of radius `0` overlaps a
/// larger disc only when its centre lies strictly inside the larger disc.
///
/// Measure centres and radii in the same units. The result is exact for every
/// input. Use `discs_gap_sign_i32` to tell touching discs from separate ones.
///
/// To check whether two points are closer than a distance `d`, use
/// `disc_contains_point_i32` with radius `d`.
///
@must_use
public fn discs_overlap_i32(
    centre_a: vec2i,
    radius_a: u32,
    centre_b: vec2i,
    radius_b: u32,
) -> bool {
    return discs_gap_sign_i32(centre_a, radius_a, centre_b, radius_b) < 0i;
}

/// Returns `-1` if `point` is inside the disc, `0` if it is on the edge,
/// or `1` if it is outside. The disc is defined by `centre` and `radius`.
///
/// Use `disc_point_side_i32(...) <= 0i` to count the edge as covered, or
/// `disc_contains_point_i32` to exclude the edge. With a radius of `0`, the
/// centre is on the edge and every other point is outside.
///
/// Measure positions and radius in the same units. The result is exact for
/// every input.
///
@must_use public fn disc_point_side_i32(centre: vec2i, radius: u32, point: vec2i) -> i32 {
    return discs_gap_sign_i32(centre, radius, point, 0u);
}

/// Returns whether `point` is strictly inside the disc with the given
/// `centre` and `radius`.
///
/// Measure positions and radius in the same units. A point on the edge
/// returns `false`. A radius of `0` covers nothing, including the centre.
/// Use `disc_point_side_i32` to distinguish an edge point from an outside point.
///
/// The result is exact for every input.
///
@must_use public fn disc_contains_point_i32(centre: vec2i, radius: u32, point: vec2i) -> bool {
    return disc_point_side_i32(centre, radius, point) < 0i;
}

/// Returns `-1`, `0`, or `1` when the ratio `rank_a / weight_a` is smaller
/// than, equal to, or larger than `rank_b / weight_b`, respectively.
///
/// Use the smaller ratio to give a candidate priority when competing for
/// space. The rank sets its starting priority; the weight adjusts it.
/// For a fixed positive weight, a lower rank comes first. For a fixed
/// positive rank, a higher weight comes first.
///
/// Comparison is exact for every `u32` input, because the cross products
/// are formed at full 64-bit width. Fractions are compared without rounding,
/// so \\(1/2\\) and \\(2/4\\) tie.
///
/// Increasing a candidate's weight never lowers its priority. With uniformly
/// random ranks, a larger weight improves its chance of coming first, but
/// that chance is not proportional to weight. A candidate with twice another's
/// weight comes first with probability close to \\(3/4\\), not \\(2/3\\).
///
/// A weight of `0` means an infinite ratio, even when the rank is `0`.
/// It comes after every nonzero weight and ties with every other zero weight.
///
/// Use `cmp_rank_ratio_cell_2d` or `cmp_rank_ratio_cell_3d` to break ratio
/// ties by grid cell.
///
@must_use public fn cmp_rank_ratio(rank_a: u32, weight_a: u32, rank_b: u32, weight_b: u32) -> i32 {
    // Handle infinite ratios first, including a zero rank with zero weight.
    let a_infinite = weight_a == 0u;
    let b_infinite = weight_b == 0u;
    if a_infinite || b_infinite {
        return select(0i, 1i, a_infinite) - select(0i, 1i, b_infinite);
    }

    // Compare fractions by multiplying each rank by the other weight.
    // Both products fit in 64 bits, so no division or rounding is needed.
    return cmp_u64(mul_wide_u32(rank_a, weight_b), mul_wide_u32(rank_b, weight_a));
}

/// Returns `-1`, `0`, or `1` when candidate `a` comes before, ties with,
/// or comes after candidate `b`, respectively.
///
/// Each candidate supplies a rank, weight, and grid cell coordinates.
/// `cmp_rank_ratio` compares the ranks and weights first, with zero weights
/// coming last and tying with each other. If the ratios tie, compare cell
/// coordinates as signed integers: `x` first, then
/// `y`.
/// The first differing coordinate decides; the smaller comes first.
///
/// The result is exact for every input. It is `0` only when both ratios and
/// cells are equal.
///
/// Parallel spacing rounds may keep a candidate unless an earlier candidate
/// that overlaps it has been kept. These rounds need a strict order: every
/// pair of different candidates must have a clear winner. Ties can cause
/// overlapping candidates to both be kept, or both be rejected.
///
/// Cell coordinates break all ties when each cell holds at most one
/// candidate. If a cell can hold several candidates, break any remaining tie
/// with a unique value, such as the candidate's index within that cell.
///
/// @family cmp_rank_ratio_cell
/// @variant type=vec2i
@must_use
public fn cmp_rank_ratio_cell_2d(
    rank_a: u32,
    weight_a: u32,
    cell_a: vec2i,
    rank_b: u32,
    weight_b: u32,
    cell_b: vec2i,
) -> i32 {
    var order = cmp_rank_ratio(rank_a, weight_a, rank_b, weight_b);

    // Check this coordinate only if the ratio and earlier coordinates tie.
    if order == 0i {
        order = select(0i, 1i, cell_a.x > cell_b.x) - select(0i, 1i, cell_a.x < cell_b.x);
    }
    if order == 0i {
        order = select(0i, 1i, cell_a.y > cell_b.y) - select(0i, 1i, cell_a.y < cell_b.y);
    }
    return order;
}

/// Returns `-1`, `0`, or `1` when candidate `a` comes before, ties with,
/// or comes after candidate `b`, respectively.
///
/// Each candidate supplies a rank, weight, and grid cell coordinates.
/// `cmp_rank_ratio` compares the ranks and weights first, with zero weights
/// coming last and tying with each other. If the ratios tie, compare cell
/// coordinates as signed integers: `x` first, then
/// `y`, then `z`.
/// The first differing coordinate decides; the smaller comes first.
///
/// The result is exact for every input. It is `0` only when both ratios and
/// cells are equal.
///
/// Parallel spacing rounds may keep a candidate unless an earlier candidate
/// that overlaps it has been kept. These rounds need a strict order: every
/// pair of different candidates must have a clear winner. Ties can cause
/// overlapping candidates to both be kept, or both be rejected.
///
/// Cell coordinates break all ties when each cell holds at most one
/// candidate. If a cell can hold several candidates, break any remaining tie
/// with a unique value, such as the candidate's index within that cell.
///
/// @family cmp_rank_ratio_cell
/// @variant type=vec3i
@must_use
public fn cmp_rank_ratio_cell_3d(
    rank_a: u32,
    weight_a: u32,
    cell_a: vec3i,
    rank_b: u32,
    weight_b: u32,
    cell_b: vec3i,
) -> i32 {
    var order = cmp_rank_ratio(rank_a, weight_a, rank_b, weight_b);

    // Check this coordinate only if the ratio and earlier coordinates tie.
    if order == 0i {
        order = select(0i, 1i, cell_a.x > cell_b.x) - select(0i, 1i, cell_a.x < cell_b.x);
    }
    if order == 0i {
        order = select(0i, 1i, cell_a.y > cell_b.y) - select(0i, 1i, cell_a.y < cell_b.y);
    }
    if order == 0i {
        order = select(0i, 1i, cell_a.z > cell_b.z) - select(0i, 1i, cell_a.z < cell_b.z);
    }
    return order;
}
