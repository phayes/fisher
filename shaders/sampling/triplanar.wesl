// Generated from src/shaders/sampling/triplanar.wesl.j2. Do not edit.
//! Triplanar mapping textures a surface without mesh UVs by projecting an image
//! along the x, y and z axes, then blending the three views.
//!
//! Use `triplanar_uvs` to get texture coordinates for each view, sample your
//! textures at those coordinates, then blend the samples with weights from
//! `triplanar_height_weights` or `triplanar_weights`. With height weights,
//! higher values in a height texture can make raised details show through at
//! the transitions. Use `triplanar_normal_whiteout` to add bumps from a normal
//! map, or `triplanar_top_normal_whiteout` for the y view alone.
//!
//! Use the same coordinate space for positions and surface normals, such as
//! world space or object space. The image orientation is fixed in that space:
//!
//! - In a right-handed space, each image appears unmirrored when seen from
//!   the positive end of its projection axis, and mirrored from the negative
//!   end. In a left-handed space these sides are reversed. The normal-map
//!   functions keep bumps aligned with the image in either space.
//! - The image's top points toward +y for the x and z views, and -z for y.
//!   With +y as up, the y view projects the texture from above.
//! - Decoded normal maps use x for the image's right, y for its top, and z
//!   for its outward direction (the OpenGL convention). For DirectX-style
//!   maps, negate the decoded y component.
//!
//! For a scene where +z is up, convert each position and normal `v` to y-up
//! with `vec3f(v.x, v.z, -v.y)` before calling these functions. Convert a
//! returned normal `n` back with `vec3f(n.x, -n.z, n.y)`. This rotation keeps
//! the mirroring described above. Swapping axes with `v.xzy` instead reflects
//! the space and reverses which sides appear mirrored.
//!
//! Choose object-space positions and normals to make textures move and scale
//! with the object. Scaling the object differently along each axis stretches
//! the textures too. Choose world-space positions and normals to keep texture
//! size fixed in the scene; a moving object then slides through the texture.
//!
//! To reduce visible repetition where views overlap, add a different constant
//! offset to each view's UV pair. For example, add `vec2f(0.33)` to `uv.y` and
//! `vec2f(0.67)` to `uv.z`. Use the same offsets for colour, height and normal
//! samples. Offsets do not rotate or mirror the images, so the normal-map
//! functions need no adjustment.
//!
//! A zero weight does not by itself make it safe to skip `textureSample`:
//! WGSL requires that call to be in uniform control flow, and a branch on a
//! weight is not uniform. To skip views in a branch that depends on weights,
//! use `textureSampleLevel` with an explicit mip level, or `textureSampleGrad`
//! with UV gradients computed by `dpdx` and `dpdy` in uniform control flow
//! before the branch. These gradients describe how UVs change across pixels
//! and let the sampler choose the texture's level of detail.
//!
//! This fragment-shader example blends colour, height and normal textures.
//! Configure `linear_repeat` with linear filtering and repeat addressing on
//! both texture axes. Read height and normal textures as linear data, without
//! sRGB decoding. The heights in this example range from `0` to `1`.
//!
//! ```wesl
//! import nibe_gpu::sampling::triplanar::{
//!     triplanar_height_weights,
//!     triplanar_normal_whiteout,
//!     triplanar_uvs,
//! };
//!
//! @group(0) @binding(0) var colour_map: texture_2d<f32>;
//! @group(0) @binding(1) var height_map: texture_2d<f32>;
//! @group(0) @binding(2) var normal_map: texture_2d<f32>;
//! @group(0) @binding(3) var linear_repeat: sampler;
//!
//! struct Shaded {
//!     colour: vec3f,
//!     normal: vec3f,
//! }
//!
//! // Use the same space for `position` and the unit-length `normal`.
//! // A positive `tile_size` sets the distance between image repeats.
//! fn shade(position: vec3f, normal: vec3f, tile_size: f32) -> Shaded {
//!     let uv = triplanar_uvs(position / tile_size);
//!
//!     let heights = vec3f(
//!         textureSample(height_map, linear_repeat, uv.x).r,
//!         textureSample(height_map, linear_repeat, uv.y).r,
//!         textureSample(height_map, linear_repeat, uv.z).r,
//!     );
//!     let w = triplanar_height_weights(normal, heights, 3.0, 0.2);
//!
//!     let colour = textureSample(colour_map, linear_repeat, uv.x).rgb * w.x
//!         + textureSample(colour_map, linear_repeat, uv.y).rgb * w.y
//!         + textureSample(colour_map, linear_repeat, uv.z).rgb * w.z;
//!
//!     // Convert stored colours in `[0, 1]` to normal components in `[-1, 1]`.
//!     let detail_x = textureSample(normal_map, linear_repeat, uv.x).xyz * 2.0 - 1.0;
//!     let detail_y = textureSample(normal_map, linear_repeat, uv.y).xyz * 2.0 - 1.0;
//!     let detail_z = textureSample(normal_map, linear_repeat, uv.z).xyz * 2.0 - 1.0;
//!     let shaded_normal = triplanar_normal_whiteout(detail_x, detail_y, detail_z, normal, w);
//!
//!     return Shaded(colour, shaded_normal);
//! }
//! ```

import nibe_gpu::math::vector::normalize_or_vec3f;

// Smallest positive normal `f32`, \\(2^{-126}\\). Used as the minimum
// sum of absolute surface-normal components for a usable direction, and as
// the minimum base passed to `pow`.
const min_normal = 1.1754943508222875e-38;

/// Texture coordinates for the x, y and z views of one position `p`.
///
/// Each field contains a `(u, v)` pair for sampling that view.
public struct TriplanarUvs {
    /// View along x: `vec2f(-p.z, -p.y)`, with the image top toward +y.
    x: vec2f,

    /// View along y: `vec2f(p.x, p.z)`, with the image top toward -z.
    y: vec2f,

    /// View along z: `vec2f(p.x, -p.y)`, with the image top toward +y.
    z: vec2f,
}

/// Returns texture coordinates for the x, y and z views of `p`.
///
/// Measure `p` in texture repeats: for example, pass `position / tile_size`
/// to repeat the image every `tile_size` position units. Coordinates are not
/// clamped or wrapped to `[0, 1]`; use a repeating sampler for tiled textures.
///
/// The coordinates use `u` increasing toward the image's right and `v` toward
/// its bottom. Each is a component of `p` or its negation. See `TriplanarUvs`
/// for the orientation of each view.
///
/// The UVs vary continuously with `p` and do not depend on the surface normal.
/// Changes in blend weights therefore introduce no UV jumps. This helps
/// `textureSample` choose a consistent level of detail from the UV changes
/// between neighbouring fragments (its implicit derivatives).
@must_use public fn triplanar_uvs(p: vec3f) -> TriplanarUvs {
    return TriplanarUvs(vec2f(-p.z, -p.y), vec2f(p.x, p.z), vec2f(p.x, -p.y));
}

/// Returns nonnegative blend weights for the x, y and z views, summing to `1`
/// up to rounding.
///
/// Views aligned with the surface normal get more weight when `facing_scale`
/// is positive. Higher texture heights can override that preference. Only
/// views less than `blend_depth` below the highest score contribute:
///
/// \\[ s_i = h_i + k \frac{|n_i|}{|n_x| + |n_y| + |n_z|}, \quad
/// w_i \propto \max\left(s_i - \max_j s_j + d,\ 0\right) \\]
///
/// Here \\(n\\) is `normal`, \\(h\\) is `heights`, \\(k\\) is `facing_scale`,
/// and \\(d\\) is `blend_depth`. The weights are divided by their sum.
///
/// - `normal` sets how strongly the surface faces each view. It need not have
///   unit length, and its signs do not affect the weights. If its absolute
///   components sum to less than \\(2^{-126}\\), about `1.2e-38`, each view
///   gets an equal facing contribution. This includes a zero normal; heights
///   then determine which views contribute.
/// - `heights` holds the sampled heights for the x, y and z views, in order.
///   Use `vec3f(0.0)` to blend using direction alone. For direction-only
///   blending with an exponent to control transitions, use `triplanar_weights`.
/// - `facing_scale` controls the influence of direction in height units.
///   With heights from `0` to `1`, try `3.0` to favour aligned views. Use `0.0`
///   to blend by height alone; negative values favour less aligned views.
/// - `blend_depth` must be positive and uses the same units as the heights.
///   Smaller values sharpen transitions; larger values mix more views.
///
/// Views tied for the highest computed score receive equal weights. Each gets
/// exactly `blend_depth` before division by the total, keeping the total
/// positive even when `blend_depth` is very small compared with the scores.
/// Views more than `blend_depth` below the highest score get exactly `0`.
/// Rounding near a tie or the edge of the blend can affect which views qualify.
@must_use
public fn triplanar_height_weights(
    normal: vec3f,
    heights: vec3f,
    facing_scale: f32,
    blend_depth: f32,
) -> vec3f {
    // Distribute the facing contribution according to alignment, or equally when
    // there is no usable direction. Guard the divisor: `select` evaluates both
    // alternatives, including the unused division.
    let facing = abs(normal);
    let facing_sum = facing.x + facing.y + facing.z;
    let has_direction = facing_sum >= min_normal;
    let shares = select(
            vec3f(1.0 / 3.0),
            facing / select(1.0, facing_sum, has_direction),
            has_direction,
        );
    let scores = heights + shares * facing_scale;

    // Keep the band of scores nearest the highest, using Andrey Mishkinis's
    // terrain splatting technique (2013) with alignment as the splat opacity.
    // Assign `blend_depth` directly to the highest scores so reassociation
    // cannot lose a small depth and leave the total weight zero.
    let highest = max(max(scores.x, scores.y), scores.z);
    let below = scores - vec3f(highest);
    let within = max(below + vec3f(blend_depth), vec3f(0.0));
    let w = select(within, vec3f(blend_depth), scores == vec3f(highest));
    return w / (w.x + w.y + w.z);
}

/// Returns nonnegative blend weights for the x, y and z views using only the
/// surface direction. The weights sum to `1` up to rounding.
///
/// Views more closely aligned with `normal` receive more weight. Each absolute
/// normal component is raised to `exponent`, then given a floor of `min_weight`:
///
/// \\[ w_i \propto \max\left(|n_i|^{p},\ m\right) \\]
///
/// Here \\(n\\) is `normal`, \\(p\\) is `exponent` and \\(m\\) is
/// `min_weight`. The values are then divided by their sum, so `min_weight`
/// is not a lower bound on the returned weights.
///
/// - `normal` must have unit length to within a few units in the last place
///   (ULP). Signs do not affect the weights. Absolute components smaller than
///   \\(2^{-126}\\), about `1.2e-38`, are treated as \\(2^{-126}\\),
///   including zero components.
/// - `exponent` must be from `0` to `64`. Larger values sharpen transitions;
///   `0` gives equal weights. Try values from `2` to `8` to start.
/// - `min_weight` must be from `0` to \\(2^{60}\\). A positive value keeps
///   every view in the blend and softens transitions at large exponents.
///   With `0`, some returned weights can be zero.
///
/// For example, `normal = vec3f(0.6, 0.8, 0.0)`, `exponent = 2.0` and
/// `min_weight = 0.001` give `(0.36, 0.64, 0.001)` divided by `1.001`.
///
/// Setting `min_weight` to `0` is safe: the total used to divide the weights
/// stays above zero. A unit normal has at least one component with magnitude
/// at least \\(1/\sqrt{3}\\). Even raised to the power `64`, that magnitude
/// remains above \\(2^{-51}\\).
///
/// Expect less precise weights at larger exponents: the relative error in
/// each power grows with `exponent`. WGSL defines the accuracy of `pow`
/// through `exp2(exponent * log2(base))`.
@must_use public fn triplanar_weights(normal: vec3f, exponent: f32, min_weight: f32) -> vec3f {
    // Give `pow` a positive base even when a normal component is zero.
    let base = max(abs(normal), vec3f(min_normal));
    let w = max(pow(base, vec3f(exponent)), vec3f(min_weight));
    return w / (w.x + w.y + w.z);
}

// Adds y-view detail to the surface normal without normalizing the result.
// Image right maps to +x and image top to -z. The magnitude of `detail.z`
// scales the surface normal's y component, preserving its sign.
fn whiteout_y(detail: vec3f, normal: vec3f) -> vec3f {
    return vec3f(detail.x + normal.x, abs(detail.z) * normal.y, normal.z - detail.y);
}

/// Returns a unit-length surface normal with bumps from three normal-map
/// samples, blended using `weights`.
///
/// Whiteout blending combines each sample's tilt with the surface normal, so
/// flat normal maps preserve the surface's shape. The result is in the same
/// coordinate space as `normal`.
///
/// - `detail_x`, `detail_y` and `detail_z` are decoded normal-map samples
///   taken at the matching coordinates from `triplanar_uvs`. Follow the
///   normal-map convention in the module introduction. Samples need not have
///   unit length. The sign of each sample's z component is ignored.
/// - `normal` is the surface normal, with unit length to within a few units
///   in the last place (ULP). Use the same coordinate space as the position
///   passed to `triplanar_uvs`.
/// - `weights` sets the x, y and z contributions. For texture blending, use
///   nonnegative weights from `triplanar_height_weights` or `triplanar_weights`.
///   The weights need not sum to `1`. Negative weights are also supported and
///   subtract the corresponding view's contribution.
///
/// Every component of `detail_x`, `detail_y`, `detail_z` and `weights` must
/// have magnitude at most \\(2^{30}\\), about `1.1e9`.
///
/// With nonnegative weights, flat samples (`vec3f(0.0, 0.0, 1.0)`) preserve
/// `normal` up to rounding. If the weighted blend's squared length is below
/// \\(2^{-102}\\), about `1.97e-31`, the function returns `normal` instead.
/// This corresponds to a length below \\(2^{-51}\\), about `4.4e-16`.
/// Cancellation, all-zero weights or very small weights can trigger this
/// fallback. Using weights that sum to `1` avoids the small-weight case.
///
/// Strong normal-map detail can tilt the result inward, past the plane
/// tangent to the surface. The function does not prevent this.
@must_use
public fn triplanar_normal_whiteout(
    detail_x: vec3f,
    detail_y: vec3f,
    detail_z: vec3f,
    normal: vec3f,
    weights: vec3f,
) -> vec3f {
    // Map each sample's tilt into the position and normal coordinate space.
    // Image right and top map to -z and +y for x, and +x and +y for z.
    // Scale the surface component along each view axis by the detail's z
    // magnitude, retaining the surface component's sign.
    let from_x = vec3f(abs(detail_x.z) * normal.x, detail_x.y + normal.y, normal.z - detail_x.x);
    let from_y = whiteout_y(detail_y, normal);
    let from_z = vec3f(detail_z.x + normal.x, detail_z.y + normal.y, abs(detail_z.z) * normal.z);

    let blended = from_x * weights.x + from_y * weights.y + from_z * weights.z;
    return normalize_or_vec3f(blended, normal);
}

/// Returns a unit-length surface normal with bumps from the y view alone.
/// Use this for textures projected from above when +y is up, such as ground
/// textures. For z-up scenes, use the conversions in the module introduction.
///
/// Sample `detail_y` at the `y` UV pair from `triplanar_uvs` and decode it
/// using the normal-map convention in the module introduction. The sample
/// need not have unit length; its z component's sign is ignored.
///
/// `normal` must have unit length to within a few units in the last place
/// (ULP), in the same space as the position passed to `triplanar_uvs`.
///
/// This blends like `triplanar_normal_whiteout` with weights
/// `vec3f(0.0, 1.0, 0.0)`, using only one sample. Flat detail
/// (`vec3f(0.0, 0.0, 1.0)`) preserves `normal` up to rounding.
///
/// If the blend's squared length is below \\(2^{-102}\\), about `1.97e-31`,
/// the function returns `normal` instead. This corresponds to a length below
/// \\(2^{-51}\\), about `4.4e-16`. Strong detail can tilt the result inward,
/// past the plane tangent to the surface; the function does not prevent this.
@must_use public fn triplanar_top_normal_whiteout(detail_y: vec3f, normal: vec3f) -> vec3f {
    return normalize_or_vec3f(whiteout_y(detail_y, normal), normal);
}
