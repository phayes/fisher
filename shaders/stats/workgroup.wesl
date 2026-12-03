// Generated from src/shaders/stats/workgroup.wesl.j2. Do not edit.
//! Combine one running-statistics accumulator per invocation (lane) into one
//! accumulator for the whole workgroup.
//!
//! Each lane summarizes its own samples with `nibe::stats::online` or
//! `nibe::stats::moments`, then every
//! lane calls a reduction here and receives the workgroup's combined
//! accumulator. This example finds the mean and population variance of the
//! samples in a buffer with one workgroup:
//!
//! ```wesl
//! public import nibe::workgroup::WORKGROUP_SIZE;
//! import nibe::workgroup::WorkgroupContext;
//! import nibe::stats::online::{
//!     online_stats_init_f32,
//!     online_stats_push_f32,
//!     online_stats_population_variance_f32,
//! };
//! import nibe::stats::workgroup::reduce_online_stats_f32;
//!
//! @group(0) @binding(0) var<storage, read> samples: array<f32>;
//! @group(0) @binding(1) var<storage, read_write> summary: vec2f;
//!
//! @compute @workgroup_size(WORKGROUP_SIZE)
//! fn main(ctx: WorkgroupContext) {
//!     // Each lane pushes every `WORKGROUP_SIZE`-th sample, starting at its own index.
//!     var stats = online_stats_init_f32();
//!     for (var i = ctx.index; i < arrayLength(&samples); i += WORKGROUP_SIZE) {
//!         stats = online_stats_push_f32(stats, samples[i]);
//!     }
//!     // Every lane must call, including lanes that pushed nothing.
//!     let total = reduce_online_stats_f32(stats, ctx);
//!     if ctx.index == 0u {
//!         summary = vec2f(total.mean, online_stats_population_variance_f32(total));
//!     }
//! }
//! ```
//!
//! Notes:
//!
//! - Names end in `_f32`, `_vec2f`, `_vec3f` or `_vec4f`, matching the accumulator types.
//! - A lane with no samples passes an empty accumulator, with `count` zero.
//! - Every result is workgroup-uniform, so it can control a branch or loop that
//!   calls more collectives.
//! - `reduce_online_stats_fast` and `reduce_online_covariance_fast` are cheaper, but
//!   lose accuracy for data whose spread is small next to its distance from zero. Use
//!   them when the samples are centered near zero.
//! - For a plain sum or mean of one value per lane, `reduce_sum` in
//!   `nibe::collectives::reduce` is cheaper.

import nibe::workgroup::WorkgroupContext;
import nibe::collectives::reduce::reduce_sum_u32;

import nibe::collectives::reduce::reduce_sum_f32;
import nibe::stats::online::{OnlineCovariance_f32, OnlineStats_f32};
import nibe::stats::moments::OnlineMoments_f32;

import nibe::collectives::reduce::reduce_sum_vec2f;
import nibe::stats::online::{OnlineCovariance_vec2f, OnlineStats_vec2f};
import nibe::stats::moments::OnlineMoments_vec2f;

import nibe::collectives::reduce::reduce_sum_vec3f;
import nibe::stats::online::{OnlineCovariance_vec3f, OnlineStats_vec3f};
import nibe::stats::moments::OnlineMoments_vec3f;

import nibe::collectives::reduce::reduce_sum_vec4f;
import nibe::stats::online::{OnlineCovariance_vec4f, OnlineStats_vec4f};
import nibe::stats::moments::OnlineMoments_vec4f;

// Returns the amount to add to `rough_mean`, the count-weighted mean of every
// lane's `lane_mean` after one rounded division by `divisor`, to bring it close to
// the exact weighted mean. The rounded mean can be off by a unit in its last place,
// which can exceed the samples' spread; the lanes' differences from it are small
// and nearly exact, so their weighted mean corrects it. Compute each lane's
// difference from the corrected mean as `(lane_mean - rough_mean) - correction`, in
// that order, to keep the precision the correction adds.
//
// All lanes must call. Empty lanes pass a zero `weight` and a finite `lane_mean`.
// The result is workgroup-uniform when `divisor` is. Uses `scratch_1a`.
fn mean_correction_f32(
    lane_mean: f32,
    weight: f32,
    rough_mean: f32,
    divisor: f32,
    ctx: WorkgroupContext,
) -> f32 {
    return reduce_sum_f32(weight * (lane_mean - rough_mean), ctx) / divisor;
}

/// Returns one accumulator holding the samples of every lane's `stats`, to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `stats`, with `count` zero, from lanes with no samples; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean`, and the sum of any subset of them, within the
///   finite `f32` range.
/// - Each lane's `m2 + count * (mean - result.mean)^2`, and the sum of any subset
///   of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_stats_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_stats
/// @variant type=f32
/// @scratch 1a
public fn reduce_online_stats_f32(
    stats: OnlineStats_f32,
    ctx: WorkgroupContext,
) -> OnlineStats_f32 {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = stats.count != 0u;
    let lane_mean = select(0.0, stats.mean, has_samples);
    let lane_m2 = select(0.0, stats.m2, has_samples);
    let weight = f32(stats.count);

    // The combined mean is the count-weighted mean of the lane means. The divisor
    // is clamped so an all-empty workgroup gets a zero mean.
    let count = reduce_sum_u32(stats.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean = reduce_sum_f32(weight * lane_mean, ctx) / divisor;

    let correction = mean_correction_f32(lane_mean, weight, rough_mean, divisor, ctx);
    let mean = rough_mean + correction;
    let delta = select(0.0, (lane_mean - rough_mean) - correction, has_samples);

    // Each lane adds its own `m2` and the spread of its mean around the combined mean.
    let m2 = reduce_sum_f32(lane_m2 + weight * delta * delta, ctx);
    return OnlineStats_f32(count, mean, m2);
}

/// Returns one accumulator holding the samples of every lane's `stats`, to every lane,
/// faster but less accurately than `reduce_online_stats` for data far from zero.
/// Workgroup collective; compute stage only.
///
/// Unlike `reduce_online_stats`, doesn't correct the combined mean for rounding. This
/// saves one `reduce_sum` workgroup reduction, but accuracy drops
/// when the samples' spread is close to the rounding step of their mean, as with
/// data far from zero such as timestamps or large coordinates. Subtracting a known
/// rough center from the samples before pushing them avoids this.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `stats`, with `count` zero, from lanes with no samples; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean`, and the sum of any subset of them, within the
///   finite `f32` range.
/// - Each lane's `m2 + count * (mean - result.mean)^2`, and the sum of any subset
///   of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_stats_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_stats_fast
/// @variant type=f32
/// @scratch 1a
public fn reduce_online_stats_fast_f32(
    stats: OnlineStats_f32,
    ctx: WorkgroupContext,
) -> OnlineStats_f32 {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = stats.count != 0u;
    let lane_mean = select(0.0, stats.mean, has_samples);
    let lane_m2 = select(0.0, stats.m2, has_samples);
    let weight = f32(stats.count);

    // The combined mean is the count-weighted mean of the lane means. The divisor
    // is clamped so an all-empty workgroup gets a zero mean.
    let count = reduce_sum_u32(stats.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean = reduce_sum_f32(weight * lane_mean, ctx) / divisor;

    let mean = rough_mean;
    let delta = select(0.0, lane_mean - rough_mean, has_samples);

    // Each lane adds its own `m2` and the spread of its mean around the combined mean.
    let m2 = reduce_sum_f32(lane_m2 + weight * delta * delta, ctx);
    return OnlineStats_f32(count, mean, m2);
}

/// Returns one accumulator holding the pairs of every lane's `cov`, to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `cov`, with `count` zero, from lanes with no pairs; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean_x`, and the sum of any subset of them, within the
///   finite `f32` range. The same for `count * mean_y`.
/// - Each lane's `comoment + count * (mean_x - result.mean_x) * (mean_y - result.mean_y)`,
///   and the sum of any subset of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_covariance_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_covariance
/// @variant type=f32
/// @scratch 1a
public fn reduce_online_covariance_f32(
    cov: OnlineCovariance_f32,
    ctx: WorkgroupContext,
) -> OnlineCovariance_f32 {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = cov.count != 0u;
    let lane_mean_x = select(0.0, cov.mean_x, has_samples);
    let lane_mean_y = select(0.0, cov.mean_y, has_samples);
    let lane_comoment = select(0.0, cov.comoment, has_samples);
    let weight = f32(cov.count);

    // Both combined means are count-weighted means of the lane means. The divisor
    // is clamped so an all-empty workgroup gets zero means.
    let count = reduce_sum_u32(cov.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean_x = reduce_sum_f32(weight * lane_mean_x, ctx) / divisor;
    let rough_mean_y = reduce_sum_f32(weight * lane_mean_y, ctx) / divisor;

    let correction_x = mean_correction_f32(lane_mean_x, weight, rough_mean_x, divisor, ctx);
    let correction_y = mean_correction_f32(lane_mean_y, weight, rough_mean_y, divisor, ctx);
    let mean_x = rough_mean_x + correction_x;
    let mean_y = rough_mean_y + correction_y;
    let delta_x = select(0.0, (lane_mean_x - rough_mean_x) - correction_x, has_samples);
    let delta_y = select(0.0, (lane_mean_y - rough_mean_y) - correction_y, has_samples);

    // Each lane adds its own `comoment` and the co-spread of its means around the
    // combined means.
    let comoment = reduce_sum_f32(lane_comoment + weight * delta_x * delta_y, ctx);
    return OnlineCovariance_f32(count, mean_x, mean_y, comoment);
}

/// Returns one accumulator holding the pairs of every lane's `cov`, to every lane,
/// faster but less accurately than `reduce_online_covariance` for data far from zero.
/// Workgroup collective; compute stage only.
///
/// Unlike `reduce_online_covariance`, doesn't correct the combined means for rounding. This
/// saves two `reduce_sum` workgroup reductions, but accuracy drops
/// when the samples' spread is close to the rounding step of their means, as with
/// data far from zero such as timestamps or large coordinates. Subtracting a known
/// rough center from the samples before pushing them avoids this.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `cov`, with `count` zero, from lanes with no pairs; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean_x`, and the sum of any subset of them, within the
///   finite `f32` range. The same for `count * mean_y`.
/// - Each lane's `comoment + count * (mean_x - result.mean_x) * (mean_y - result.mean_y)`,
///   and the sum of any subset of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_covariance_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_covariance_fast
/// @variant type=f32
/// @scratch 1a
public fn reduce_online_covariance_fast_f32(
    cov: OnlineCovariance_f32,
    ctx: WorkgroupContext,
) -> OnlineCovariance_f32 {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = cov.count != 0u;
    let lane_mean_x = select(0.0, cov.mean_x, has_samples);
    let lane_mean_y = select(0.0, cov.mean_y, has_samples);
    let lane_comoment = select(0.0, cov.comoment, has_samples);
    let weight = f32(cov.count);

    // Both combined means are count-weighted means of the lane means. The divisor
    // is clamped so an all-empty workgroup gets zero means.
    let count = reduce_sum_u32(cov.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean_x = reduce_sum_f32(weight * lane_mean_x, ctx) / divisor;
    let rough_mean_y = reduce_sum_f32(weight * lane_mean_y, ctx) / divisor;

    let mean_x = rough_mean_x;
    let mean_y = rough_mean_y;
    let delta_x = select(0.0, lane_mean_x - rough_mean_x, has_samples);
    let delta_y = select(0.0, lane_mean_y - rough_mean_y, has_samples);

    // Each lane adds its own `comoment` and the co-spread of its means around the
    // combined means.
    let comoment = reduce_sum_f32(lane_comoment + weight * delta_x * delta_y, ctx);
    return OnlineCovariance_f32(count, mean_x, mean_y, comoment);
}

/// Returns one accumulator holding the samples of every lane's `moments`, to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `moments`, with `count` zero, from lanes with no samples; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Every sample, across all lanes, within `2^20` of the mean of all samples. This keeps
///   every intermediate sum finite for any `count`, as for `online_moments_merge`.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_moments_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte workgroup variables per entry point,
/// which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_moments
/// @variant type=f32
/// @scratch 1a
public fn reduce_online_moments_f32(
    moments: OnlineMoments_f32,
    ctx: WorkgroupContext,
) -> OnlineMoments_f32 {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = moments.count != 0u;
    let lane_mean = select(0.0, moments.mean, has_samples);
    let lane_m2 = select(0.0, moments.m2, has_samples);
    let lane_m3 = select(0.0, moments.m3, has_samples);
    let lane_m4 = select(0.0, moments.m4, has_samples);
    let weight = f32(moments.count);

    // The combined mean is the count-weighted mean of the lane means, corrected
    // for rounding: a mean off by its rounding step could overflow `d^4` below.
    // The divisor is clamped so an all-empty workgroup gets a zero mean.
    let count = reduce_sum_u32(moments.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean = reduce_sum_f32(weight * lane_mean, ctx) / divisor;
    let correction = mean_correction_f32(lane_mean, weight, rough_mean, divisor, ctx);
    let mean = rough_mean + correction;

    // Shift each lane's central sums from its own mean to the combined mean, by
    // `d = lane_mean - mean`, using the binomial expansion of `(x - lane_mean + d)^p`.
    // An empty lane adds zero, since all its sums, its weight and its `d` are zero.
    let d = select(0.0, (lane_mean - rough_mean) - correction, has_samples);
    let d2 = d * d;
    let m2 = reduce_sum_f32(lane_m2 + weight * d2, ctx);
    let m3 = reduce_sum_f32(lane_m3 + d * (3.0 * lane_m2 + weight * d2), ctx);
    let m4 = reduce_sum_f32(lane_m4 + d * (4.0 * lane_m3 + d * (6.0 * lane_m2 + weight * d2)), ctx);
    return OnlineMoments_f32(count, mean, m2, m3, m4);
}

// Returns the amount to add to `rough_mean`, the count-weighted mean of every
// lane's `lane_mean` after one rounded division by `divisor`, to bring it close to
// the exact weighted mean. The rounded mean can be off by a unit in its last place,
// which can exceed the samples' spread; the lanes' differences from it are small
// and nearly exact, so their weighted mean corrects it. Compute each lane's
// difference from the corrected mean as `(lane_mean - rough_mean) - correction`, in
// that order, to keep the precision the correction adds.
//
// All lanes must call. Empty lanes pass a zero `weight` and a finite `lane_mean`.
// The result is workgroup-uniform when `divisor` is. Uses `scratch_4a`.
fn mean_correction_vec2f(
    lane_mean: vec2f,
    weight: f32,
    rough_mean: vec2f,
    divisor: f32,
    ctx: WorkgroupContext,
) -> vec2f {
    return reduce_sum_vec2f(weight * (lane_mean - rough_mean), ctx) / divisor;
}

/// Returns one accumulator holding the samples of every lane's `stats`, to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `stats`, with `count` zero, from lanes with no samples; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean`, and the sum of any subset of them, within the
///   finite `f32` range.
/// - Each lane's `m2 + count * (mean - result.mean)^2`, and the sum of any subset
///   of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_stats_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte and one 16-byte workgroup variables per
/// entry point, which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_stats
/// @variant type=vec2f
/// @scratch 1a 4a
public fn reduce_online_stats_vec2f(
    stats: OnlineStats_vec2f,
    ctx: WorkgroupContext,
) -> OnlineStats_vec2f {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = stats.count != 0u;
    let lane_mean = select(vec2f(0.0), stats.mean, has_samples);
    let lane_m2 = select(vec2f(0.0), stats.m2, has_samples);
    let weight = f32(stats.count);

    // The combined mean is the count-weighted mean of the lane means. The divisor
    // is clamped so an all-empty workgroup gets a zero mean.
    let count = reduce_sum_u32(stats.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean = reduce_sum_vec2f(weight * lane_mean, ctx) / divisor;

    let correction = mean_correction_vec2f(lane_mean, weight, rough_mean, divisor, ctx);
    let mean = rough_mean + correction;
    let delta = select(vec2f(0.0), (lane_mean - rough_mean) - correction, has_samples);

    // Each lane adds its own `m2` and the spread of its mean around the combined mean.
    let m2 = reduce_sum_vec2f(lane_m2 + weight * delta * delta, ctx);
    return OnlineStats_vec2f(count, mean, m2);
}

/// Returns one accumulator holding the samples of every lane's `stats`, to every lane,
/// faster but less accurately than `reduce_online_stats` for data far from zero.
/// Workgroup collective; compute stage only.
///
/// Unlike `reduce_online_stats`, doesn't correct the combined mean for rounding. This
/// saves one `reduce_sum` workgroup reduction, but accuracy drops
/// when the samples' spread is close to the rounding step of their mean, as with
/// data far from zero such as timestamps or large coordinates. Subtracting a known
/// rough center from the samples before pushing them avoids this.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `stats`, with `count` zero, from lanes with no samples; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean`, and the sum of any subset of them, within the
///   finite `f32` range.
/// - Each lane's `m2 + count * (mean - result.mean)^2`, and the sum of any subset
///   of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_stats_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte and one 16-byte workgroup variables per
/// entry point, which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_stats_fast
/// @variant type=vec2f
/// @scratch 1a 4a
public fn reduce_online_stats_fast_vec2f(
    stats: OnlineStats_vec2f,
    ctx: WorkgroupContext,
) -> OnlineStats_vec2f {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = stats.count != 0u;
    let lane_mean = select(vec2f(0.0), stats.mean, has_samples);
    let lane_m2 = select(vec2f(0.0), stats.m2, has_samples);
    let weight = f32(stats.count);

    // The combined mean is the count-weighted mean of the lane means. The divisor
    // is clamped so an all-empty workgroup gets a zero mean.
    let count = reduce_sum_u32(stats.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean = reduce_sum_vec2f(weight * lane_mean, ctx) / divisor;

    let mean = rough_mean;
    let delta = select(vec2f(0.0), lane_mean - rough_mean, has_samples);

    // Each lane adds its own `m2` and the spread of its mean around the combined mean.
    let m2 = reduce_sum_vec2f(lane_m2 + weight * delta * delta, ctx);
    return OnlineStats_vec2f(count, mean, m2);
}

/// Returns one accumulator holding the pairs of every lane's `cov`, to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `cov`, with `count` zero, from lanes with no pairs; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean_x`, and the sum of any subset of them, within the
///   finite `f32` range. The same for `count * mean_y`.
/// - Each lane's `comoment + count * (mean_x - result.mean_x) * (mean_y - result.mean_y)`,
///   and the sum of any subset of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_covariance_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte and one 16-byte workgroup variables per
/// entry point, which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_covariance
/// @variant type=vec2f
/// @scratch 1a 4a
public fn reduce_online_covariance_vec2f(
    cov: OnlineCovariance_vec2f,
    ctx: WorkgroupContext,
) -> OnlineCovariance_vec2f {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = cov.count != 0u;
    let lane_mean_x = select(vec2f(0.0), cov.mean_x, has_samples);
    let lane_mean_y = select(vec2f(0.0), cov.mean_y, has_samples);
    let lane_comoment = select(vec2f(0.0), cov.comoment, has_samples);
    let weight = f32(cov.count);

    // Both combined means are count-weighted means of the lane means. The divisor
    // is clamped so an all-empty workgroup gets zero means.
    let count = reduce_sum_u32(cov.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean_x = reduce_sum_vec2f(weight * lane_mean_x, ctx) / divisor;
    let rough_mean_y = reduce_sum_vec2f(weight * lane_mean_y, ctx) / divisor;

    let correction_x = mean_correction_vec2f(lane_mean_x, weight, rough_mean_x, divisor, ctx);
    let correction_y = mean_correction_vec2f(lane_mean_y, weight, rough_mean_y, divisor, ctx);
    let mean_x = rough_mean_x + correction_x;
    let mean_y = rough_mean_y + correction_y;
    let delta_x = select(vec2f(0.0), (lane_mean_x - rough_mean_x) - correction_x, has_samples);
    let delta_y = select(vec2f(0.0), (lane_mean_y - rough_mean_y) - correction_y, has_samples);

    // Each lane adds its own `comoment` and the co-spread of its means around the
    // combined means.
    let comoment = reduce_sum_vec2f(lane_comoment + weight * delta_x * delta_y, ctx);
    return OnlineCovariance_vec2f(count, mean_x, mean_y, comoment);
}

/// Returns one accumulator holding the pairs of every lane's `cov`, to every lane,
/// faster but less accurately than `reduce_online_covariance` for data far from zero.
/// Workgroup collective; compute stage only.
///
/// Unlike `reduce_online_covariance`, doesn't correct the combined means for rounding. This
/// saves two `reduce_sum` workgroup reductions, but accuracy drops
/// when the samples' spread is close to the rounding step of their means, as with
/// data far from zero such as timestamps or large coordinates. Subtracting a known
/// rough center from the samples before pushing them avoids this.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `cov`, with `count` zero, from lanes with no pairs; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean_x`, and the sum of any subset of them, within the
///   finite `f32` range. The same for `count * mean_y`.
/// - Each lane's `comoment + count * (mean_x - result.mean_x) * (mean_y - result.mean_y)`,
///   and the sum of any subset of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_covariance_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte and one 16-byte workgroup variables per
/// entry point, which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_covariance_fast
/// @variant type=vec2f
/// @scratch 1a 4a
public fn reduce_online_covariance_fast_vec2f(
    cov: OnlineCovariance_vec2f,
    ctx: WorkgroupContext,
) -> OnlineCovariance_vec2f {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = cov.count != 0u;
    let lane_mean_x = select(vec2f(0.0), cov.mean_x, has_samples);
    let lane_mean_y = select(vec2f(0.0), cov.mean_y, has_samples);
    let lane_comoment = select(vec2f(0.0), cov.comoment, has_samples);
    let weight = f32(cov.count);

    // Both combined means are count-weighted means of the lane means. The divisor
    // is clamped so an all-empty workgroup gets zero means.
    let count = reduce_sum_u32(cov.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean_x = reduce_sum_vec2f(weight * lane_mean_x, ctx) / divisor;
    let rough_mean_y = reduce_sum_vec2f(weight * lane_mean_y, ctx) / divisor;

    let mean_x = rough_mean_x;
    let mean_y = rough_mean_y;
    let delta_x = select(vec2f(0.0), lane_mean_x - rough_mean_x, has_samples);
    let delta_y = select(vec2f(0.0), lane_mean_y - rough_mean_y, has_samples);

    // Each lane adds its own `comoment` and the co-spread of its means around the
    // combined means.
    let comoment = reduce_sum_vec2f(lane_comoment + weight * delta_x * delta_y, ctx);
    return OnlineCovariance_vec2f(count, mean_x, mean_y, comoment);
}

/// Returns one accumulator holding the samples of every lane's `moments`, to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `moments`, with `count` zero, from lanes with no samples; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Every sample, across all lanes, within `2^20` of the mean of all samples. This keeps
///   every intermediate sum finite for any `count`, as for `online_moments_merge`.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_moments_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte and one 16-byte workgroup variables per
/// entry point, which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_moments
/// @variant type=vec2f
/// @scratch 1a 4a
public fn reduce_online_moments_vec2f(
    moments: OnlineMoments_vec2f,
    ctx: WorkgroupContext,
) -> OnlineMoments_vec2f {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = moments.count != 0u;
    let lane_mean = select(vec2f(0.0), moments.mean, has_samples);
    let lane_m2 = select(vec2f(0.0), moments.m2, has_samples);
    let lane_m3 = select(vec2f(0.0), moments.m3, has_samples);
    let lane_m4 = select(vec2f(0.0), moments.m4, has_samples);
    let weight = f32(moments.count);

    // The combined mean is the count-weighted mean of the lane means, corrected
    // for rounding: a mean off by its rounding step could overflow `d^4` below.
    // The divisor is clamped so an all-empty workgroup gets a zero mean.
    let count = reduce_sum_u32(moments.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean = reduce_sum_vec2f(weight * lane_mean, ctx) / divisor;
    let correction = mean_correction_vec2f(lane_mean, weight, rough_mean, divisor, ctx);
    let mean = rough_mean + correction;

    // Shift each lane's central sums from its own mean to the combined mean, by
    // `d = lane_mean - mean`, using the binomial expansion of `(x - lane_mean + d)^p`.
    // An empty lane adds zero, since all its sums, its weight and its `d` are zero.
    let d = select(vec2f(0.0), (lane_mean - rough_mean) - correction, has_samples);
    let d2 = d * d;
    let m2 = reduce_sum_vec2f(lane_m2 + weight * d2, ctx);
    let m3 = reduce_sum_vec2f(lane_m3 + d * (3.0 * lane_m2 + weight * d2), ctx);
    let m4 = reduce_sum_vec2f(
            lane_m4 + d * (4.0 * lane_m3 + d * (6.0 * lane_m2 + weight * d2)),
            ctx,
        );
    return OnlineMoments_vec2f(count, mean, m2, m3, m4);
}

// Returns the amount to add to `rough_mean`, the count-weighted mean of every
// lane's `lane_mean` after one rounded division by `divisor`, to bring it close to
// the exact weighted mean. The rounded mean can be off by a unit in its last place,
// which can exceed the samples' spread; the lanes' differences from it are small
// and nearly exact, so their weighted mean corrects it. Compute each lane's
// difference from the corrected mean as `(lane_mean - rough_mean) - correction`, in
// that order, to keep the precision the correction adds.
//
// All lanes must call. Empty lanes pass a zero `weight` and a finite `lane_mean`.
// The result is workgroup-uniform when `divisor` is. Uses `scratch_4a`.
fn mean_correction_vec3f(
    lane_mean: vec3f,
    weight: f32,
    rough_mean: vec3f,
    divisor: f32,
    ctx: WorkgroupContext,
) -> vec3f {
    return reduce_sum_vec3f(weight * (lane_mean - rough_mean), ctx) / divisor;
}

/// Returns one accumulator holding the samples of every lane's `stats`, to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `stats`, with `count` zero, from lanes with no samples; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean`, and the sum of any subset of them, within the
///   finite `f32` range.
/// - Each lane's `m2 + count * (mean - result.mean)^2`, and the sum of any subset
///   of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_stats_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte and one 16-byte workgroup variables per
/// entry point, which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_stats
/// @variant type=vec3f
/// @scratch 1a 4a
public fn reduce_online_stats_vec3f(
    stats: OnlineStats_vec3f,
    ctx: WorkgroupContext,
) -> OnlineStats_vec3f {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = stats.count != 0u;
    let lane_mean = select(vec3f(0.0), stats.mean, has_samples);
    let lane_m2 = select(vec3f(0.0), stats.m2, has_samples);
    let weight = f32(stats.count);

    // The combined mean is the count-weighted mean of the lane means. The divisor
    // is clamped so an all-empty workgroup gets a zero mean.
    let count = reduce_sum_u32(stats.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean = reduce_sum_vec3f(weight * lane_mean, ctx) / divisor;

    let correction = mean_correction_vec3f(lane_mean, weight, rough_mean, divisor, ctx);
    let mean = rough_mean + correction;
    let delta = select(vec3f(0.0), (lane_mean - rough_mean) - correction, has_samples);

    // Each lane adds its own `m2` and the spread of its mean around the combined mean.
    let m2 = reduce_sum_vec3f(lane_m2 + weight * delta * delta, ctx);
    return OnlineStats_vec3f(count, mean, m2);
}

/// Returns one accumulator holding the samples of every lane's `stats`, to every lane,
/// faster but less accurately than `reduce_online_stats` for data far from zero.
/// Workgroup collective; compute stage only.
///
/// Unlike `reduce_online_stats`, doesn't correct the combined mean for rounding. This
/// saves one `reduce_sum` workgroup reduction, but accuracy drops
/// when the samples' spread is close to the rounding step of their mean, as with
/// data far from zero such as timestamps or large coordinates. Subtracting a known
/// rough center from the samples before pushing them avoids this.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `stats`, with `count` zero, from lanes with no samples; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean`, and the sum of any subset of them, within the
///   finite `f32` range.
/// - Each lane's `m2 + count * (mean - result.mean)^2`, and the sum of any subset
///   of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_stats_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte and one 16-byte workgroup variables per
/// entry point, which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_stats_fast
/// @variant type=vec3f
/// @scratch 1a 4a
public fn reduce_online_stats_fast_vec3f(
    stats: OnlineStats_vec3f,
    ctx: WorkgroupContext,
) -> OnlineStats_vec3f {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = stats.count != 0u;
    let lane_mean = select(vec3f(0.0), stats.mean, has_samples);
    let lane_m2 = select(vec3f(0.0), stats.m2, has_samples);
    let weight = f32(stats.count);

    // The combined mean is the count-weighted mean of the lane means. The divisor
    // is clamped so an all-empty workgroup gets a zero mean.
    let count = reduce_sum_u32(stats.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean = reduce_sum_vec3f(weight * lane_mean, ctx) / divisor;

    let mean = rough_mean;
    let delta = select(vec3f(0.0), lane_mean - rough_mean, has_samples);

    // Each lane adds its own `m2` and the spread of its mean around the combined mean.
    let m2 = reduce_sum_vec3f(lane_m2 + weight * delta * delta, ctx);
    return OnlineStats_vec3f(count, mean, m2);
}

/// Returns one accumulator holding the pairs of every lane's `cov`, to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `cov`, with `count` zero, from lanes with no pairs; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean_x`, and the sum of any subset of them, within the
///   finite `f32` range. The same for `count * mean_y`.
/// - Each lane's `comoment + count * (mean_x - result.mean_x) * (mean_y - result.mean_y)`,
///   and the sum of any subset of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_covariance_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte and one 16-byte workgroup variables per
/// entry point, which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_covariance
/// @variant type=vec3f
/// @scratch 1a 4a
public fn reduce_online_covariance_vec3f(
    cov: OnlineCovariance_vec3f,
    ctx: WorkgroupContext,
) -> OnlineCovariance_vec3f {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = cov.count != 0u;
    let lane_mean_x = select(vec3f(0.0), cov.mean_x, has_samples);
    let lane_mean_y = select(vec3f(0.0), cov.mean_y, has_samples);
    let lane_comoment = select(vec3f(0.0), cov.comoment, has_samples);
    let weight = f32(cov.count);

    // Both combined means are count-weighted means of the lane means. The divisor
    // is clamped so an all-empty workgroup gets zero means.
    let count = reduce_sum_u32(cov.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean_x = reduce_sum_vec3f(weight * lane_mean_x, ctx) / divisor;
    let rough_mean_y = reduce_sum_vec3f(weight * lane_mean_y, ctx) / divisor;

    let correction_x = mean_correction_vec3f(lane_mean_x, weight, rough_mean_x, divisor, ctx);
    let correction_y = mean_correction_vec3f(lane_mean_y, weight, rough_mean_y, divisor, ctx);
    let mean_x = rough_mean_x + correction_x;
    let mean_y = rough_mean_y + correction_y;
    let delta_x = select(vec3f(0.0), (lane_mean_x - rough_mean_x) - correction_x, has_samples);
    let delta_y = select(vec3f(0.0), (lane_mean_y - rough_mean_y) - correction_y, has_samples);

    // Each lane adds its own `comoment` and the co-spread of its means around the
    // combined means.
    let comoment = reduce_sum_vec3f(lane_comoment + weight * delta_x * delta_y, ctx);
    return OnlineCovariance_vec3f(count, mean_x, mean_y, comoment);
}

/// Returns one accumulator holding the pairs of every lane's `cov`, to every lane,
/// faster but less accurately than `reduce_online_covariance` for data far from zero.
/// Workgroup collective; compute stage only.
///
/// Unlike `reduce_online_covariance`, doesn't correct the combined means for rounding. This
/// saves two `reduce_sum` workgroup reductions, but accuracy drops
/// when the samples' spread is close to the rounding step of their means, as with
/// data far from zero such as timestamps or large coordinates. Subtracting a known
/// rough center from the samples before pushing them avoids this.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `cov`, with `count` zero, from lanes with no pairs; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean_x`, and the sum of any subset of them, within the
///   finite `f32` range. The same for `count * mean_y`.
/// - Each lane's `comoment + count * (mean_x - result.mean_x) * (mean_y - result.mean_y)`,
///   and the sum of any subset of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_covariance_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte and one 16-byte workgroup variables per
/// entry point, which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_covariance_fast
/// @variant type=vec3f
/// @scratch 1a 4a
public fn reduce_online_covariance_fast_vec3f(
    cov: OnlineCovariance_vec3f,
    ctx: WorkgroupContext,
) -> OnlineCovariance_vec3f {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = cov.count != 0u;
    let lane_mean_x = select(vec3f(0.0), cov.mean_x, has_samples);
    let lane_mean_y = select(vec3f(0.0), cov.mean_y, has_samples);
    let lane_comoment = select(vec3f(0.0), cov.comoment, has_samples);
    let weight = f32(cov.count);

    // Both combined means are count-weighted means of the lane means. The divisor
    // is clamped so an all-empty workgroup gets zero means.
    let count = reduce_sum_u32(cov.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean_x = reduce_sum_vec3f(weight * lane_mean_x, ctx) / divisor;
    let rough_mean_y = reduce_sum_vec3f(weight * lane_mean_y, ctx) / divisor;

    let mean_x = rough_mean_x;
    let mean_y = rough_mean_y;
    let delta_x = select(vec3f(0.0), lane_mean_x - rough_mean_x, has_samples);
    let delta_y = select(vec3f(0.0), lane_mean_y - rough_mean_y, has_samples);

    // Each lane adds its own `comoment` and the co-spread of its means around the
    // combined means.
    let comoment = reduce_sum_vec3f(lane_comoment + weight * delta_x * delta_y, ctx);
    return OnlineCovariance_vec3f(count, mean_x, mean_y, comoment);
}

/// Returns one accumulator holding the samples of every lane's `moments`, to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `moments`, with `count` zero, from lanes with no samples; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Every sample, across all lanes, within `2^20` of the mean of all samples. This keeps
///   every intermediate sum finite for any `count`, as for `online_moments_merge`.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_moments_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte and one 16-byte workgroup variables per
/// entry point, which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_moments
/// @variant type=vec3f
/// @scratch 1a 4a
public fn reduce_online_moments_vec3f(
    moments: OnlineMoments_vec3f,
    ctx: WorkgroupContext,
) -> OnlineMoments_vec3f {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = moments.count != 0u;
    let lane_mean = select(vec3f(0.0), moments.mean, has_samples);
    let lane_m2 = select(vec3f(0.0), moments.m2, has_samples);
    let lane_m3 = select(vec3f(0.0), moments.m3, has_samples);
    let lane_m4 = select(vec3f(0.0), moments.m4, has_samples);
    let weight = f32(moments.count);

    // The combined mean is the count-weighted mean of the lane means, corrected
    // for rounding: a mean off by its rounding step could overflow `d^4` below.
    // The divisor is clamped so an all-empty workgroup gets a zero mean.
    let count = reduce_sum_u32(moments.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean = reduce_sum_vec3f(weight * lane_mean, ctx) / divisor;
    let correction = mean_correction_vec3f(lane_mean, weight, rough_mean, divisor, ctx);
    let mean = rough_mean + correction;

    // Shift each lane's central sums from its own mean to the combined mean, by
    // `d = lane_mean - mean`, using the binomial expansion of `(x - lane_mean + d)^p`.
    // An empty lane adds zero, since all its sums, its weight and its `d` are zero.
    let d = select(vec3f(0.0), (lane_mean - rough_mean) - correction, has_samples);
    let d2 = d * d;
    let m2 = reduce_sum_vec3f(lane_m2 + weight * d2, ctx);
    let m3 = reduce_sum_vec3f(lane_m3 + d * (3.0 * lane_m2 + weight * d2), ctx);
    let m4 = reduce_sum_vec3f(
            lane_m4 + d * (4.0 * lane_m3 + d * (6.0 * lane_m2 + weight * d2)),
            ctx,
        );
    return OnlineMoments_vec3f(count, mean, m2, m3, m4);
}

// Returns the amount to add to `rough_mean`, the count-weighted mean of every
// lane's `lane_mean` after one rounded division by `divisor`, to bring it close to
// the exact weighted mean. The rounded mean can be off by a unit in its last place,
// which can exceed the samples' spread; the lanes' differences from it are small
// and nearly exact, so their weighted mean corrects it. Compute each lane's
// difference from the corrected mean as `(lane_mean - rough_mean) - correction`, in
// that order, to keep the precision the correction adds.
//
// All lanes must call. Empty lanes pass a zero `weight` and a finite `lane_mean`.
// The result is workgroup-uniform when `divisor` is. Uses `scratch_4a`.
fn mean_correction_vec4f(
    lane_mean: vec4f,
    weight: f32,
    rough_mean: vec4f,
    divisor: f32,
    ctx: WorkgroupContext,
) -> vec4f {
    return reduce_sum_vec4f(weight * (lane_mean - rough_mean), ctx) / divisor;
}

/// Returns one accumulator holding the samples of every lane's `stats`, to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `stats`, with `count` zero, from lanes with no samples; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean`, and the sum of any subset of them, within the
///   finite `f32` range.
/// - Each lane's `m2 + count * (mean - result.mean)^2`, and the sum of any subset
///   of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_stats_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte and one 16-byte workgroup variables per
/// entry point, which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_stats
/// @variant type=vec4f
/// @scratch 1a 4a
public fn reduce_online_stats_vec4f(
    stats: OnlineStats_vec4f,
    ctx: WorkgroupContext,
) -> OnlineStats_vec4f {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = stats.count != 0u;
    let lane_mean = select(vec4f(0.0), stats.mean, has_samples);
    let lane_m2 = select(vec4f(0.0), stats.m2, has_samples);
    let weight = f32(stats.count);

    // The combined mean is the count-weighted mean of the lane means. The divisor
    // is clamped so an all-empty workgroup gets a zero mean.
    let count = reduce_sum_u32(stats.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean = reduce_sum_vec4f(weight * lane_mean, ctx) / divisor;

    let correction = mean_correction_vec4f(lane_mean, weight, rough_mean, divisor, ctx);
    let mean = rough_mean + correction;
    let delta = select(vec4f(0.0), (lane_mean - rough_mean) - correction, has_samples);

    // Each lane adds its own `m2` and the spread of its mean around the combined mean.
    let m2 = reduce_sum_vec4f(lane_m2 + weight * delta * delta, ctx);
    return OnlineStats_vec4f(count, mean, m2);
}

/// Returns one accumulator holding the samples of every lane's `stats`, to every lane,
/// faster but less accurately than `reduce_online_stats` for data far from zero.
/// Workgroup collective; compute stage only.
///
/// Unlike `reduce_online_stats`, doesn't correct the combined mean for rounding. This
/// saves one `reduce_sum` workgroup reduction, but accuracy drops
/// when the samples' spread is close to the rounding step of their mean, as with
/// data far from zero such as timestamps or large coordinates. Subtracting a known
/// rough center from the samples before pushing them avoids this.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `stats`, with `count` zero, from lanes with no samples; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean`, and the sum of any subset of them, within the
///   finite `f32` range.
/// - Each lane's `m2 + count * (mean - result.mean)^2`, and the sum of any subset
///   of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_stats_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte and one 16-byte workgroup variables per
/// entry point, which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_stats_fast
/// @variant type=vec4f
/// @scratch 1a 4a
public fn reduce_online_stats_fast_vec4f(
    stats: OnlineStats_vec4f,
    ctx: WorkgroupContext,
) -> OnlineStats_vec4f {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = stats.count != 0u;
    let lane_mean = select(vec4f(0.0), stats.mean, has_samples);
    let lane_m2 = select(vec4f(0.0), stats.m2, has_samples);
    let weight = f32(stats.count);

    // The combined mean is the count-weighted mean of the lane means. The divisor
    // is clamped so an all-empty workgroup gets a zero mean.
    let count = reduce_sum_u32(stats.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean = reduce_sum_vec4f(weight * lane_mean, ctx) / divisor;

    let mean = rough_mean;
    let delta = select(vec4f(0.0), lane_mean - rough_mean, has_samples);

    // Each lane adds its own `m2` and the spread of its mean around the combined mean.
    let m2 = reduce_sum_vec4f(lane_m2 + weight * delta * delta, ctx);
    return OnlineStats_vec4f(count, mean, m2);
}

/// Returns one accumulator holding the pairs of every lane's `cov`, to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `cov`, with `count` zero, from lanes with no pairs; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean_x`, and the sum of any subset of them, within the
///   finite `f32` range. The same for `count * mean_y`.
/// - Each lane's `comoment + count * (mean_x - result.mean_x) * (mean_y - result.mean_y)`,
///   and the sum of any subset of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_covariance_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte and one 16-byte workgroup variables per
/// entry point, which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_covariance
/// @variant type=vec4f
/// @scratch 1a 4a
public fn reduce_online_covariance_vec4f(
    cov: OnlineCovariance_vec4f,
    ctx: WorkgroupContext,
) -> OnlineCovariance_vec4f {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = cov.count != 0u;
    let lane_mean_x = select(vec4f(0.0), cov.mean_x, has_samples);
    let lane_mean_y = select(vec4f(0.0), cov.mean_y, has_samples);
    let lane_comoment = select(vec4f(0.0), cov.comoment, has_samples);
    let weight = f32(cov.count);

    // Both combined means are count-weighted means of the lane means. The divisor
    // is clamped so an all-empty workgroup gets zero means.
    let count = reduce_sum_u32(cov.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean_x = reduce_sum_vec4f(weight * lane_mean_x, ctx) / divisor;
    let rough_mean_y = reduce_sum_vec4f(weight * lane_mean_y, ctx) / divisor;

    let correction_x = mean_correction_vec4f(lane_mean_x, weight, rough_mean_x, divisor, ctx);
    let correction_y = mean_correction_vec4f(lane_mean_y, weight, rough_mean_y, divisor, ctx);
    let mean_x = rough_mean_x + correction_x;
    let mean_y = rough_mean_y + correction_y;
    let delta_x = select(vec4f(0.0), (lane_mean_x - rough_mean_x) - correction_x, has_samples);
    let delta_y = select(vec4f(0.0), (lane_mean_y - rough_mean_y) - correction_y, has_samples);

    // Each lane adds its own `comoment` and the co-spread of its means around the
    // combined means.
    let comoment = reduce_sum_vec4f(lane_comoment + weight * delta_x * delta_y, ctx);
    return OnlineCovariance_vec4f(count, mean_x, mean_y, comoment);
}

/// Returns one accumulator holding the pairs of every lane's `cov`, to every lane,
/// faster but less accurately than `reduce_online_covariance` for data far from zero.
/// Workgroup collective; compute stage only.
///
/// Unlike `reduce_online_covariance`, doesn't correct the combined means for rounding. This
/// saves two `reduce_sum` workgroup reductions, but accuracy drops
/// when the samples' spread is close to the rounding step of their means, as with
/// data far from zero such as timestamps or large coordinates. Subtracting a known
/// rough center from the samples before pushing them avoids this.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `cov`, with `count` zero, from lanes with no pairs; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Each lane's `count * mean_x`, and the sum of any subset of them, within the
///   finite `f32` range. The same for `count * mean_y`.
/// - Each lane's `comoment + count * (mean_x - result.mean_x) * (mean_y - result.mean_y)`,
///   and the sum of any subset of them, within the finite `f32` range.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_covariance_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte and one 16-byte workgroup variables per
/// entry point, which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_covariance_fast
/// @variant type=vec4f
/// @scratch 1a 4a
public fn reduce_online_covariance_fast_vec4f(
    cov: OnlineCovariance_vec4f,
    ctx: WorkgroupContext,
) -> OnlineCovariance_vec4f {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = cov.count != 0u;
    let lane_mean_x = select(vec4f(0.0), cov.mean_x, has_samples);
    let lane_mean_y = select(vec4f(0.0), cov.mean_y, has_samples);
    let lane_comoment = select(vec4f(0.0), cov.comoment, has_samples);
    let weight = f32(cov.count);

    // Both combined means are count-weighted means of the lane means. The divisor
    // is clamped so an all-empty workgroup gets zero means.
    let count = reduce_sum_u32(cov.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean_x = reduce_sum_vec4f(weight * lane_mean_x, ctx) / divisor;
    let rough_mean_y = reduce_sum_vec4f(weight * lane_mean_y, ctx) / divisor;

    let mean_x = rough_mean_x;
    let mean_y = rough_mean_y;
    let delta_x = select(vec4f(0.0), lane_mean_x - rough_mean_x, has_samples);
    let delta_y = select(vec4f(0.0), lane_mean_y - rough_mean_y, has_samples);

    // Each lane adds its own `comoment` and the co-spread of its means around the
    // combined means.
    let comoment = reduce_sum_vec4f(lane_comoment + weight * delta_x * delta_y, ctx);
    return OnlineCovariance_vec4f(count, mean_x, mean_y, comoment);
}

/// Returns one accumulator holding the samples of every lane's `moments`, to every lane.
/// Workgroup collective; compute stage only.
///
/// The caller must:
///
/// - set `WORKGROUP_SIZE` to the entry point's total invocations (any positive
///   size, including one and sizes that are not powers of two);
/// - call from every lane, in workgroup-uniform control flow and in the same order;
/// - pass the entry point's `WorkgroupContext` unchanged as `ctx`;
/// - pass an empty `moments`, with `count` zero, from lanes with no samples; they
///   must still call. The other fields of an empty accumulator are ignored.
///
/// Requires:
///
/// - Every sample, across all lanes, within `2^20` of the mean of all samples. This keeps
///   every intermediate sum finite for any `count`, as for `online_moments_merge`.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Matches merging every lane's accumulator with `online_moments_merge`, up to rounding.
/// Workgroup size, subgroup layout, lane order and the `subgroups` feature change
/// only the rounding. When every lane's `count` is zero, returns an empty
/// accumulator with every field zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Every field of the result is workgroup-uniform, so it can control a branch or
/// loop that calls more collectives.
///
/// With `subgroups`, also uses two 4-byte and one 16-byte workgroup variables per
/// entry point, which count as 16 bytes each toward the device's workgroup storage limit.
/// They are the variables of `nibe::collectives::reduce`, shared by every type, so an
/// entry point that also calls those reductions pays for them once.
///
/// @family reduce_online_moments
/// @variant type=vec4f
/// @scratch 1a 4a
public fn reduce_online_moments_vec4f(
    moments: OnlineMoments_vec4f,
    ctx: WorkgroupContext,
) -> OnlineMoments_vec4f {
    // Zero the fields of an empty accumulator so its contents can't reach the sums.
    let has_samples = moments.count != 0u;
    let lane_mean = select(vec4f(0.0), moments.mean, has_samples);
    let lane_m2 = select(vec4f(0.0), moments.m2, has_samples);
    let lane_m3 = select(vec4f(0.0), moments.m3, has_samples);
    let lane_m4 = select(vec4f(0.0), moments.m4, has_samples);
    let weight = f32(moments.count);

    // The combined mean is the count-weighted mean of the lane means, corrected
    // for rounding: a mean off by its rounding step could overflow `d^4` below.
    // The divisor is clamped so an all-empty workgroup gets a zero mean.
    let count = reduce_sum_u32(moments.count, ctx);
    let divisor = f32(max(count, 1u));
    let rough_mean = reduce_sum_vec4f(weight * lane_mean, ctx) / divisor;
    let correction = mean_correction_vec4f(lane_mean, weight, rough_mean, divisor, ctx);
    let mean = rough_mean + correction;

    // Shift each lane's central sums from its own mean to the combined mean, by
    // `d = lane_mean - mean`, using the binomial expansion of `(x - lane_mean + d)^p`.
    // An empty lane adds zero, since all its sums, its weight and its `d` are zero.
    let d = select(vec4f(0.0), (lane_mean - rough_mean) - correction, has_samples);
    let d2 = d * d;
    let m2 = reduce_sum_vec4f(lane_m2 + weight * d2, ctx);
    let m3 = reduce_sum_vec4f(lane_m3 + d * (3.0 * lane_m2 + weight * d2), ctx);
    let m4 = reduce_sum_vec4f(
            lane_m4 + d * (4.0 * lane_m3 + d * (6.0 * lane_m2 + weight * d2)),
            ctx,
        );
    return OnlineMoments_vec4f(count, mean, m2, m3, m4);
}
