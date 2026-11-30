// Generated from src/shaders/memory/stride.wesl.j2. Do not edit.
//! Array strides and grid-edge handling.
//!
//! A stride is the number of array elements to skip for one step along an axis.
//! `strides` computes these distances for grids stored without gaps. For example,
//! a grid four elements wide has an `x` stride of `1` and a `y` stride of `4`.
//! Use WGSL's built-in `dot(coord, strides)` to calculate an array index. Custom
//! strides can account for padding between rows or gaps between elements.
//!
//! Grids without gaps use the same order as `fisher::memory::index`: `x` changes
//! fastest, followed by `y`, `z`, then `w`. That module converts between grid
//! coordinates and array indices.
//!
//! For coordinates outside the grid, `wrap_index` treats opposite edges as
//! connected, while `clamp_index` uses the nearest edge coordinate. Both accept
//! negative coordinates and handle each axis independently.
//!
//! Inputs are not checked. Follow each function's requirements; results outside
//! those requirements are unspecified unless overflow behaviour is stated.

/// Returns the strides for a grid stored in an array without gaps. Each stride
/// is the distance in array elements for one step along an axis. `dims` gives
/// the size of each axis. The `x` stride is `1`; each later stride is the product
/// of the preceding components of `dims`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Every returned stride must fit in `u32` to give the correct array distance.
/// A stride that is too large wraps modulo 2^32.
///
/// The last component of `dims` is never used, so the grid's total element count
/// may exceed the `u32` range. A zero in any other component makes the stride
/// of every later axis zero.
///
/// @family strides
/// @variant type=vec2u
@must_use public fn strides_2d(dims: vec2u) -> vec2u {
    return vec2u(1u, dims.x);
}

/// Returns the strides for a grid stored in an array without gaps. Each stride
/// is the distance in array elements for one step along an axis. `dims` gives
/// the size of each axis. The `x` stride is `1`; each later stride is the product
/// of the preceding components of `dims`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Every returned stride must fit in `u32` to give the correct array distance.
/// A stride that is too large wraps modulo 2^32.
///
/// The last component of `dims` is never used, so the grid's total element count
/// may exceed the `u32` range. A zero in any other component makes the stride
/// of every later axis zero.
///
/// @family strides
/// @variant type=vec3u
@must_use public fn strides_3d(dims: vec3u) -> vec3u {
    return vec3u(1u, dims.x, dims.x * dims.y);
}

/// Returns the strides for a grid stored in an array without gaps. Each stride
/// is the distance in array elements for one step along an axis. `dims` gives
/// the size of each axis. The `x` stride is `1`; each later stride is the product
/// of the preceding components of `dims`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Every returned stride must fit in `u32` to give the correct array distance.
/// A stride that is too large wraps modulo 2^32.
///
/// The last component of `dims` is never used, so the grid's total element count
/// may exceed the `u32` range. A zero in any other component makes the stride
/// of every later axis zero.
///
/// @family strides
/// @variant type=vec4u
@must_use public fn strides_4d(dims: vec4u) -> vec4u {
    let plane = dims.x * dims.y;
    return vec4u(1u, dims.x, plane, plane * dims.z);
}

/// Returns `coord` wrapped into a grid of size `dims`, treating each edge as
/// connected to the opposite edge. On each axis, `-1` wraps to `dims - 1`, and
/// a coordinate equal to `dims` wraps to zero. Coordinates farther away wrap
/// as many times as needed.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Every component of `dims` must be positive. Supports every `i32` value in
/// `coord` and every positive `u32` value in `dims`, including sizes above the
/// `i32` range. Each returned component is in the range from zero to `dims - 1`.
///
/// @family wrap_index
/// @variant type=vec2i
@must_use public fn wrap_index_2d(coord: vec2i, dims: vec2u) -> vec2u {
    // For nonnegative components of `coord`, the unsigned remainder gives
    // the wrapped coordinate directly.
    let forward = bitcast<vec2u>(coord) % dims;

    // Count backwards from the last element for negative components of `coord`.
    // The complement gives the distance from `-1` without negating the minimum
    // `i32` value, which would overflow.
    let backward = dims - vec2u(1u) - bitcast<vec2u>(~coord) % dims;

    return select(forward, backward, coord < vec2i(0i));
}

/// Returns `coord` wrapped into a grid of size `dims`, treating each edge as
/// connected to the opposite edge. On each axis, `-1` wraps to `dims - 1`, and
/// a coordinate equal to `dims` wraps to zero. Coordinates farther away wrap
/// as many times as needed.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Every component of `dims` must be positive. Supports every `i32` value in
/// `coord` and every positive `u32` value in `dims`, including sizes above the
/// `i32` range. Each returned component is in the range from zero to `dims - 1`.
///
/// @family wrap_index
/// @variant type=vec3i
@must_use public fn wrap_index_3d(coord: vec3i, dims: vec3u) -> vec3u {
    // For nonnegative components of `coord`, the unsigned remainder gives
    // the wrapped coordinate directly.
    let forward = bitcast<vec3u>(coord) % dims;

    // Count backwards from the last element for negative components of `coord`.
    // The complement gives the distance from `-1` without negating the minimum
    // `i32` value, which would overflow.
    let backward = dims - vec3u(1u) - bitcast<vec3u>(~coord) % dims;

    return select(forward, backward, coord < vec3i(0i));
}

/// Returns `coord` with each component limited to the grid of size `dims`.
/// Negative components become zero, components at or beyond `dims` become
/// `dims - 1`, and components already inside the grid stay unchanged.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Every component of `dims` must be positive. Supports every `i32` value in
/// `coord` and every positive `u32` value in `dims`, including sizes above the
/// `i32` range.
///
/// @family clamp_index
/// @variant type=vec2i
@must_use public fn clamp_index_2d(coord: vec2i, dims: vec2u) -> vec2u {
    let nonnegative = bitcast<vec2u>(max(coord, vec2i(0i)));
    return min(nonnegative, dims - vec2u(1u));
}

/// Returns `coord` with each component limited to the grid of size `dims`.
/// Negative components become zero, components at or beyond `dims` become
/// `dims - 1`, and components already inside the grid stay unchanged.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Every component of `dims` must be positive. Supports every `i32` value in
/// `coord` and every positive `u32` value in `dims`, including sizes above the
/// `i32` range.
///
/// @family clamp_index
/// @variant type=vec3i
@must_use public fn clamp_index_3d(coord: vec3i, dims: vec3u) -> vec3u {
    let nonnegative = bitcast<vec3u>(max(coord, vec3i(0i)));
    return min(nonnegative, dims - vec3u(1u));
}
