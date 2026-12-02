// Generated from src/shaders/noise/split.wesl.j2. Do not edit.
//! Split coordinates: positions held as an integer lattice cell plus a
//! fraction within that cell.
//!
//! An `f32` position loses detail as it grows: at 2^20 its spacing is already
//! 1/8. A split coordinate keeps the fraction at full precision however far the
//! cell is from the origin, so noise sampled from it looks the same everywhere.
//! `nibe::noise::gradient`, `nibe::noise::value`,
//! `nibe::noise::cellular` and `nibe::noise::fractal` accept split
//! coordinates directly.
//!
//! - Build one from a small position with `split_from`, or from a cell you
//!   already know plus a local offset with `split_from_parts`.
//! - Move it with `split_translate`, mirror it with `split_negate`, and double
//!   it exactly with `split_double`, as for each octave of a [fractal sum](https://en.wikipedia.org/wiki/Fractional_Brownian_motion).
//! - Convert back with `split_to`, which rounds to `f32`.
//!
//! ```wesl
//! import nibe::noise::split::{Split_vec2f, split_double_vec2f, split_from_parts_vec2f, split_translate_vec2f};
//!
//! // World chunks are 256 cells square.
//! const cells_per_chunk = 256i;
//!
//! // Returns the position `local` cells into chunk `chunk`, at twice the
//! // frequency and shifted by half a cell.
//! fn next_octave(chunk: vec2i, local: vec2f) -> Split_vec2f {
//!     let p = split_from_parts_vec2f(chunk * cells_per_chunk, local);
//!     return split_translate_vec2f(split_double_vec2f(p), vec2f(0.5));
//! }
//! ```
//!
//! Every function returns a fraction at least `0` and below `1` in every
//! component, so the cell is the floor of the position it represents. Cells
//! are `i32`: each function states how much room it needs before a cell
//! component would [overflow](https://en.wikipedia.org/wiki/Integer_overflow).

// Provenance: original Nibe code.

/// A position split into the integer lattice cell holding it and the fraction
/// of the way through that cell. The position is `cell + fraction`.
/// @family Split
/// @variant type=vec2f
public struct Split_vec2f {
    /// The lattice cell: the floor of the position.
    cell: vec2i,

    /// The position within `cell`, at least `0` and below `1` in every component.
    fraction: vec2f,
}

/// Returns the split coordinate `cell + offset`, with `offset` of any size or
/// sign: its whole part moves to the cell and the rest becomes the fraction.
///
/// Requires, in every component:
/// - finite `offset` whose floor is itself in the `i32` range;
/// - `cell + floor(offset)` from the `i32` minimum to one below the `i32`
///   maximum, so a carry of one more cell still fits.
///
/// The position `cell + fraction` is within 2^-23 of `cell + offset`. The
/// fraction can round: an `offset` component just below `0` can give a fraction
/// that rounds up to `1`, and the result then moves to the next cell with a
/// fraction of `0`.
///
/// @family split_from_parts
/// @variant type=vec2f
@must_use public fn split_from_parts_vec2f(cell: vec2i, offset: vec2f) -> Split_vec2f {
    let whole = floor(offset);
    // Rounding, reassociation or flushing can leave `offset - whole` slightly
    // outside [0, 1): just below 0, or exactly 1 for a tiny negative offset.
    // Clamping below and carrying above both move the position by at most
    // that rounding.
    let fraction = max(offset - whole, vec2f(0.0));
    let wrap = fraction >= vec2f(1.0);
    return Split_vec2f(
            cell + vec2i(whole) + select(vec2i(0i), vec2i(1i), wrap),
            select(fraction, vec2f(0.0), wrap),
        );
}

/// Returns `position` as a split coordinate.
///
/// Requires finite `position` whose floor is in the `i32` range and below the
/// `i32` maximum in every component. The position `cell + fraction` is within
/// 2^-23 of `position`, as `split_from_parts` describes.
///
/// Positions far from the origin have already lost detail as `f32` values.
/// To keep it, build the coordinate from a cell and a local offset with
/// `split_from_parts`.
///
/// @family split_from
/// @variant type=vec2f
@must_use public fn split_from_vec2f(position: vec2f) -> Split_vec2f {
    return split_from_parts_vec2f(vec2i(0i), position);
}

/// Returns `split` as an `f32` position, `cell + fraction`, rounded to `f32`.
///
/// The result loses detail as the cell grows: beyond 2^24 it can't hold the
/// fraction at all.
///
/// @family split_to
/// @variant type=vec2f
@must_use public fn split_to_vec2f(split: Split_vec2f) -> vec2f {
    return vec2f(split.cell) + split.fraction;
}

/// Returns `split` doubled.
///
/// Doubling moves the fraction's carry into the cell, so the result's cell is
/// `2 * cell` or `2 * cell + 1`. Use it to step a fractal sum from one octave to
/// the next. The result is exact when the fraction is a normal `f32` or zero;
/// a subnormal fraction may flush to zero first.
///
/// Requires every cell component from `-2^30` to `2^30 - 1`, so the result
/// stays in the `i32` range. Each doubling halves that range, so `n` doublings
/// require cells within `-2^(31 - n)` to `2^(31 - n) - 1`.
///
/// @family split_double
/// @variant type=vec2f
@must_use public fn split_double_vec2f(split: Split_vec2f) -> Split_vec2f {
    // For a normal fraction below 1, doubling is exact and stays below 2, and
    // subtracting a carry of 1 from a value in [1, 2) is exact.
    let doubled = 2.0 * split.fraction;
    let carry = floor(doubled);
    return Split_vec2f(2 * split.cell + vec2i(carry), doubled - carry);
}

/// Returns `split` moved by `offset`.
///
/// Requires, in every component:
/// - finite `offset` whose floor is itself in the `i32` range;
/// - `split.cell + floor(offset)` from the `i32` minimum to one below the
///   `i32` maximum, so a carry of one more cell still fits.
///
/// The result's position is within 2^-21 of `split` plus `offset`, however far
/// the cell is from the origin.
///
/// @family split_translate
/// @variant type=vec2f
@must_use public fn split_translate_vec2f(split: Split_vec2f, offset: vec2f) -> Split_vec2f {
    // Split the offset first, so the sum of the two fractions stays in [0, 2).
    let moved = split_from_parts_vec2f(split.cell, offset);
    return split_from_parts_vec2f(moved.cell, split.fraction + moved.fraction);
}

/// Returns the split coordinate of `-(cell + fraction)`.
///
/// Where a fraction component is `0`, the result's cell is `-cell` with a
/// fraction of `0`. Elsewhere it is usually `-cell - 1` with a fraction of
/// `1 - fraction`, rounded to `f32`. When that rounds to `1`, as it can for a
/// fraction below 2^-24, the result is `-cell` with a fraction of `0` instead.
/// Either way the position is within 2^-23 of the exact negation.
///
/// Requires every cell component above the `i32` minimum.
///
/// @family split_negate
/// @variant type=vec2f
@must_use public fn split_negate_vec2f(split: Split_vec2f) -> Split_vec2f {
    // `~cell` is `-cell - 1` with no overflow; a fraction of `1 - 0` then wraps.
    return split_from_parts_vec2f(~split.cell, vec2f(1.0) - split.fraction);
}

/// A position split into the integer lattice cell holding it and the fraction
/// of the way through that cell. The position is `cell + fraction`.
/// @family Split
/// @variant type=vec3f
public struct Split_vec3f {
    /// The lattice cell: the floor of the position.
    cell: vec3i,

    /// The position within `cell`, at least `0` and below `1` in every component.
    fraction: vec3f,
}

/// Returns the split coordinate `cell + offset`, with `offset` of any size or
/// sign: its whole part moves to the cell and the rest becomes the fraction.
///
/// Requires, in every component:
/// - finite `offset` whose floor is itself in the `i32` range;
/// - `cell + floor(offset)` from the `i32` minimum to one below the `i32`
///   maximum, so a carry of one more cell still fits.
///
/// The position `cell + fraction` is within 2^-23 of `cell + offset`. The
/// fraction can round: an `offset` component just below `0` can give a fraction
/// that rounds up to `1`, and the result then moves to the next cell with a
/// fraction of `0`.
///
/// @family split_from_parts
/// @variant type=vec3f
@must_use public fn split_from_parts_vec3f(cell: vec3i, offset: vec3f) -> Split_vec3f {
    let whole = floor(offset);
    // Rounding, reassociation or flushing can leave `offset - whole` slightly
    // outside [0, 1): just below 0, or exactly 1 for a tiny negative offset.
    // Clamping below and carrying above both move the position by at most
    // that rounding.
    let fraction = max(offset - whole, vec3f(0.0));
    let wrap = fraction >= vec3f(1.0);
    return Split_vec3f(
            cell + vec3i(whole) + select(vec3i(0i), vec3i(1i), wrap),
            select(fraction, vec3f(0.0), wrap),
        );
}

/// Returns `position` as a split coordinate.
///
/// Requires finite `position` whose floor is in the `i32` range and below the
/// `i32` maximum in every component. The position `cell + fraction` is within
/// 2^-23 of `position`, as `split_from_parts` describes.
///
/// Positions far from the origin have already lost detail as `f32` values.
/// To keep it, build the coordinate from a cell and a local offset with
/// `split_from_parts`.
///
/// @family split_from
/// @variant type=vec3f
@must_use public fn split_from_vec3f(position: vec3f) -> Split_vec3f {
    return split_from_parts_vec3f(vec3i(0i), position);
}

/// Returns `split` as an `f32` position, `cell + fraction`, rounded to `f32`.
///
/// The result loses detail as the cell grows: beyond 2^24 it can't hold the
/// fraction at all.
///
/// @family split_to
/// @variant type=vec3f
@must_use public fn split_to_vec3f(split: Split_vec3f) -> vec3f {
    return vec3f(split.cell) + split.fraction;
}

/// Returns `split` doubled.
///
/// Doubling moves the fraction's carry into the cell, so the result's cell is
/// `2 * cell` or `2 * cell + 1`. Use it to step a fractal sum from one octave to
/// the next. The result is exact when the fraction is a normal `f32` or zero;
/// a subnormal fraction may flush to zero first.
///
/// Requires every cell component from `-2^30` to `2^30 - 1`, so the result
/// stays in the `i32` range. Each doubling halves that range, so `n` doublings
/// require cells within `-2^(31 - n)` to `2^(31 - n) - 1`.
///
/// @family split_double
/// @variant type=vec3f
@must_use public fn split_double_vec3f(split: Split_vec3f) -> Split_vec3f {
    // For a normal fraction below 1, doubling is exact and stays below 2, and
    // subtracting a carry of 1 from a value in [1, 2) is exact.
    let doubled = 2.0 * split.fraction;
    let carry = floor(doubled);
    return Split_vec3f(2 * split.cell + vec3i(carry), doubled - carry);
}

/// Returns `split` moved by `offset`.
///
/// Requires, in every component:
/// - finite `offset` whose floor is itself in the `i32` range;
/// - `split.cell + floor(offset)` from the `i32` minimum to one below the
///   `i32` maximum, so a carry of one more cell still fits.
///
/// The result's position is within 2^-21 of `split` plus `offset`, however far
/// the cell is from the origin.
///
/// @family split_translate
/// @variant type=vec3f
@must_use public fn split_translate_vec3f(split: Split_vec3f, offset: vec3f) -> Split_vec3f {
    // Split the offset first, so the sum of the two fractions stays in [0, 2).
    let moved = split_from_parts_vec3f(split.cell, offset);
    return split_from_parts_vec3f(moved.cell, split.fraction + moved.fraction);
}

/// Returns the split coordinate of `-(cell + fraction)`.
///
/// Where a fraction component is `0`, the result's cell is `-cell` with a
/// fraction of `0`. Elsewhere it is usually `-cell - 1` with a fraction of
/// `1 - fraction`, rounded to `f32`. When that rounds to `1`, as it can for a
/// fraction below 2^-24, the result is `-cell` with a fraction of `0` instead.
/// Either way the position is within 2^-23 of the exact negation.
///
/// Requires every cell component above the `i32` minimum.
///
/// @family split_negate
/// @variant type=vec3f
@must_use public fn split_negate_vec3f(split: Split_vec3f) -> Split_vec3f {
    // `~cell` is `-cell - 1` with no overflow; a fraction of `1 - 0` then wraps.
    return split_from_parts_vec3f(~split.cell, vec3f(1.0) - split.fraction);
}
