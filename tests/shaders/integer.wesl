import fisher::math::integer::{div_ceil_u32, div_ceil_vec2u, div_ceil_vec3u, div_ceil_vec4u};

@group(0) @binding(0) var<storage, read_write> results: array<u32>;

@compute @workgroup_size(1)
fn main() {
    results[0] = div_ceil_u32(0xffffffffu, 2u);
    results[1] = div_ceil_vec2u(vec2u(0u, 5u), vec2u(2u)).y;
    results[2] = div_ceil_vec3u(vec3u(6u), vec3u(3u)).x;
    results[3] = div_ceil_vec4u(vec4u(7u), vec4u(4u)).w;
}
