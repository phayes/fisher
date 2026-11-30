// Generated from src/shaders/stats/online.wesl.j2. Do not edit.
//! Summarize samples as they arrive, without storing the full dataset.
//!
//! The mean is the average value, variance measures how far values spread
//! around that average, and covariance measures how two values vary together.
//! These accumulators keep the information needed to calculate those statistics.
//! Add samples with the push functions, or summarize separate parts of a dataset
//! and combine them with the merge functions. Different orders of pushing and
//! merging can produce different rounded results.
//!
//! `OnlineStats_f32`, `OnlineStats_vec2f`, `OnlineStats_vec3f` and
//! `OnlineStats_vec4f` summarize a stream of samples in three fields:
//!
//! - `count` is the number of samples, stored as a `u32`.
//! - `mean` is their average. It starts at zero and has no statistical meaning
//!   while `count` is zero.
//! - `m2` is the sum of squared differences from the mean, up to rounding.
//!   Use the variance functions to divide this sum by the appropriate count.
//!   They also return zero for fewer than two samples.
//!
//! `OnlineCovariance_f32`, `OnlineCovariance_vec2f`, `OnlineCovariance_vec3f`
//! and `OnlineCovariance_vec4f` summarize pairs of samples, `x` and `y`.
//! They store the number of pairs in `count`, their averages in `mean_x` and
//! `mean_y`, and the sum of `(x - mean_x) * (y - mean_y)` in `comoment`,
//! up to rounding. Use the covariance functions to divide this sum by the
//! appropriate count.
//!
//! Start with an initialization function, which returns a struct with all
//! fields zero. Fields can be read directly, and callers can also construct
//! accumulators from their own summaries. A zero `count` marks an empty
//! accumulator; operations ignore its other fields. Vector variants summarize
//! each component separately, with one shared `count`. Each push adds one
//! sample or pair to every component.
//!
//! This example summarizes two halves of a dataset, merges them, and returns
//! the mean and population variance of all four samples:
//!
//! ```wesl
//! import fisher::stats::online::{
//!     online_stats_init_f32,
//!     online_stats_push_f32,
//!     online_stats_merge_f32,
//!     online_stats_population_variance_f32,
//! };
//!
//! fn summarize() -> vec2f {
//!     var first = online_stats_init_f32();
//!     first = online_stats_push_f32(first, 1.0);
//!     first = online_stats_push_f32(first, 3.0);
//!
//!     var second = online_stats_init_f32();
//!     second = online_stats_push_f32(second, 5.0);
//!     second = online_stats_push_f32(second, 7.0);
//!
//!     // Mean 4 and population variance 5, up to rounding.
//!     let total = online_stats_merge_f32(first, second);
//!     return vec2f(total.mean, online_stats_population_variance_f32(total));
//! }
//! ```
//!
//! Updates use Welford's method; merges use the combination method of Chan,
//! Golub and LeVeque. Both calculate statistics from differences between values.
//! When the mean is large compared with the spread, rounding the mean to `f32`
//! can lose those small differences and reduce accuracy. A large common offset
//! can therefore affect the result even though it does not change the true
//! variance or covariance. No error bound is promised.

/// A summary of `f32` samples for calculating their mean and variance.
/// The module introduction explains `count`, `mean` and `m2`.
public struct OnlineStats_f32 {
    count: u32,
    mean: f32,
    m2: f32,
}

/// Starts a new summary with `count`, `mean` and `m2` set to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// @family online_stats_init
/// @variant type=f32
@must_use public fn online_stats_init_f32() -> OnlineStats_f32 {
    return OnlineStats_f32(0u, 0.0, 0.0);
}

/// Adds `value` to the summary in `stats` and returns the updated summary.
///
/// For an empty accumulator, sets `count` to one, copies `value` into `mean`,
/// and sets `m2` to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_push
/// @variant type=f32
@must_use public fn online_stats_push_f32(stats: OnlineStats_f32, value: f32) -> OnlineStats_f32 {
    // Start with the sample itself as the mean and zero spread.
    if stats.count == 0u {
        return OnlineStats_f32(1u, value, 0.0);
    }

    // Update the mean, then update `m2` using the differences from both
    // the old and new means.
    let count = stats.count + 1u;
    let delta = value - stats.mean;
    let mean = stats.mean + delta / f32(count);
    let m2 = stats.m2 + delta * (value - mean);
    return OnlineStats_f32(count, mean, m2);
}

/// Combines the summaries `a` and `b` into one summary of all their samples.
///
/// Use this to combine summaries of separate parts of a dataset. The result
/// describes the same data as pushing all samples into one accumulator, but
/// rounding depends on the order of operations. If either summary is empty,
/// returns the other unchanged.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_merge
/// @variant type=f32
@must_use
public fn online_stats_merge_f32(a: OnlineStats_f32, b: OnlineStats_f32) -> OnlineStats_f32 {
    // Ignore the other fields of an empty summary.
    if a.count == 0u {
        return b;
    }
    if b.count == 0u {
        return a;
    }

    // Weight the mean by each summary's count. Include the difference
    // between the two means when combining their squared differences.
    let count = a.count + b.count;
    let weight_b = f32(b.count) / f32(count);
    let delta = b.mean - a.mean;
    let mean = a.mean + delta * weight_b;
    let m2 = a.m2 + b.m2 + delta * delta * (f32(a.count) * weight_b);
    return OnlineStats_f32(count, mean, m2);
}

/// Returns `stats.m2 / stats.count`, the average squared distance from the mean.
/// Use this population variance to describe the samples themselves.
///
/// Returns exactly zero for fewer than two samples.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_population_variance
/// @variant type=f32
@must_use public fn online_stats_population_variance_f32(stats: OnlineStats_f32) -> f32 {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let variance = stats.m2 / f32(max(stats.count, 1u));
    return select(variance, 0.0, stats.count < 2u);
}

/// Returns `stats.m2 / (stats.count - 1)`. Use this sample variance to estimate
/// the variance of a larger population from independent samples drawn from it.
/// Dividing by one less than the count corrects the bias from using a sample mean.
///
/// Returns exactly zero for fewer than two samples, when this estimate is undefined.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_sample_variance
/// @variant type=f32
@must_use public fn online_stats_sample_variance_f32(stats: OnlineStats_f32) -> f32 {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let variance = stats.m2 / f32(max(stats.count, 2u) - 1u);
    return select(variance, 0.0, stats.count < 2u);
}

/// A summary of `vec2f` samples for calculating their mean and variance.
/// The module introduction explains `count`, `mean` and `m2`.
public struct OnlineStats_vec2f {
    count: u32,
    mean: vec2f,
    m2: vec2f,
}

/// Starts a new summary with `count`, `mean` and `m2` set to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// @family online_stats_init
/// @variant type=vec2f
@must_use public fn online_stats_init_vec2f() -> OnlineStats_vec2f {
    return OnlineStats_vec2f(0u, vec2f(0.0), vec2f(0.0));
}

/// Adds `value` to the summary in `stats` and returns the updated summary.
///
/// For an empty accumulator, sets `count` to one, copies `value` into `mean`,
/// and sets `m2` to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_push
/// @variant type=vec2f
@must_use
public fn online_stats_push_vec2f(stats: OnlineStats_vec2f, value: vec2f) -> OnlineStats_vec2f {
    // Start with the sample itself as the mean and zero spread.
    if stats.count == 0u {
        return OnlineStats_vec2f(1u, value, vec2f(0.0));
    }

    // Update the mean, then update `m2` using the differences from both
    // the old and new means.
    let count = stats.count + 1u;
    let delta = value - stats.mean;
    let mean = stats.mean + delta / f32(count);
    let m2 = stats.m2 + delta * (value - mean);
    return OnlineStats_vec2f(count, mean, m2);
}

/// Combines the summaries `a` and `b` into one summary of all their samples.
///
/// Use this to combine summaries of separate parts of a dataset. The result
/// describes the same data as pushing all samples into one accumulator, but
/// rounding depends on the order of operations. If either summary is empty,
/// returns the other unchanged.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_merge
/// @variant type=vec2f
@must_use
public fn online_stats_merge_vec2f(
    a: OnlineStats_vec2f,
    b: OnlineStats_vec2f,
) -> OnlineStats_vec2f {
    // Ignore the other fields of an empty summary.
    if a.count == 0u {
        return b;
    }
    if b.count == 0u {
        return a;
    }

    // Weight the mean by each summary's count. Include the difference
    // between the two means when combining their squared differences.
    let count = a.count + b.count;
    let weight_b = f32(b.count) / f32(count);
    let delta = b.mean - a.mean;
    let mean = a.mean + delta * weight_b;
    let m2 = a.m2 + b.m2 + delta * delta * (f32(a.count) * weight_b);
    return OnlineStats_vec2f(count, mean, m2);
}

/// Returns `stats.m2 / stats.count`, the average squared distance from the mean.
/// Use this population variance to describe the samples themselves.
///
/// Returns exactly zero for fewer than two samples.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_population_variance
/// @variant type=vec2f
@must_use public fn online_stats_population_variance_vec2f(stats: OnlineStats_vec2f) -> vec2f {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let variance = stats.m2 / f32(max(stats.count, 1u));
    return select(variance, vec2f(0.0), stats.count < 2u);
}

/// Returns `stats.m2 / (stats.count - 1)`. Use this sample variance to estimate
/// the variance of a larger population from independent samples drawn from it.
/// Dividing by one less than the count corrects the bias from using a sample mean.
///
/// Returns exactly zero for fewer than two samples, when this estimate is undefined.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_sample_variance
/// @variant type=vec2f
@must_use public fn online_stats_sample_variance_vec2f(stats: OnlineStats_vec2f) -> vec2f {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let variance = stats.m2 / f32(max(stats.count, 2u) - 1u);
    return select(variance, vec2f(0.0), stats.count < 2u);
}

/// A summary of `vec3f` samples for calculating their mean and variance.
/// The module introduction explains `count`, `mean` and `m2`.
public struct OnlineStats_vec3f {
    count: u32,
    mean: vec3f,
    m2: vec3f,
}

/// Starts a new summary with `count`, `mean` and `m2` set to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// @family online_stats_init
/// @variant type=vec3f
@must_use public fn online_stats_init_vec3f() -> OnlineStats_vec3f {
    return OnlineStats_vec3f(0u, vec3f(0.0), vec3f(0.0));
}

/// Adds `value` to the summary in `stats` and returns the updated summary.
///
/// For an empty accumulator, sets `count` to one, copies `value` into `mean`,
/// and sets `m2` to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_push
/// @variant type=vec3f
@must_use
public fn online_stats_push_vec3f(stats: OnlineStats_vec3f, value: vec3f) -> OnlineStats_vec3f {
    // Start with the sample itself as the mean and zero spread.
    if stats.count == 0u {
        return OnlineStats_vec3f(1u, value, vec3f(0.0));
    }

    // Update the mean, then update `m2` using the differences from both
    // the old and new means.
    let count = stats.count + 1u;
    let delta = value - stats.mean;
    let mean = stats.mean + delta / f32(count);
    let m2 = stats.m2 + delta * (value - mean);
    return OnlineStats_vec3f(count, mean, m2);
}

/// Combines the summaries `a` and `b` into one summary of all their samples.
///
/// Use this to combine summaries of separate parts of a dataset. The result
/// describes the same data as pushing all samples into one accumulator, but
/// rounding depends on the order of operations. If either summary is empty,
/// returns the other unchanged.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_merge
/// @variant type=vec3f
@must_use
public fn online_stats_merge_vec3f(
    a: OnlineStats_vec3f,
    b: OnlineStats_vec3f,
) -> OnlineStats_vec3f {
    // Ignore the other fields of an empty summary.
    if a.count == 0u {
        return b;
    }
    if b.count == 0u {
        return a;
    }

    // Weight the mean by each summary's count. Include the difference
    // between the two means when combining their squared differences.
    let count = a.count + b.count;
    let weight_b = f32(b.count) / f32(count);
    let delta = b.mean - a.mean;
    let mean = a.mean + delta * weight_b;
    let m2 = a.m2 + b.m2 + delta * delta * (f32(a.count) * weight_b);
    return OnlineStats_vec3f(count, mean, m2);
}

/// Returns `stats.m2 / stats.count`, the average squared distance from the mean.
/// Use this population variance to describe the samples themselves.
///
/// Returns exactly zero for fewer than two samples.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_population_variance
/// @variant type=vec3f
@must_use public fn online_stats_population_variance_vec3f(stats: OnlineStats_vec3f) -> vec3f {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let variance = stats.m2 / f32(max(stats.count, 1u));
    return select(variance, vec3f(0.0), stats.count < 2u);
}

/// Returns `stats.m2 / (stats.count - 1)`. Use this sample variance to estimate
/// the variance of a larger population from independent samples drawn from it.
/// Dividing by one less than the count corrects the bias from using a sample mean.
///
/// Returns exactly zero for fewer than two samples, when this estimate is undefined.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_sample_variance
/// @variant type=vec3f
@must_use public fn online_stats_sample_variance_vec3f(stats: OnlineStats_vec3f) -> vec3f {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let variance = stats.m2 / f32(max(stats.count, 2u) - 1u);
    return select(variance, vec3f(0.0), stats.count < 2u);
}

/// A summary of `vec4f` samples for calculating their mean and variance.
/// The module introduction explains `count`, `mean` and `m2`.
public struct OnlineStats_vec4f {
    count: u32,
    mean: vec4f,
    m2: vec4f,
}

/// Starts a new summary with `count`, `mean` and `m2` set to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// @family online_stats_init
/// @variant type=vec4f
@must_use public fn online_stats_init_vec4f() -> OnlineStats_vec4f {
    return OnlineStats_vec4f(0u, vec4f(0.0), vec4f(0.0));
}

/// Adds `value` to the summary in `stats` and returns the updated summary.
///
/// For an empty accumulator, sets `count` to one, copies `value` into `mean`,
/// and sets `m2` to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_push
/// @variant type=vec4f
@must_use
public fn online_stats_push_vec4f(stats: OnlineStats_vec4f, value: vec4f) -> OnlineStats_vec4f {
    // Start with the sample itself as the mean and zero spread.
    if stats.count == 0u {
        return OnlineStats_vec4f(1u, value, vec4f(0.0));
    }

    // Update the mean, then update `m2` using the differences from both
    // the old and new means.
    let count = stats.count + 1u;
    let delta = value - stats.mean;
    let mean = stats.mean + delta / f32(count);
    let m2 = stats.m2 + delta * (value - mean);
    return OnlineStats_vec4f(count, mean, m2);
}

/// Combines the summaries `a` and `b` into one summary of all their samples.
///
/// Use this to combine summaries of separate parts of a dataset. The result
/// describes the same data as pushing all samples into one accumulator, but
/// rounding depends on the order of operations. If either summary is empty,
/// returns the other unchanged.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_merge
/// @variant type=vec4f
@must_use
public fn online_stats_merge_vec4f(
    a: OnlineStats_vec4f,
    b: OnlineStats_vec4f,
) -> OnlineStats_vec4f {
    // Ignore the other fields of an empty summary.
    if a.count == 0u {
        return b;
    }
    if b.count == 0u {
        return a;
    }

    // Weight the mean by each summary's count. Include the difference
    // between the two means when combining their squared differences.
    let count = a.count + b.count;
    let weight_b = f32(b.count) / f32(count);
    let delta = b.mean - a.mean;
    let mean = a.mean + delta * weight_b;
    let m2 = a.m2 + b.m2 + delta * delta * (f32(a.count) * weight_b);
    return OnlineStats_vec4f(count, mean, m2);
}

/// Returns `stats.m2 / stats.count`, the average squared distance from the mean.
/// Use this population variance to describe the samples themselves.
///
/// Returns exactly zero for fewer than two samples.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_population_variance
/// @variant type=vec4f
@must_use public fn online_stats_population_variance_vec4f(stats: OnlineStats_vec4f) -> vec4f {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let variance = stats.m2 / f32(max(stats.count, 1u));
    return select(variance, vec4f(0.0), stats.count < 2u);
}

/// Returns `stats.m2 / (stats.count - 1)`. Use this sample variance to estimate
/// the variance of a larger population from independent samples drawn from it.
/// Dividing by one less than the count corrects the bias from using a sample mean.
///
/// Returns exactly zero for fewer than two samples, when this estimate is undefined.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_stats_sample_variance
/// @variant type=vec4f
@must_use public fn online_stats_sample_variance_vec4f(stats: OnlineStats_vec4f) -> vec4f {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let variance = stats.m2 / f32(max(stats.count, 2u) - 1u);
    return select(variance, vec4f(0.0), stats.count < 2u);
}

/// A summary of paired `f32` samples for calculating their covariance.
/// The module introduction explains `count`, `mean_x`, `mean_y` and `comoment`.
public struct OnlineCovariance_f32 {
    count: u32,
    mean_x: f32,
    mean_y: f32,
    comoment: f32,
}

/// Starts a new summary with `count`, `mean_x`, `mean_y` and `comoment`
/// set to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// @family online_covariance_init
/// @variant type=f32
@must_use public fn online_covariance_init_f32() -> OnlineCovariance_f32 {
    return OnlineCovariance_f32(0u, 0.0, 0.0, 0.0);
}

/// Adds the pair `x`, `y` to the summary in `cov` and returns the updated summary.
///
/// For an empty accumulator, sets `count` to one, copies `x` and `y` into
/// `mean_x` and `mean_y`, and sets `comoment` to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_push
/// @variant type=f32
@must_use
public fn online_covariance_push_f32(
    cov: OnlineCovariance_f32,
    x: f32,
    y: f32,
) -> OnlineCovariance_f32 {
    // Start with the pair itself as the two means and a zero `comoment`.
    if cov.count == 0u {
        return OnlineCovariance_f32(1u, x, y, 0.0);
    }

    // Update both means. Update `comoment` using the difference of `x`
    // from its old mean and the difference of `y` from its new mean.
    let count = cov.count + 1u;
    let delta_x = x - cov.mean_x;
    let delta_y = y - cov.mean_y;
    let mean_x = cov.mean_x + delta_x / f32(count);
    let mean_y = cov.mean_y + delta_y / f32(count);
    let comoment = cov.comoment + delta_x * (y - mean_y);
    return OnlineCovariance_f32(count, mean_x, mean_y, comoment);
}

/// Combines the summaries `a` and `b` into one summary of all their sample pairs.
///
/// Use this to combine summaries of separate parts of a dataset. The result
/// describes the same data as pushing all samples into one accumulator, but
/// rounding depends on the order of operations. If either summary is empty,
/// returns the other unchanged.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_merge
/// @variant type=f32
@must_use
public fn online_covariance_merge_f32(
    a: OnlineCovariance_f32,
    b: OnlineCovariance_f32,
) -> OnlineCovariance_f32 {
    // Ignore the other fields of an empty summary.
    if a.count == 0u {
        return b;
    }
    if b.count == 0u {
        return a;
    }

    // Weight both means by each summary's count. Include the differences
    // between the summaries' means when combining their `comoment` values.
    let count = a.count + b.count;
    let weight_b = f32(b.count) / f32(count);
    let delta_x = b.mean_x - a.mean_x;
    let delta_y = b.mean_y - a.mean_y;
    let mean_x = a.mean_x + delta_x * weight_b;
    let mean_y = a.mean_y + delta_y * weight_b;
    let comoment = a.comoment + b.comoment + delta_x * delta_y * (f32(a.count) * weight_b);
    return OnlineCovariance_f32(count, mean_x, mean_y, comoment);
}

/// Returns `cov.comoment / cov.count`, the population covariance of the pairs.
/// Positive covariance indicates that the values tend to rise together; negative
/// covariance indicates that one tends to fall as the other rises.
///
/// Returns exactly zero for fewer than two samples.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_population
/// @variant type=f32
@must_use public fn online_covariance_population_f32(cov: OnlineCovariance_f32) -> f32 {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let covariance = cov.comoment / f32(max(cov.count, 1u));
    return select(covariance, 0.0, cov.count < 2u);
}

/// Returns `cov.comoment / (cov.count - 1)`. Use this sample covariance to
/// estimate covariance in a larger population from independent pairs drawn from
/// it. Dividing by one less than the count corrects the bias from using sample means.
///
/// Returns exactly zero for fewer than two samples, when this estimate is undefined.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_sample
/// @variant type=f32
@must_use public fn online_covariance_sample_f32(cov: OnlineCovariance_f32) -> f32 {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let covariance = cov.comoment / f32(max(cov.count, 2u) - 1u);
    return select(covariance, 0.0, cov.count < 2u);
}

/// A summary of paired `vec2f` samples for calculating their covariance.
/// The module introduction explains `count`, `mean_x`, `mean_y` and `comoment`.
public struct OnlineCovariance_vec2f {
    count: u32,
    mean_x: vec2f,
    mean_y: vec2f,
    comoment: vec2f,
}

/// Starts a new summary with `count`, `mean_x`, `mean_y` and `comoment`
/// set to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// @family online_covariance_init
/// @variant type=vec2f
@must_use public fn online_covariance_init_vec2f() -> OnlineCovariance_vec2f {
    return OnlineCovariance_vec2f(0u, vec2f(0.0), vec2f(0.0), vec2f(0.0));
}

/// Adds the pair `x`, `y` to the summary in `cov` and returns the updated summary.
///
/// For an empty accumulator, sets `count` to one, copies `x` and `y` into
/// `mean_x` and `mean_y`, and sets `comoment` to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_push
/// @variant type=vec2f
@must_use
public fn online_covariance_push_vec2f(
    cov: OnlineCovariance_vec2f,
    x: vec2f,
    y: vec2f,
) -> OnlineCovariance_vec2f {
    // Start with the pair itself as the two means and a zero `comoment`.
    if cov.count == 0u {
        return OnlineCovariance_vec2f(1u, x, y, vec2f(0.0));
    }

    // Update both means. Update `comoment` using the difference of `x`
    // from its old mean and the difference of `y` from its new mean.
    let count = cov.count + 1u;
    let delta_x = x - cov.mean_x;
    let delta_y = y - cov.mean_y;
    let mean_x = cov.mean_x + delta_x / f32(count);
    let mean_y = cov.mean_y + delta_y / f32(count);
    let comoment = cov.comoment + delta_x * (y - mean_y);
    return OnlineCovariance_vec2f(count, mean_x, mean_y, comoment);
}

/// Combines the summaries `a` and `b` into one summary of all their sample pairs.
///
/// Use this to combine summaries of separate parts of a dataset. The result
/// describes the same data as pushing all samples into one accumulator, but
/// rounding depends on the order of operations. If either summary is empty,
/// returns the other unchanged.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_merge
/// @variant type=vec2f
@must_use
public fn online_covariance_merge_vec2f(
    a: OnlineCovariance_vec2f,
    b: OnlineCovariance_vec2f,
) -> OnlineCovariance_vec2f {
    // Ignore the other fields of an empty summary.
    if a.count == 0u {
        return b;
    }
    if b.count == 0u {
        return a;
    }

    // Weight both means by each summary's count. Include the differences
    // between the summaries' means when combining their `comoment` values.
    let count = a.count + b.count;
    let weight_b = f32(b.count) / f32(count);
    let delta_x = b.mean_x - a.mean_x;
    let delta_y = b.mean_y - a.mean_y;
    let mean_x = a.mean_x + delta_x * weight_b;
    let mean_y = a.mean_y + delta_y * weight_b;
    let comoment = a.comoment + b.comoment + delta_x * delta_y * (f32(a.count) * weight_b);
    return OnlineCovariance_vec2f(count, mean_x, mean_y, comoment);
}

/// Returns `cov.comoment / cov.count`, the population covariance of the pairs.
/// Positive covariance indicates that the values tend to rise together; negative
/// covariance indicates that one tends to fall as the other rises.
///
/// Returns exactly zero for fewer than two samples.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_population
/// @variant type=vec2f
@must_use public fn online_covariance_population_vec2f(cov: OnlineCovariance_vec2f) -> vec2f {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let covariance = cov.comoment / f32(max(cov.count, 1u));
    return select(covariance, vec2f(0.0), cov.count < 2u);
}

/// Returns `cov.comoment / (cov.count - 1)`. Use this sample covariance to
/// estimate covariance in a larger population from independent pairs drawn from
/// it. Dividing by one less than the count corrects the bias from using sample means.
///
/// Returns exactly zero for fewer than two samples, when this estimate is undefined.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_sample
/// @variant type=vec2f
@must_use public fn online_covariance_sample_vec2f(cov: OnlineCovariance_vec2f) -> vec2f {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let covariance = cov.comoment / f32(max(cov.count, 2u) - 1u);
    return select(covariance, vec2f(0.0), cov.count < 2u);
}

/// A summary of paired `vec3f` samples for calculating their covariance.
/// The module introduction explains `count`, `mean_x`, `mean_y` and `comoment`.
public struct OnlineCovariance_vec3f {
    count: u32,
    mean_x: vec3f,
    mean_y: vec3f,
    comoment: vec3f,
}

/// Starts a new summary with `count`, `mean_x`, `mean_y` and `comoment`
/// set to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// @family online_covariance_init
/// @variant type=vec3f
@must_use public fn online_covariance_init_vec3f() -> OnlineCovariance_vec3f {
    return OnlineCovariance_vec3f(0u, vec3f(0.0), vec3f(0.0), vec3f(0.0));
}

/// Adds the pair `x`, `y` to the summary in `cov` and returns the updated summary.
///
/// For an empty accumulator, sets `count` to one, copies `x` and `y` into
/// `mean_x` and `mean_y`, and sets `comoment` to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_push
/// @variant type=vec3f
@must_use
public fn online_covariance_push_vec3f(
    cov: OnlineCovariance_vec3f,
    x: vec3f,
    y: vec3f,
) -> OnlineCovariance_vec3f {
    // Start with the pair itself as the two means and a zero `comoment`.
    if cov.count == 0u {
        return OnlineCovariance_vec3f(1u, x, y, vec3f(0.0));
    }

    // Update both means. Update `comoment` using the difference of `x`
    // from its old mean and the difference of `y` from its new mean.
    let count = cov.count + 1u;
    let delta_x = x - cov.mean_x;
    let delta_y = y - cov.mean_y;
    let mean_x = cov.mean_x + delta_x / f32(count);
    let mean_y = cov.mean_y + delta_y / f32(count);
    let comoment = cov.comoment + delta_x * (y - mean_y);
    return OnlineCovariance_vec3f(count, mean_x, mean_y, comoment);
}

/// Combines the summaries `a` and `b` into one summary of all their sample pairs.
///
/// Use this to combine summaries of separate parts of a dataset. The result
/// describes the same data as pushing all samples into one accumulator, but
/// rounding depends on the order of operations. If either summary is empty,
/// returns the other unchanged.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_merge
/// @variant type=vec3f
@must_use
public fn online_covariance_merge_vec3f(
    a: OnlineCovariance_vec3f,
    b: OnlineCovariance_vec3f,
) -> OnlineCovariance_vec3f {
    // Ignore the other fields of an empty summary.
    if a.count == 0u {
        return b;
    }
    if b.count == 0u {
        return a;
    }

    // Weight both means by each summary's count. Include the differences
    // between the summaries' means when combining their `comoment` values.
    let count = a.count + b.count;
    let weight_b = f32(b.count) / f32(count);
    let delta_x = b.mean_x - a.mean_x;
    let delta_y = b.mean_y - a.mean_y;
    let mean_x = a.mean_x + delta_x * weight_b;
    let mean_y = a.mean_y + delta_y * weight_b;
    let comoment = a.comoment + b.comoment + delta_x * delta_y * (f32(a.count) * weight_b);
    return OnlineCovariance_vec3f(count, mean_x, mean_y, comoment);
}

/// Returns `cov.comoment / cov.count`, the population covariance of the pairs.
/// Positive covariance indicates that the values tend to rise together; negative
/// covariance indicates that one tends to fall as the other rises.
///
/// Returns exactly zero for fewer than two samples.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_population
/// @variant type=vec3f
@must_use public fn online_covariance_population_vec3f(cov: OnlineCovariance_vec3f) -> vec3f {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let covariance = cov.comoment / f32(max(cov.count, 1u));
    return select(covariance, vec3f(0.0), cov.count < 2u);
}

/// Returns `cov.comoment / (cov.count - 1)`. Use this sample covariance to
/// estimate covariance in a larger population from independent pairs drawn from
/// it. Dividing by one less than the count corrects the bias from using sample means.
///
/// Returns exactly zero for fewer than two samples, when this estimate is undefined.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_sample
/// @variant type=vec3f
@must_use public fn online_covariance_sample_vec3f(cov: OnlineCovariance_vec3f) -> vec3f {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let covariance = cov.comoment / f32(max(cov.count, 2u) - 1u);
    return select(covariance, vec3f(0.0), cov.count < 2u);
}

/// A summary of paired `vec4f` samples for calculating their covariance.
/// The module introduction explains `count`, `mean_x`, `mean_y` and `comoment`.
public struct OnlineCovariance_vec4f {
    count: u32,
    mean_x: vec4f,
    mean_y: vec4f,
    comoment: vec4f,
}

/// Starts a new summary with `count`, `mean_x`, `mean_y` and `comoment`
/// set to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// @family online_covariance_init
/// @variant type=vec4f
@must_use public fn online_covariance_init_vec4f() -> OnlineCovariance_vec4f {
    return OnlineCovariance_vec4f(0u, vec4f(0.0), vec4f(0.0), vec4f(0.0));
}

/// Adds the pair `x`, `y` to the summary in `cov` and returns the updated summary.
///
/// For an empty accumulator, sets `count` to one, copies `x` and `y` into
/// `mean_x` and `mean_y`, and sets `comoment` to zero.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_push
/// @variant type=vec4f
@must_use
public fn online_covariance_push_vec4f(
    cov: OnlineCovariance_vec4f,
    x: vec4f,
    y: vec4f,
) -> OnlineCovariance_vec4f {
    // Start with the pair itself as the two means and a zero `comoment`.
    if cov.count == 0u {
        return OnlineCovariance_vec4f(1u, x, y, vec4f(0.0));
    }

    // Update both means. Update `comoment` using the difference of `x`
    // from its old mean and the difference of `y` from its new mean.
    let count = cov.count + 1u;
    let delta_x = x - cov.mean_x;
    let delta_y = y - cov.mean_y;
    let mean_x = cov.mean_x + delta_x / f32(count);
    let mean_y = cov.mean_y + delta_y / f32(count);
    let comoment = cov.comoment + delta_x * (y - mean_y);
    return OnlineCovariance_vec4f(count, mean_x, mean_y, comoment);
}

/// Combines the summaries `a` and `b` into one summary of all their sample pairs.
///
/// Use this to combine summaries of separate parts of a dataset. The result
/// describes the same data as pushing all samples into one accumulator, but
/// rounding depends on the order of operations. If either summary is empty,
/// returns the other unchanged.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Samples must be finite. Their differences, the products of those
/// differences, and the running sums kept in `m2` or `comoment` must all fit in
/// the finite `f32` range. NaNs and infinities are unsupported.
///
/// Keep the total sample count at or below `4294967295`. A larger count wraps
/// around and makes the statistics invalid. Above 2^24 = `16777216`, converting
/// a count to `f32` may round it, with relative error below 2^-23 (about 1.2e-7). This
/// rounding also affects the weights used to update the statistics.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_merge
/// @variant type=vec4f
@must_use
public fn online_covariance_merge_vec4f(
    a: OnlineCovariance_vec4f,
    b: OnlineCovariance_vec4f,
) -> OnlineCovariance_vec4f {
    // Ignore the other fields of an empty summary.
    if a.count == 0u {
        return b;
    }
    if b.count == 0u {
        return a;
    }

    // Weight both means by each summary's count. Include the differences
    // between the summaries' means when combining their `comoment` values.
    let count = a.count + b.count;
    let weight_b = f32(b.count) / f32(count);
    let delta_x = b.mean_x - a.mean_x;
    let delta_y = b.mean_y - a.mean_y;
    let mean_x = a.mean_x + delta_x * weight_b;
    let mean_y = a.mean_y + delta_y * weight_b;
    let comoment = a.comoment + b.comoment + delta_x * delta_y * (f32(a.count) * weight_b);
    return OnlineCovariance_vec4f(count, mean_x, mean_y, comoment);
}

/// Returns `cov.comoment / cov.count`, the population covariance of the pairs.
/// Positive covariance indicates that the values tend to rise together; negative
/// covariance indicates that one tends to fall as the other rises.
///
/// Returns exactly zero for fewer than two samples.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_population
/// @variant type=vec4f
@must_use public fn online_covariance_population_vec4f(cov: OnlineCovariance_vec4f) -> vec4f {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let covariance = cov.comoment / f32(max(cov.count, 1u));
    return select(covariance, vec4f(0.0), cov.count < 2u);
}

/// Returns `cov.comoment / (cov.count - 1)`. Use this sample covariance to
/// estimate covariance in a larger population from independent pairs drawn from
/// it. Dividing by one less than the count corrects the bias from using sample means.
///
/// Returns exactly zero for fewer than two samples, when this estimate is undefined.
///
/// Each invocation can call this independently in any shader stage.
/// No shared resources are used.
///
/// Vector components are summarized independently and share one `count`.
///
/// Known issue: wgpu enables fast math when compiling shaders for Metal.
/// The compiler may reorder calculations or combine them with the caller's
/// arithmetic, changing the last bits of the result compared with evaluating
/// operations in source order. The exact results described above for empty
/// accumulators and accumulators with one sample are unaffected. See
/// [known issues](../known_issues.md#fast-math-on-metal).
///
/// @family online_covariance_sample
/// @variant type=vec4f
@must_use public fn online_covariance_sample_vec4f(cov: OnlineCovariance_vec4f) -> vec4f {
    // `select` evaluates both results, so clamp the divisor to keep the
    // discarded division from dividing by zero when the count is small.
    let covariance = cov.comoment / f32(max(cov.count, 2u) - 1u);
    return select(covariance, vec4f(0.0), cov.count < 2u);
}
