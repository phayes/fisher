// Generated from src/shaders/noise/cellular.wesl.j2. Do not edit.
//! Cellular ([Worley](https://en.wikipedia.org/wiki/Worley_noise)) noise in 2D and 3D: distances to the nearest [pseudo-random](https://en.wikipedia.org/wiki/Pseudorandom_number_generator)
//! feature points.
//!
//! Every lattice cell holds one feature point, placed pseudo-randomly from
//! `seed`. Cellular noise reports, for a position:
//!
//! - `f1`, the distance to the nearest feature point, and `f2`, the distance
//!   to the second nearest. `f1` draws cells like stones or scales; `f2 - f1`
//!   is zero on the borders between cells, for cracks and veins.
//! - The nearest feature's `offset` from the position, its lattice `cell`, and
//!   an `id` to colour or vary each cell.
//!
//! `jitter`, from `0` to `1`, sets how far feature points stray from their cell
//! centres: `0` gives a regular grid of squares, `1` the most irregular cells.
//! The search covers the 3x3 (2D) or 3x3x3 (3D) cells around the position,
//! which is exact for small enough jitter; each function gives the limit.
//!
//! ```wesl
//! import nibe::noise::cellular::cellular_noise_vec2f;
//!
//! // Returns a cobblestone pattern at `position`, in metres, with stones about
//! // 0.4 metres across: 1 inside each stone, falling to 0 in the joints, and a
//! // shade from 0.8 to 1 that varies from stone to stone.
//! fn cobbles(position: vec2f, seed: u32) -> vec2f {
//!     let c = cellular_noise_vec2f(position / 0.4, seed, 0.3);
//!     let stone = smoothstep(0.0, 0.1, c.f2 - c.f1);
//!     let shade = 0.8 + 0.2 * f32(c.id >> 8u) / 16777216.0;
//!     return vec2f(stone, shade);
//! }
//! ```
//!
//! The same position and seed give the same result on every device, up to
//! `f32` rounding.

// Provenance: original Nibe code, after Steven Worley, "A Cellular Texture
// Basis Function", SIGGRAPH 1996.
//
// Feature points: cell `c` holds `c + 0.5 + jitter * (hash_to_unit(h) - 0.5)`
// per axis, with `h = hash_cell(c, seed)`; the last hash word is the id.
//
// Search limits, for jitter `a` in `N` dimensions: a feature lies within
// `(1 + a) / 2` of the position along each axis of its own cell, and a feature
// two or more cells away lies at least `(3 - a) / 2` away along that axis.
// - F1 is at most the own cell's distance, `sqrt(N) (1 + a) / 2`, so the
//   search finds it when that is at most `(3 - a) / 2`:
//   `a <= (3 - sqrt(N)) / (1 + sqrt(N))`.
// - F2 is at most the larger of the own cell's distance and that of the
//   neighbour on the nearer side along one axis, which is
//   `sqrt((1 + a / 2)^2 + (N - 1) (1 + a)^2 / 4)`. Requiring that to be at most
//   `(3 - a) / 2` gives `a <= sqrt(40) - 6` in 2D and
//   `a <= (sqrt(220) - 14) / 4` in 3D.

import nibe::hash::float::{hash_to_unit_vec2f, hash_to_unit_vec3f};
import nibe::hash::vector::{hash_cell_vec2i, hash_cell_vec3i};
import nibe::noise::split::{Split_vec2f, Split_vec3f, split_from_vec2f, split_from_vec3f};

/// Cellular noise at one position: the distances to the nearest and second
/// nearest feature points, and which feature is nearest.
/// @family Cellular
/// @variant type=vec2f
public struct Cellular_vec2f {
    /// The distance to the nearest feature point, in cells.
    f1: f32,

    /// The distance to the second nearest feature point, in cells. At least
    /// `f1`; equal to it where two features are equally near.
    f2: f32,

    /// The nearest feature point minus the position, in cells. Its length is
    /// `f1`. Where one feature is strictly nearest (`f1 < f2`) and `f1` isn't
    /// `0`, `-offset / f1` is the gradient of `f1`. Elsewhere `f1` has no
    /// gradient: on a border where two features are equally near, as at
    /// position `(0, 0.5)` with jitter `0`, and at a feature point itself.
    offset: vec2f,

    /// The lattice cell that holds the nearest feature point.
    cell: vec2i,

    /// A pseudo-random number for the nearest feature point, the same
    /// wherever that feature is nearest. Different features have unrelated
    /// ids; two can share one, with a chance of 2^-32.
    id: u32,
}

/// Cellular noise at one position: the distances to the nearest and second
/// nearest feature points, and which feature is nearest.
/// @family Cellular
/// @variant type=vec3f
public struct Cellular_vec3f {
    /// The distance to the nearest feature point, in cells.
    f1: f32,

    /// The distance to the second nearest feature point, in cells. At least
    /// `f1`; equal to it where two features are equally near.
    f2: f32,

    /// The nearest feature point minus the position, in cells. Its length is
    /// `f1`. Where one feature is strictly nearest (`f1 < f2`) and `f1` isn't
    /// `0`, `-offset / f1` is the gradient of `f1`. Elsewhere `f1` has no
    /// gradient: on a border where two features are equally near, as at
    /// position `(0, 0.5, 0.5)` with jitter `0`, and at a feature point itself.
    offset: vec3f,

    /// The lattice cell that holds the nearest feature point.
    cell: vec3i,

    /// A pseudo-random number for the nearest feature point, the same
    /// wherever that feature is nearest. Different features have unrelated
    /// ids; two can share one, with a chance of 2^-32.
    id: u32,
}

/// Returns 2D cellular noise at split coordinate `p` for `seed`, with feature
/// points `jitter` of the way from their cell centres to anywhere in the cell.
///
/// `jitter` must be from `0` to `1`. The search is exact for `f1`, `offset`,
/// `cell` and `id` when `jitter` is at most
/// `(3 - sqrt(2)) / (1 + sqrt(2))`, about `0.657`, and exact for `f2` when it
/// is at most `sqrt(40) - 6`, about `0.325`.
/// With larger jitter, a nearer feature outside the search can rarely be
/// missed, giving a slightly larger result.
///
/// Where two features are equally near, the one found first in the search is
/// reported as nearest. Requires every `p.cell` component above the `i32`
/// minimum and below the `i32` maximum, so the neighbouring cells can be
/// addressed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the distances. Where two
/// features are within rounding of equally near, it can change which is
/// reported as nearest. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cellular_noise_split
/// @variant type=vec2f
@must_use
public fn cellular_noise_split_vec2f(p: Split_vec2f, seed: u32, jitter: f32) -> Cellular_vec2f {
    var best = Cellular_vec2f(0.0, 0.0, vec2f(0.0), vec2i(0), 0u);
    var d1 = 1e30;
    var d2 = 1e30;
    for(var dy = -1i; dy <= 1i; dy++) {
        for(var dx = -1i; dx <= 1i; dx++) {
            // This neighbour's feature point, relative to the position.
            let step = vec2i(dx, dy);
            let h = hash_cell_vec2i(p.cell + step, seed);
            let feature = vec2f(step) + 0.5 + jitter * (hash_to_unit_vec2f(h.xy) - 0.5);
            let offset = feature - p.fraction;
            let d = dot(offset, offset);

            // Keep the nearest two squared distances, and the nearest feature.
            if d < d1 {
                d2 = d1;
                d1 = d;
                best.offset = offset;
                best.cell = p.cell + step;
                best.id = h.z;
            } else if d < d2 {
                d2 = d;
            }
        }
    }
    best.f1 = sqrt(d1);
    best.f2 = sqrt(d2);
    return best;
}

/// Returns 3D cellular noise at split coordinate `p` for `seed`, with feature
/// points `jitter` of the way from their cell centres to anywhere in the cell.
///
/// `jitter` must be from `0` to `1`. The search is exact for `f1`, `offset`,
/// `cell` and `id` when `jitter` is at most
/// `(3 - sqrt(3)) / (1 + sqrt(3))`, about `0.464`, and exact for `f2` when it
/// is at most `(sqrt(220) - 14) / 4`, about `0.208`.
/// With larger jitter, a nearer feature outside the search can rarely be
/// missed, giving a slightly larger result.
///
/// Where two features are equally near, the one found first in the search is
/// reported as nearest. Requires every `p.cell` component above the `i32`
/// minimum and below the `i32` maximum, so the neighbouring cells can be
/// addressed.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the distances. Where two
/// features are within rounding of equally near, it can change which is
/// reported as nearest. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cellular_noise_split
/// @variant type=vec3f
@must_use
public fn cellular_noise_split_vec3f(p: Split_vec3f, seed: u32, jitter: f32) -> Cellular_vec3f {
    var best = Cellular_vec3f(0.0, 0.0, vec3f(0.0), vec3i(0), 0u);
    var d1 = 1e30;
    var d2 = 1e30;
    for(var dz = -1i; dz <= 1i; dz++) {
        for(var dy = -1i; dy <= 1i; dy++) {
            for(var dx = -1i; dx <= 1i; dx++) {
                // This neighbour's feature point, relative to the position.
                let step = vec3i(dx, dy, dz);
                let h = hash_cell_vec3i(p.cell + step, seed);
                let feature = vec3f(step) + 0.5 + jitter * (hash_to_unit_vec3f(h.xyz) - 0.5);
                let offset = feature - p.fraction;
                let d = dot(offset, offset);

                // Keep the nearest two squared distances, and the nearest feature.
                if d < d1 {
                    d2 = d1;
                    d1 = d;
                    best.offset = offset;
                    best.cell = p.cell + step;
                    best.id = h.w;
                } else if d < d2 {
                    d2 = d;
                }
            }
        }
    }
    best.f1 = sqrt(d1);
    best.f2 = sqrt(d2);
    return best;
}

/// Returns 2D cellular noise at `position` for `seed`, with feature
/// points `jitter` of the way from their cell centres to anywhere in the cell.
///
/// The same as `cellular_noise_split` at `split_from(position)`, with the same
/// limits on `jitter`.
///
/// Requires finite `position` with every component above the `i32` minimum
/// plus one and below the `i32` maximum. Detail fades far from the origin, as
/// `f32` spacing grows: at 2^16 the position is already rounded to 2^-7 of a
/// cell. Use the split version there.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the distances. Where two
/// features are within rounding of equally near, it can change which is
/// reported as nearest. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cellular_noise
/// @variant type=vec2f
@must_use
public fn cellular_noise_vec2f(position: vec2f, seed: u32, jitter: f32) -> Cellular_vec2f {
    return cellular_noise_split_vec2f(split_from_vec2f(position), seed, jitter);
}

/// Returns 3D cellular noise at `position` for `seed`, with feature
/// points `jitter` of the way from their cell centres to anywhere in the cell.
///
/// The same as `cellular_noise_split` at `split_from(position)`, with the same
/// limits on `jitter`.
///
/// Requires finite `position` with every component above the `i32` minimum
/// plus one and below the `i32` maximum. Detail fades far from the origin, as
/// `f32` spacing grows: at 2^16 the position is already rounded to 2^-7 of a
/// cell. Use the split version there.
///
/// Known issue: on Metal through wgpu, fast math may fuse or reorder this
/// function's arithmetic, changing the last bits of the distances. Where two
/// features are within rounding of equally near, it can change which is
/// reported as nearest. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family cellular_noise
/// @variant type=vec3f
@must_use
public fn cellular_noise_vec3f(position: vec3f, seed: u32, jitter: f32) -> Cellular_vec3f {
    return cellular_noise_split_vec3f(split_from_vec3f(position), seed, jitter);
}
