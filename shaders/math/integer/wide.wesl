// Generated from src/shaders/math/integer/wide.wesl.j2. Do not edit.
//! Wide integer arithmetic: results that need more than 32 bits, split into 32-bit words.
//!
//! WGSL keeps only the low 32 bits of a product or sum. These functions also return the
//! bits it drops, which is what you need for 64-bit counters, fixed-point products,
//! multiply-high random generators such as Philox, and overflow-free test references.
//!
//! - `mul_wide` returns the full 64-bit product as `vec2u(lo, hi)`.
//! - `mul_hi` returns only the high 32 bits of the product. Vectors are supported here;
//!   combine it with WGSL's own `a * b`, which already gives the low word.
//! - `add_carry` and `sub_borrow` add or subtract with a carry or borrow word, so multi-word
//!   numbers can be processed one 32-bit word at a time, least significant word first.
//!
//! All two-word results are `vec2u` values. For `mul_wide`, `x` is the low word of the product and
//! `y` is the high word. For `add_carry` and `sub_borrow`, `x` is the 32-bit result word and `y` is
//! the carry or borrow count to pass to the next word, not a high word.

/// Returns the high 32 bits of the full 64-bit product `a * b`, the part that `a * b` discards.
/// Vectors multiply each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Defined for every input; the full product always fits in 64 bits.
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
/// Vectors multiply each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Defined for every input; the full product always fits in 64 bits.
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
/// Vectors multiply each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Defined for every input; the full product always fits in 64 bits.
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
/// Vectors multiply each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Defined for every input; the full product always fits in 64 bits.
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
/// Vectors multiply each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Defined for every input; the full product always fits in 64 bits.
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
/// Vectors multiply each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Defined for every input; the full product always fits in 64 bits.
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
/// Vectors multiply each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Defined for every input; the full product always fits in 64 bits.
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
/// Vectors multiply each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Defined for every input; the full product always fits in 64 bits.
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
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Defined for every input; the full product always fits in 64 bits.
///
/// @family mul_wide
/// @variant type=u32
@must_use public fn mul_wide_u32(a: u32, b: u32) -> vec2u {
    return vec2u(a * b, mul_hi_u32(a, b));
}

/// Returns the full 64-bit two's-complement product `a * b` as `vec2u(lo, hi)`, where `lo` is
/// the low 32 bits and `hi` is the high 32 bits.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Defined for every input; the full product always fits in 64 bits.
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
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Exact for every input: `carry_out` is `0` or `1` when `carry_in` is `0` or `1`, and at most `2`
/// for larger `carry_in` values.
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
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Exact for every input: `borrow_out` is `0` or `1` when `borrow_in` is `0` or `1`, and at most `2`
/// for larger `borrow_in` values.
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
