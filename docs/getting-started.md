# Getting started

This tutorial builds a few small shaders with Nibe. It has three parts:

1. [First shaders](tutorial/first_shaders.md) call plain functions, such as
   hashes, random numbers and noise.
2. [Workgroup configuration](tutorial/workgroups.md) lets the host choose the
   workgroup size and lets lanes work together.
3. [Subgroups](tutorial/subgroups.md) lets those shared operations use the
   hardware's subgroup operations.

## Set up

Nibe is a WESL package named `nibe_gpu`. Install it with your package manager:

```sh
cargo add nibe_gpu
```

```sh
npm install nibe_gpu
```

Then list it as a dependency in your project's `wesl.toml`:

```toml
edition = "2026_pre"
package-manager = "cargo" # or "npm"

[dependencies]
nibe_gpu = {}
```

In Rust, the `wesl` crate links only packages you register in code, so also
add Nibe to the compiler's dependencies:

```rust
let mut compiler = wesl::Compiler::default();
compiler.options.dependencies.push(&nibe_gpu::nibe_gpu::PACKAGE);
let wgsl = compiler.compile("src/shaders/main.wesl")?.to_string();
```

## A first shader

Import Nibe functions by module path, starting with `nibe_gpu`. This compute shader
eases each value in a buffer with `smootherstep_f32`:

```wesl
import nibe_gpu::math::interpolation::smootherstep_f32;

@group(0) @binding(0) var<storage, read_write> values: array<f32>;

@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) id: vec3u) {
    if id.x >= arrayLength(&values) {
        return;
    }
    values[id.x] = smootherstep_f32(0.0, 1.0, values[id.x]);
}
```

Your WESL linker combines this shader and the Nibe functions it uses into one
WGSL shader. Load that into your GPU API as usual.

Most functions come in several types. The type is part of the name, such as
`smootherstep_f32` or `remap_vec3f`. The [library reference](lib/README.md)
lists every function and its supported types.
