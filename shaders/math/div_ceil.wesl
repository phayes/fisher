// Generated from src/shaders/math/div_ceil.wesl.j2. Do not edit.

/// Ceiling division: value / divisor, rounded up toward positive infinity,
/// without the overflow of the usual (value + divisor - 1) / divisor trick.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// The one quotient that doesn't fit in i32, -2147483648 / -1, returns
/// -2147483648, following WGSL's rule for that division.
///
/// @family div_ceil
/// @variant type=i32
@must_use
public fn div_ceil_i32(value: i32, divisor: i32) -> i32 {
    // `/` rounds toward zero, so only a positive, inexact quotient needs one
    // added. The remainder takes the sign of value, so that happens when the
    // remainder and divisor have the same sign.
    let remainder = value % divisor;
    let round_up = (remainder != 0i) & ((remainder > 0i) == (divisor > 0i));
    return value / divisor + select(0i, 1i, round_up);
}

/// Ceiling division: value / divisor, rounded up toward positive infinity,
/// without the overflow of the usual (value + divisor - 1) / divisor trick.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// @family div_ceil
/// @variant type=u32
@must_use
public fn div_ceil_u32(value: u32, divisor: u32) -> u32 {
    return value / divisor + select(0u, 1u, value % divisor != 0u);
}

/// Ceiling division: value / divisor, rounded up toward positive infinity,
/// without the overflow of the usual (value + divisor - 1) / divisor trick.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// The one quotient that doesn't fit in i32, -2147483648 / -1, returns
/// -2147483648, following WGSL's rule for that division.
///
/// @family div_ceil
/// @variant type=vec2i
@must_use
public fn div_ceil_vec2i(value: vec2i, divisor: vec2i) -> vec2i {
    // `/` rounds toward zero, so only a positive, inexact quotient needs one
    // added. The remainder takes the sign of value, so that happens when the
    // remainder and divisor have the same sign.
    let remainder = value % divisor;
    let round_up = (remainder != vec2i(0i)) & ((remainder > vec2i(0i)) == (divisor > vec2i(0i)));
    return value / divisor + select(vec2i(0i), vec2i(1i), round_up);
}

/// Ceiling division: value / divisor, rounded up toward positive infinity,
/// without the overflow of the usual (value + divisor - 1) / divisor trick.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// @family div_ceil
/// @variant type=vec2u
@must_use
public fn div_ceil_vec2u(value: vec2u, divisor: vec2u) -> vec2u {
    return value / divisor + select(vec2u(0u), vec2u(1u), value % divisor != vec2u(0u));
}

/// Ceiling division: value / divisor, rounded up toward positive infinity,
/// without the overflow of the usual (value + divisor - 1) / divisor trick.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// The one quotient that doesn't fit in i32, -2147483648 / -1, returns
/// -2147483648, following WGSL's rule for that division.
///
/// @family div_ceil
/// @variant type=vec3i
@must_use
public fn div_ceil_vec3i(value: vec3i, divisor: vec3i) -> vec3i {
    // `/` rounds toward zero, so only a positive, inexact quotient needs one
    // added. The remainder takes the sign of value, so that happens when the
    // remainder and divisor have the same sign.
    let remainder = value % divisor;
    let round_up = (remainder != vec3i(0i)) & ((remainder > vec3i(0i)) == (divisor > vec3i(0i)));
    return value / divisor + select(vec3i(0i), vec3i(1i), round_up);
}

/// Ceiling division: value / divisor, rounded up toward positive infinity,
/// without the overflow of the usual (value + divisor - 1) / divisor trick.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// @family div_ceil
/// @variant type=vec3u
@must_use
public fn div_ceil_vec3u(value: vec3u, divisor: vec3u) -> vec3u {
    return value / divisor + select(vec3u(0u), vec3u(1u), value % divisor != vec3u(0u));
}

/// Ceiling division: value / divisor, rounded up toward positive infinity,
/// without the overflow of the usual (value + divisor - 1) / divisor trick.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// The one quotient that doesn't fit in i32, -2147483648 / -1, returns
/// -2147483648, following WGSL's rule for that division.
///
/// @family div_ceil
/// @variant type=vec4i
@must_use
public fn div_ceil_vec4i(value: vec4i, divisor: vec4i) -> vec4i {
    // `/` rounds toward zero, so only a positive, inexact quotient needs one
    // added. The remainder takes the sign of value, so that happens when the
    // remainder and divisor have the same sign.
    let remainder = value % divisor;
    let round_up = (remainder != vec4i(0i)) & ((remainder > vec4i(0i)) == (divisor > vec4i(0i)));
    return value / divisor + select(vec4i(0i), vec4i(1i), round_up);
}

/// Ceiling division: value / divisor, rounded up toward positive infinity,
/// without the overflow of the usual (value + divisor - 1) / divisor trick.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Preconditions: every component of divisor must be nonzero.
///
/// @family div_ceil
/// @variant type=vec4u
@must_use
public fn div_ceil_vec4u(value: vec4u, divisor: vec4u) -> vec4u {
    return value / divisor + select(vec4u(0u), vec4u(1u), value % divisor != vec4u(0u));
}
