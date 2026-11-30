// Generated from src/shaders/bits/float/ordered.wesl.j2. Do not edit.
//! Order-preserving integer encoding of `f32` values: `encode_ordered` and `decode_ordered`.
//!
//! `encode_ordered` turns a float into a `u32` key whose unsigned integer order follows the
//! float's numeric order: for normal values, or any inputs that keep their bits, `a < b`
//! implies `encode(a) < encode(b)`. Keys like this let
//! integer-only tools work on floats: `atomicMin` and `atomicMax` on `u32` storage, or a radix
//! sort over the key's bits. `decode_ordered` turns a key back into the original float.
//!
//! The key transform itself is exact: it rearranges bit patterns and does no arithmetic.
//! Passing values through `f32` is not always exact, though. WGSL lets an implementation
//! flush a subnormal to zero when `bitcast` reinterprets it, and lets it ignore the sign of
//! a zero. Normal values always keep their bits; subnormals and zeros may not. Each
//! function's contract spells out what that means for its result.

/// Encodes `value` as an unsigned key whose integer order follows numeric order.
/// Vectors encode each component separately.
///
/// When two inputs keep their bits, `a < b` implies that the key for `a` is less than the key
/// for `b`, and equal keys mean identical bits. Negative zero and positive zero get two
/// different, adjacent keys: `-0.0` encodes to `0x7fffffff`, just below `+0.0` at `0x80000000`.
/// Sorting keys therefore puts `-0.0` before `+0.0`, even though the two compare equal as
/// floats. Negative values that keep their bits encode below `0x80000000`, and positive
/// values at or above it. Keys of finite values lie in `0x00800000` through `0xff7fffff` inclusive.
///
/// Normal values always keep their bits, so their keys are exact and strictly ordered.
/// WGSL lets an implementation flush a subnormal to zero and ignore the sign of a zero.
/// A subnormal therefore encodes either to its own key or to one of the two zero keys,
/// and a zero encodes to either zero key. Zeros and subnormals still encode above every
/// negative normal value and below every positive one, but their order among themselves
/// is not guaranteed.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite inputs. Infinities and NaNs are outside the supported domain: WGSL lets
/// implementations assume runtime `f32` values are finite, so their bits are not guaranteed
/// to reach this function intact, and no key or order is promised for them. Keys outside
/// the finite range above are never produced from a finite value, so they can serve as
/// sentinels: `0x00000000` sorts below every finite key and `0xffffffff` above.
///
/// @family encode_ordered
/// @variant type=f32
@must_use public fn encode_ordered_f32(value: f32) -> u32 {
    // Flip every bit of a negative value, which reverses the order of negative
    // magnitudes and moves them below the positives. Set only the sign bit of a
    // nonnegative value, which moves it above every negative key.
    let bits = bitcast<u32>(value);
    let negative = (bits >> 31u) == 1u;
    return select(bits | 2147483648u, ~bits, negative);
}

/// Encodes `value` as an unsigned key whose integer order follows numeric order.
/// Vectors encode each component separately.
///
/// When two inputs keep their bits, `a < b` implies that the key for `a` is less than the key
/// for `b`, and equal keys mean identical bits. Negative zero and positive zero get two
/// different, adjacent keys: `-0.0` encodes to `0x7fffffff`, just below `+0.0` at `0x80000000`.
/// Sorting keys therefore puts `-0.0` before `+0.0`, even though the two compare equal as
/// floats. Negative values that keep their bits encode below `0x80000000`, and positive
/// values at or above it. Keys of finite values lie in `0x00800000` through `0xff7fffff` inclusive.
///
/// Normal values always keep their bits, so their keys are exact and strictly ordered.
/// WGSL lets an implementation flush a subnormal to zero and ignore the sign of a zero.
/// A subnormal therefore encodes either to its own key or to one of the two zero keys,
/// and a zero encodes to either zero key. Zeros and subnormals still encode above every
/// negative normal value and below every positive one, but their order among themselves
/// is not guaranteed.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite inputs. Infinities and NaNs are outside the supported domain: WGSL lets
/// implementations assume runtime `f32` values are finite, so their bits are not guaranteed
/// to reach this function intact, and no key or order is promised for them. Keys outside
/// the finite range above are never produced from a finite value, so they can serve as
/// sentinels: `0x00000000` sorts below every finite key and `0xffffffff` above.
///
/// @family encode_ordered
/// @variant type=vec2f
@must_use public fn encode_ordered_vec2f(value: vec2f) -> vec2u {
    // Flip every bit of a negative value, which reverses the order of negative
    // magnitudes and moves them below the positives. Set only the sign bit of a
    // nonnegative value, which moves it above every negative key.
    let bits = bitcast<vec2u>(value);
    let negative = (bits >> vec2u(31u)) == vec2u(1u);
    return select(bits | vec2u(2147483648u), ~bits, negative);
}

/// Encodes `value` as an unsigned key whose integer order follows numeric order.
/// Vectors encode each component separately.
///
/// When two inputs keep their bits, `a < b` implies that the key for `a` is less than the key
/// for `b`, and equal keys mean identical bits. Negative zero and positive zero get two
/// different, adjacent keys: `-0.0` encodes to `0x7fffffff`, just below `+0.0` at `0x80000000`.
/// Sorting keys therefore puts `-0.0` before `+0.0`, even though the two compare equal as
/// floats. Negative values that keep their bits encode below `0x80000000`, and positive
/// values at or above it. Keys of finite values lie in `0x00800000` through `0xff7fffff` inclusive.
///
/// Normal values always keep their bits, so their keys are exact and strictly ordered.
/// WGSL lets an implementation flush a subnormal to zero and ignore the sign of a zero.
/// A subnormal therefore encodes either to its own key or to one of the two zero keys,
/// and a zero encodes to either zero key. Zeros and subnormals still encode above every
/// negative normal value and below every positive one, but their order among themselves
/// is not guaranteed.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite inputs. Infinities and NaNs are outside the supported domain: WGSL lets
/// implementations assume runtime `f32` values are finite, so their bits are not guaranteed
/// to reach this function intact, and no key or order is promised for them. Keys outside
/// the finite range above are never produced from a finite value, so they can serve as
/// sentinels: `0x00000000` sorts below every finite key and `0xffffffff` above.
///
/// @family encode_ordered
/// @variant type=vec3f
@must_use public fn encode_ordered_vec3f(value: vec3f) -> vec3u {
    // Flip every bit of a negative value, which reverses the order of negative
    // magnitudes and moves them below the positives. Set only the sign bit of a
    // nonnegative value, which moves it above every negative key.
    let bits = bitcast<vec3u>(value);
    let negative = (bits >> vec3u(31u)) == vec3u(1u);
    return select(bits | vec3u(2147483648u), ~bits, negative);
}

/// Encodes `value` as an unsigned key whose integer order follows numeric order.
/// Vectors encode each component separately.
///
/// When two inputs keep their bits, `a < b` implies that the key for `a` is less than the key
/// for `b`, and equal keys mean identical bits. Negative zero and positive zero get two
/// different, adjacent keys: `-0.0` encodes to `0x7fffffff`, just below `+0.0` at `0x80000000`.
/// Sorting keys therefore puts `-0.0` before `+0.0`, even though the two compare equal as
/// floats. Negative values that keep their bits encode below `0x80000000`, and positive
/// values at or above it. Keys of finite values lie in `0x00800000` through `0xff7fffff` inclusive.
///
/// Normal values always keep their bits, so their keys are exact and strictly ordered.
/// WGSL lets an implementation flush a subnormal to zero and ignore the sign of a zero.
/// A subnormal therefore encodes either to its own key or to one of the two zero keys,
/// and a zero encodes to either zero key. Zeros and subnormals still encode above every
/// negative normal value and below every positive one, but their order among themselves
/// is not guaranteed.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires finite inputs. Infinities and NaNs are outside the supported domain: WGSL lets
/// implementations assume runtime `f32` values are finite, so their bits are not guaranteed
/// to reach this function intact, and no key or order is promised for them. Keys outside
/// the finite range above are never produced from a finite value, so they can serve as
/// sentinels: `0x00000000` sorts below every finite key and `0xffffffff` above.
///
/// @family encode_ordered
/// @variant type=vec4f
@must_use public fn encode_ordered_vec4f(value: vec4f) -> vec4u {
    // Flip every bit of a negative value, which reverses the order of negative
    // magnitudes and moves them below the positives. Set only the sign bit of a
    // nonnegative value, which moves it above every negative key.
    let bits = bitcast<vec4u>(value);
    let negative = (bits >> vec4u(31u)) == vec4u(1u);
    return select(bits | vec4u(2147483648u), ~bits, negative);
}

/// Decodes a key from `encode_ordered` back into its float value.
/// Vectors decode each component separately.
///
/// For a normal value, `decode_ordered(encode_ordered(value))` returns the exact bits of
/// `value`. Keys of negative normal values lie below `0x80000000` and keys of positive normal
/// values above it, so the sign of a decoded normal value follows its key.
///
/// WGSL lets an implementation flush a subnormal to zero and ignore the sign of a zero. A
/// key for a subnormal therefore decodes either to that subnormal or to a zero of either
/// sign, and a key for a zero decodes to a zero of either sign.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires keys produced by `encode_ordered` from finite values. Other keys decode to the
/// bits of an infinity or NaN, which are outside the supported domain: WGSL does not
/// guarantee that such an `f32` result keeps its bits.
///
/// @family decode_ordered
/// @variant type=f32
@must_use public fn decode_ordered_f32(key: u32) -> f32 {
    // Keys with the top bit set came from nonnegative values: clear that bit.
    // The rest came from negative values: flip every bit back.
    let nonnegative = (key >> 31u) == 1u;
    return bitcast<f32>(select(~key, key & 2147483647u, nonnegative));
}

/// Decodes a key from `encode_ordered` back into its float value.
/// Vectors decode each component separately.
///
/// For a normal value, `decode_ordered(encode_ordered(value))` returns the exact bits of
/// `value`. Keys of negative normal values lie below `0x80000000` and keys of positive normal
/// values above it, so the sign of a decoded normal value follows its key.
///
/// WGSL lets an implementation flush a subnormal to zero and ignore the sign of a zero. A
/// key for a subnormal therefore decodes either to that subnormal or to a zero of either
/// sign, and a key for a zero decodes to a zero of either sign.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires keys produced by `encode_ordered` from finite values. Other keys decode to the
/// bits of an infinity or NaN, which are outside the supported domain: WGSL does not
/// guarantee that such an `f32` result keeps its bits.
///
/// @family decode_ordered
/// @variant type=vec2f
@must_use public fn decode_ordered_vec2f(key: vec2u) -> vec2f {
    // Keys with the top bit set came from nonnegative values: clear that bit.
    // The rest came from negative values: flip every bit back.
    let nonnegative = (key >> vec2u(31u)) == vec2u(1u);
    return bitcast<vec2f>(select(~key, key & vec2u(2147483647u), nonnegative));
}

/// Decodes a key from `encode_ordered` back into its float value.
/// Vectors decode each component separately.
///
/// For a normal value, `decode_ordered(encode_ordered(value))` returns the exact bits of
/// `value`. Keys of negative normal values lie below `0x80000000` and keys of positive normal
/// values above it, so the sign of a decoded normal value follows its key.
///
/// WGSL lets an implementation flush a subnormal to zero and ignore the sign of a zero. A
/// key for a subnormal therefore decodes either to that subnormal or to a zero of either
/// sign, and a key for a zero decodes to a zero of either sign.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires keys produced by `encode_ordered` from finite values. Other keys decode to the
/// bits of an infinity or NaN, which are outside the supported domain: WGSL does not
/// guarantee that such an `f32` result keeps its bits.
///
/// @family decode_ordered
/// @variant type=vec3f
@must_use public fn decode_ordered_vec3f(key: vec3u) -> vec3f {
    // Keys with the top bit set came from nonnegative values: clear that bit.
    // The rest came from negative values: flip every bit back.
    let nonnegative = (key >> vec3u(31u)) == vec3u(1u);
    return bitcast<vec3f>(select(~key, key & vec3u(2147483647u), nonnegative));
}

/// Decodes a key from `encode_ordered` back into its float value.
/// Vectors decode each component separately.
///
/// For a normal value, `decode_ordered(encode_ordered(value))` returns the exact bits of
/// `value`. Keys of negative normal values lie below `0x80000000` and keys of positive normal
/// values above it, so the sign of a decoded normal value follows its key.
///
/// WGSL lets an implementation flush a subnormal to zero and ignore the sign of a zero. A
/// key for a subnormal therefore decodes either to that subnormal or to a zero of either
/// sign, and a key for a zero decodes to a zero of either sign.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
///
/// Requires keys produced by `encode_ordered` from finite values. Other keys decode to the
/// bits of an infinity or NaN, which are outside the supported domain: WGSL does not
/// guarantee that such an `f32` result keeps its bits.
///
/// @family decode_ordered
/// @variant type=vec4f
@must_use public fn decode_ordered_vec4f(key: vec4u) -> vec4f {
    // Keys with the top bit set came from nonnegative values: clear that bit.
    // The rest came from negative values: flip every bit back.
    let nonnegative = (key >> vec4u(31u)) == vec4u(1u);
    return bitcast<vec4f>(select(~key, key & vec4u(2147483647u), nonnegative));
}
