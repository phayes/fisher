// Generated from src/shaders/math/integer/order.wesl.j2. Do not edit.
//! Exact orderings of integer values: `cmp_ratio_u32` compares two fractions,
//! and `cmp_lexicographic` compares integer vectors component by component.
//!
//! Each returns `-1`, `0`, or `1` as its first argument comes before, ties
//! with, or comes after its second. Combine them to build a strict order, for
//! example a priority that falls back on grid coordinates when it ties:
//!
//! ```wesl
//! import nibe_gpu::math::integer::order::{cmp_lexicographic_vec2i, cmp_ratio_u32};
//!
//! let order = cmp_ratio_u32(rank_a, weight_a, rank_b, weight_b);
//! let full_order = select(cmp_lexicographic_vec2i(cell_a, cell_b), order, order != 0i);
//! ```

import nibe_gpu::math::integer::wide::{cmp_u64, mul_wide_u32};

/// Returns `-1`, `0`, or `1` as the fraction `num_a / den_a` is smaller than,
/// equal to, or larger than `num_b / den_b`.
///
/// The comparison is exact for every input. Pass each fraction’s numerator
/// and denominator separately; no division is needed. Equal fractions such
/// as `1 / 2` and `2 / 4` return `0`.
///
/// A zero denominator represents an infinite fraction, including `0 / 0`.
/// It sorts after every fraction with a nonzero denominator and ties with
/// every other fraction whose denominator is zero.
///
/// For example, to give priority to the candidate with the smaller
/// `rank / weight`, where weight `0` sorts after every nonzero weight, use
/// `cmp_ratio_u32(rank_a, weight_a, rank_b, weight_b) < 0i`. A larger weight
/// never lowers a candidate’s priority for a fixed rank. With uniformly random
/// ranks, a candidate with twice another's weight comes first with probability close
/// to 3/4, not 2/3: priority grows with weight, but not in proportion to it.
///
@must_use public fn cmp_ratio_u32(num_a: u32, den_a: u32, num_b: u32, den_b: u32) -> i32 {
    // Handle zero denominators before cross-multiplying, including 0 / 0.
    let a_infinite = den_a == 0u;
    let b_infinite = den_b == 0u;
    if a_infinite || b_infinite {
        return select(0i, 1i, a_infinite) - select(0i, 1i, b_infinite);
    }

    // Compare num_a * den_b with num_b * den_a exactly; each fits in 64 bits.
    return cmp_u64(mul_wide_u32(num_a, den_b), mul_wide_u32(num_b, den_a));
}

/// Returns `-1`, `0`, or `1` as `a` comes before, ties with, or comes after
/// `b` in [lexicographic order](https://en.wikipedia.org/wiki/Lexicographic_order): `x` first, then `y`.
///
/// The first differing component determines the order: the smaller value
/// comes first, compared as signed integers. The result is `0` only when
/// `a` equals `b`.
///
/// To break a tie in an existing comparison `order`, compare grid cells only
/// when `order` is `0`:
/// `select(cmp_lexicographic_vec2i(cell_a, cell_b), order, order != 0i)`.
///
/// @family cmp_lexicographic
/// @variant type=vec2i
@must_use public fn cmp_lexicographic_vec2i(a: vec2i, b: vec2i) -> i32 {
    // Start with the last component’s comparison. Each earlier difference
    // overrides it, so the first differing component determines the result.
    let order = select(vec2i(0i), vec2i(1i), a > b) - select(vec2i(0i), vec2i(1i), a < b);
    var result = order.y;
    result = select(result, order.x, order.x != 0i);
    return result;
}

/// Returns `-1`, `0`, or `1` as `a` comes before, ties with, or comes after
/// `b` in [lexicographic order](https://en.wikipedia.org/wiki/Lexicographic_order): `x` first, then `y`.
///
/// The first differing component determines the order: the smaller value
/// comes first. The result is `0` only when
/// `a` equals `b`.
///
/// To break a tie in an existing comparison `order`, compare grid cells only
/// when `order` is `0`:
/// `select(cmp_lexicographic_vec2u(cell_a, cell_b), order, order != 0i)`.
///
/// @family cmp_lexicographic
/// @variant type=vec2u
@must_use public fn cmp_lexicographic_vec2u(a: vec2u, b: vec2u) -> i32 {
    // Start with the last component’s comparison. Each earlier difference
    // overrides it, so the first differing component determines the result.
    let order = select(vec2i(0i), vec2i(1i), a > b) - select(vec2i(0i), vec2i(1i), a < b);
    var result = order.y;
    result = select(result, order.x, order.x != 0i);
    return result;
}

/// Returns `-1`, `0`, or `1` as `a` comes before, ties with, or comes after
/// `b` in [lexicographic order](https://en.wikipedia.org/wiki/Lexicographic_order): `x` first, then `y`, then `z`.
///
/// The first differing component determines the order: the smaller value
/// comes first, compared as signed integers. The result is `0` only when
/// `a` equals `b`.
///
/// To break a tie in an existing comparison `order`, compare grid cells only
/// when `order` is `0`:
/// `select(cmp_lexicographic_vec3i(cell_a, cell_b), order, order != 0i)`.
///
/// @family cmp_lexicographic
/// @variant type=vec3i
@must_use public fn cmp_lexicographic_vec3i(a: vec3i, b: vec3i) -> i32 {
    // Start with the last component’s comparison. Each earlier difference
    // overrides it, so the first differing component determines the result.
    let order = select(vec3i(0i), vec3i(1i), a > b) - select(vec3i(0i), vec3i(1i), a < b);
    var result = order.z;
    result = select(result, order.y, order.y != 0i);
    result = select(result, order.x, order.x != 0i);
    return result;
}

/// Returns `-1`, `0`, or `1` as `a` comes before, ties with, or comes after
/// `b` in [lexicographic order](https://en.wikipedia.org/wiki/Lexicographic_order): `x` first, then `y`, then `z`.
///
/// The first differing component determines the order: the smaller value
/// comes first. The result is `0` only when
/// `a` equals `b`.
///
/// To break a tie in an existing comparison `order`, compare grid cells only
/// when `order` is `0`:
/// `select(cmp_lexicographic_vec3u(cell_a, cell_b), order, order != 0i)`.
///
/// @family cmp_lexicographic
/// @variant type=vec3u
@must_use public fn cmp_lexicographic_vec3u(a: vec3u, b: vec3u) -> i32 {
    // Start with the last component’s comparison. Each earlier difference
    // overrides it, so the first differing component determines the result.
    let order = select(vec3i(0i), vec3i(1i), a > b) - select(vec3i(0i), vec3i(1i), a < b);
    var result = order.z;
    result = select(result, order.y, order.y != 0i);
    result = select(result, order.x, order.x != 0i);
    return result;
}

/// Returns `-1`, `0`, or `1` as `a` comes before, ties with, or comes after
/// `b` in [lexicographic order](https://en.wikipedia.org/wiki/Lexicographic_order): `x` first, then `y`, then `z`, then `w`.
///
/// The first differing component determines the order: the smaller value
/// comes first, compared as signed integers. The result is `0` only when
/// `a` equals `b`.
///
/// To break a tie in an existing comparison `order`, compare grid cells only
/// when `order` is `0`:
/// `select(cmp_lexicographic_vec4i(cell_a, cell_b), order, order != 0i)`.
///
/// @family cmp_lexicographic
/// @variant type=vec4i
@must_use public fn cmp_lexicographic_vec4i(a: vec4i, b: vec4i) -> i32 {
    // Start with the last component’s comparison. Each earlier difference
    // overrides it, so the first differing component determines the result.
    let order = select(vec4i(0i), vec4i(1i), a > b) - select(vec4i(0i), vec4i(1i), a < b);
    var result = order.w;
    result = select(result, order.z, order.z != 0i);
    result = select(result, order.y, order.y != 0i);
    result = select(result, order.x, order.x != 0i);
    return result;
}

/// Returns `-1`, `0`, or `1` as `a` comes before, ties with, or comes after
/// `b` in [lexicographic order](https://en.wikipedia.org/wiki/Lexicographic_order): `x` first, then `y`, then `z`, then `w`.
///
/// The first differing component determines the order: the smaller value
/// comes first. The result is `0` only when
/// `a` equals `b`.
///
/// To break a tie in an existing comparison `order`, compare grid cells only
/// when `order` is `0`:
/// `select(cmp_lexicographic_vec4u(cell_a, cell_b), order, order != 0i)`.
///
/// @family cmp_lexicographic
/// @variant type=vec4u
@must_use public fn cmp_lexicographic_vec4u(a: vec4u, b: vec4u) -> i32 {
    // Start with the last component’s comparison. Each earlier difference
    // overrides it, so the first differing component determines the result.
    let order = select(vec4i(0i), vec4i(1i), a > b) - select(vec4i(0i), vec4i(1i), a < b);
    var result = order.w;
    result = select(result, order.z, order.z != 0i);
    result = select(result, order.y, order.y != 0i);
    result = select(result, order.x, order.x != 0i);
    return result;
}
