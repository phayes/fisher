// Generated from src/shaders/memory/index.wesl.j2. Do not edit.
//! Multidimensional indexing: convert between grid coordinates and linear indices.
//!
//! `flatten_2d`, `flatten_3d`, and `flatten_4d` turn a coordinate in a grid of size
//! `dims` into the position of that element in a densely packed one-dimensional
//! array. `unflatten_2d`, `unflatten_3d`, and `unflatten_4d` do the reverse.
//!
//! The layout is row-major with `x` varying fastest: the linear index of `(x, y, z)`
//! in a grid of size `(X, Y, Z)` is `x + y * X + z * X * Y`, and a fourth axis `w`
//! varies slowest. This matches how WGSL
//! numbers the invocations of a workgroup, so `local_invocation_index` is the
//! flattened `local_invocation_id` with `dims` equal to the workgroup size. See
//! "Compute Shaders and Workgroups" in the WGSL specification
//! (https://www.w3.org/TR/WGSL/#compute-shader-workgroups).
//!
//! These functions do not check their inputs. Each function lists the inputs it
//! supports; outside them the result is unspecified.
//!
//! For layouts with padding or custom strides, use WGSL's built-in
//! `dot(coord, strides)` to compute the element offset directly.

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
/// compiler can miscompile `u32` division, which this function uses. The
/// result is wrong when `index` is a constant from `4294967168` to `4294967294`
/// and `dims` is known only at run time. See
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
/// compiler can miscompile `u32` division, which this function uses. The
/// result is wrong when `index` is a constant from `4294967168` to `4294967294`
/// and `dims` is known only at run time. See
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
///
/// @family flatten
/// @variant type=vec4u
@must_use public fn flatten_4d(coord: vec4u, dims: vec4u) -> u32 {
    // Nested form keeps every intermediate below the product of `dims`.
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
/// compiler can miscompile `u32` division, which this function uses. The
/// result is wrong when `index` is a constant from `4294967168` to `4294967294`
/// and `dims` is known only at run time. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
///
/// @family unflatten
/// @variant type=vec4u
@must_use public fn unflatten_4d(index: u32, dims: vec4u) -> vec4u {
    // Divide by each extent in turn, so no intermediate product is formed.
    let row = index / dims.x;
    let plane = row / dims.y;
    let w = plane / dims.z;
    return vec4u(index - row * dims.x, row - plane * dims.y, plane - w * dims.z, w);
}
