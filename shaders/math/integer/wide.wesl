// Generated from src/shaders/math/integer/wide.wesl.j2. Do not edit.
//! Wide integer arithmetic: results that need more than 32 bits, split into 32-bit words.
//!
//! WGSL keeps only the low 32 bits of a product or sum. These functions also return the
//! bits it drops, which is what you need for 64-bit counters, [fixed-point](https://en.wikipedia.org/wiki/Fixed-point_arithmetic) products,
//! multiply-high random generators such as [Philox](https://en.wikipedia.org/wiki/Counter-based_random_number_generator), exact geometric predicates, and
//! overflow-free test references.
//!
//! **Word-level helpers**
//!
//! - `mul_hi` returns only the high 32 bits of a 32-bit product. Vectors are supported here;
//!   combine it with WGSL's own `a * b`, which already gives the low word.
//! - `add_carry` and `sub_borrow` add or subtract with a [carry or borrow](https://en.wikipedia.org/wiki/Carry_%28arithmetic%29) word, so multi-word
//!   numbers can be processed one 32-bit word at a time, least significant word first. Their
//!   result is `vec2u(word, carry)`, where `y` is the carry or borrow count to pass to the
//!   next word, not a high word.
//!
//! **64-bit and 128-bit numbers**
//!
//! A 64-bit number is a `vec2u` and a 128-bit number is a `vec4u`, least significant word
//! first: `x` holds bits 0 to 31. Signed numbers use [two's complement](https://en.wikipedia.org/wiki/Two%27s_complement), so the sign is the top
//! bit of the last word.
//!
//! - `mul_wide` returns the full product of two 32-bit or two 64-bit numbers, in twice as
//!   many words.
//! - `add`, `sub`, and `neg` wrap modulo 2^64 or 2^128. Wrapping arithmetic gives the same
//!   bits for signed and unsigned numbers, so the `_i64` and `_i128` versions also serve
//!   unsigned ones.
//! - `cmp` and `sign` return `-1`, `0`, or `1`, and depend on signedness.
//! - `count_leading_zeros_u64` counts zeros before the first `1` in a 64-bit number's
//!   binary representation, starting at the most significant bit.
//! - `i64_from_i32` and `i128_from_i64` [sign-extend](https://en.wikipedia.org/wiki/Sign_extension) to the next size.
//!
//! A 192-bit number is an `Int192`, with a `vec4u` low part and a `vec2u` high part. It
//! holds the product of a 128-bit and a 64-bit number, from `mul_wide_i128_i64`, and sums of
//! such products, from `add_i192`; `sign_i192` reads the result.
//!
//! For example, this returns the sign of `a * b - c * d` exactly for every `i32` input. The
//! products lie in [-2^62, 2^62], so their difference cannot wrap:
//!
//! ```wesl
//! import nibe_gpu::math::integer::wide::{mul_wide_i32, sign_i64, sub_i64};
//!
//! fn sign_of_difference(a: i32, b: i32, c: i32, d: i32) -> i32 {
//!     return sign_i64(sub_i64(mul_wide_i32(a, b), mul_wide_i32(c, d)));
//! }
//! ```

/// Returns the high 32 bits of the full 64-bit product `a * b`, the part that `a * b` discards.
///
/// Inputs are two's-complement signed values, so the high word carries the product's sign:
/// for example, `-1 * 1` returns `-1` and `-2147483648 * -1` returns `0`.
///
/// @family mul_hi
/// @variant type=i32
@must_use public fn mul_hi_i32(a: i32, b: i32) -> i32 {
    // Treat the operands as unsigned, then correct the high word. A negative
    // signed value `s` has the unsigned value `s + 2^32`, so the unsigned product
    // exceeds the signed one by `2^32 * b` for negative `a`, and by `2^32 * a` for
    // negative `b`. Subtracting those, modulo 2^32, gives the signed high word.
    let ua = bitcast<u32>(a);
    let ub = bitcast<u32>(b);
    let unsigned_hi = mul_hi_u32(ua, ub);
    let fix_a = select(0u, ub, a < 0i);
    let fix_b = select(0u, ua, b < 0i);
    return bitcast<i32>(unsigned_hi - fix_a - fix_b);
}

/// Returns the high 32 bits of the full 64-bit product `a * b`, the part that `a * b` discards.
///
/// @family mul_hi
/// @variant type=u32
@must_use public fn mul_hi_u32(a: u32, b: u32) -> u32 {
    // Split each operand into 16-bit halves so every partial product fits in
    // 32 bits: `a * b = p3 * 2^32 + (p1 + p2) * 2^16 + p0`.
    let half_mask = 65535u;
    let half_shift = 16u;
    let a_lo = a & half_mask;
    let a_hi = a >> half_shift;
    let b_lo = b & half_mask;
    let b_hi = b >> half_shift;
    let p0 = a_lo * b_lo;
    let p1 = a_lo * b_hi;
    let p2 = a_hi * b_lo;
    let p3 = a_hi * b_hi;

    // Sum the terms landing in bits `16..31`; at most `3 * 0xFFFF`, so it cannot
    // overflow. Its bits from `16` up carry into the high word.
    let mid = (p0 >> half_shift) + (p1 & half_mask) + (p2 & half_mask);
    return p3 + (p1 >> half_shift) + (p2 >> half_shift) + (mid >> half_shift);
}

/// Returns the high 32 bits of the full 64-bit product `a * b`, the part that `a * b` discards.
///
/// Works on each component separately.
///
/// Inputs are two's-complement signed values, so the high word carries the product's sign:
/// for example, `-1 * 1` returns `-1` and `-2147483648 * -1` returns `0`.
///
/// @family mul_hi
/// @variant type=vec2i
@must_use public fn mul_hi_vec2i(a: vec2i, b: vec2i) -> vec2i {
    // Treat the operands as unsigned, then correct the high word. A negative
    // signed value `s` has the unsigned value `s + 2^32`, so the unsigned product
    // exceeds the signed one by `2^32 * b` for negative `a`, and by `2^32 * a` for
    // negative `b`. Subtracting those, modulo 2^32, gives the signed high word.
    let ua = bitcast<vec2u>(a);
    let ub = bitcast<vec2u>(b);
    let unsigned_hi = mul_hi_vec2u(ua, ub);
    let fix_a = select(vec2u(0u), ub, a < vec2i(0i));
    let fix_b = select(vec2u(0u), ua, b < vec2i(0i));
    return bitcast<vec2i>(unsigned_hi - fix_a - fix_b);
}

/// Returns the high 32 bits of the full 64-bit product `a * b`, the part that `a * b` discards.
///
/// Works on each component separately.
///
/// @family mul_hi
/// @variant type=vec2u
@must_use public fn mul_hi_vec2u(a: vec2u, b: vec2u) -> vec2u {
    // Split each operand into 16-bit halves so every partial product fits in
    // 32 bits: `a * b = p3 * 2^32 + (p1 + p2) * 2^16 + p0`.
    let half_mask = vec2u(65535u);
    let half_shift = vec2u(16u);
    let a_lo = a & half_mask;
    let a_hi = a >> half_shift;
    let b_lo = b & half_mask;
    let b_hi = b >> half_shift;
    let p0 = a_lo * b_lo;
    let p1 = a_lo * b_hi;
    let p2 = a_hi * b_lo;
    let p3 = a_hi * b_hi;

    // Sum the terms landing in bits `16..31`; at most `3 * 0xFFFF`, so it cannot
    // overflow. Its bits from `16` up carry into the high word.
    let mid = (p0 >> half_shift) + (p1 & half_mask) + (p2 & half_mask);
    return p3 + (p1 >> half_shift) + (p2 >> half_shift) + (mid >> half_shift);
}

/// Returns the high 32 bits of the full 64-bit product `a * b`, the part that `a * b` discards.
///
/// Works on each component separately.
///
/// Inputs are two's-complement signed values, so the high word carries the product's sign:
/// for example, `-1 * 1` returns `-1` and `-2147483648 * -1` returns `0`.
///
/// @family mul_hi
/// @variant type=vec3i
@must_use public fn mul_hi_vec3i(a: vec3i, b: vec3i) -> vec3i {
    // Treat the operands as unsigned, then correct the high word. A negative
    // signed value `s` has the unsigned value `s + 2^32`, so the unsigned product
    // exceeds the signed one by `2^32 * b` for negative `a`, and by `2^32 * a` for
    // negative `b`. Subtracting those, modulo 2^32, gives the signed high word.
    let ua = bitcast<vec3u>(a);
    let ub = bitcast<vec3u>(b);
    let unsigned_hi = mul_hi_vec3u(ua, ub);
    let fix_a = select(vec3u(0u), ub, a < vec3i(0i));
    let fix_b = select(vec3u(0u), ua, b < vec3i(0i));
    return bitcast<vec3i>(unsigned_hi - fix_a - fix_b);
}

/// Returns the high 32 bits of the full 64-bit product `a * b`, the part that `a * b` discards.
///
/// Works on each component separately.
///
/// @family mul_hi
/// @variant type=vec3u
@must_use public fn mul_hi_vec3u(a: vec3u, b: vec3u) -> vec3u {
    // Split each operand into 16-bit halves so every partial product fits in
    // 32 bits: `a * b = p3 * 2^32 + (p1 + p2) * 2^16 + p0`.
    let half_mask = vec3u(65535u);
    let half_shift = vec3u(16u);
    let a_lo = a & half_mask;
    let a_hi = a >> half_shift;
    let b_lo = b & half_mask;
    let b_hi = b >> half_shift;
    let p0 = a_lo * b_lo;
    let p1 = a_lo * b_hi;
    let p2 = a_hi * b_lo;
    let p3 = a_hi * b_hi;

    // Sum the terms landing in bits `16..31`; at most `3 * 0xFFFF`, so it cannot
    // overflow. Its bits from `16` up carry into the high word.
    let mid = (p0 >> half_shift) + (p1 & half_mask) + (p2 & half_mask);
    return p3 + (p1 >> half_shift) + (p2 >> half_shift) + (mid >> half_shift);
}

/// Returns the high 32 bits of the full 64-bit product `a * b`, the part that `a * b` discards.
///
/// Works on each component separately.
///
/// Inputs are two's-complement signed values, so the high word carries the product's sign:
/// for example, `-1 * 1` returns `-1` and `-2147483648 * -1` returns `0`.
///
/// @family mul_hi
/// @variant type=vec4i
@must_use public fn mul_hi_vec4i(a: vec4i, b: vec4i) -> vec4i {
    // Treat the operands as unsigned, then correct the high word. A negative
    // signed value `s` has the unsigned value `s + 2^32`, so the unsigned product
    // exceeds the signed one by `2^32 * b` for negative `a`, and by `2^32 * a` for
    // negative `b`. Subtracting those, modulo 2^32, gives the signed high word.
    let ua = bitcast<vec4u>(a);
    let ub = bitcast<vec4u>(b);
    let unsigned_hi = mul_hi_vec4u(ua, ub);
    let fix_a = select(vec4u(0u), ub, a < vec4i(0i));
    let fix_b = select(vec4u(0u), ua, b < vec4i(0i));
    return bitcast<vec4i>(unsigned_hi - fix_a - fix_b);
}

/// Returns the high 32 bits of the full 64-bit product `a * b`, the part that `a * b` discards.
///
/// Works on each component separately.
///
/// @family mul_hi
/// @variant type=vec4u
@must_use public fn mul_hi_vec4u(a: vec4u, b: vec4u) -> vec4u {
    // Split each operand into 16-bit halves so every partial product fits in
    // 32 bits: `a * b = p3 * 2^32 + (p1 + p2) * 2^16 + p0`.
    let half_mask = vec4u(65535u);
    let half_shift = vec4u(16u);
    let a_lo = a & half_mask;
    let a_hi = a >> half_shift;
    let b_lo = b & half_mask;
    let b_hi = b >> half_shift;
    let p0 = a_lo * b_lo;
    let p1 = a_lo * b_hi;
    let p2 = a_hi * b_lo;
    let p3 = a_hi * b_hi;

    // Sum the terms landing in bits `16..31`; at most `3 * 0xFFFF`, so it cannot
    // overflow. Its bits from `16` up carry into the high word.
    let mid = (p0 >> half_shift) + (p1 & half_mask) + (p2 & half_mask);
    return p3 + (p1 >> half_shift) + (p2 >> half_shift) + (mid >> half_shift);
}

/// Returns the full 64-bit product `a * b` as `vec2u(lo, hi)`, where `lo` is the low 32 bits
/// (the same as `a * b`) and `hi` is the high 32 bits.
///
/// @family mul_wide
/// @variant type=u32
@must_use public fn mul_wide_u32(a: u32, b: u32) -> vec2u {
    return vec2u(a * b, mul_hi_u32(a, b));
}

/// Returns the full 64-bit two's-complement product `a * b` as `vec2u(lo, hi)`, where `lo` is
/// the low 32 bits and `hi` is the high 32 bits.
///
/// Both words are returned as raw bits in a `vec2u`. Use `bitcast<i32>(result.y)` to read the
/// signed high word, which is negative exactly when the product is negative. For example,
/// `-1 * 1` returns `vec2u(0xFFFFFFFF, 0xFFFFFFFF)`, the 64-bit pattern of `-1`.
///
/// @family mul_wide
/// @variant type=i32
@must_use public fn mul_wide_i32(a: i32, b: i32) -> vec2u {
    // Unsigned multiplication gives the same low 32 bits as signed multiplication.
    let lo = bitcast<u32>(a) * bitcast<u32>(b);
    return vec2u(lo, bitcast<u32>(mul_hi_i32(a, b)));
}

/// Returns `a + b + carry_in` as `vec2u(sum, carry_out)`, where `sum` is the low 32 bits of the
/// total and `carry_out` is the number of times it wrapped past 2^32.
///
/// To add multi-word numbers, call this once per word, least significant first, passing
/// each call's `carry_out` as the next call's `carry_in`, and `0` for the first word.
///
/// `carry_out` is `0` or `1` when `carry_in` is `0` or `1`, and at most `2` for larger
/// `carry_in` values.
///
/// @family add_carry
/// @variant type=u32
@must_use public fn add_carry_u32(a: u32, b: u32, carry_in: u32) -> vec2u {
    // Unsigned addition wrapped exactly when the result is smaller than an operand.
    let partial = a + b;
    let sum = partial + carry_in;
    let carry_out = select(0u, 1u, partial < a) + select(0u, 1u, sum < partial);
    return vec2u(sum, carry_out);
}

/// Returns `a - b - borrow_in` as `vec2u(difference, borrow_out)`, where `difference` is the low
/// 32 bits of the result and `borrow_out` is the number of times 2^32 had to be borrowed to
/// keep it nonnegative. That is, `a - b - borrow_in = difference - borrow_out * 2^32`.
///
/// To subtract multi-word numbers, call this once per word, least significant first,
/// passing each call's `borrow_out` as the next call's `borrow_in`, and `0` for the first word.
///
/// `borrow_out` is `0` or `1` when `borrow_in` is `0` or `1`, and at most `2` for larger
/// `borrow_in` values.
///
/// @family sub_borrow
/// @variant type=u32
@must_use public fn sub_borrow_u32(a: u32, b: u32, borrow_in: u32) -> vec2u {
    // Unsigned subtraction wrapped exactly when the subtrahend is larger.
    let partial = a - b;
    let difference = partial - borrow_in;
    let borrow_out = select(0u, 1u, b > a) + select(0u, 1u, borrow_in > partial);
    return vec2u(difference, borrow_out);
}

/// Returns the signed 64-bit value of `value`, sign-extended to `vec2u(lo, hi)`.
///
@must_use public fn i64_from_i32(value: i32) -> vec2u {
    return vec2u(bitcast<u32>(value), select(0u, 0xFFFFFFFFu, value < 0i));
}

/// Returns the signed 64-bit `value` sign-extended to a signed 128-bit `vec4u`.
///
@must_use public fn i128_from_i64(value: vec2u) -> vec4u {
    let extension = select(0u, 0xFFFFFFFFu, bitcast<i32>(value.y) < 0i);
    return vec4u(value, extension, extension);
}

/// Returns `a + b` for 64-bit numbers, wrapping modulo 2^64.
///
/// Gives the same bits for signed and unsigned operands. A signed sum outside
/// [-2^63, 2^63) wraps to the other end of the range.
///
@must_use public fn add_i64(a: vec2u, b: vec2u) -> vec2u {
    let low = add_carry_u32(a.x, b.x, 0u);
    return vec2u(low.x, a.y + b.y + low.y);
}

/// Returns `a - b` for 64-bit numbers, wrapping modulo 2^64.
///
/// Gives the same bits for signed and unsigned operands. A signed difference
/// outside [-2^63, 2^63) wraps to the other end of the range.
///
@must_use public fn sub_i64(a: vec2u, b: vec2u) -> vec2u {
    let low = sub_borrow_u32(a.x, b.x, 0u);
    return vec2u(low.x, a.y - b.y - low.y);
}

/// Returns `-value` for a signed 64-bit number, wrapping modulo 2^64.
///
/// The minimum, -2^63, has no positive counterpart and is returned unchanged.
///
@must_use public fn neg_i64(value: vec2u) -> vec2u {
    return sub_i64(vec2u(0u), value);
}

/// Returns `-1`, `0`, or `1` as the signed 64-bit `a` is less than, equal to,
/// or greater than `b`.
///
/// Use `cmp_u64` for unsigned numbers.
///
@must_use public fn cmp_i64(a: vec2u, b: vec2u) -> i32 {
    // The high words decide with their signs; equal high words fall back to the
    // low words, which are unsigned.
    let a_hi = bitcast<i32>(a.y);
    let b_hi = bitcast<i32>(b.y);
    let same_hi = a.y == b.y;
    let greater = a_hi > b_hi || (same_hi && a.x > b.x);
    let less = a_hi < b_hi || (same_hi && a.x < b.x);
    return select(0i, 1i, greater) - select(0i, 1i, less);
}

/// Returns `-1`, `0`, or `1` as the unsigned 64-bit `a` is less than, equal to,
/// or greater than `b`.
///
/// Use `cmp_i64` for signed numbers.
///
@must_use public fn cmp_u64(a: vec2u, b: vec2u) -> i32 {
    let same_hi = a.y == b.y;
    let greater = a.y > b.y || (same_hi && a.x > b.x);
    let less = a.y < b.y || (same_hi && a.x < b.x);
    return select(0i, 1i, greater) - select(0i, 1i, less);
}

/// Returns the number of consecutive zero bits before the first `1`, starting
/// at the most significant bit of the unsigned 64-bit `value`.
///
/// Pass the low 32 bits in `value.x` and the high 32 bits in `value.y`.
/// The result ranges from `0` to `64`; zero gives `64`.
/// For example, `vec2u(1u, 0u)` gives `63` and `vec2u(0u, 1u)` gives `31`.
/// Use WGSL's `countLeadingZeros` for a single 32-bit number.
///
@must_use public fn count_leading_zeros_u64(value: vec2u) -> u32 {
    return select(32u + countLeadingZeros(value.x), countLeadingZeros(value.y), value.y != 0u);
}

/// Returns `-1`, `0`, or `1` as the signed 64-bit `value` is negative, zero,
/// or positive.
///
@must_use public fn sign_i64(value: vec2u) -> i32 {
    let nonzero = select(0i, 1i, (value.x | value.y) != 0u);
    return select(nonzero, -1i, bitcast<i32>(value.y) < 0i);
}

/// Returns the full 128-bit product of the unsigned 64-bit `a` and `b`.
///
@must_use public fn mul_wide_u64(a: vec2u, b: vec2u) -> vec4u {
    // Schoolbook multiplication: four 64-bit partial products, one per pair of
    // words, summed by column with carries.
    let p00 = mul_wide_u32(a.x, b.x);
    let p01 = mul_wide_u32(a.x, b.y);
    let p10 = mul_wide_u32(a.y, b.x);
    let p11 = mul_wide_u32(a.y, b.y);

    // Word 1 sums three terms and can carry up to 2 into word 2.
    let w1_first = add_carry_u32(p00.y, p01.x, 0u);
    let w1 = add_carry_u32(w1_first.x, p10.x, 0u);
    let carry1 = w1_first.y + w1.y;

    // Word 2 likewise; the product fits in 128 bits, so word 3 takes the last
    // carry without wrapping.
    let w2_first = add_carry_u32(p01.y, p10.y, carry1);
    let w2 = add_carry_u32(w2_first.x, p11.x, 0u);
    let carry2 = w2_first.y + w2.y;
    return vec4u(p00.x, w1.x, w2.x, p11.y + carry2);
}

/// Returns the full 128-bit two's-complement product of the signed 64-bit `a`
/// and `b`.
///
/// The product is exact for every input: it lies in [-2^126 + 2^63, 2^126].
///
@must_use public fn mul_wide_i64(a: vec2u, b: vec2u) -> vec4u {
    // Multiply the bit patterns as unsigned, then correct the high half: a
    // negative signed value `s` has the unsigned value `s + 2^64`, so the
    // unsigned product exceeds the signed one by `2^64 * b` for negative `a`, and
    // by `2^64 * a` for negative `b`.
    let product = mul_wide_u64(a, b);
    let fix_a = select(vec2u(0u), b, bitcast<i32>(a.y) < 0i);
    let fix_b = select(vec2u(0u), a, bitcast<i32>(b.y) < 0i);
    let high = sub_i64(sub_i64(product.zw, fix_a), fix_b);
    return vec4u(product.xy, high);
}

/// Returns `a + b` for 128-bit numbers, wrapping modulo 2^128.
///
/// Gives the same bits for signed and unsigned operands. A signed sum outside
/// [-2^127, 2^127) wraps to the other end of the range.
///
@must_use public fn add_i128(a: vec4u, b: vec4u) -> vec4u {
    let w0 = add_carry_u32(a.x, b.x, 0u);
    let w1 = add_carry_u32(a.y, b.y, w0.y);
    let w2 = add_carry_u32(a.z, b.z, w1.y);
    return vec4u(w0.x, w1.x, w2.x, a.w + b.w + w2.y);
}

/// Returns `a - b` for 128-bit numbers, wrapping modulo 2^128.
///
/// Gives the same bits for signed and unsigned operands. A signed difference
/// outside [-2^127, 2^127) wraps to the other end of the range.
///
@must_use public fn sub_i128(a: vec4u, b: vec4u) -> vec4u {
    let w0 = sub_borrow_u32(a.x, b.x, 0u);
    let w1 = sub_borrow_u32(a.y, b.y, w0.y);
    let w2 = sub_borrow_u32(a.z, b.z, w1.y);
    return vec4u(w0.x, w1.x, w2.x, a.w - b.w - w2.y);
}

/// Returns `-value` for a signed 128-bit number, wrapping modulo 2^128.
///
/// The minimum, -2^127, has no positive counterpart and is returned unchanged.
///
@must_use public fn neg_i128(value: vec4u) -> vec4u {
    return sub_i128(vec4u(0u), value);
}

/// Returns `-1`, `0`, or `1` as the signed 128-bit `value` is negative, zero,
/// or positive.
///
@must_use public fn sign_i128(value: vec4u) -> i32 {
    let nonzero = select(0i, 1i, any(value != vec4u(0u)));
    return select(nonzero, -1i, bitcast<i32>(value.w) < 0i);
}

/// A signed 192-bit two's-complement number.
public struct Int192 {
    /// Bits 0 to 127, least significant word first.
    low: vec4u,

    /// Bits 128 to 191, least significant word first. The top bit is the sign.
    high: vec2u,
}

/// Returns the full 192-bit two's-complement product of the signed 128-bit `a`
/// and the signed 64-bit `b`.
///
/// The product is exact for every input: it lies within [-2^190, 2^190].
///
@must_use public fn mul_wide_i128_i64(a: vec4u, b: vec2u) -> Int192 {
    // Multiply the bit patterns as unsigned, in two 64-bit halves of `a`: the
    // high half's product lands 64 bits up.
    let low_half = mul_wide_u64(a.xy, b);
    let high_half = mul_wide_u64(a.zw, b);
    let upper = add_i128(vec4u(low_half.zw, 0u, 0u), high_half);

    // Correct for signs, modulo 2^192: a negative `a` has the unsigned value
    // `a + 2^128`, adding `2^128 * b`, and a negative `b` has the unsigned value
    // `b + 2^64`, adding `2^64 * a`.
    let fix_b = select(vec4u(0u), a, bitcast<i32>(b.y) < 0i);
    let fix_a = select(vec2u(0u), b, bitcast<i32>(a.w) < 0i);
    let corrected = sub_i128(sub_i128(upper, fix_b), vec4u(0u, 0u, fix_a));
    return Int192(vec4u(low_half.xy, corrected.xy), corrected.zw);
}

/// Returns `a + b` for 192-bit numbers, wrapping modulo 2^192.
///
/// Gives the same bits for signed and unsigned operands. A signed sum outside
/// [-2^191, 2^191) wraps to the other end of the range.
///
@must_use public fn add_i192(a: Int192, b: Int192) -> Int192 {
    let w0 = add_carry_u32(a.low.x, b.low.x, 0u);
    let w1 = add_carry_u32(a.low.y, b.low.y, w0.y);
    let w2 = add_carry_u32(a.low.z, b.low.z, w1.y);
    let w3 = add_carry_u32(a.low.w, b.low.w, w2.y);
    let w4 = add_carry_u32(a.high.x, b.high.x, w3.y);
    return Int192(vec4u(w0.x, w1.x, w2.x, w3.x), vec2u(w4.x, a.high.y + b.high.y + w4.y));
}

/// Returns `-1`, `0`, or `1` as the signed 192-bit `value` is negative, zero,
/// or positive.
///
@must_use public fn sign_i192(value: Int192) -> i32 {
    let nonzero = any(value.low != vec4u(0u)) || any(value.high != vec2u(0u));
    return select(select(0i, 1i, nonzero), -1i, bitcast<i32>(value.high.y) < 0i);
}
