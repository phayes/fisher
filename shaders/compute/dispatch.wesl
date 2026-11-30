// Generated from src/shaders/compute/dispatch.wesl.j2. Do not edit.
//! Choose how many workgroups to launch and assign items to their invocations.
//!
//! A dispatch launches workgroups; each workgroup runs several shader invocations.
//! For a one-dimensional job, the items to process have indices below `item_count`.
//! These helpers distribute those items across the dispatch:
//!
//! - `dispatch_size_1d` chooses workgroup counts for one invocation per item,
//!   using the other dispatch dimensions when the job is too large for one axis.
//!   A shader can write these counts to a buffer for an indirect dispatch, where
//!   the GPU reads the launch size from that buffer.
//! - `linear_invocation_index` assigns each invocation an item index, keeping
//!   the items within each workgroup together.
//! - `dispatch_invocation_count` and `grid_stride_next` let a smaller dispatch
//!   process a larger job. In this grid-stride loop, each invocation starts at
//!   its own index and repeatedly advances by the total number of invocations.
//!
//! Pass the entry point's `workgroup_id`, `num_workgroups`, and
//! `local_invocation_index` builtins, and pass `WORKGROUP_SIZE` from
//! `fisher::compute_config` as the workgroup's total invocation count.
//!
//! A dispatch can launch more invocations than there are items. Check the
//! index against the item count before accessing an item, as both examples
//! below do.
//! Invocations can skip work or take different numbers of loop iterations, so
//! do not call operations that need the whole workgroup to cooperate inside
//! that check or loop. When using such operations elsewhere, keep invocations
//! without an item participating as required by the operation's contract.
//!
//! This example doubles every item, with one invocation per item. The first
//! entry point sizes the dispatch on the GPU from a count written by an earlier
//! pass, and the second processes the items:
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
//! This example doubles every item with a grid-stride loop, which works for a
//! dispatch of any size:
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
//! For jobs whose items form a 2D or 3D grid:
//!
//! - Compute workgroup counts on each axis with
//!   `div_ceil_vec2u(item_dims, workgroup_dims)` or `div_ceil_vec3u` from
//!   `fisher::math::integer::division`.
//! - Use the `global_invocation_id` builtin for an invocation's grid coordinate.
//!   It equals `workgroup_id * workgroup_dims + local_invocation_id`.
//! - Skip invocations outside the grid by checking every axis, with
//!   `all(global_invocation_id.xy < item_dims)` or
//!   `all(global_invocation_id < item_dims)`, before flattening the coordinate
//!   or accessing an item. Rounding up on each axis adds padding on every row,
//!   not only at the end, so a linear check such as `index < count` is not
//!   enough. For example, with `item_dims = vec2u(3u, 2u)` and
//!   `workgroup_dims = vec2u(2u, 1u)`, the padding coordinate `(3, 0)` would
//!   flatten to index `3`, which belongs to the real item `(0, 1)`.
//! - Convert a coordinate inside the grid to a linear index with `flatten_2d` or
//!   `flatten_3d` from `fisher::memory::index`.

import fisher::math::integer::arith::saturating_add_u32;
import fisher::math::integer::division::div_ceil_u32;
import fisher::math::integer::wide::mul_hi_u32;

// Multiplies `a` and `b`, clamping products above the `u32` maximum to
// `4294967295` instead of letting them wrap to a smaller value.
fn saturating_mul_u32(a: u32, b: u32) -> u32 {
    return select(a * b, 4294967295u, mul_hi_u32(a, b) != 0u);
}

/// Returns workgroup counts `vec3u(x, y, z)` large enough to give each of
/// `item_count` items its own invocation. Pass the total invocations per
/// workgroup as `workgroup_size` and the device's workgroup limit per dispatch
/// dimension as `max_per_dimension`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Both `workgroup_size` and `max_per_dimension` must be positive. Every `u32`
/// item count is supported, up to `4294967295`, without intermediate overflow.
/// An empty job (`item_count == 0`) returns `vec3u(0u)` to launch no workgroups.
///
/// The required workgroup count is `ceil(item_count / workgroup_size)`. If it
/// fits on one axis, the result has that count in `x` and `1` in `y` and `z`.
/// Otherwise, `x` is `max_per_dimension`, and the workgroups fill rows along
/// `y`, then layers along `z`. Rounding up the last row or layer adds fewer
/// than `x` extra workgroups when `z == 1`, or fewer than `x * y` otherwise.
/// Use `linear_invocation_index` and process only indices below `item_count`
/// to skip these extra workgroups and unused invocations in the final group.
///
/// The returned `x` and `y` never exceed `max_per_dimension`. The returned `z`
/// exceeds it only if the required workgroup count is greater than
/// `max_per_dimension` cubed. A limit of at least `1626` accommodates every
/// supported item count; for smaller limits, check `z` before dispatching.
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

    // Fill `x`, then `y`, then `z`. Successive divisions avoid multiplying
    // dimension limits, whose product could overflow `u32`.
    let x = min(groups, max_per_dimension);
    let rows = div_ceil_u32(groups, x);
    let y = min(rows, max_per_dimension);
    return vec3u(x, y, div_ceil_u32(rows, y));
}

/// Returns a linear item index for this invocation. Workgroups are ordered
/// with `x` changing fastest, then `y`, then `z`. Each workgroup gets a
/// consecutive run of `workgroup_size` indices, ordered by `local_index`.
/// With a dispatch sized by `dispatch_size_1d`, every index below `item_count`
/// belongs to exactly one invocation. Check that bound before accessing an item.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Pass the entry point's `workgroup_id` and `num_workgroups` builtins. For
/// `local_index`, pass `local_invocation_index`, or `ctx.index` from
/// `WorkgroupContext`. Set `workgroup_size` to the workgroup's total invocation
/// count, normally `WORKGROUP_SIZE`. Requires `workgroup_id < num_workgroups`
/// in every component and `local_index < workgroup_size`; using the builtins
/// and the matching workgroup size satisfies these requirements.
///
/// Supports any workgroup shape and dispatch size. Indices above `4294967295`
/// are clamped to `4294967295` rather than wrapping to another item's index.
/// This can happen in the extra workgroups of a dispatch for nearly 2^32 items.
/// Since `item_count` is a `u32`, the check `index < item_count` also rejects
/// every clamped index.
@must_use
public fn linear_invocation_index(
    workgroup_id: vec3u,
    num_workgroups: vec3u,
    local_index: u32,
    workgroup_size: u32,
) -> u32 {
    // With valid inputs, each multiplier is positive. Once an intermediate
    // index reaches `4294967295`, later steps keep it at that value.
    let slab = saturating_add_u32(
            workgroup_id.y,
            saturating_mul_u32(num_workgroups.y, workgroup_id.z),
        );
    let group = saturating_add_u32(workgroup_id.x, saturating_mul_u32(num_workgroups.x, slab));
    return saturating_add_u32(saturating_mul_u32(group, workgroup_size), local_index);
}

/// Returns the total number of invocations in the dispatch, clamped to
/// `4294967295` if it exceeds the `u32` range. Use this as the stride for
/// `grid_stride_next`, so each invocation advances past the items assigned to
/// the other invocations.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Pass the `num_workgroups` builtin and the total invocations per workgroup
/// as `workgroup_size`, normally `WORKGROUP_SIZE`. Every input is supported.
/// If any component of `num_workgroups` or `workgroup_size` is zero, returns `0`.
///
/// A clamped stride still works with `linear_invocation_index` and
/// `grid_stride_next`: for a job with a `u32` item count, a dispatch this large
/// already gives every item its own invocation, so no second iteration is needed.
@must_use public fn dispatch_invocation_count(num_workgroups: vec3u, workgroup_size: u32) -> u32 {
    let groups = saturating_mul_u32(
            saturating_mul_u32(num_workgroups.x, num_workgroups.y),
            num_workgroups.z,
        );
    return saturating_mul_u32(groups, workgroup_size);
}

/// Advances from `index` by `stride` items, returning `count` when the next
/// index would reach or pass the end. Here `count` is the number of items,
/// so returning it ends a loop whose condition is `index < count`.
/// Unlike a plain `index += stride`, this cannot wrap to a smaller index and
/// revisit items when the addition exceeds `4294967295`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Every input is supported. If `index` is already at or beyond `count`,
/// returns `count`. Otherwise, a `stride` of `0` leaves `index` unchanged.
/// Use a positive stride to ensure the loop ends; `dispatch_invocation_count`
/// provides one for any dispatch that actually runs invocations.
@must_use public fn grid_stride_next(index: u32, stride: u32, count: u32) -> u32 {
    // Compare the stride with the remaining distance to the end. `select`
    // evaluates the addition even if it wraps, but chooses that sum only
    // when it is below `count` and cannot have overflowed.
    let in_range = index < count && stride < count - index;
    return select(count, index + stride, in_range);
}
