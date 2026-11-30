// Generated from src/shaders/memory/index.wesl.j2. Do not edit.
//! Convert grid coordinates to array indices and back.
//!
//! `flatten_2d`, `flatten_3d`, and `flatten_4d` find an element's index in a
//! one-dimensional array that stores a grid without gaps. `dims` gives the size
//! of each axis. `unflatten_2d`, `unflatten_3d`, and `unflatten_4d` recover the
//! coordinates from an array index.
//!
//! Elements are stored with `x` changing fastest, then `y`, then `z`, then `w`.
//! For example, a grid with `dims = vec2u(4u, 3u)` stores `(0, 0)` through
//! `(3, 0)` at indices `0` through `3`; `(0, 1)` has index `4`.
//! This order matches WGSL workgroup numbering: `local_invocation_index` is
//! the flattened `local_invocation_id` when `dims` is the workgroup size. See
//! "Compute Shaders and Workgroups" in the WGSL specification
//! (https://www.w3.org/TR/WGSL/#compute-shader-workgroups).
//!
//! Inputs are not checked. Follow each function's requirements; results outside
//! those requirements are unspecified.
//!
//! For arrays with padding or custom spacing, use WGSL's built-in
//! `dot(coord, strides)` with strides measured in array elements.

/// Returns the linear index of `coord` in a grid of size `dims`, with `x` varying
/// fastest: `coord.x + coord.y * dims.x`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires `coord < dims` in every component, and the product of all components
/// of `dims` to fit in `u32`. The result is then less than that product.
///
/// `dims.y` does not affect the result.
///
/// @family flatten
/// @variant type=vec2u
@must_use public fn flatten_2d(coord: vec2u, dims: vec2u) -> u32 {
    return coord.x + coord.y * dims.x;
}

/// Returns the linear index of `coord` in a grid of size `dims`, with `x` varying
/// fastest: `coord.x + coord.y * dims.x + coord.z * dims.x * dims.y`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires `coord < dims` in every component, and the product of all components
/// of `dims` to fit in `u32`. The result is then less than that product.
///
/// `dims.z` does not affect the result.
///
/// @family flatten
/// @variant type=vec3u
@must_use public fn flatten_3d(coord: vec3u, dims: vec3u) -> u32 {
    // Nested form keeps every intermediate below the product of `dims`.
    return coord.x + dims.x * (coord.y + dims.y * coord.z);
}

/// Returns the coordinate of linear `index` in a grid of size `dims`, with `x`
/// varying fastest. This is the inverse of `flatten_2d`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `dims` to be positive and `index` to be less than
/// the product of all components of `dims`. That product may exceed the `u32`
/// range. The result is then less than `dims` in every component.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` division. This function
/// returns a wrong coordinate when `index` is a constant from `4294967168` to
/// `4294967294` and `dims` is known only when the shader runs. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family unflatten
/// @variant type=vec2u
@must_use public fn unflatten_2d(index: u32, dims: vec2u) -> vec2u {
    let y = index / dims.x;
    return vec2u(index - y * dims.x, y);
}

/// Returns the coordinate of linear `index` in a grid of size `dims`, with `x`
/// varying fastest. This is the inverse of `flatten_3d`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires every component of `dims` to be positive and `index` to be less than
/// the product of all components of `dims`. That product may exceed the `u32`
/// range. The result is then less than `dims` in every component.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` division. This function
/// returns a wrong coordinate when `index` is a constant from `4294967168` to
/// `4294967294` and `dims` is known only when the shader runs. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family unflatten
/// @variant type=vec3u
@must_use public fn unflatten_3d(index: u32, dims: vec3u) -> vec3u {
    // Divide by each extent in turn rather than by `dims.x * dims.y`, so no
    // intermediate product is formed.
    let row = index / dims.x;
    let z = row / dims.y;
    return vec3u(index - row * dims.x, row - z * dims.y, z);
}

/// Returns the array index of `coord` in a four-dimensional grid of size `dims`.
/// Elements are stored without gaps, with `x` changing fastest, followed by
/// `y`, `z`, and `w`. Each step along `w` skips a complete three-dimensional grid.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Every component of `coord` must be less than the matching component of
/// `dims`. The total element count, the product of all components of `dims`,
/// must fit in `u32`. The returned index is less than that count.
///
/// `dims.w` limits the valid coordinates but is not used to calculate the index.
///
/// @family flatten
/// @variant type=vec4u
@must_use public fn flatten_4d(coord: vec4u, dims: vec4u) -> u32 {
    // Nesting the calculation keeps intermediate values below the total element count.
    return coord.x + dims.x * (coord.y + dims.y * (coord.z + dims.z * coord.w));
}

/// Returns the four-dimensional coordinate at array position `index` in a grid
/// of size `dims`. Uses the same storage order as `flatten_4d`: `x` changes
/// fastest, followed by `y`, `z`, and `w`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Every component of `dims` must be positive. `index` must be less than the
/// total element count, the product of all components of `dims`. That count
/// may exceed the `u32` range, though `index` must still fit in `u32`. Each
/// returned coordinate is less than the matching component of `dims`.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect results for `u32` division. This function
/// uses the same division as `unflatten_3d`, which returns a wrong coordinate
/// when `index` is a constant from `4294967168` to `4294967294` and `dims` is
/// known only when the shader runs. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family unflatten
/// @variant type=vec4u
@must_use public fn unflatten_4d(index: u32, dims: vec4u) -> vec4u {
    // Divide by one axis size at a time to avoid multiplying sizes together.
    // Their product could exceed the `u32` range even for a valid `index`.
    let row = index / dims.x;
    let plane = row / dims.y;
    let w = plane / dims.z;
    return vec4u(index - row * dims.x, row - plane * dims.y, plane - w * dims.z, w);
}
