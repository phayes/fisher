import nibe_gpu::math::interpolation::remap_f32;
import nibe_gpu::noise::simplex::simplex_noise_vec2f;

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    let noise = simplex_noise_vec2f(uv * 8.0, 7u);
    let shade = saturate(remap_f32(noise, -1.0, 1.0, 0.0, 1.0));
    return vec4f(vec3f(shade), 1.0);
}
