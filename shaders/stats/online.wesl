// Generated from src/shaders/stats/online.wesl.j2. Do not edit.
//! Running mean, variance and covariance, updated one sample at a time without storing the samples.
//!
//! Create an accumulator with `online_stats_init` for single values or `online_covariance_init`
//! for pairs, then use:
//!
//! - `online_stats_push`: add one sample.
//! - `online_stats_merge`: combine two accumulators, for example one per invocation.
//! - `online_stats_population_variance`: the spread of the samples themselves.
//! - `online_stats_sample_variance`: an estimate of the spread of the population they came from.
//! - `online_covariance_push`, `online_covariance_merge`: the same for pairs `x`, `y`.
//! - `online_covariance_population`, `online_covariance_sample`: population and sample covariance.
//!
//! Each name ends in its type: `_f32`, `_vec2f`, `_vec3f` or `_vec4f`. Vector variants treat
//! each component as a separate statistic and share one `count`.
//!
//! The fields can be read directly:
//!
//! - `OnlineStats_*`: `count`, the number of samples; `mean`; and `m2`, the sum of squared
//!   differences from the mean.
//! - `OnlineCovariance_*`: `count`; `mean_x` and `mean_y`; and `comoment`, the sum of
//!   `(x - mean_x) * (y - mean_y)`.
//!
//! A `count` of zero marks an empty accumulator, and every function ignores its other fields.
//!
//! This example summarizes two halves of a dataset, merges them, and returns the mean and
//! population variance of all four samples:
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
//! Notes:
//!
//! - Accuracy drops when the mean is large compared with the spread of the data. No error
//!   bound is promised.
//! - Pushing or merging the same samples in a different order can round differently.
//! - Pushes use Welford's method; merges use the method of Chan, Golub and LeVeque.

/// Running mean and variance of `f32` samples. Create it with
/// `online_stats_init_f32`. The module introduction describes the fields.
public struct OnlineStats_f32 {
    count: u32,
    mean: f32,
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
/// Pushing into an empty accumulator gives `count` one, `mean` exactly `value`, and `m2` zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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
/// If either is empty, returns the other unchanged. Otherwise the result matches pushing all
/// the samples into one accumulator, up to rounding.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the population variance, `m2 / count`: how far the samples spread around their mean.
///
/// Returns exactly zero for fewer than two samples.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the sample variance, `m2 / (count - 1)`: an estimate of the variance of the
/// population the samples were drawn from.
///
/// Returns exactly zero for fewer than two samples.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Running mean and variance of `vec2f` samples. Create it with
/// `online_stats_init_vec2f`. The module introduction describes the fields.
public struct OnlineStats_vec2f {
    count: u32,
    mean: vec2f,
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
/// Pushing into an empty accumulator gives `count` one, `mean` exactly `value`, and `m2` zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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
/// If either is empty, returns the other unchanged. Otherwise the result matches pushing all
/// the samples into one accumulator, up to rounding.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the population variance, `m2 / count`: how far the samples spread around their mean.
///
/// Returns exactly zero for fewer than two samples.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the sample variance, `m2 / (count - 1)`: an estimate of the variance of the
/// population the samples were drawn from.
///
/// Returns exactly zero for fewer than two samples.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Running mean and variance of `vec3f` samples. Create it with
/// `online_stats_init_vec3f`. The module introduction describes the fields.
public struct OnlineStats_vec3f {
    count: u32,
    mean: vec3f,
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
/// Pushing into an empty accumulator gives `count` one, `mean` exactly `value`, and `m2` zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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
/// If either is empty, returns the other unchanged. Otherwise the result matches pushing all
/// the samples into one accumulator, up to rounding.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the population variance, `m2 / count`: how far the samples spread around their mean.
///
/// Returns exactly zero for fewer than two samples.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the sample variance, `m2 / (count - 1)`: an estimate of the variance of the
/// population the samples were drawn from.
///
/// Returns exactly zero for fewer than two samples.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Running mean and variance of `vec4f` samples. Create it with
/// `online_stats_init_vec4f`. The module introduction describes the fields.
public struct OnlineStats_vec4f {
    count: u32,
    mean: vec4f,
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
/// Pushing into an empty accumulator gives `count` one, `mean` exactly `value`, and `m2` zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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
/// If either is empty, returns the other unchanged. Otherwise the result matches pushing all
/// the samples into one accumulator, up to rounding.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the population variance, `m2 / count`: how far the samples spread around their mean.
///
/// Returns exactly zero for fewer than two samples.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the sample variance, `m2 / (count - 1)`: an estimate of the variance of the
/// population the samples were drawn from.
///
/// Returns exactly zero for fewer than two samples.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Running covariance of paired `f32` samples. Create it with
/// `online_covariance_init_f32`. The module introduction describes the fields.
public struct OnlineCovariance_f32 {
    count: u32,
    mean_x: f32,
    mean_y: f32,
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
/// Pushing into an empty accumulator gives `count` one, `mean_x` and `mean_y` exactly `x` and
/// `y`, and `comoment` zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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
/// If either is empty, returns the other unchanged. Otherwise the result matches pushing all
/// the pairs into one accumulator, up to rounding.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the population covariance, `comoment / count`. It is positive when `x` and `y` tend to
/// rise together and negative when one tends to fall as the other rises.
///
/// Returns exactly zero for fewer than two pairs.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the sample covariance, `comoment / (count - 1)`: an estimate of the covariance of the
/// population the pairs were drawn from.
///
/// Returns exactly zero for fewer than two pairs.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Running covariance of paired `vec2f` samples. Create it with
/// `online_covariance_init_vec2f`. The module introduction describes the fields.
public struct OnlineCovariance_vec2f {
    count: u32,
    mean_x: vec2f,
    mean_y: vec2f,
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
/// Pushing into an empty accumulator gives `count` one, `mean_x` and `mean_y` exactly `x` and
/// `y`, and `comoment` zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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
/// If either is empty, returns the other unchanged. Otherwise the result matches pushing all
/// the pairs into one accumulator, up to rounding.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the population covariance, `comoment / count`. It is positive when `x` and `y` tend to
/// rise together and negative when one tends to fall as the other rises.
///
/// Returns exactly zero for fewer than two pairs.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the sample covariance, `comoment / (count - 1)`: an estimate of the covariance of the
/// population the pairs were drawn from.
///
/// Returns exactly zero for fewer than two pairs.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Running covariance of paired `vec3f` samples. Create it with
/// `online_covariance_init_vec3f`. The module introduction describes the fields.
public struct OnlineCovariance_vec3f {
    count: u32,
    mean_x: vec3f,
    mean_y: vec3f,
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
/// Pushing into an empty accumulator gives `count` one, `mean_x` and `mean_y` exactly `x` and
/// `y`, and `comoment` zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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
/// If either is empty, returns the other unchanged. Otherwise the result matches pushing all
/// the pairs into one accumulator, up to rounding.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the population covariance, `comoment / count`. It is positive when `x` and `y` tend to
/// rise together and negative when one tends to fall as the other rises.
///
/// Returns exactly zero for fewer than two pairs.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the sample covariance, `comoment / (count - 1)`: an estimate of the covariance of the
/// population the pairs were drawn from.
///
/// Returns exactly zero for fewer than two pairs.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Running covariance of paired `vec4f` samples. Create it with
/// `online_covariance_init_vec4f`. The module introduction describes the fields.
public struct OnlineCovariance_vec4f {
    count: u32,
    mean_x: vec4f,
    mean_y: vec4f,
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
/// Pushing into an empty accumulator gives `count` one, `mean_x` and `mean_y` exactly `x` and
/// `y`, and `comoment` zero.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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
/// If either is empty, returns the other unchanged. Otherwise the result matches pushing all
/// the pairs into one accumulator, up to rounding.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires:
///
/// - finite samples, with their differences, products of differences and the running `m2` or
///   `comoment` sums all within the finite `f32` range. NaNs and infinities are not supported.
/// - a total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the population covariance, `comoment / count`. It is positive when `x` and `y` tend to
/// rise together and negative when one tends to fall as the other rises.
///
/// Returns exactly zero for fewer than two pairs.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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

/// Returns the sample covariance, `comoment / (count - 1)`: an estimate of the covariance of the
/// population the pairs were drawn from.
///
/// Returns exactly zero for fewer than two pairs.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Vector components are separate statistics that share one `count`.
///
/// Known issue: on Metal through wgpu, fast math lets the compiler reorder this arithmetic, so
/// results can differ in the last bits. The exact results described above are unaffected. See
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
