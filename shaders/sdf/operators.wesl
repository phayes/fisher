// Generated from src/shaders/sdf/operators.wesl.j2. Do not edit.
//! Combine, reshape, and repeat signed-distance shapes from modules such as
//! `sdf::primitives`. Blend shapes together, add flat bevels, round edges,
//! or turn a solid shape into a hollow shell. To repeat or mirror a shape,
//! transform the query point before measuring its distance.
//!
//! The repetition functions return a cell result you can use to give
//! each repeated copy its own material or colour. Use the
//! blend-factor functions to mix the materials or
//! colours of two shapes across a smooth join.
//!
//! Distance operators use distances measured at the same point, in the same
//! units. Results are negative inside, zero on the surface, and positive
//! outside. Each operator explains where its distance is exact and where
//! it is only a bound: inside the shape, outside it, or both. A bound has the right
//! sign and never exceeds the true distance in magnitude, making it useful
//! for ray-marching steps. These guarantees assume exact input distances;
//! inputs that are only bounds give, at best, a bound.
//!
//! For joins without a blend or bevel, use `min(a, b)` for union (exact only
//! outside), `max(a, b)` for intersection (a bound), or `max(a, -b)` to remove
//! `b` from `a` (a bound).
//!
//! This example blends a ball onto each of two opposite sides of a box, then
//! repeats the shape in a 3 by 3 grid in the xz plane, 4 units apart:
//!
//! ```wesl
//! import nibe_gpu::sdf::operators::{
//!     sdf_mirror_vec3f,
//!     sdf_repeat_limited_vec3f,
//!     sdf_smooth_union_f32,
//! };
//! import nibe_gpu::sdf::primitives::{sdf_box_vec3f, sdf_sphere_vec3f};
//!
//! // Measure the combined shape at `point`.
//! fn scene(point: vec3f) -> f32 {
//!     let local = sdf_repeat_limited_vec3f(point, vec3f(4.0), vec3u(3u, 1u, 3u)).local;
//!     let block = sdf_box_vec3f(local, vec3f(0.5));
//!     // Mirror the ball on the positive x side across x = 0.
//!     let side = sdf_mirror_vec3f(local, vec3f(1.0, 0.0, 0.0), 0.0);
//!     let balls = sdf_sphere_vec3f(side - vec3f(0.9, 0.0, 0.0), 0.4);
//!     return sdf_smooth_union_f32(block, balls, 0.2);
//! }
//! ```

import nibe_gpu::math::consts::frac_1_sqrt_2;

/// Returns a distance bound for two shapes joined with a smooth blend.
/// `a` and `b` are their signed distances at the same point.
///
/// `width` sets the blend size in distance units and must be positive.
/// When the distances differ by at least `width`, the result is `min(a, b)`.
/// Closer distances add material between the shapes: the result decreases
/// from `min(a, b)` by up to `width / 4`, reached when `a` equals `b`.
///
/// To blend three or more shapes, blend two first, then pass their result
/// into another call with the next shape's distance. Changing the order
/// can change the final shape.
///
@must_use public fn sdf_smooth_union_f32(a: f32, b: f32, width: f32) -> f32 {
    // Subtract up to `width / 4`; stop blending when the gap reaches `width`.
    let overlap = max(width - abs(a - b), 0.0);
    return min(a, b) - overlap * overlap / (4.0 * width);
}

/// Returns a distance bound for the region shared by two shapes, with a
/// smooth blend along their join. `a` and `b` are their signed distances
/// at the same point.
///
/// `width` sets the blend size in distance units and must be positive.
/// When the distances differ by at least `width`, the result is `max(a, b)`.
/// Closer distances remove material along the join: the result increases
/// from `max(a, b)` by up to `width / 4`, reached when `a` equals `b`.
///
@must_use public fn sdf_smooth_intersection_f32(a: f32, b: f32, width: f32) -> f32 {
    // Add the blend to remove material along the intersection.
    let overlap = max(width - abs(a - b), 0.0);
    return max(a, b) + overlap * overlap / (4.0 * width);
}

/// Returns a distance bound for a shape with another shape cut out of it,
/// with a smooth blend along the cut. `a` is the signed distance to the
/// shape to keep; `b` is the signed distance to the shape to remove.
/// Measure both at the same point.
///
/// `width` sets the blend size in distance units and must be positive.
/// The cut blends `a` with `-b`, the distance to the outside of the removed
/// shape, as in `sdf_smooth_intersection_f32`. When `a` and `-b` differ by
/// at least `width`, the result is `max(a, -b)`.
///
@must_use public fn sdf_smooth_subtraction_f32(a: f32, b: f32, width: f32) -> f32 {
    return sdf_smooth_intersection_f32(a, -b, width);
}

/// Returns a material blend factor for `sdf_smooth_union_f32`: 0 selects
/// shape `a`, 1 selects shape `b`, and values between them mix the two.
/// For example, use `mix(colour_a, colour_b, blend)` to blend their colours.
///
/// Pass the same signed distances `a` and `b` and positive `width` used for
/// the smooth union. `width` is measured in distance units.
/// The factor is 0 when `a <= b - width`, 1 when `b <= a - width`, and
/// 0.5 when `a` equals `b`. Within the blend, it increases linearly with
/// `a - b`, giving more weight to the shape with the smaller distance.
///
@must_use public fn sdf_smooth_union_blend_f32(a: f32, b: f32, width: f32) -> f32 {
    // Give `b` more weight as its distance falls below `a`.
    return clamp(0.5 + (a - b) / (2.0 * width), 0.0, 1.0);
}

/// Returns a material blend factor for `sdf_smooth_intersection_f32`:
/// 0 selects shape `a`, 1 selects shape `b`, and values between them mix
/// the two. For example, use `mix(colour_a, colour_b, blend)`.
///
/// Pass the same signed distances `a` and `b` and positive `width` used for
/// the smooth intersection. `width` is measured in distance units.
/// The factor is 0 when `b <= a - width`, 1 when `a <= b - width`, and
/// 0.5 when `a` equals `b`. Within the blend, it increases linearly with
/// `b - a`, giving more weight to the shape with the larger distance.
///
@must_use public fn sdf_smooth_intersection_blend_f32(a: f32, b: f32, width: f32) -> f32 {
    // Give `b` more weight as its distance rises above `a`.
    return clamp(0.5 + (b - a) / (2.0 * width), 0.0, 1.0);
}

/// Returns a material blend factor for `sdf_smooth_subtraction_f32`:
/// 0 selects the surface of shape `a`, and 1 selects the cut made by
/// shape `b`. Values between them mix the two. For example, use
/// `mix(colour_a, colour_cut, blend)` to give the cut its own colour.
///
/// Pass the same signed distances `a` and `b` and positive `width` used for
/// the smooth subtraction. `a` describes the shape to keep and `b` the
/// shape to remove; `width` is measured in distance units.
/// The factor is 0 when `-b <= a - width`, 1 when `a <= -b - width`, and
/// 0.5 when `a` equals `-b`.
///
@must_use public fn sdf_smooth_subtraction_blend_f32(a: f32, b: f32, width: f32) -> f32 {
    return sdf_smooth_intersection_blend_f32(a, -b, width);
}

/// Returns the signed distance for two shapes joined by a flat bevel
/// filling the inside corner where their surfaces cross.
/// `a` and `b` are their signed distances at the same point.
///
/// `size` sets the bevel size in distance units and must be nonnegative.
/// For flat surfaces crossing at a right angle, the bevel is a flat face
/// at 45 degrees to each surface. It meets each surface `size` from their
/// line of intersection.
///
/// With exact input distances and flat surfaces crossing at a right angle,
/// the result is exact outside the joined shape and a bound inside.
/// At other angles, its magnitude can exceed the true distance by up to a
/// factor of √2. Multiply the result by `frac_1_sqrt_2` (√½, from
/// `math::consts`) when a bound is needed, for example when choosing a
/// ray-marching step.
///
@must_use public fn sdf_chamfer_union_f32(a: f32, b: f32, size: f32) -> f32 {
    // The bevel lies at `a + b = size`. The factor √½ gives a distance
    // for perpendicular surface normals.
    return min(min(a, b), (a + b - size) * frac_1_sqrt_2);
}

/// Returns the signed distance for the region shared by two shapes, with
/// a flat bevel cutting off the outside edge where their surfaces cross.
/// `a` and `b` are their signed distances at the same point.
///
/// `size` sets the bevel size in distance units and must be nonnegative.
/// For flat surfaces crossing at a right angle, the bevel is a flat face
/// at 45 degrees to each surface. It meets each surface `size` from their
/// line of intersection.
///
/// With exact input distances and flat surfaces crossing at a right angle,
/// the result is a bound.
/// At other angles, its magnitude can exceed the true distance by up to a
/// factor of √2. Multiply the result by `frac_1_sqrt_2` (√½, from
/// `math::consts`) when a bound is needed, for example when choosing a
/// ray-marching step.
///
@must_use public fn sdf_chamfer_intersection_f32(a: f32, b: f32, size: f32) -> f32 {
    // The bevel lies at `a + b = -size`, with the same scale as the union.
    return max(max(a, b), (a + b + size) * frac_1_sqrt_2);
}

/// Returns the signed distance for a shape with another shape cut out of
/// it, with a flat bevel along the cut where their surfaces cross.
/// `a` is the signed distance to the shape to keep; `b` is the signed
/// distance to the shape to remove. Measure both at the same point.
///
/// `size` sets the bevel size in distance units and must be nonnegative.
/// For flat surfaces crossing at a right angle, the bevel is a flat face
/// at 45 degrees to each surface. It meets each surface `size` from their
/// line of intersection.
///
/// The cut joins `a` with `-b`, the distance to the outside of the removed
/// shape, as in `sdf_chamfer_intersection_f32`.
///
/// With exact input distances and flat surfaces crossing at a right angle,
/// the result is a bound.
/// At other angles, its magnitude can exceed the true distance by up to a
/// factor of √2. Multiply the result by `frac_1_sqrt_2` (√½, from
/// `math::consts`) when a bound is needed, for example when choosing a
/// ray-marching step.
///
@must_use public fn sdf_chamfer_subtraction_f32(a: f32, b: f32, size: f32) -> f32 {
    return sdf_chamfer_intersection_f32(a, -b, size);
}

/// Returns the signed distance for a shape expanded outward by `radius`,
/// rounding its edges and corners. `distance` is the signed distance to
/// the original shape.
///
/// `radius` must be nonnegative. The expanded shape includes every point
/// within `radius` of the original and extends `radius` farther in each
/// direction. To round a shape without enlarging it, shrink it by `radius`
/// first, as `sdf_rounded_box` does.
///
/// With an exact input distance, the result is exact outside the expanded
/// shape and a bound inside.
///
@must_use public fn sdf_round_f32(distance: f32, radius: f32) -> f32 {
    return distance - radius;
}

/// Returns the signed distance for a hollow shell around a shape's surface.
/// `distance` is the signed distance to the original shape.
///
/// `half_thickness` must be nonnegative. The wall extends this far on each
/// side of the original surface, giving a total thickness of twice
/// `half_thickness`. Applying this operation again can split the wall into
/// two thinner walls.
///
/// With an exact input distance, the result is exact outside the shell
/// and a bound inside its wall.
///
@must_use public fn sdf_shell_f32(distance: f32, half_thickness: f32) -> f32 {
    return abs(distance) - half_thickness;
}

/// The result from `sdf_repeat` or `sdf_repeat_limited`, identifying the
/// selected grid cell and locating the point relative to its centre.
/// @family SdfRepeatCell
/// @variant type=vec2f
public struct SdfRepeatCell_vec2f {
    /// Point coordinates measured from the selected cell's centre. Evaluate
    /// the shape's distance at these coordinates to repeat it in this cell.
    local: vec2f,

    /// Cell number along each axis. Use it to choose a colour or material
    /// for each copy, for example by hashing it into a random seed. See
    /// the repetition function for where numbering starts.
    index: vec2i,
}

/// Returns the selected cell in an infinite grid and `point`'s coordinates
/// relative to its centre. Evaluate a shape's distance at the returned
/// `local` coordinates to repeat the shape across the grid.
///
/// Each component of `cell` sets the spacing along that axis and must be
/// nonzero. Negative spacing has the same size as its absolute value, but
/// reverses the cell numbering. Cell `index` is centred at `index * cell`,
/// with index zero at the origin.
///
/// Every component of `point / cell` must be less than $`2^{31}`$ in
/// magnitude so the index fits in `i32`. Beyond $`2^{24}`$ cells from the
/// origin, `f32` cannot distinguish every neighbouring cell, so indices
/// skip values.
///
/// Each `local` coordinate has a rounding error of about one ULP at the
/// size of the matching `point` component. A
/// [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) is one step
/// between neighbouring floating-point values. These steps grow with the
/// magnitude of the coordinates, so copies far from the origin lose detail.
///
/// A point within a few ULP of a cell boundary may be assigned to either
/// neighbouring cell. Its `local` coordinate can then exceed half a cell
/// by that small distance. Otherwise, each coordinate is within half a
/// cell of zero. `local` and `index` always describe the same cell.
///
/// For exact repeated distances, use an exact shape distance and a shape
/// that fits strictly inside one cell, without touching its boundary. The
/// shape must have mirror symmetry along every axis: changing the sign of
/// any local coordinate must leave the shape unchanged. A small sphere or
/// box centred on the origin meets these conditions.
///
/// If the shape touches the cell boundary, neighbouring copies meet there.
/// Distances remain exact outside the combined shape, but are zero where
/// copies meet, even when that join is inside the combined shape.
/// If these conditions are not met, a neighbouring copy may be closer
/// than the selected copy, so distances may be too large.
///
/// @family sdf_repeat
/// @variant type=vec2f
@must_use public fn sdf_repeat_vec2f(point: vec2f, cell: vec2f) -> SdfRepeatCell_vec2f {
    let centre = round(point / cell);
    return SdfRepeatCell_vec2f(point - cell * centre, vec2i(centre));
}

/// Returns the nearest cell in a finite grid and `point`'s coordinates
/// relative to its centre. Evaluate a shape's distance at the returned
/// `local` coordinates to repeat the shape `count` times along each axis.
/// Points beyond the grid select the nearest edge cell.
///
/// The grid is centred on the origin. An odd count places a cell centre
/// at zero on that axis; an even count places zero halfway between the
/// two middle centres. Each component of `count` must be from 1 to
/// $`2^{24}`$, inclusive.
///
/// Each component of `cell` sets the spacing along that axis and must be
/// nonzero. Negative spacing has the same size as its absolute value, but
/// reverses the cell numbering.
///
/// Along each axis, indices run from 0 to `count - 1`. Cell `index` is
/// centred at `(index - (count - 1) / 2) * cell`. With positive spacing,
/// index 0 is at the most negative end of the grid; with negative spacing,
/// it is at the most positive end. Every index fits in `i32`.
///
/// Each `local` coordinate has a rounding error of about one ULP at the
/// size of the matching `point` component. A
/// [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) is one step
/// between neighbouring floating-point values. These steps grow with the
/// magnitude of the coordinates.
///
/// Inside the grid, a point within a few ULP of a cell boundary may be
/// assigned to either neighbouring cell. Its `local` coordinate can then
/// exceed half a cell by that small distance. Otherwise, inside the grid,
/// each coordinate is within half a cell of zero. `local` and `index`
/// always describe the same cell.
///
/// For exact repeated distances, use an exact shape distance and a shape
/// that fits strictly inside one cell, without touching its boundary. The
/// shape must have mirror symmetry along every axis: changing the sign of
/// any local coordinate must leave the shape unchanged. A small sphere or
/// box centred on the origin meets these conditions.
///
/// If the shape touches the cell boundary, neighbouring copies meet there.
/// Distances remain exact outside the combined shape, but are zero where
/// copies meet, even when that join is inside the combined shape.
/// If these conditions are not met, a neighbouring copy may be closer
/// than the selected copy, so distances may be too large.
///
/// @family sdf_repeat_limited
/// @variant type=vec2f
@must_use
public fn sdf_repeat_limited_vec2f(point: vec2f, cell: vec2f, count: vec2u) -> SdfRepeatCell_vec2f {
    // Measure centres from the grid midpoint in units of `cell`. Centres
    // are whole numbers for odd counts and halfway between whole numbers
    // for even counts. Round here to preserve precision near the origin
    // even in large grids, then clamp to select the nearest edge cell.
    let middle = (vec2f(count) - 1.0) * 0.5;
    let shift = middle - floor(middle);
    let centre = clamp(round(point / cell - shift) + shift, -middle, middle);

    // Shift to indices starting at zero. Both terms are integers or
    // half-integers with magnitude below 2^24, and their sum is an exactly
    // representable integer in 0..count - 1.
    return SdfRepeatCell_vec2f(point - cell * centre, vec2i(centre + middle));
}

/// Returns `point` reflected onto the side of a line that `normal`
/// points towards. Points already on that side or on the line stay
/// unchanged. Evaluate a shape at the returned coordinates to mirror it
/// from that side onto the other side.
///
/// `normal` must have length 1. The line is defined by
/// `dot(normal, point) + offset = 0`, matching `sdf_line`.
/// `offset` is in distance units; zero places the line through the
/// origin. For example, a normal pointing along positive x and an offset
/// of `-2` place the line at `x = 2` and keep the side `x >= 2`.
///
/// With an exact shape distance, mirrored distances are exact when the
/// original shape lies entirely on the side `normal` points towards,
/// without touching the line.
///
/// If the shape touches the line without crossing it, its mirror image
/// touches it there. Distances remain exact outside the joined shape, but
/// are zero where the copies meet, even when that join is inside the
/// combined shape. If the original shape crosses the line, only the
/// part on the side `normal` points towards and its reflection remain.
/// In that case, the distance is a bound.
///
/// @family sdf_mirror
/// @variant type=vec2f
@must_use public fn sdf_mirror_vec2f(point: vec2f, normal: vec2f, offset: f32) -> vec2f {
    // Reflect points behind the line by moving twice the distance to it.
    return point - 2.0 * min(dot(point, normal) + offset, 0.0) * normal;
}

/// The result from `sdf_repeat` or `sdf_repeat_limited`, identifying the
/// selected grid cell and locating the point relative to its centre.
/// @family SdfRepeatCell
/// @variant type=vec3f
public struct SdfRepeatCell_vec3f {
    /// Point coordinates measured from the selected cell's centre. Evaluate
    /// the shape's distance at these coordinates to repeat it in this cell.
    local: vec3f,

    /// Cell number along each axis. Use it to choose a colour or material
    /// for each copy, for example by hashing it into a random seed. See
    /// the repetition function for where numbering starts.
    index: vec3i,
}

/// Returns the selected cell in an infinite grid and `point`'s coordinates
/// relative to its centre. Evaluate a shape's distance at the returned
/// `local` coordinates to repeat the shape across the grid.
///
/// Each component of `cell` sets the spacing along that axis and must be
/// nonzero. Negative spacing has the same size as its absolute value, but
/// reverses the cell numbering. Cell `index` is centred at `index * cell`,
/// with index zero at the origin.
///
/// Every component of `point / cell` must be less than $`2^{31}`$ in
/// magnitude so the index fits in `i32`. Beyond $`2^{24}`$ cells from the
/// origin, `f32` cannot distinguish every neighbouring cell, so indices
/// skip values.
///
/// Each `local` coordinate has a rounding error of about one ULP at the
/// size of the matching `point` component. A
/// [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) is one step
/// between neighbouring floating-point values. These steps grow with the
/// magnitude of the coordinates, so copies far from the origin lose detail.
///
/// A point within a few ULP of a cell boundary may be assigned to either
/// neighbouring cell. Its `local` coordinate can then exceed half a cell
/// by that small distance. Otherwise, each coordinate is within half a
/// cell of zero. `local` and `index` always describe the same cell.
///
/// For exact repeated distances, use an exact shape distance and a shape
/// that fits strictly inside one cell, without touching its boundary. The
/// shape must have mirror symmetry along every axis: changing the sign of
/// any local coordinate must leave the shape unchanged. A small sphere or
/// box centred on the origin meets these conditions.
///
/// If the shape touches the cell boundary, neighbouring copies meet there.
/// Distances remain exact outside the combined shape, but are zero where
/// copies meet, even when that join is inside the combined shape.
/// If these conditions are not met, a neighbouring copy may be closer
/// than the selected copy, so distances may be too large.
///
/// @family sdf_repeat
/// @variant type=vec3f
@must_use public fn sdf_repeat_vec3f(point: vec3f, cell: vec3f) -> SdfRepeatCell_vec3f {
    let centre = round(point / cell);
    return SdfRepeatCell_vec3f(point - cell * centre, vec3i(centre));
}

/// Returns the nearest cell in a finite grid and `point`'s coordinates
/// relative to its centre. Evaluate a shape's distance at the returned
/// `local` coordinates to repeat the shape `count` times along each axis.
/// Points beyond the grid select the nearest edge cell.
///
/// The grid is centred on the origin. An odd count places a cell centre
/// at zero on that axis; an even count places zero halfway between the
/// two middle centres. Each component of `count` must be from 1 to
/// $`2^{24}`$, inclusive.
///
/// Each component of `cell` sets the spacing along that axis and must be
/// nonzero. Negative spacing has the same size as its absolute value, but
/// reverses the cell numbering.
///
/// Along each axis, indices run from 0 to `count - 1`. Cell `index` is
/// centred at `(index - (count - 1) / 2) * cell`. With positive spacing,
/// index 0 is at the most negative end of the grid; with negative spacing,
/// it is at the most positive end. Every index fits in `i32`.
///
/// Each `local` coordinate has a rounding error of about one ULP at the
/// size of the matching `point` component. A
/// [ULP](https://en.wikipedia.org/wiki/Unit_in_the_last_place) is one step
/// between neighbouring floating-point values. These steps grow with the
/// magnitude of the coordinates.
///
/// Inside the grid, a point within a few ULP of a cell boundary may be
/// assigned to either neighbouring cell. Its `local` coordinate can then
/// exceed half a cell by that small distance. Otherwise, inside the grid,
/// each coordinate is within half a cell of zero. `local` and `index`
/// always describe the same cell.
///
/// For exact repeated distances, use an exact shape distance and a shape
/// that fits strictly inside one cell, without touching its boundary. The
/// shape must have mirror symmetry along every axis: changing the sign of
/// any local coordinate must leave the shape unchanged. A small sphere or
/// box centred on the origin meets these conditions.
///
/// If the shape touches the cell boundary, neighbouring copies meet there.
/// Distances remain exact outside the combined shape, but are zero where
/// copies meet, even when that join is inside the combined shape.
/// If these conditions are not met, a neighbouring copy may be closer
/// than the selected copy, so distances may be too large.
///
/// @family sdf_repeat_limited
/// @variant type=vec3f
@must_use
public fn sdf_repeat_limited_vec3f(point: vec3f, cell: vec3f, count: vec3u) -> SdfRepeatCell_vec3f {
    // Measure centres from the grid midpoint in units of `cell`. Centres
    // are whole numbers for odd counts and halfway between whole numbers
    // for even counts. Round here to preserve precision near the origin
    // even in large grids, then clamp to select the nearest edge cell.
    let middle = (vec3f(count) - 1.0) * 0.5;
    let shift = middle - floor(middle);
    let centre = clamp(round(point / cell - shift) + shift, -middle, middle);

    // Shift to indices starting at zero. Both terms are integers or
    // half-integers with magnitude below 2^24, and their sum is an exactly
    // representable integer in 0..count - 1.
    return SdfRepeatCell_vec3f(point - cell * centre, vec3i(centre + middle));
}

/// Returns `point` reflected onto the side of a plane that `normal`
/// points towards. Points already on that side or on the plane stay
/// unchanged. Evaluate a shape at the returned coordinates to mirror it
/// from that side onto the other side.
///
/// `normal` must have length 1. The plane is defined by
/// `dot(normal, point) + offset = 0`, matching `sdf_plane`.
/// `offset` is in distance units; zero places the plane through the
/// origin. For example, a normal pointing along positive x and an offset
/// of `-2` place the plane at `x = 2` and keep the side `x >= 2`.
///
/// With an exact shape distance, mirrored distances are exact when the
/// original shape lies entirely on the side `normal` points towards,
/// without touching the plane.
///
/// If the shape touches the plane without crossing it, its mirror image
/// touches it there. Distances remain exact outside the joined shape, but
/// are zero where the copies meet, even when that join is inside the
/// combined shape. If the original shape crosses the plane, only the
/// part on the side `normal` points towards and its reflection remain.
/// In that case, the distance is a bound.
///
/// @family sdf_mirror
/// @variant type=vec3f
@must_use public fn sdf_mirror_vec3f(point: vec3f, normal: vec3f, offset: f32) -> vec3f {
    // Reflect points behind the plane by moving twice the distance to it.
    return point - 2.0 * min(dot(point, normal) + offset, 0.0) * normal;
}
