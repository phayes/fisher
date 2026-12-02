<p align="center">
  <img src="misc/taadle.svg" alt="Taadle logo" width="128" height="100">
</p>

# Taadle

**A general-purpose GPU compute shader library built with [WESL](https://wesl-lang.dev/).**

Taadle is a toolkit providing reusable algorithms, data structures, and computational primitives for general-purpose GPU computing.

Taadle aims to make GPU programming more modular, composable, and portable through a comprehensive collection of shader modules that can be imported directly into WESL kernels.

## Getting Started

- [The Taadle Book](https://phayes.github.io/taadle/) - Comprehensive documentation, concepts, and examples.
- [Getting Started & Tutorials](https://phayes.github.io/taadle/getting-started.html) - Learn how to integrate Taadle into your project and write your first compute shader.
- [Library Reference](docs/lib/README.md) - Detailed function signatures, documentation, and API contracts.
- [Compute Configuration](docs/compute_config.md) - Configure workgroup dimensions, invocation contexts, and subgroup functionality.

## Design Philosophy

Taadle is built around several principles:

- **General-purpose computing:** Algorithms and computational primitives applicable across a broad range of GPU workloads.
- **Composability:** Reusable WESL modules that can be combined into larger shader programs.
- **Portability:** Built on WebGPU-compatible shader technologies. Should work on almost any GPU, including on the web. 
- **Performance:** Efficient algorithms designed around GPU parallelism and heretical memory. 
- **Explicit contracts:** Clearly documented requirements for correctness.
- **Extensibility:** A shared foundation for increasingly sophisticated GPU kernels.

## Library Structure

| Domain | Description | Status |
|---|---|:---:|
| [Animation](https://phayes.github.io/taadle/animation.html) | Easing, spring dynamics, spline interpolation, and skinning. | 🚫 |
| [Atomic](https://phayes.github.io/taadle/atomic.html) | Atomic operations, compare-and-exchange utilities, and synchronization patterns. | 🚫 |
| [Bits](https://phayes.github.io/taadle/bits.html) | Bit manipulation, masks, packing, alignment, and interleaving. | 🚧 |
| [Collections](https://phayes.github.io/taadle/collections.html) | Bitsets, hash maps, hash sets, queues, sparse arrays, and CSR structures. | 🚧 |
| [Colour](https://phayes.github.io/taadle/colour.html) | Colour spaces, transfer functions, luminance, blending, and tone mapping. | 🚫 |
| [Compute](https://phayes.github.io/taadle/compute.html) | Dispatch indexing, parallel reductions, scans, sorting, histograms, and compaction. | 🚧 |
| [Core](https://phayes.github.io/taadle/core.html) | Fundamental types, utilities, and shared shader functionality. | 🚧 |
| [Curve](https://phayes.github.io/taadle/curve.html) | Bézier, Hermite, and Catmull–Rom curves, arc lengths, and parametric surfaces. | 🚫 |
| [Debug](https://phayes.github.io/taadle/debug.html) | Numerical diagnostics, diagnostic colour maps, and buffer instrumentation. | 🚫 |
| [Diff](https://phayes.github.io/taadle/diff.html) | Finite differences, gradients, Jacobians, divergence, curl, and Laplacians. | 🚫 |
| [Draw](https://phayes.github.io/taadle/draw.html) | Analytical shapes, strokes, fills, and antialiasing. | 🚫 |
| [Encoding](https://phayes.github.io/taadle/encoding.html) | Quantization, normalized integers, octahedral encoding, and compact numeric formats. | 🚧 |
| [Filter](https://phayes.github.io/taadle/filter.html) | Gaussian and bilateral filtering, edge detection, and morphology. | 🚫 |
| [Geom](https://phayes.github.io/taadle/geom.html) | Geometric primitives, bounding volumes, barycentric coordinates, distances, and intersections. | 🚧 |
| [Hash](https://phayes.github.io/taadle/hash.html) | Integer, floating-point, and vector hash functions. | 🚧 |
| [Light](https://phayes.github.io/taadle/light.html) | BRDFs, Fresnel functions, attenuation, and physically based shading. | 🚫 |
| [Linalg](https://phayes.github.io/taadle/linalg.html) | Linear algebra, matrix operations, decompositions, linear systems, and eigenvalues. | 🚫 |
| [Math](https://phayes.github.io/taadle/math.html) | Arithmetic, complex numbers, interpolation, numerical functions, vector operations, and reductions. | 🚧 |
| [Memory](https://phayes.github.io/taadle/memory.html) | Multidimensional indexing, strides, alignment, and buffer layout utilities. | 🚧 |
| [Noise](https://phayes.github.io/taadle/noise.html) | Perlin, simplex, Worley, and fractal noise. | 🚫 |
| [Numerics](https://phayes.github.io/taadle/numerics.html) | Root finding, numerical integration, optimization, and differential equation solvers. | 🚫 |
| [Rand](https://phayes.github.io/taadle/rand.html) | Pseudorandom generators, probability distributions, and low-discrepancy sequences. | 🚧 |
| [Sampling](https://phayes.github.io/taadle/sampling.html) | Texture interpolation, boundary handling, importance sampling, and reconstruction. | 🚫 |
| [SDF](https://phayes.github.io/taadle/sdf.html) | Signed distance functions, geometric primitives, composition, and smooth unions. | 🚫 |
| [Signal](https://phayes.github.io/taadle/signal.html) | Fourier transforms, convolution, correlation, and window functions. | 🚫 |
| [Spatial](https://phayes.github.io/taadle/spatial.html) | Morton codes, spatial hashing, grids, bounding volume hierarchies, and neighbourhood queries. | 🚧 |
| [Stats](https://phayes.github.io/taadle/stats.html) | Statistical moments, mean, variance, covariance, and online statistics. | 🚧 |
| [Trans](https://phayes.github.io/taadle/trans.html) | Quaternions, rotations, projections, affine transformations, and coordinate systems. | 🚫 |

✅ Done · 🚧 Work in progress · 🚫 Planned (not started).

## The Taadle Book

**[Read the Taadle Book](https://phayes.github.io/taadle/)**

The Taadle Book is the companion guide to the library, providing explanations, tutorials, examples, and technical reference material.

## Development and Tooling

Taadle includes Rust-based development tooling and a command-line interface for generating, validating, documenting, and testing its WESL shader modules.

### Command-Line Interface

From the repository root:

```bash
# Generate library artifacts
taadle generate

# Validate the library
taadle check

# Generate library documentation
taadle doc

# Run GPU tests (requires a GPU)
taadle test

# Run Rust tooling tests
cargo test
```

### Contributing

For information about the library's architecture, shader development conventions, function contracts, and testing requirements, see:

- [Contributor Guide](docs/contributing/index.md)
- [Architecture](docs/contributing/architecture.md)
- [Function Contracts](docs/contributing/contracts.md)
- [Testing Guide](docs/contributing/testing.md)

## Roadmap

Taadle is under active development, with the following broad priorities:

1. **Expand foundational functionality.** Complete library development for simple functions. Parallelism will only include workgroup and subgroup parallelism. 
2. **Better Memory Management.** Allow users to bring their own buffers (BYOB).  Requires naga to support [`unrestricted_pointer_parameters`](https://github.com/gfx-rs/wgpu/issues/5158). 
3. **Introduce kernel-level parallelism.** Extend Taadle beyond individual workgroups to device-wide algorithms and coordinated execution across compute dispatches.
