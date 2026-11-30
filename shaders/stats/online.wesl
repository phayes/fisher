// Generated from src/shaders/stats/online.wesl.j2. Do not edit.
//! Running mean, variance and covariance without storing samples. Use these accumulators when
//! you need variance or covariance, or samples arrive one at a time.
//!
//! - `online_stats_init`: create an empty accumulator for single values.
//! - `online_stats_push`: add one sample.
//! - `online_stats_merge`: combine two accumulators.
//! - `online_stats_population_variance`: variance of the samples.
//! - `online_stats_sample_variance`: estimate the population's variance from samples.
//! - `online_covariance_init`: create an empty accumulator for pairs.
//! - `online_covariance_push`: add one pair.
//! - `online_covariance_merge`: combine two paired accumulators.
//! - `online_covariance_population`: covariance of the pairs.
//! - `online_covariance_sample`: estimate the population's covariance from pairs.
//!
//! This example merges two accumulators and returns the mean and population variance of all
//! four samples:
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
//!     // Mean `4` and population variance `5`, up to rounding.
//!     let total = online_stats_merge_f32(first, second);
//!     return vec2f(total.mean, online_stats_population_variance_f32(total));
//! }
//! ```
//!
//! Notes:
//!
//! - Names end in `_f32`, `_vec2f`, `_vec3f` or `_vec4f`; vector components are separate
//!   statistics sharing one `count`.
//! - The fields of `OnlineStats` and `OnlineCovariance` are public; see their struct docs.
//! - Accuracy drops when the mean is large compared with the spread. No error bound is promised.
//! - Different push and merge orders can round differently.
//! - For a plain sum or mean across a workgroup, use `reduce_sum` in
//!   `fisher::math::reduction::workgroup`.
//! - Credits: Welford for pushes; Chan, Golub and LeVeque for merges.

/// Running mean and variance of a stream of samples.
///
/// Create one with `online_stats_init`, or build one from your own summary values: the fields
/// are public and can be read or set directly.
///
/// @family OnlineStats
/// @variant type=f32
public struct OnlineStats_f32 {
    /// Number of samples. Zero marks an empty accumulator, whose other fields every function
    /// ignores.
    count: u32,

    /// Mean of the samples. It has no statistical meaning while `count` is zero.
    mean: f32,

    /// Sum of squared differences between each sample and `mean`, up to rounding.
    m2: f32,
}

/// Returns an empty accumulator, with every field zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family online_stats_init
/// @variant type=f32
@must_use public fn online_stats_init_f32() -> OnlineStats_f32 {
    return OnlineStats_f32(0u, 0.0, 0.0);
}

/// Returns `stats` with `value` added.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// For an empty accumulator, returns `count` one, `mean` exactly `value`, and `m2` zero.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns one accumulator holding the samples of both `a` and `b`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// If either side is empty, returns the other unchanged. Otherwise, matches pushing all samples
/// into one accumulator, up to rounding.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the population variance, `m2 / count`.
///
/// Returns exactly zero for fewer than two samples.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the sample variance, `m2 / (count - 1)`: an estimate of the population variance
/// from independent samples drawn from it.
///
/// Returns exactly zero for fewer than two samples, where the estimate is undefined.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Running mean and variance of a stream of samples.
///
/// Create one with `online_stats_init`, or build one from your own summary values: the fields
/// are public and can be read or set directly.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family OnlineStats
/// @variant type=vec2f
public struct OnlineStats_vec2f {
    /// Number of samples. Zero marks an empty accumulator, whose other fields every function
    /// ignores.
    count: u32,

    /// Mean of the samples. It has no statistical meaning while `count` is zero.
    mean: vec2f,

    /// Sum of squared differences between each sample and `mean`, up to rounding.
    m2: vec2f,
}

/// Returns an empty accumulator, with every field zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family online_stats_init
/// @variant type=vec2f
@must_use public fn online_stats_init_vec2f() -> OnlineStats_vec2f {
    return OnlineStats_vec2f(0u, vec2f(0.0), vec2f(0.0));
}

/// Returns `stats` with `value` added.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// For an empty accumulator, returns `count` one, `mean` exactly `value`, and `m2` zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns one accumulator holding the samples of both `a` and `b`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// If either side is empty, returns the other unchanged. Otherwise, matches pushing all samples
/// into one accumulator, up to rounding.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the population variance, `m2 / count`.
///
/// Returns exactly zero for fewer than two samples.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the sample variance, `m2 / (count - 1)`: an estimate of the population variance
/// from independent samples drawn from it.
///
/// Returns exactly zero for fewer than two samples, where the estimate is undefined.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Running mean and variance of a stream of samples.
///
/// Create one with `online_stats_init`, or build one from your own summary values: the fields
/// are public and can be read or set directly.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family OnlineStats
/// @variant type=vec3f
public struct OnlineStats_vec3f {
    /// Number of samples. Zero marks an empty accumulator, whose other fields every function
    /// ignores.
    count: u32,

    /// Mean of the samples. It has no statistical meaning while `count` is zero.
    mean: vec3f,

    /// Sum of squared differences between each sample and `mean`, up to rounding.
    m2: vec3f,
}

/// Returns an empty accumulator, with every field zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family online_stats_init
/// @variant type=vec3f
@must_use public fn online_stats_init_vec3f() -> OnlineStats_vec3f {
    return OnlineStats_vec3f(0u, vec3f(0.0), vec3f(0.0));
}

/// Returns `stats` with `value` added.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// For an empty accumulator, returns `count` one, `mean` exactly `value`, and `m2` zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns one accumulator holding the samples of both `a` and `b`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// If either side is empty, returns the other unchanged. Otherwise, matches pushing all samples
/// into one accumulator, up to rounding.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the population variance, `m2 / count`.
///
/// Returns exactly zero for fewer than two samples.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the sample variance, `m2 / (count - 1)`: an estimate of the population variance
/// from independent samples drawn from it.
///
/// Returns exactly zero for fewer than two samples, where the estimate is undefined.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Running mean and variance of a stream of samples.
///
/// Create one with `online_stats_init`, or build one from your own summary values: the fields
/// are public and can be read or set directly.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family OnlineStats
/// @variant type=vec4f
public struct OnlineStats_vec4f {
    /// Number of samples. Zero marks an empty accumulator, whose other fields every function
    /// ignores.
    count: u32,

    /// Mean of the samples. It has no statistical meaning while `count` is zero.
    mean: vec4f,

    /// Sum of squared differences between each sample and `mean`, up to rounding.
    m2: vec4f,
}

/// Returns an empty accumulator, with every field zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family online_stats_init
/// @variant type=vec4f
@must_use public fn online_stats_init_vec4f() -> OnlineStats_vec4f {
    return OnlineStats_vec4f(0u, vec4f(0.0), vec4f(0.0));
}

/// Returns `stats` with `value` added.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// For an empty accumulator, returns `count` one, `mean` exactly `value`, and `m2` zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns one accumulator holding the samples of both `a` and `b`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// If either side is empty, returns the other unchanged. Otherwise, matches pushing all samples
/// into one accumulator, up to rounding.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the population variance, `m2 / count`.
///
/// Returns exactly zero for fewer than two samples.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the sample variance, `m2 / (count - 1)`: an estimate of the population variance
/// from independent samples drawn from it.
///
/// Returns exactly zero for fewer than two samples, where the estimate is undefined.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Running covariance of a stream of paired samples `x` and `y`.
///
/// Create one with `online_covariance_init`, or build one from your own summary values: the
/// fields are public and can be read or set directly.
///
/// @family OnlineCovariance
/// @variant type=f32
public struct OnlineCovariance_f32 {
    /// Number of pairs. Zero marks an empty accumulator, whose other fields every function
    /// ignores.
    count: u32,

    /// Mean of the `x` samples. It has no statistical meaning while `count` is zero.
    mean_x: f32,

    /// Mean of the `y` samples. It has no statistical meaning while `count` is zero.
    mean_y: f32,

    /// Sum over all pairs of `(x - mean_x) * (y - mean_y)`, up to rounding.
    comoment: f32,
}

/// Returns an empty accumulator, with every field zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family online_covariance_init
/// @variant type=f32
@must_use public fn online_covariance_init_f32() -> OnlineCovariance_f32 {
    return OnlineCovariance_f32(0u, 0.0, 0.0, 0.0);
}

/// Returns `cov` with the pair `x`, `y` added.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// For an empty accumulator, returns `count` one, means exactly `x` and `y`, and `comoment` zero.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns one accumulator holding the pairs of both `a` and `b`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// If either side is empty, returns the other unchanged. Otherwise, matches pushing all pairs
/// into one accumulator, up to rounding.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the population covariance, `comoment / count`.
/// Positive means `x` and `y` tend to rise together; negative means they move oppositely.
///
/// Returns exactly zero for fewer than two pairs.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the sample covariance, `comoment / (count - 1)`: an estimate of the population
/// covariance from independent pairs drawn from it.
///
/// Returns exactly zero for fewer than two pairs, where the estimate is undefined.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Running covariance of a stream of paired samples `x` and `y`.
///
/// Create one with `online_covariance_init`, or build one from your own summary values: the
/// fields are public and can be read or set directly.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family OnlineCovariance
/// @variant type=vec2f
public struct OnlineCovariance_vec2f {
    /// Number of pairs. Zero marks an empty accumulator, whose other fields every function
    /// ignores.
    count: u32,

    /// Mean of the `x` samples. It has no statistical meaning while `count` is zero.
    mean_x: vec2f,

    /// Mean of the `y` samples. It has no statistical meaning while `count` is zero.
    mean_y: vec2f,

    /// Sum over all pairs of `(x - mean_x) * (y - mean_y)`, up to rounding.
    comoment: vec2f,
}

/// Returns an empty accumulator, with every field zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family online_covariance_init
/// @variant type=vec2f
@must_use public fn online_covariance_init_vec2f() -> OnlineCovariance_vec2f {
    return OnlineCovariance_vec2f(0u, vec2f(0.0), vec2f(0.0), vec2f(0.0));
}

/// Returns `cov` with the pair `x`, `y` added.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// For an empty accumulator, returns `count` one, means exactly `x` and `y`, and `comoment` zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns one accumulator holding the pairs of both `a` and `b`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// If either side is empty, returns the other unchanged. Otherwise, matches pushing all pairs
/// into one accumulator, up to rounding.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the population covariance, `comoment / count`.
/// Positive means `x` and `y` tend to rise together; negative means they move oppositely.
///
/// Returns exactly zero for fewer than two pairs.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the sample covariance, `comoment / (count - 1)`: an estimate of the population
/// covariance from independent pairs drawn from it.
///
/// Returns exactly zero for fewer than two pairs, where the estimate is undefined.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Running covariance of a stream of paired samples `x` and `y`.
///
/// Create one with `online_covariance_init`, or build one from your own summary values: the
/// fields are public and can be read or set directly.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family OnlineCovariance
/// @variant type=vec3f
public struct OnlineCovariance_vec3f {
    /// Number of pairs. Zero marks an empty accumulator, whose other fields every function
    /// ignores.
    count: u32,

    /// Mean of the `x` samples. It has no statistical meaning while `count` is zero.
    mean_x: vec3f,

    /// Mean of the `y` samples. It has no statistical meaning while `count` is zero.
    mean_y: vec3f,

    /// Sum over all pairs of `(x - mean_x) * (y - mean_y)`, up to rounding.
    comoment: vec3f,
}

/// Returns an empty accumulator, with every field zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family online_covariance_init
/// @variant type=vec3f
@must_use public fn online_covariance_init_vec3f() -> OnlineCovariance_vec3f {
    return OnlineCovariance_vec3f(0u, vec3f(0.0), vec3f(0.0), vec3f(0.0));
}

/// Returns `cov` with the pair `x`, `y` added.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// For an empty accumulator, returns `count` one, means exactly `x` and `y`, and `comoment` zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns one accumulator holding the pairs of both `a` and `b`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// If either side is empty, returns the other unchanged. Otherwise, matches pushing all pairs
/// into one accumulator, up to rounding.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the population covariance, `comoment / count`.
/// Positive means `x` and `y` tend to rise together; negative means they move oppositely.
///
/// Returns exactly zero for fewer than two pairs.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the sample covariance, `comoment / (count - 1)`: an estimate of the population
/// covariance from independent pairs drawn from it.
///
/// Returns exactly zero for fewer than two pairs, where the estimate is undefined.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Running covariance of a stream of paired samples `x` and `y`.
///
/// Create one with `online_covariance_init`, or build one from your own summary values: the
/// fields are public and can be read or set directly.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family OnlineCovariance
/// @variant type=vec4f
public struct OnlineCovariance_vec4f {
    /// Number of pairs. Zero marks an empty accumulator, whose other fields every function
    /// ignores.
    count: u32,

    /// Mean of the `x` samples. It has no statistical meaning while `count` is zero.
    mean_x: vec4f,

    /// Mean of the `y` samples. It has no statistical meaning while `count` is zero.
    mean_y: vec4f,

    /// Sum over all pairs of `(x - mean_x) * (y - mean_y)`, up to rounding.
    comoment: vec4f,
}

/// Returns an empty accumulator, with every field zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// @family online_covariance_init
/// @variant type=vec4f
@must_use public fn online_covariance_init_vec4f() -> OnlineCovariance_vec4f {
    return OnlineCovariance_vec4f(0u, vec4f(0.0), vec4f(0.0), vec4f(0.0));
}

/// Returns `cov` with the pair `x`, `y` added.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// For an empty accumulator, returns `count` one, means exactly `x` and `y`, and `comoment` zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns one accumulator holding the pairs of both `a` and `b`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - Finite samples, differences, products of differences, and running `m2` or `comoment`
///   sums within the finite `f32` range. NaNs and infinities are unsupported.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// If either side is empty, returns the other unchanged. Otherwise, matches pushing all pairs
/// into one accumulator, up to rounding.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the population covariance, `comoment / count`.
/// Positive means `x` and `y` tend to rise together; negative means they move oppositely.
///
/// Returns exactly zero for fewer than two pairs.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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

/// Returns the sample covariance, `comoment / (count - 1)`: an estimate of the population
/// covariance from independent pairs drawn from it.
///
/// Returns exactly zero for fewer than two pairs, where the estimate is undefined.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder these calculations
/// or combine them with the caller's own arithmetic, which can change the last bits of results.
/// The exact results described above are unaffected. See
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
