// Generated from src/shaders/math/integer.wesl.j2. Do not edit.

// Ceiling division without overflowing the numerator.
// Preconditions: every component of divisor must be nonzero.
//
// Type: u32
public fn div_ceil_u32(value: u32, divisor: u32) -> u32 {
    return value / divisor + select(0u, 1u, value % divisor != 0u);
}

// Ceiling division without overflowing the numerator.
// Preconditions: every component of divisor must be nonzero.
//
// Type: vec2u
public fn div_ceil_vec2u(value: vec2u, divisor: vec2u) -> vec2u {
    return value / divisor + select(vec2u(0u), vec2u(1u), value % divisor != vec2u(0u));
}

// Ceiling division without overflowing the numerator.
// Preconditions: every component of divisor must be nonzero.
//
// Type: vec3u
public fn div_ceil_vec3u(value: vec3u, divisor: vec3u) -> vec3u {
    return value / divisor + select(vec3u(0u), vec3u(1u), value % divisor != vec3u(0u));
}

// Ceiling division without overflowing the numerator.
// Preconditions: every component of divisor must be nonzero.
//
// Type: vec4u
public fn div_ceil_vec4u(value: vec4u, divisor: vec4u) -> vec4u {
    return value / divisor + select(vec4u(0u), vec4u(1u), value % divisor != vec4u(0u));
}

