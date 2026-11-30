// Generated from src/shaders/memory/stride.wesl.j2. Do not edit.
//! Helpers for storing grids in arrays and handling coordinates at grid edges.
//!
//! A stride is the number of array elements between neighbours along one axis.
//! `strides` computes these distances for a grid packed without gaps; `offset`
//! uses them to find an element's position in the array. Custom strides can
//! account for gaps between rows or spacing between elements.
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

/// Returns the distance in array elements between neighbours along each axis
/// of a densely packed grid of size `dims`. The `x` stride is 1; each later
/// axis has a stride equal to the product of the preceding sizes in `dims`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// For strides that describe the grid without overflow, the product of all
/// components of `dims` must fit in `u32`. Computed products that overflow wrap
/// modulo 2^32 and no longer give the correct distance in the array.
///
/// The last component of `dims` does not affect the result.
///
/// @family strides
/// @variant type=vec2u
@must_use public fn strides_2d(dims: vec2u) -> vec2u {
    return vec2u(1u, dims.x);
}

/// Returns the distance in array elements between neighbours along each axis
/// of a densely packed grid of size `dims`. The `x` stride is 1; each later
/// axis has a stride equal to the product of the preceding sizes in `dims`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// For strides that describe the grid without overflow, the product of all
/// components of `dims` must fit in `u32`. Computed products that overflow wrap
/// modulo 2^32 and no longer give the correct distance in the array.
///
/// The last component of `dims` does not affect the result.
///
/// @family strides
/// @variant type=vec3u
@must_use public fn strides_3d(dims: vec3u) -> vec3u {
    return vec3u(1u, dims.x, dims.x * dims.y);
}

/// Returns the distance in array elements between neighbours along each axis
/// of a densely packed grid of size `dims`. The `x` stride is 1; each later
/// axis has a stride equal to the product of the preceding sizes in `dims`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// For strides that describe the grid without overflow, the product of all
/// components of `dims` must fit in `u32`. Computed products that overflow wrap
/// modulo 2^32 and no longer give the correct distance in the array.
///
/// The last component of `dims` does not affect the result.
///
/// @family strides
/// @variant type=vec4u
@must_use public fn strides_4d(dims: vec4u) -> vec4u {
    let plane = dims.x * dims.y;
    return vec4u(1u, dims.x, plane, plane * dims.z);
}

/// Returns the array offset of `coord` by multiplying each component by its
/// matching component in `strides` and adding the results.
///
/// Each component of `strides` is the distance in array elements for one step
/// along that axis. Use the corresponding `strides` function for a densely
/// packed grid, or supply custom distances for padding or spaced elements.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// The sum must fit in `u32` to give the exact offset. If it exceeds that range,
/// the result wraps modulo 2^32. This function does not check grid bounds.
///
/// @family offset
/// @variant type=vec2u
@must_use public fn offset_2d(coord: vec2u, strides: vec2u) -> u32 {
    return dot(coord, strides);
}

/// Returns the array offset of `coord` by multiplying each component by its
/// matching component in `strides` and adding the results.
///
/// Each component of `strides` is the distance in array elements for one step
/// along that axis. Use the corresponding `strides` function for a densely
/// packed grid, or supply custom distances for padding or spaced elements.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// The sum must fit in `u32` to give the exact offset. If it exceeds that range,
/// the result wraps modulo 2^32. This function does not check grid bounds.
///
/// @family offset
/// @variant type=vec3u
@must_use public fn offset_3d(coord: vec3u, strides: vec3u) -> u32 {
    return dot(coord, strides);
}

/// Returns the array offset of `coord` by multiplying each component by its
/// matching component in `strides` and adding the results.
///
/// Each component of `strides` is the distance in array elements for one step
/// along that axis. Use the corresponding `strides` function for a densely
/// packed grid, or supply custom distances for padding or spaced elements.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// The sum must fit in `u32` to give the exact offset. If it exceeds that range,
/// the result wraps modulo 2^32. This function does not check grid bounds.
///
/// @family offset
/// @variant type=vec4u
@must_use public fn offset_4d(coord: vec4u, strides: vec4u) -> u32 {
    return dot(coord, strides);
}

/// Returns the position of `coord` in a densely packed four-dimensional grid
/// of size `dims`. Positions start at zero, with `x` changing fastest, followed
/// by `y`, `z`, then `w`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Every component of `dims` must be positive, `coord < dims` must hold on every
/// axis, and the product of all components of `dims` must fit in `u32`. The
/// result is then less than that product.
///
/// `dims.w` sets the valid range of `coord.w` but does not enter the calculation.
@must_use public fn flatten_4d(coord: vec4u, dims: vec4u) -> u32 {
    // Build the index from the slowest axis to the fastest. Under the input
    // requirements, all intermediate values fit in `u32`.
    return coord.x + dims.x * (coord.y + dims.y * (coord.z + dims.z * coord.w));
}

/// Returns the grid coordinate at linear `index` in a densely packed
/// four-dimensional grid of size `dims`. This reverses `flatten_4d`, using the
/// same axis order: `x` changes fastest, followed by `y`, `z`, then `w`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Every component of `dims` must be positive, and `index` must be less than
/// their product. The product may exceed the `u32` range, although `index`
/// itself must fit in `u32`. Each returned component is less than the matching
/// component of `dims`.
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
/// @family wrap_index
/// @variant type=vec2i
@must_use public fn wrap_index_2d(coord: vec2i, dims: vec2u) -> vec2u {
    // For nonnegative components of `coord`, the unsigned remainder gives
    // the wrapped coordinate directly.
    let forward = bitcast<vec2u>(coord) % dims;

    // Count backwards from the last element for negative components of `coord`.
    // The complement gives the distance from -1 without negating the minimum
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
    // The complement gives the distance from -1 without negating the minimum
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
