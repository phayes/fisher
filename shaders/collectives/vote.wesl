// Generated from src/shaders/collectives/vote.wesl.j2. Do not edit.
//! Workgroup collectives that combine a `bool` from every lane.
//!
//! This example halves every lane's value until all reach zero, then stores the
//! number of rounds that took:
//!
//! ```wesl
//! public import nibe_gpu::workgroup::WORKGROUP_SIZE;
//! import nibe_gpu::workgroup::WorkgroupContext;
//! import nibe_gpu::collectives::vote::all_true;
//!
//! @group(0) @binding(0) var<storage, read_write> values: array<u32>;
//!
//! @compute @workgroup_size(WORKGROUP_SIZE)
//! fn main(ctx: WorkgroupContext) {
//!     var value = values[ctx.index];
//!     var rounds = 0u;
//!     loop {
//!         if all_true(value == 0u, ctx) {
//!             break;
//!         }
//!         value >>= 1u;
//!         rounds += 1u;
//!     }
//!     values[ctx.index] = rounds;
//! }
//! ```
//!
//! - Bind at least `WORKGROUP_SIZE` elements and dispatch one workgroup.
//! - Every lane must call each function, in the same order, passing its entry
//!   point's `ctx`. Lanes are numbered by `ctx.index`.
//! - Every result is workgroup-uniform, so it can control a branch or loop that
//!   contains more collectives, as `all_true` does in the example.
//! - For the sum, product, minimum or maximum of numbers across the workgroup, use
//!   `nibe_gpu::collectives::reduce`.
//! - To share one lane's value with every lane, use `nibe_gpu::collectives::broadcast`.

import nibe_gpu::workgroup::WorkgroupContext;
import nibe_gpu::collectives::reduce::{reduce_max_u32, reduce_min_u32, reduce_sum_u32};

/// Every lane receives `true` if at least one lane passes `true` as `predicate`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass `false` from inactive lanes, which have nothing to vote on.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @scratch 1a
public fn any_true(predicate: bool, ctx: WorkgroupContext) -> bool {
    // Encode votes as `0` or `1`; the maximum detects any `true` vote.
    return reduce_max_u32(select(0u, 1u, predicate), ctx) == 1u;
}

/// Every lane receives `true` if every lane passes `true` as `predicate`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass `true` from inactive lanes, which have nothing to vote on.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @scratch 1a
public fn all_true(predicate: bool, ctx: WorkgroupContext) -> bool {
    // Encode votes as `0` or `1`; the minimum detects whether all votes are `true`.
    return reduce_min_u32(select(0u, 1u, predicate), ctx) == 1u;
}

/// Every lane receives the number of lanes that pass `true` as `predicate`, at most
/// `WORKGROUP_SIZE`.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive size);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass `false` from inactive lanes, which have nothing to vote on.
///
/// The result is workgroup-uniform, so it can control a branch or loop that
/// contains more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
///
/// @scratch 1a
public fn count_true(predicate: bool, ctx: WorkgroupContext) -> u32 {
    // Count `true` votes by adding `1` for each, and `0` for each `false` vote.
    return reduce_sum_u32(select(0u, 1u, predicate), ctx);
}
