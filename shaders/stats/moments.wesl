// Generated from src/shaders/stats/moments.wesl.j2. Do not edit.
//! Running [skewness](https://en.wikipedia.org/wiki/Skewness) and
//! [kurtosis](https://en.wikipedia.org/wiki/Kurtosis) without storing samples.
//!
//! This example merges two accumulators and returns the skewness and excess kurtosis of all
//! four samples:
//!
//! ```wesl
//! import nibe::stats::moments::{
//!     online_moments_init_f32,
//!     online_moments_push_f32,
//!     online_moments_merge_f32,
//!     online_moments_skewness_f32,
//!     online_moments_excess_kurtosis_f32,
//! };
//!
//! fn summarize() -> vec2f {
//!     var first = online_moments_init_f32();
//!     first = online_moments_push_f32(first, 1.0);
//!     first = online_moments_push_f32(first, 2.0);
//!
//!     var second = online_moments_init_f32();
//!     second = online_moments_push_f32(second, 3.0);
//!     second = online_moments_push_f32(second, 10.0);
//!
//!     // Skewness about `1.018` and excess kurtosis `-0.7696`, up to rounding.
//!     let total = online_moments_merge_f32(first, second);
//!     return vec2f(online_moments_skewness_f32(total), online_moments_excess_kurtosis_f32(total));
//! }
//! ```
//!
//! Notes:
//!
//! - Names end in `_f32`, `_vec2f`, `_vec3f` or `_vec4f`; vector components are separate
//!   statistics sharing one `count`.
//! - For the mean and variance, convert with `online_moments_to_stats` and use the functions in
//!   `nibe::stats::online`.
//! - Accuracy drops when the mean is large compared with the spread. No error bound is promised.
//! - Different push and merge orders can round differently.
//! - Credits: Pébay, [Formulas for robust, one-pass parallel computation of covariances and arbitrary-order statistical moments](https://doi.org/10.2172/1028931)
//!   (Sandia report SAND2008-6212, 2008) for merges; Terriberry, *Computing higher-order
//!   moments online*, for pushes.

import nibe::stats::online::{
    OnlineStats_f32,
    OnlineStats_vec2f,
    OnlineStats_vec3f,
    OnlineStats_vec4f
};

/// Running mean, variance, skewness and kurtosis of a stream of samples.
///
/// Create one with `online_moments_init`, or build one from your own summary values: the fields
/// are public and can be read or set directly.
///
/// @family OnlineMoments
/// @variant type=f32
public struct OnlineMoments_f32 {
    /// Number of samples. Zero marks an empty accumulator, whose other fields every function
    /// ignores.
    count: u32,

    /// Mean of the samples. It has no statistical meaning while `count` is zero.
    mean: f32,

    /// Sum of squared differences between each sample and `mean`, up to rounding.
    m2: f32,

    /// Sum of cubed differences between each sample and `mean`, up to rounding.
    m3: f32,

    /// Sum of fourth powers of the differences between each sample and `mean`, up to rounding.
    m4: f32,
}

/// Returns an empty accumulator, with every field zero.
///
/// @family online_moments_init
/// @variant type=f32
@must_use public fn online_moments_init_f32() -> OnlineMoments_f32 {
    return OnlineMoments_f32(0u, 0.0, 0.0, 0.0, 0.0);
}

/// Returns `moments` with `value` added.
///
/// Requires:
///
/// - Running `m2`, `m3` and `m4` within the finite `f32` range. `m4` grows with the fourth
///   power of the spread, so far smaller spreads are usable than for `OnlineStats`: samples
///   within `2^20` of the mean keep every sum finite for any `count`.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// When samples lie within about `2^-30` of the mean, `m3` and `m4` can fall below the normal
/// `f32` range and may be flushed to zero, so skewness and kurtosis become unreliable.
///
/// For an empty accumulator, returns `count` one, `mean` exactly `value`, and `m2`, `m3` and
/// `m4` zero.
///
/// @family online_moments_push
/// @variant type=f32
@must_use
public fn online_moments_push_f32(moments: OnlineMoments_f32, value: f32) -> OnlineMoments_f32 {
    // Start with the sample itself as the mean and zero spread.
    if moments.count == 0u {
        return OnlineMoments_f32(1u, value, 0.0, 0.0, 0.0);
    }

    // Shift the mean by `delta / n`. `term` is the new sample's
    // contribution to `m2`: `delta^2 * (n - 1) / n`.
    let n = f32(moments.count + 1u);
    let delta = value - moments.mean;
    let delta_n = delta / n;
    let term = delta * delta_n * f32(moments.count);
    let mean = moments.mean + delta_n;

    // Update the higher sums first, since they use the old lower sums.
    // The factors `(n - 2) / n` and `1 - 3 / n + 3 / n^2` stay in [0, 1],
    // which keeps intermediates within the range of the result.
    let m4 =
        moments.m4 + term * delta * delta * (1.0 - 3.0 / n * (1.0 - 1.0 / n))
        + 6.0 * delta_n * delta_n * moments.m2 - 4.0 * delta_n * moments.m3;
    let m3 = moments.m3 + term * delta * ((n - 2.0) / n) - 3.0 * delta_n * moments.m2;
    let m2 = moments.m2 + term;
    return OnlineMoments_f32(moments.count + 1u, mean, m2, m3, m4);
}

/// Returns one accumulator holding the samples of both `a` and `b`.
///
/// Requires:
///
/// - Running `m2`, `m3` and `m4` within the finite `f32` range. `m4` grows with the fourth
///   power of the spread, so far smaller spreads are usable than for `OnlineStats`: samples
///   within `2^20` of the mean keep every sum finite for any `count`.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// When samples lie within about `2^-30` of the mean, `m3` and `m4` can fall below the normal
/// `f32` range and may be flushed to zero, so skewness and kurtosis become unreliable.
///
/// If either side is empty, returns the other unchanged. Otherwise, matches pushing all samples
/// into one accumulator, up to rounding.
///
/// @family online_moments_merge
/// @variant type=f32
@must_use
public fn online_moments_merge_f32(
    a: OnlineMoments_f32,
    b: OnlineMoments_f32,
) -> OnlineMoments_f32 {
    // Ignore the other fields of an empty summary.
    if a.count == 0u {
        return b;
    }
    if b.count == 0u {
        return a;
    }

    // Express the count ratios as weights in [0, 1], so no intermediate
    // grows with a power of the count.
    let count = a.count + b.count;
    let weight_a = f32(a.count) / f32(count);
    let weight_b = f32(b.count) / f32(count);
    let delta = b.mean - a.mean;
    let delta2 = delta * delta;
    let mean = a.mean + delta * weight_b;

    // Combine each sum, correcting for the difference between the two
    // means. `cross` is `a.count * b.count / count`.
    let cross = f32(a.count) * weight_b;
    let m2 = a.m2 + b.m2 + delta2 * cross;
    let m3 = a.m3 + b.m3 + delta2 * delta * cross * (weight_a - weight_b)
        + 3.0 * delta * (weight_a * b.m2 - weight_b * a.m2);
    let m4 =
        a.m4 + b.m4
        + delta2 * delta2 * cross
        * (weight_a * weight_a - weight_a * weight_b + weight_b * weight_b)
        + 6.0 * delta2 * (weight_a * weight_a * b.m2 + weight_b * weight_b * a.m2)
        + 4.0 * delta * (weight_a * b.m3 - weight_b * a.m3);
    return OnlineMoments_f32(count, mean, m2, m3, m4);
}

/// Returns the population skewness, `sqrt(count) * m3 / m2^1.5`. Positive values mean a longer
/// tail above the mean; negative values, below it.
///
/// Returns exactly zero for fewer than two samples or where `m2` is zero.
///
/// @family online_moments_skewness
/// @variant type=f32
@must_use public fn online_moments_skewness_f32(moments: OnlineMoments_f32) -> f32 {
    // `select` evaluates both results, so replace a zero `m2` to keep the
    // discarded division from dividing by zero. Dividing by `m2` twice
    // avoids `m2^1.5`, which can overflow or underflow before the ratio.
    let undefined = (moments.m2 == 0.0) | bool(moments.count < 2u);
    let m2 = select(moments.m2, 1.0, undefined);
    let skewness = moments.m3 / m2 * sqrt(f32(moments.count) / m2);
    return select(skewness, 0.0, undefined);
}

/// Returns the population excess kurtosis, `count * m4 / m2^2 - 3`. It is near zero for samples
/// from a normal distribution; positive values mean heavier tails.
///
/// Returns exactly zero for fewer than two samples or where `m2` is zero.
///
/// @family online_moments_excess_kurtosis
/// @variant type=f32
@must_use public fn online_moments_excess_kurtosis_f32(moments: OnlineMoments_f32) -> f32 {
    // `select` evaluates both results, so replace a zero `m2` to keep the
    // discarded division from dividing by zero. Dividing by `m2` twice
    // avoids `m2^2`, which can overflow or underflow before the ratio.
    let undefined = (moments.m2 == 0.0) | bool(moments.count < 2u);
    let m2 = select(moments.m2, 1.0, undefined);
    let kurtosis = moments.m4 / m2 * (f32(moments.count) / m2) - 3.0;
    return select(kurtosis, 0.0, undefined);
}

/// Returns the `count`, `mean` and `m2` of `moments` as an `OnlineStats` from
/// `nibe::stats::online`, for use with its variance functions.
///
/// @family online_moments_to_stats
/// @variant type=f32
@must_use public fn online_moments_to_stats_f32(moments: OnlineMoments_f32) -> OnlineStats_f32 {
    return OnlineStats_f32(moments.count, moments.mean, moments.m2);
}

/// Running mean, variance, skewness and kurtosis of a stream of samples.
///
/// Create one with `online_moments_init`, or build one from your own summary values: the fields
/// are public and can be read or set directly.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family OnlineMoments
/// @variant type=vec2f
public struct OnlineMoments_vec2f {
    /// Number of samples. Zero marks an empty accumulator, whose other fields every function
    /// ignores.
    count: u32,

    /// Mean of the samples. It has no statistical meaning while `count` is zero.
    mean: vec2f,

    /// Sum of squared differences between each sample and `mean`, up to rounding.
    m2: vec2f,

    /// Sum of cubed differences between each sample and `mean`, up to rounding.
    m3: vec2f,

    /// Sum of fourth powers of the differences between each sample and `mean`, up to rounding.
    m4: vec2f,
}

/// Returns an empty accumulator, with every field zero.
///
/// @family online_moments_init
/// @variant type=vec2f
@must_use public fn online_moments_init_vec2f() -> OnlineMoments_vec2f {
    return OnlineMoments_vec2f(0u, vec2f(0.0), vec2f(0.0), vec2f(0.0), vec2f(0.0));
}

/// Returns `moments` with `value` added.
///
/// Requires:
///
/// - Running `m2`, `m3` and `m4` within the finite `f32` range. `m4` grows with the fourth
///   power of the spread, so far smaller spreads are usable than for `OnlineStats`: samples
///   within `2^20` of the mean keep every sum finite for any `count`.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// When samples lie within about `2^-30` of the mean, `m3` and `m4` can fall below the normal
/// `f32` range and may be flushed to zero, so skewness and kurtosis become unreliable.
///
/// For an empty accumulator, returns `count` one, `mean` exactly `value`, and `m2`, `m3` and
/// `m4` zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family online_moments_push
/// @variant type=vec2f
@must_use
public fn online_moments_push_vec2f(
    moments: OnlineMoments_vec2f,
    value: vec2f,
) -> OnlineMoments_vec2f {
    // Start with the sample itself as the mean and zero spread.
    if moments.count == 0u {
        return OnlineMoments_vec2f(1u, value, vec2f(0.0), vec2f(0.0), vec2f(0.0));
    }

    // Shift the mean by `delta / n`. `term` is the new sample's
    // contribution to `m2`: `delta^2 * (n - 1) / n`.
    let n = f32(moments.count + 1u);
    let delta = value - moments.mean;
    let delta_n = delta / n;
    let term = delta * delta_n * f32(moments.count);
    let mean = moments.mean + delta_n;

    // Update the higher sums first, since they use the old lower sums.
    // The factors `(n - 2) / n` and `1 - 3 / n + 3 / n^2` stay in [0, 1],
    // which keeps intermediates within the range of the result.
    let m4 =
        moments.m4 + term * delta * delta * (1.0 - 3.0 / n * (1.0 - 1.0 / n))
        + 6.0 * delta_n * delta_n * moments.m2 - 4.0 * delta_n * moments.m3;
    let m3 = moments.m3 + term * delta * ((n - 2.0) / n) - 3.0 * delta_n * moments.m2;
    let m2 = moments.m2 + term;
    return OnlineMoments_vec2f(moments.count + 1u, mean, m2, m3, m4);
}

/// Returns one accumulator holding the samples of both `a` and `b`.
///
/// Requires:
///
/// - Running `m2`, `m3` and `m4` within the finite `f32` range. `m4` grows with the fourth
///   power of the spread, so far smaller spreads are usable than for `OnlineStats`: samples
///   within `2^20` of the mean keep every sum finite for any `count`.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// When samples lie within about `2^-30` of the mean, `m3` and `m4` can fall below the normal
/// `f32` range and may be flushed to zero, so skewness and kurtosis become unreliable.
///
/// If either side is empty, returns the other unchanged. Otherwise, matches pushing all samples
/// into one accumulator, up to rounding.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family online_moments_merge
/// @variant type=vec2f
@must_use
public fn online_moments_merge_vec2f(
    a: OnlineMoments_vec2f,
    b: OnlineMoments_vec2f,
) -> OnlineMoments_vec2f {
    // Ignore the other fields of an empty summary.
    if a.count == 0u {
        return b;
    }
    if b.count == 0u {
        return a;
    }

    // Express the count ratios as weights in [0, 1], so no intermediate
    // grows with a power of the count.
    let count = a.count + b.count;
    let weight_a = f32(a.count) / f32(count);
    let weight_b = f32(b.count) / f32(count);
    let delta = b.mean - a.mean;
    let delta2 = delta * delta;
    let mean = a.mean + delta * weight_b;

    // Combine each sum, correcting for the difference between the two
    // means. `cross` is `a.count * b.count / count`.
    let cross = f32(a.count) * weight_b;
    let m2 = a.m2 + b.m2 + delta2 * cross;
    let m3 = a.m3 + b.m3 + delta2 * delta * cross * (weight_a - weight_b)
        + 3.0 * delta * (weight_a * b.m2 - weight_b * a.m2);
    let m4 =
        a.m4 + b.m4
        + delta2 * delta2 * cross
        * (weight_a * weight_a - weight_a * weight_b + weight_b * weight_b)
        + 6.0 * delta2 * (weight_a * weight_a * b.m2 + weight_b * weight_b * a.m2)
        + 4.0 * delta * (weight_a * b.m3 - weight_b * a.m3);
    return OnlineMoments_vec2f(count, mean, m2, m3, m4);
}

/// Returns the population skewness, `sqrt(count) * m3 / m2^1.5`. Positive values mean a longer
/// tail above the mean; negative values, below it.
///
/// Returns exactly zero for fewer than two samples or where `m2` is zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family online_moments_skewness
/// @variant type=vec2f
@must_use public fn online_moments_skewness_vec2f(moments: OnlineMoments_vec2f) -> vec2f {
    // `select` evaluates both results, so replace a zero `m2` to keep the
    // discarded division from dividing by zero. Dividing by `m2` twice
    // avoids `m2^1.5`, which can overflow or underflow before the ratio.
    let undefined = (moments.m2 == vec2f(0.0)) | vec2<bool>(moments.count < 2u);
    let m2 = select(moments.m2, vec2f(1.0), undefined);
    let skewness = moments.m3 / m2 * sqrt(f32(moments.count) / m2);
    return select(skewness, vec2f(0.0), undefined);
}

/// Returns the population excess kurtosis, `count * m4 / m2^2 - 3`. It is near zero for samples
/// from a normal distribution; positive values mean heavier tails.
///
/// Returns exactly zero for fewer than two samples or where `m2` is zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family online_moments_excess_kurtosis
/// @variant type=vec2f
@must_use public fn online_moments_excess_kurtosis_vec2f(moments: OnlineMoments_vec2f) -> vec2f {
    // `select` evaluates both results, so replace a zero `m2` to keep the
    // discarded division from dividing by zero. Dividing by `m2` twice
    // avoids `m2^2`, which can overflow or underflow before the ratio.
    let undefined = (moments.m2 == vec2f(0.0)) | vec2<bool>(moments.count < 2u);
    let m2 = select(moments.m2, vec2f(1.0), undefined);
    let kurtosis = moments.m4 / m2 * (f32(moments.count) / m2) - 3.0;
    return select(kurtosis, vec2f(0.0), undefined);
}

/// Returns the `count`, `mean` and `m2` of `moments` as an `OnlineStats` from
/// `nibe::stats::online`, for use with its variance functions.
///
/// @family online_moments_to_stats
/// @variant type=vec2f
@must_use
public fn online_moments_to_stats_vec2f(moments: OnlineMoments_vec2f) -> OnlineStats_vec2f {
    return OnlineStats_vec2f(moments.count, moments.mean, moments.m2);
}

/// Running mean, variance, skewness and kurtosis of a stream of samples.
///
/// Create one with `online_moments_init`, or build one from your own summary values: the fields
/// are public and can be read or set directly.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family OnlineMoments
/// @variant type=vec3f
public struct OnlineMoments_vec3f {
    /// Number of samples. Zero marks an empty accumulator, whose other fields every function
    /// ignores.
    count: u32,

    /// Mean of the samples. It has no statistical meaning while `count` is zero.
    mean: vec3f,

    /// Sum of squared differences between each sample and `mean`, up to rounding.
    m2: vec3f,

    /// Sum of cubed differences between each sample and `mean`, up to rounding.
    m3: vec3f,

    /// Sum of fourth powers of the differences between each sample and `mean`, up to rounding.
    m4: vec3f,
}

/// Returns an empty accumulator, with every field zero.
///
/// @family online_moments_init
/// @variant type=vec3f
@must_use public fn online_moments_init_vec3f() -> OnlineMoments_vec3f {
    return OnlineMoments_vec3f(0u, vec3f(0.0), vec3f(0.0), vec3f(0.0), vec3f(0.0));
}

/// Returns `moments` with `value` added.
///
/// Requires:
///
/// - Running `m2`, `m3` and `m4` within the finite `f32` range. `m4` grows with the fourth
///   power of the spread, so far smaller spreads are usable than for `OnlineStats`: samples
///   within `2^20` of the mean keep every sum finite for any `count`.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// When samples lie within about `2^-30` of the mean, `m3` and `m4` can fall below the normal
/// `f32` range and may be flushed to zero, so skewness and kurtosis become unreliable.
///
/// For an empty accumulator, returns `count` one, `mean` exactly `value`, and `m2`, `m3` and
/// `m4` zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family online_moments_push
/// @variant type=vec3f
@must_use
public fn online_moments_push_vec3f(
    moments: OnlineMoments_vec3f,
    value: vec3f,
) -> OnlineMoments_vec3f {
    // Start with the sample itself as the mean and zero spread.
    if moments.count == 0u {
        return OnlineMoments_vec3f(1u, value, vec3f(0.0), vec3f(0.0), vec3f(0.0));
    }

    // Shift the mean by `delta / n`. `term` is the new sample's
    // contribution to `m2`: `delta^2 * (n - 1) / n`.
    let n = f32(moments.count + 1u);
    let delta = value - moments.mean;
    let delta_n = delta / n;
    let term = delta * delta_n * f32(moments.count);
    let mean = moments.mean + delta_n;

    // Update the higher sums first, since they use the old lower sums.
    // The factors `(n - 2) / n` and `1 - 3 / n + 3 / n^2` stay in [0, 1],
    // which keeps intermediates within the range of the result.
    let m4 =
        moments.m4 + term * delta * delta * (1.0 - 3.0 / n * (1.0 - 1.0 / n))
        + 6.0 * delta_n * delta_n * moments.m2 - 4.0 * delta_n * moments.m3;
    let m3 = moments.m3 + term * delta * ((n - 2.0) / n) - 3.0 * delta_n * moments.m2;
    let m2 = moments.m2 + term;
    return OnlineMoments_vec3f(moments.count + 1u, mean, m2, m3, m4);
}

/// Returns one accumulator holding the samples of both `a` and `b`.
///
/// Requires:
///
/// - Running `m2`, `m3` and `m4` within the finite `f32` range. `m4` grows with the fourth
///   power of the spread, so far smaller spreads are usable than for `OnlineStats`: samples
///   within `2^20` of the mean keep every sum finite for any `count`.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// When samples lie within about `2^-30` of the mean, `m3` and `m4` can fall below the normal
/// `f32` range and may be flushed to zero, so skewness and kurtosis become unreliable.
///
/// If either side is empty, returns the other unchanged. Otherwise, matches pushing all samples
/// into one accumulator, up to rounding.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family online_moments_merge
/// @variant type=vec3f
@must_use
public fn online_moments_merge_vec3f(
    a: OnlineMoments_vec3f,
    b: OnlineMoments_vec3f,
) -> OnlineMoments_vec3f {
    // Ignore the other fields of an empty summary.
    if a.count == 0u {
        return b;
    }
    if b.count == 0u {
        return a;
    }

    // Express the count ratios as weights in [0, 1], so no intermediate
    // grows with a power of the count.
    let count = a.count + b.count;
    let weight_a = f32(a.count) / f32(count);
    let weight_b = f32(b.count) / f32(count);
    let delta = b.mean - a.mean;
    let delta2 = delta * delta;
    let mean = a.mean + delta * weight_b;

    // Combine each sum, correcting for the difference between the two
    // means. `cross` is `a.count * b.count / count`.
    let cross = f32(a.count) * weight_b;
    let m2 = a.m2 + b.m2 + delta2 * cross;
    let m3 = a.m3 + b.m3 + delta2 * delta * cross * (weight_a - weight_b)
        + 3.0 * delta * (weight_a * b.m2 - weight_b * a.m2);
    let m4 =
        a.m4 + b.m4
        + delta2 * delta2 * cross
        * (weight_a * weight_a - weight_a * weight_b + weight_b * weight_b)
        + 6.0 * delta2 * (weight_a * weight_a * b.m2 + weight_b * weight_b * a.m2)
        + 4.0 * delta * (weight_a * b.m3 - weight_b * a.m3);
    return OnlineMoments_vec3f(count, mean, m2, m3, m4);
}

/// Returns the population skewness, `sqrt(count) * m3 / m2^1.5`. Positive values mean a longer
/// tail above the mean; negative values, below it.
///
/// Returns exactly zero for fewer than two samples or where `m2` is zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family online_moments_skewness
/// @variant type=vec3f
@must_use public fn online_moments_skewness_vec3f(moments: OnlineMoments_vec3f) -> vec3f {
    // `select` evaluates both results, so replace a zero `m2` to keep the
    // discarded division from dividing by zero. Dividing by `m2` twice
    // avoids `m2^1.5`, which can overflow or underflow before the ratio.
    let undefined = (moments.m2 == vec3f(0.0)) | vec3<bool>(moments.count < 2u);
    let m2 = select(moments.m2, vec3f(1.0), undefined);
    let skewness = moments.m3 / m2 * sqrt(f32(moments.count) / m2);
    return select(skewness, vec3f(0.0), undefined);
}

/// Returns the population excess kurtosis, `count * m4 / m2^2 - 3`. It is near zero for samples
/// from a normal distribution; positive values mean heavier tails.
///
/// Returns exactly zero for fewer than two samples or where `m2` is zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family online_moments_excess_kurtosis
/// @variant type=vec3f
@must_use public fn online_moments_excess_kurtosis_vec3f(moments: OnlineMoments_vec3f) -> vec3f {
    // `select` evaluates both results, so replace a zero `m2` to keep the
    // discarded division from dividing by zero. Dividing by `m2` twice
    // avoids `m2^2`, which can overflow or underflow before the ratio.
    let undefined = (moments.m2 == vec3f(0.0)) | vec3<bool>(moments.count < 2u);
    let m2 = select(moments.m2, vec3f(1.0), undefined);
    let kurtosis = moments.m4 / m2 * (f32(moments.count) / m2) - 3.0;
    return select(kurtosis, vec3f(0.0), undefined);
}

/// Returns the `count`, `mean` and `m2` of `moments` as an `OnlineStats` from
/// `nibe::stats::online`, for use with its variance functions.
///
/// @family online_moments_to_stats
/// @variant type=vec3f
@must_use
public fn online_moments_to_stats_vec3f(moments: OnlineMoments_vec3f) -> OnlineStats_vec3f {
    return OnlineStats_vec3f(moments.count, moments.mean, moments.m2);
}

/// Running mean, variance, skewness and kurtosis of a stream of samples.
///
/// Create one with `online_moments_init`, or build one from your own summary values: the fields
/// are public and can be read or set directly.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family OnlineMoments
/// @variant type=vec4f
public struct OnlineMoments_vec4f {
    /// Number of samples. Zero marks an empty accumulator, whose other fields every function
    /// ignores.
    count: u32,

    /// Mean of the samples. It has no statistical meaning while `count` is zero.
    mean: vec4f,

    /// Sum of squared differences between each sample and `mean`, up to rounding.
    m2: vec4f,

    /// Sum of cubed differences between each sample and `mean`, up to rounding.
    m3: vec4f,

    /// Sum of fourth powers of the differences between each sample and `mean`, up to rounding.
    m4: vec4f,
}

/// Returns an empty accumulator, with every field zero.
///
/// @family online_moments_init
/// @variant type=vec4f
@must_use public fn online_moments_init_vec4f() -> OnlineMoments_vec4f {
    return OnlineMoments_vec4f(0u, vec4f(0.0), vec4f(0.0), vec4f(0.0), vec4f(0.0));
}

/// Returns `moments` with `value` added.
///
/// Requires:
///
/// - Running `m2`, `m3` and `m4` within the finite `f32` range. `m4` grows with the fourth
///   power of the spread, so far smaller spreads are usable than for `OnlineStats`: samples
///   within `2^20` of the mean keep every sum finite for any `count`.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// When samples lie within about `2^-30` of the mean, `m3` and `m4` can fall below the normal
/// `f32` range and may be flushed to zero, so skewness and kurtosis become unreliable.
///
/// For an empty accumulator, returns `count` one, `mean` exactly `value`, and `m2`, `m3` and
/// `m4` zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family online_moments_push
/// @variant type=vec4f
@must_use
public fn online_moments_push_vec4f(
    moments: OnlineMoments_vec4f,
    value: vec4f,
) -> OnlineMoments_vec4f {
    // Start with the sample itself as the mean and zero spread.
    if moments.count == 0u {
        return OnlineMoments_vec4f(1u, value, vec4f(0.0), vec4f(0.0), vec4f(0.0));
    }

    // Shift the mean by `delta / n`. `term` is the new sample's
    // contribution to `m2`: `delta^2 * (n - 1) / n`.
    let n = f32(moments.count + 1u);
    let delta = value - moments.mean;
    let delta_n = delta / n;
    let term = delta * delta_n * f32(moments.count);
    let mean = moments.mean + delta_n;

    // Update the higher sums first, since they use the old lower sums.
    // The factors `(n - 2) / n` and `1 - 3 / n + 3 / n^2` stay in [0, 1],
    // which keeps intermediates within the range of the result.
    let m4 =
        moments.m4 + term * delta * delta * (1.0 - 3.0 / n * (1.0 - 1.0 / n))
        + 6.0 * delta_n * delta_n * moments.m2 - 4.0 * delta_n * moments.m3;
    let m3 = moments.m3 + term * delta * ((n - 2.0) / n) - 3.0 * delta_n * moments.m2;
    let m2 = moments.m2 + term;
    return OnlineMoments_vec4f(moments.count + 1u, mean, m2, m3, m4);
}

/// Returns one accumulator holding the samples of both `a` and `b`.
///
/// Requires:
///
/// - Running `m2`, `m3` and `m4` within the finite `f32` range. `m4` grows with the fourth
///   power of the spread, so far smaller spreads are usable than for `OnlineStats`: samples
///   within `2^20` of the mean keep every sum finite for any `count`.
/// - A total `count` of at most `4294967295`. A larger total wraps and corrupts the result.
///
/// Counts above 2^24 = `16777216` may round when converted to `f32`, with relative error
/// below 2^-23.
///
/// When samples lie within about `2^-30` of the mean, `m3` and `m4` can fall below the normal
/// `f32` range and may be flushed to zero, so skewness and kurtosis become unreliable.
///
/// If either side is empty, returns the other unchanged. Otherwise, matches pushing all samples
/// into one accumulator, up to rounding.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family online_moments_merge
/// @variant type=vec4f
@must_use
public fn online_moments_merge_vec4f(
    a: OnlineMoments_vec4f,
    b: OnlineMoments_vec4f,
) -> OnlineMoments_vec4f {
    // Ignore the other fields of an empty summary.
    if a.count == 0u {
        return b;
    }
    if b.count == 0u {
        return a;
    }

    // Express the count ratios as weights in [0, 1], so no intermediate
    // grows with a power of the count.
    let count = a.count + b.count;
    let weight_a = f32(a.count) / f32(count);
    let weight_b = f32(b.count) / f32(count);
    let delta = b.mean - a.mean;
    let delta2 = delta * delta;
    let mean = a.mean + delta * weight_b;

    // Combine each sum, correcting for the difference between the two
    // means. `cross` is `a.count * b.count / count`.
    let cross = f32(a.count) * weight_b;
    let m2 = a.m2 + b.m2 + delta2 * cross;
    let m3 = a.m3 + b.m3 + delta2 * delta * cross * (weight_a - weight_b)
        + 3.0 * delta * (weight_a * b.m2 - weight_b * a.m2);
    let m4 =
        a.m4 + b.m4
        + delta2 * delta2 * cross
        * (weight_a * weight_a - weight_a * weight_b + weight_b * weight_b)
        + 6.0 * delta2 * (weight_a * weight_a * b.m2 + weight_b * weight_b * a.m2)
        + 4.0 * delta * (weight_a * b.m3 - weight_b * a.m3);
    return OnlineMoments_vec4f(count, mean, m2, m3, m4);
}

/// Returns the population skewness, `sqrt(count) * m3 / m2^1.5`. Positive values mean a longer
/// tail above the mean; negative values, below it.
///
/// Returns exactly zero for fewer than two samples or where `m2` is zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family online_moments_skewness
/// @variant type=vec4f
@must_use public fn online_moments_skewness_vec4f(moments: OnlineMoments_vec4f) -> vec4f {
    // `select` evaluates both results, so replace a zero `m2` to keep the
    // discarded division from dividing by zero. Dividing by `m2` twice
    // avoids `m2^1.5`, which can overflow or underflow before the ratio.
    let undefined = (moments.m2 == vec4f(0.0)) | vec4<bool>(moments.count < 2u);
    let m2 = select(moments.m2, vec4f(1.0), undefined);
    let skewness = moments.m3 / m2 * sqrt(f32(moments.count) / m2);
    return select(skewness, vec4f(0.0), undefined);
}

/// Returns the population excess kurtosis, `count * m4 / m2^2 - 3`. It is near zero for samples
/// from a normal distribution; positive values mean heavier tails.
///
/// Returns exactly zero for fewer than two samples or where `m2` is zero.
///
/// Vector components are separate statistics that share one `count`.
///
/// @family online_moments_excess_kurtosis
/// @variant type=vec4f
@must_use public fn online_moments_excess_kurtosis_vec4f(moments: OnlineMoments_vec4f) -> vec4f {
    // `select` evaluates both results, so replace a zero `m2` to keep the
    // discarded division from dividing by zero. Dividing by `m2` twice
    // avoids `m2^2`, which can overflow or underflow before the ratio.
    let undefined = (moments.m2 == vec4f(0.0)) | vec4<bool>(moments.count < 2u);
    let m2 = select(moments.m2, vec4f(1.0), undefined);
    let kurtosis = moments.m4 / m2 * (f32(moments.count) / m2) - 3.0;
    return select(kurtosis, vec4f(0.0), undefined);
}

/// Returns the `count`, `mean` and `m2` of `moments` as an `OnlineStats` from
/// `nibe::stats::online`, for use with its variance functions.
///
/// @family online_moments_to_stats
/// @variant type=vec4f
@must_use
public fn online_moments_to_stats_vec4f(moments: OnlineMoments_vec4f) -> OnlineStats_vec4f {
    return OnlineStats_vec4f(moments.count, moments.mean, moments.m2);
}
