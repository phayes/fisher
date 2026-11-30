// Generated from src/shaders/math/div_floor.wesl.j2. Do not edit.

/// Returns value / divisor rounded down toward negative infinity.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of divisor to be nonzero.
///
/// The unrepresentable quotient -2147483648 / -1 returns -2147483648, following
/// WGSL's signed division rule. All other quotients are representable.
///
/// @family div_floor
/// @variant type=i32
@must_use
public fn div_floor_i32(value: i32, divisor: i32) -> i32 {
    // Truncating division needs correction only for a negative, inexact quotient.
    // Compare signs without multiplying or negating either operand.
    let remainder = value % divisor;
    let round_down = (remainder != 0i) & ((remainder < 0i) != (divisor < 0i));
    return value / divisor - select(0i, 1i, round_down);
}

/// Returns value / divisor rounded down toward negative infinity.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of divisor to be nonzero.
///
/// @family div_floor
/// @variant type=u32
@must_use
public fn div_floor_u32(value: u32, divisor: u32) -> u32 {
    return value / divisor;
}

/// Returns value / divisor rounded down toward negative infinity.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of divisor to be nonzero.
///
/// The unrepresentable quotient -2147483648 / -1 returns -2147483648, following
/// WGSL's signed division rule. All other quotients are representable.
///
/// @family div_floor
/// @variant type=vec2i
@must_use
public fn div_floor_vec2i(value: vec2i, divisor: vec2i) -> vec2i {
    // Truncating division needs correction only for a negative, inexact quotient.
    // Compare signs without multiplying or negating either operand.
    let remainder = value % divisor;
    let round_down = (remainder != vec2i(0i)) & ((remainder < vec2i(0i)) != (divisor < vec2i(0i)));
    return value / divisor - select(vec2i(0i), vec2i(1i), round_down);
}

/// Returns value / divisor rounded down toward negative infinity.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of divisor to be nonzero.
///
/// @family div_floor
/// @variant type=vec2u
@must_use
public fn div_floor_vec2u(value: vec2u, divisor: vec2u) -> vec2u {
    return value / divisor;
}

/// Returns value / divisor rounded down toward negative infinity.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of divisor to be nonzero.
///
/// The unrepresentable quotient -2147483648 / -1 returns -2147483648, following
/// WGSL's signed division rule. All other quotients are representable.
///
/// @family div_floor
/// @variant type=vec3i
@must_use
public fn div_floor_vec3i(value: vec3i, divisor: vec3i) -> vec3i {
    // Truncating division needs correction only for a negative, inexact quotient.
    // Compare signs without multiplying or negating either operand.
    let remainder = value % divisor;
    let round_down = (remainder != vec3i(0i)) & ((remainder < vec3i(0i)) != (divisor < vec3i(0i)));
    return value / divisor - select(vec3i(0i), vec3i(1i), round_down);
}

/// Returns value / divisor rounded down toward negative infinity.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of divisor to be nonzero.
///
/// @family div_floor
/// @variant type=vec3u
@must_use
public fn div_floor_vec3u(value: vec3u, divisor: vec3u) -> vec3u {
    return value / divisor;
}

/// Returns value / divisor rounded down toward negative infinity.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of divisor to be nonzero.
///
/// The unrepresentable quotient -2147483648 / -1 returns -2147483648, following
/// WGSL's signed division rule. All other quotients are representable.
///
/// @family div_floor
/// @variant type=vec4i
@must_use
public fn div_floor_vec4i(value: vec4i, divisor: vec4i) -> vec4i {
    // Truncating division needs correction only for a negative, inexact quotient.
    // Compare signs without multiplying or negating either operand.
    let remainder = value % divisor;
    let round_down = (remainder != vec4i(0i)) & ((remainder < vec4i(0i)) != (divisor < vec4i(0i)));
    return value / divisor - select(vec4i(0i), vec4i(1i), round_down);
}

/// Returns value / divisor rounded down toward negative infinity.
/// Vectors divide each component separately.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires every component of divisor to be nonzero.
///
/// @family div_floor
/// @variant type=vec4u
@must_use
public fn div_floor_vec4u(value: vec4u, divisor: vec4u) -> vec4u {
    return value / divisor;
}
