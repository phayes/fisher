// Generated from src/shaders/trans/projection.wesl.j2. Do not edit.
//! Camera projection: [perspective](https://en.wikipedia.org/wiki/3D_projection#Perspective_projection) and [orthographic](https://en.wikipedia.org/wiki/Orthographic_projection) matrices, linear depth,
//! world units per pixel, screen UVs, and [motion vectors](https://en.wikipedia.org/wiki/Motion_estimation).
//!
//! Conventions:
//!
//! - View space is [right-handed](https://en.wikipedia.org/wiki/Right-hand_rule): +x right, +y up, and the camera looks down -z.
//!   A point in front of the camera has negative view z; its view depth is -z.
//! - [Clip space](https://en.wikipedia.org/wiki/Clip_coordinates) is WebGPU's: after dividing by `w`, x and y run from -1 to 1
//!   (+y up), and depth runs from 0 to 1.
//! - Standard depth is 0 at the near plane and 1 at the far plane. Reversed
//!   depth (reversed-Z) is 1 at the near plane and 0 at the far plane, which
//!   spreads `f32` precision far more evenly over distance; use it with a
//!   greater-than depth test and a [depth buffer](https://en.wikipedia.org/wiki/Z-buffering) cleared to 0. Each constructor
//!   comes in standard and reversed form, and the perspective one also with an
//!   infinite far plane, as Bevy uses by default.
//! - Screen UVs run from (0, 0) at the top-left of the viewport to (1, 1) at
//!   the bottom-right: y points down, as for WebGPU texture coordinates.
//!
//! Matrices are column-major and map view-space points to clip space:
//! `clip = clip_from_view * vec4f(view_position, 1.0)`. Every camera value is a
//! parameter.
//!
//! ```wesl
//! import nibe::trans::projection::world_units_per_pixel;
//!
//! // Widens a strip that would be thinner than `min_pixels` on screen, for a
//! // vertex at `view_position` drawn with `clip_from_view` into a viewport
//! // `width` pixels wide.
//! fn widened(clip_from_view: mat4x4f, view_position: vec3f, width: f32, strip_width: f32, min_pixels: f32) -> f32 {
//!     let clip = clip_from_view * vec4f(view_position, 1.0);
//!     let per_pixel = world_units_per_pixel(clip_from_view, clip.w, width);
//!     return max(strip_width, min_pixels * per_pixel);
//! }
//! ```

// Returns the x and y scales of a perspective projection: (f / aspect, f) with
// f = 1 / tan(fov_y / 2).
fn perspective_scales(fov_y: f32, aspect: f32) -> vec2f {
    let half = 0.5 * fov_y;
    let f = cos(half) / sin(half);
    return vec2f(f / aspect, f);
}

// Returns a perspective matrix with the given x and y scales and depth row
// `depth = (a * z + b) / -z`.
fn perspective_from_parts(scales: vec2f, a: f32, b: f32) -> mat4x4f {
    return mat4x4f(
            vec4f(scales.x, 0.0, 0.0, 0.0),
            vec4f(0.0, scales.y, 0.0, 0.0),
            vec4f(0.0, 0.0, a, -1.0),
            vec4f(0.0, 0.0, b, 0.0),
        );
}

/// Returns a perspective projection with standard depth: 0 at `near` and 1 at
/// `far`.
///
/// `fov_y` is the full vertical field of view in radians, and `aspect` is the
/// viewport's width divided by its height. `near` and `far` are the distances
/// to the clipping planes, in front of the camera.
///
/// Standard depth loses precision quickly with distance. Prefer
/// `perspective_matrix_reversed` or `perspective_matrix_infinite_reversed` when
/// the depth buffer is `f32`, and always for large `far / near` ratios.
///
/// Requires `fov_y` from 2^-8 to π - 2^-8 radians, about 0.22° to 179.78°, so
/// that `sin` and `cos` of half of it stay above their WGSL error bound and
/// the scales stay positive and finite, and `aspect` from 2^-60 to 2^60.
///
/// Requires planes with `0 < near < far`, each from 2^-30 to 2^30, about
/// 9.3e-10 to 1.1e9, with `far - near` at least 2^-30, so that the depth row
/// stays finite.
///
/// The x and y scales are `1 / tan(fov_y / 2)`, divided by `aspect` for x,
/// computed from `sin` and `cos`. WGSL bounds their error only to 2^-11
/// absolute, so the scales' relative error can reach about
/// 2^-11 / sin(fov_y / 2) + 2^-11 / cos(fov_y / 2): about 0.14% for a 90°
/// field of view, and up to about 25% at the ends of the allowed range. Most
/// GPUs are far more accurate. For exact scales, build the matrix on the host.
///
/// Also requires `far / near` no larger than 2^16, about 65536. The depth
/// scale is about `-(1 + near / far)`, so a larger ratio leaves too little of
/// `near / far` after rounding: `linear_depth` near the far plane loses
/// accuracy as the ratio grows, and at about 2^24 it divides by zero. Within
/// the limit, `linear_depth` at the far plane has a relative error of up to
/// about `far / near` times 2^-23, about 0.8% at the limit.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace
/// divisions with reciprocal multiplies, changing the last bits of the result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn perspective_matrix(fov_y: f32, aspect: f32, near: f32, far: f32) -> mat4x4f {
    let range = near - far;
    return perspective_from_parts(
            perspective_scales(fov_y, aspect),
            far / range,
            near * far / range,
        );
}

/// Returns a perspective projection with reversed depth: 1 at `near` and 0 at
/// `far`.
///
/// `fov_y` is the full vertical field of view in radians, and `aspect` is the
/// viewport's width divided by its height. `near` and `far` are the distances
/// to the clipping planes, in front of the camera.
///
/// Requires `fov_y` from 2^-8 to π - 2^-8 radians, about 0.22° to 179.78°, so
/// that `sin` and `cos` of half of it stay above their WGSL error bound and
/// the scales stay positive and finite, and `aspect` from 2^-60 to 2^60.
///
/// Requires planes with `0 < near < far`, each from 2^-30 to 2^30, about
/// 9.3e-10 to 1.1e9, with `far - near` at least 2^-30, so that the depth row
/// stays finite.
///
/// The x and y scales are `1 / tan(fov_y / 2)`, divided by `aspect` for x,
/// computed from `sin` and `cos`. WGSL bounds their error only to 2^-11
/// absolute, so the scales' relative error can reach about
/// 2^-11 / sin(fov_y / 2) + 2^-11 / cos(fov_y / 2): about 0.14% for a 90°
/// field of view, and up to about 25% at the ends of the allowed range. Most
/// GPUs are far more accurate. For exact scales, build the matrix on the host.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace
/// divisions with reciprocal multiplies, changing the last bits of the result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
@must_use
public fn perspective_matrix_reversed(fov_y: f32, aspect: f32, near: f32, far: f32) -> mat4x4f {
    let range = far - near;
    return perspective_from_parts(
            perspective_scales(fov_y, aspect),
            near / range,
            near * far / range,
        );
}

/// Returns a perspective projection with reversed depth and no far plane: depth
/// is `near / distance`, 1 at `near` and approaching 0 far away.
///
/// This is the default projection in Bevy. `fov_y` is the full vertical field
/// of view in radians, and `aspect` is the viewport's width divided by its
/// height. `near` is the distance to the near clipping plane.
///
/// Requires `fov_y` from 2^-8 to π - 2^-8 radians, about 0.22° to 179.78°, so
/// that `sin` and `cos` of half of it stay above their WGSL error bound and
/// the scales stay positive and finite, and `aspect` from 2^-60 to 2^60.
///
/// Requires `near` from 2^-30 to 2^30, about 9.3e-10 to 1.1e9.
///
/// The x and y scales are `1 / tan(fov_y / 2)`, divided by `aspect` for x,
/// computed from `sin` and `cos`. WGSL bounds their error only to 2^-11
/// absolute, so the scales' relative error can reach about
/// 2^-11 / sin(fov_y / 2) + 2^-11 / cos(fov_y / 2): about 0.14% for a 90°
/// field of view, and up to about 25% at the ends of the allowed range. Most
/// GPUs are far more accurate. For exact scales, build the matrix on the host.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace
/// divisions with reciprocal multiplies, changing the last bits of the result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
@must_use
public fn perspective_matrix_infinite_reversed(fov_y: f32, aspect: f32, near: f32) -> mat4x4f {
    return perspective_from_parts(perspective_scales(fov_y, aspect), 0.0, near);
}

// Returns an orthographic matrix for the given box, with depth row
// `depth = depth_scale * z + depth_offset`.
fn orthographic_from_parts(
    left: f32,
    right: f32,
    bottom: f32,
    top: f32,
    depth_scale: f32,
    depth_offset: f32,
) -> mat4x4f {
    let width = right - left;
    let height = top - bottom;
    return mat4x4f(
            vec4f(2.0 / width, 0.0, 0.0, 0.0),
            vec4f(0.0, 2.0 / height, 0.0, 0.0),
            vec4f(0.0, 0.0, depth_scale, 0.0),
            vec4f(-(right + left) / width, -(top + bottom) / height, depth_offset, 1.0),
        );
}

/// Returns an orthographic projection of the view-space box from `left` to
/// `right`, `bottom` to `top`, and `near` to `far` in front of the camera, with
/// standard depth: 0 at `near` and 1 at `far`.
///
/// Requires `left != right`, `bottom != top`, and `near != far`, with each
/// difference at least 2^-30 in magnitude and every value no larger than 2^30,
/// so that the scales and offsets stay normal and finite.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace
/// divisions with reciprocal multiplies, changing the last bits of the result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
@must_use
public fn orthographic_matrix(
    left: f32,
    right: f32,
    bottom: f32,
    top: f32,
    near: f32,
    far: f32,
) -> mat4x4f {
    let range = far - near;
    return orthographic_from_parts(left, right, bottom, top, -1.0 / range, -near / range);
}

/// Returns an orthographic projection of the view-space box from `left` to
/// `right`, `bottom` to `top`, and `near` to `far` in front of the camera, with
/// reversed depth: 1 at `near` and 0 at `far`.
///
/// Requires `left != right`, `bottom != top`, and `near != far`, with each
/// difference at least 2^-30 in magnitude and every value no larger than 2^30,
/// so that the scales and offsets stay normal and finite.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace
/// divisions with reciprocal multiplies, changing the last bits of the result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
@must_use
public fn orthographic_matrix_reversed(
    left: f32,
    right: f32,
    bottom: f32,
    top: f32,
    near: f32,
    far: f32,
) -> mat4x4f {
    let range = far - near;
    return orthographic_from_parts(left, right, bottom, top, 1.0 / range, far / range);
}

/// Returns the view depth, the distance in front of the camera along its view
/// direction (`-z` in view space), of a point whose depth after projection is
/// `depth`.
///
/// `depth` is the value in the depth buffer, or `clip.z / clip.w` for a clip
/// position. It solves the matrix's depth and `w` rows for z, so no inverse is
/// needed, and works for every projection in this module, standard or reversed,
/// perspective or orthographic.
///
/// Requires a `clip_from_view` built by one of this module's constructors,
/// within its documented ranges, and a `depth` from 0 to 1. For
/// `perspective_matrix_infinite_reversed`, depth 0 is infinitely far, so the
/// depth must be above 0: at least `near` divided by the largest distance
/// wanted, and no less than 2^-60. The result is not specified elsewhere. For
/// standard perspective depth, depths near 1 lose most of their precision, so
/// distant results are coarse.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace
/// divisions with reciprocal multiplies, changing the last bits of the result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn linear_depth(clip_from_view: mat4x4f, depth: f32) -> f32 {
    // depth = (a * z + b) / (c * z + d) for the depth row (a, b) and w row
    // (c, d); solve for -z.
    let a = clip_from_view[2][2];
    let b = clip_from_view[3][2];
    let c = clip_from_view[2][3];
    let d = clip_from_view[3][3];
    return (depth * d - b) / (depth * c - a);
}

/// Returns the size, in world units, that one pixel covers at a point drawn with
/// `clip_from_view`, where `clip_w` is the `w` of the point's clip position and
/// `viewport_width` is the viewport's width in pixels.
///
/// For a perspective projection, `clip_w` is the point's view depth, and the
/// size grows with distance; for an orthographic one it is 1, and the size is
/// the same everywhere. The size is measured across the viewport, along view
/// x, and assumes square pixels.
///
/// Requires a `clip_w` from about 2^-60 to 2^60, a `viewport_width` from 1 to
/// about 2^30, and `clip_from_view[0][0]`, the x scale, from about 2^-60 to
/// 2^60 in magnitude.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace
/// divisions with reciprocal multiplies, changing the last bits of the result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
@must_use
public fn world_units_per_pixel(clip_from_view: mat4x4f, clip_w: f32, viewport_width: f32) -> f32 {
    return 2.0 * clip_w / (abs(clip_from_view[0][0]) * viewport_width);
}

/// Returns the screen UV of the clip position `clip`: (0, 0) at the top-left
/// of the viewport and (1, 1) at the bottom-right.
///
/// Requires a point in front of the camera, with `clip.w` from about 2^-60 to
/// 2^60, and each coordinate of `clip.xy / clip.w` no larger than 2^126 in
/// magnitude. Points outside the view give UVs outside [0, 1].
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace
/// divisions with reciprocal multiplies, changing the last bits of the result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn clip_to_uv(clip: vec4f) -> vec2f {
    return clip.xy / clip.w * vec2f(0.5, -0.5) + 0.5;
}

/// Returns the screen-space motion of a point from its clip position
/// `previous_clip` in the last frame to `clip` in this one, as a UV
/// displacement: the difference of `clip_to_uv` of the two, with y down.
///
/// This is the form Bevy's motion vector prepass stores. Use unjittered clip
/// positions from each frame's own view and projection, so that camera jitter
/// for temporal antialiasing does not count as motion.
///
/// Requires points in front of the camera in both frames, with `w` from about
/// 2^-60 to 2^60, and each coordinate of `xy / w` no larger than 2^126 in
/// magnitude, so that the difference between the frames stays finite.
///
/// Known issue: on Metal through wgpu, shaders are compiled with fast math
/// enabled. The compiler may fuse or reorder the arithmetic or replace
/// divisions with reciprocal multiplies, changing the last bits of the result.
/// See [known issues](../known_issues.md#fast-math-on-metal).
@must_use public fn motion_vector(clip: vec4f, previous_clip: vec4f) -> vec2f {
    return (clip.xy / clip.w - previous_clip.xy / previous_clip.w) * vec2f(0.5, -0.5);
}
