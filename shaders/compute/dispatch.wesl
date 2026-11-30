// Generated from src/shaders/compute/dispatch.wesl.j2. Do not edit.
//! Size a dispatch for a one-dimensional job and find which item each invocation handles.
//!
//! - `dispatch_size_1d`: workgroup counts that give each item its own invocation.
//! - `linear_invocation_index`: the item index of the calling invocation.
//! - `dispatch_invocation_count`: the stride for a grid-stride loop.
//! - `grid_stride_next`: the next index in a grid-stride loop.
//!
//! Size a dispatch on the GPU from an earlier pass's item count, then launch it indirectly:
//!
//! ```wesl
//! public import fisher::compute_config::WORKGROUP_SIZE;
//! import fisher::compute::dispatch::{dispatch_size_1d, linear_invocation_index};
//!
//! @group(0) @binding(0) var<storage, read_write> items: array<u32>;
//! @group(0) @binding(1) var<storage, read> item_count: u32;
//! @group(0) @binding(2) var<storage, read_write> indirect_args: array<u32, 3>;
//!
//! // Run as one invocation before `process`. Create both pipelines with the same
//! // `WORKGROUP_SIZE`, then dispatch `process` indirectly from `indirect_args`.
//! @compute @workgroup_size(1)
//! fn size_dispatch() {
//!     let groups = dispatch_size_1d(item_count, WORKGROUP_SIZE, 65535u);
//!     indirect_args[0] = groups.x;
//!     indirect_args[1] = groups.y;
//!     indirect_args[2] = groups.z;
//! }
//!
//! @compute @workgroup_size(WORKGROUP_SIZE)
//! fn process(
//!     @builtin(workgroup_id) workgroup_id: vec3u,
//!     @builtin(num_workgroups) num_workgroups: vec3u,
//!     @builtin(local_invocation_index) local_index: u32,
//! ) {
//!     let i = linear_invocation_index(workgroup_id, num_workgroups, local_index, WORKGROUP_SIZE);
//!     if i < item_count {
//!         items[i] = items[i] * 2u;
//!     }
//! }
//! ```
//!
//! Cover the job with any nonzero dispatch size using a grid-stride loop:
//!
//! ```wesl
//! public import fisher::compute_config::WORKGROUP_SIZE;
//! import fisher::compute::dispatch::{
//!     dispatch_invocation_count,
//!     grid_stride_next,
//!     linear_invocation_index
//! };
//!
//! @group(0) @binding(0) var<storage, read_write> items: array<u32>;
//!
//! // Dispatch any number of workgroups; each invocation handles every item
//! // `stride` apart from its first one.
//! @compute @workgroup_size(WORKGROUP_SIZE)
//! fn process_all(
//!     @builtin(workgroup_id) workgroup_id: vec3u,
//!     @builtin(num_workgroups) num_workgroups: vec3u,
//!     @builtin(local_invocation_index) local_index: u32,
//! ) {
//!     let count = arrayLength(&items);
//!     let stride = dispatch_invocation_count(num_workgroups, WORKGROUP_SIZE);
//!     var i = linear_invocation_index(workgroup_id, num_workgroups, local_index, WORKGROUP_SIZE);
//!     for (; i < count; i = grid_stride_next(i, stride, count)) {
//!         items[i] = items[i] * 2u;
//!     }
//! }
//! ```
//!
//! - Check `index < count` before using an item; a dispatch can include extra invocations.
//! - Keep workgroup collectives outside the bounds check and grid-stride loop so
//!   every invocation participates.
//!
//! For a 2D or 3D grid of items, use these instead:
//!
//! - Workgroup counts per axis: `div_ceil_vec2u(item_dims, workgroup_dims)` or
//!   `div_ceil_vec3u` in `fisher::math::integer::division`.
//! - Grid coordinate: the `global_invocation_id` builtin.
//! - Bounds check: `all(global_invocation_id.xy < item_dims)`, or
//!   `all(global_invocation_id < item_dims)` in 3D, before using an item. A
//!   linear `index < count` check is not enough: rounding up pads every row, so
//!   a padding coordinate can flatten onto a real item's index.
//! - Linear index of a coordinate inside the grid: `flatten_2d` or `flatten_3d`
//!   in `fisher::memory::index`.

import fisher::math::integer::arith::saturating_add_u32;
import fisher::math::integer::division::div_ceil_u32;
import fisher::math::integer::wide::mul_hi_u32;

// Returns `a * b`, clamped to `4294967295` instead of wrapping.
fn saturating_mul_u32(a: u32, b: u32) -> u32 {
    return select(a * b, 4294967295u, mul_hi_u32(a, b) != 0u);
}

/// Returns workgroup counts `vec3u(x, y, z)` that give each of `item_count`
/// items its own invocation.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// - `workgroup_size`: invocations per workgroup, normally `WORKGROUP_SIZE`.
///   Must be positive.
/// - `max_per_dimension`: the device's limit on workgroups per dimension, such
///   as WebGPU's default `65535`. Must be positive.
///
/// Results:
///
/// - An `item_count` of `0` returns `vec3u(0u)`, which launches nothing.
/// - The job needs `ceil(item_count / workgroup_size)` workgroups. When that
///   count fits on one axis, the result is `vec3u(count, 1u, 1u)`.
/// - Counts that don't fit in `x` spill into `y`, then `z`. This can add extra
///   workgroups: fewer than `x` when `z == 1`, fewer than `x * y` otherwise.
///   Find each invocation's item with `linear_invocation_index` and skip
///   indices at or above `item_count`.
/// - `x` and `y` never exceed `max_per_dimension`. `z` can, but only when
///   `max_per_dimension` is below `1626`; check `z` before dispatching then.
/// - Every `item_count` works, up to `4294967295`, without overflow.
///
/// Known issue: on Metal on Apple Silicon before macOS 26.6, Apple's shader
/// compiler can produce incorrect `u32` division results. Counts can be wrong
/// when `item_count`, or the required workgroup count, is a constant from
/// `4294967168` to `4294967294` and the corresponding divisor (`workgroup_size`
/// or `max_per_dimension`) is known only when the shader runs. See
/// [known issues](../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
@must_use
public fn dispatch_size_1d(item_count: u32, workgroup_size: u32, max_per_dimension: u32) -> vec3u {
    let groups = div_ceil_u32(item_count, workgroup_size);
    if groups == 0u {
        return vec3u(0u);
    }

    // Fill `x`, then `y`, then `z` without overflowing a product of limits.
    let x = min(groups, max_per_dimension);
    let rows = div_ceil_u32(groups, x);
    let y = min(rows, max_per_dimension);
    return vec3u(x, y, div_ceil_u32(rows, y));
}

/// Returns the item index of the calling invocation. Each workgroup takes the
/// next `workgroup_size` items, with workgroups ordered `x` fastest, then `y`,
/// then `z`. Within a workgroup, indices follow `local_index`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// - `workgroup_id`, `num_workgroups`: the builtins of the same names; requires
///   `workgroup_id < num_workgroups` on every axis.
/// - `local_index`: the `local_invocation_index` builtin, or `ctx.index` from
///   `WorkgroupContext`; requires `local_index < workgroup_size`.
/// - `workgroup_size`: invocations per workgroup, normally `WORKGROUP_SIZE`.
///
/// Works for any workgroup shape. The builtins satisfy these bounds when
/// `workgroup_size` matches the entry point's total invocations per workgroup.
///
/// In a dispatch sized by `dispatch_size_1d`, every item below `item_count`
/// gets exactly one invocation; check `index < item_count` before using it. An
/// index above `4294967295` returns `4294967295`, which that check rejects, so
/// extra invocations never land on a real item.
@must_use
public fn linear_invocation_index(
    workgroup_id: vec3u,
    num_workgroups: vec3u,
    local_index: u32,
    workgroup_size: u32,
) -> u32 {
    // Flatten the workgroup position and lane, saturating instead of wrapping.
    let slab = saturating_add_u32(
            workgroup_id.y,
            saturating_mul_u32(num_workgroups.y, workgroup_id.z),
        );
    let group = saturating_add_u32(workgroup_id.x, saturating_mul_u32(num_workgroups.x, slab));
    return saturating_add_u32(saturating_mul_u32(group, workgroup_size), local_index);
}

/// Returns the total number of invocations in the dispatch, for use as the
/// `stride` of `grid_stride_next`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// - `num_workgroups`: the builtin of the same name.
/// - `workgroup_size`: invocations per workgroup, normally `WORKGROUP_SIZE`.
///
/// Accepts any input. Returns `0` if any count is zero. A total above
/// `4294967295` returns `4294967295`; a grid-stride loop starting at
/// `linear_invocation_index` with that stride still visits every item exactly once.
@must_use public fn dispatch_invocation_count(num_workgroups: vec3u, workgroup_size: u32) -> u32 {
    let groups = saturating_mul_u32(
            saturating_mul_u32(num_workgroups.x, num_workgroups.y),
            num_workgroups.z,
        );
    return saturating_mul_u32(groups, workgroup_size);
}

/// Returns the next index of a grid-stride loop over `count` items:
/// `index + stride` if that is below `count`, otherwise `count`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Use as the update of a loop that runs while `index < count`, with a positive
/// `stride` from `dispatch_invocation_count`. It never wraps past `4294967295`
/// back to a small index, so a positive stride always ends the loop.
///
/// Accepts any input:
///
/// - An `index` at or beyond `count` returns `count`.
/// - A `stride` of `0` leaves `index` unchanged while `index < count`, so the
///   loop never ends.
@must_use public fn grid_stride_next(index: u32, stride: u32, count: u32) -> u32 {
    // Check the remaining distance so a wrapped sum is never chosen.
    let in_range = index < count && stride < count - index;
    return select(count, index + stride, in_range);
}
