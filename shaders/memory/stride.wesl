// Generated from src/shaders/memory/stride.wesl.j2. Do not edit.
//! Helpers for storing grids in arrays and handling coordinates at grid edges.
//!
//! A stride is the distance in array elements for one step along a grid axis.
//! `strides` computes these distances for a grid stored without gaps. Callers
//! find the array index of a coordinate `coord` with WGSL's built-in
//! `dot(coord, strides)`. This also works with custom strides for padding
//! between rows or spacing between elements.
//!
//! Dense layouts use the same axis order as `fisher::memory::index`: `x` changes
//! fastest, followed by `y`, `z`, then `w`. `flatten_4d` and `unflatten_4d` extend
//! that module's coordinate-to-index conversions to four dimensions.
//!
//! For neighbours outside a grid, `wrap_index` repeats the grid at each edge,
//! while `clamp_index` uses the nearest edge coordinate. Both work independently
//! on each axis and accept negative coordinates.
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

/// Returns the linear index of `coord` in a grid of size `dims`, with `x` varying
/// fastest: `coord.x + coord.y * dims.x + coord.z * dims.x * dims.y +
/// coord.w * dims.x * dims.y * dims.z`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires `coord < dims` in every component, and the product of all components
/// of `dims` to fit in `u32`. The result is then less than that product.
///
/// `dims.w` does not affect the result.
@must_use public fn flatten_4d(coord: vec4u, dims: vec4u) -> u32 {
    // Build the index from the slowest axis to the fastest. Under the input
    // requirements, all intermediate values fit in `u32`.
    return coord.x + dims.x * (coord.y + dims.y * (coord.z + dims.z * coord.w));
}

/// Returns the coordinate of linear `index` in a grid of size `dims`, with `x`
/// varying fastest. This is the inverse of `flatten_4d`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `dims` to be positive and `index` to be less than
/// the product of all components of `dims`. That product may exceed the `u32`
/// range. The result is then less than `dims` in every component.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can miscompile `u32` division, which this function uses. No wrong
/// result has been observed here. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
@must_use public fn unflatten_4d(index: u32, dims: vec4u) -> vec4u {
    // Divide out one axis at a time to avoid multiplying grid sizes, whose
    // product may be too large for `u32`.
    let row = index / dims.x;
    let plane = row / dims.y;
    let w = plane / dims.z;
    return vec4u(index - row * dims.x, row - plane * dims.y, plane - w * dims.z, w);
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
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can miscompile `u32` remainder, which this function uses. No wrong
/// result has been observed here. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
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
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can miscompile `u32` remainder, which this function uses. No wrong
/// result has been observed here. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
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
