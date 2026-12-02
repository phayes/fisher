# First shaders

Most Nibe functions are ordinary functions. They work in any shader stage and
with any workgroup size. Here are a few examples:

## Random values from a hash

A hash turns an index into scrambled bits. Nearby inputs give unrelated results.
This compute shader fills a buffer with one random value per element:

```wesl
import nibe::hash::float::hash_to_unit_f32;
import nibe::hash::integer::pcg_u32;

@group(0) @binding(0) var<storage, read_write> values: array<f32>;

@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= arrayLength(&values) {
        return;
    }
    // Scramble the index, then turn the bits into a value in [0, 1).
    values[id.x] = hash_to_unit_f32(pcg_u32(id.x));
}
```

- `pcg_u32` hashes the index.
- `hash_to_unit_f32` turns the hash into an `f32` from 0 up to, but not
  including, 1.

The same index always gives the same value, on every device.

## Many values from a generator

A hash gives one value per input. When an invocation needs many values, use a
`Pcg32` generator instead. Keep it in a `var` and pass `&rng` to each draw.

This shader writes four random points per invocation:

```wesl
import nibe::rand::pcg::{pcg32_from_seed_stream, pcg32_next_range_f32};

@group(0) @binding(0) var<storage, read_write> points: array<vec2f>;

const POINTS_PER_INVOCATION: u32 = 4u;
const SEED: u32 = 1234u;

@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) id: vec3u) {
    // One generator per invocation. The stream keeps the sequences independent.
    var rng = pcg32_from_seed_stream(vec2u(SEED, 0u), vec2u(id.x, 0u));
    for (var i = 0u; i < POINTS_PER_INVOCATION; i++) {
        let slot = id.x * POINTS_PER_INVOCATION + i;
        if slot >= arrayLength(&points) {
            return;
        }
        let x = pcg32_next_range_f32(&rng, -1.0, 1.0);
        let y = pcg32_next_range_f32(&rng, -1.0, 1.0);
        points[slot] = vec2f(x, y);
    }
}
```

Seeds and streams are 64-bit values, passed as two `u32` words. For a 32-bit
value, set the second word to `0u`. Change `SEED` to get a different set of
points.

## Noise in a fragment shader

Nibe functions are not limited to compute shaders. This fragment shader draws
grayscale noise:

```wesl
import nibe::math::interpolation::remap_f32;
import nibe::noise::simplex::simplex_noise_vec2f;

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    let noise = simplex_noise_vec2f(uv * 8.0, 7u);
    let shade = saturate(remap_f32(noise, -1.0, 1.0, 0.0, 1.0));
    return vec4f(vec3f(shade), 1.0);
}
```

- `simplex_noise_vec2f` returns smooth noise, roughly from -1 to 1.
  Multiplying `uv` by 8 makes the noise finer. The `7u` is a seed.
- `remap_f32` maps -1 to 1 onto 0 to 1. It doesn't clamp, so `saturate` keeps
  values that fall outside in range.
