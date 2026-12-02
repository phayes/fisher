<p align="center">
  <img src="misc/nibe.svg" alt="Nibe logo" width="250">
</p>

**A general-purpose GPU compute shader library built with [WESL](https://wesl-lang.dev/).**

Nibe is a toolkit providing reusable algorithms, data structures, and computational primitives for general-purpose GPU computing.

Nibe aims to make GPU programming more modular, composable, and portable through a comprehensive collection of shader modules that can be imported directly into WESL kernels.

## Getting Started

- [The Nibe Book](https://phayes.github.io/nibe/) - Comprehensive documentation, concepts, and examples.
- [Getting Started & Tutorials](https://phayes.github.io/nibe/getting-started.html) - Learn how to integrate Nibe into your project and write your first compute shader.
- [Library Reference](docs/lib/README.md) - Detailed function signatures, documentation, and API contracts.
- [Compute Configuration](docs/compute_config.md) - Configure workgroup dimensions, invocation contexts, and subgroup functionality.

## Design Philosophy

Nibe is built around several principles:

- **General-purpose computing:** Algorithms and computational primitives applicable across a broad range of GPU workloads.
- **Composability:** Reusable WESL modules that can be combined into larger shader programs.
- **Portability:** Built on WebGPU-compatible shader technologies. Should work on almost any GPU, including on the web. 
- **Performance:** Efficient algorithms designed around GPU parallelism and heretical memory. 
- **Explicit contracts:** Clearly documented requirements for correctness.
- **Extensibility:** A shared foundation for increasingly sophisticated GPU kernels.

## Library Structure

| Domain | Description | Status |
|---|---|:---:|
| [Animation](https://phayes.github.io/nibe/animation.html) | Easing, spring dynamics, spline interpolation, and skinning. | 🚫 |
| [Atomic](https://phayes.github.io/nibe/atomic.html) | Atomic operations, compare-and-exchange utilities, and synchronization patterns. | 🚫 |
| [Bits](https://phayes.github.io/nibe/bits.html) | Bit manipulation, masks, packing, alignment, and interleaving. | 🚧 |
| [Collections](https://phayes.github.io/nibe/collections.html) | Bitsets, hash maps, hash sets, queues, sparse arrays, and CSR structures. | 🚧 |
| [Colour](https://phayes.github.io/nibe/colour.html) | Colour spaces, transfer functions, luminance, blending, and tone mapping. | 🚫 |
| [Compute](https://phayes.github.io/nibe/compute.html) | Dispatch indexing, parallel reductions, scans, sorting, histograms, and compaction. | 🚧 |
| [Core](https://phayes.github.io/nibe/core.html) | Fundamental types, utilities, and shared shader functionality. | 🚧 |
| [Curve](https://phayes.github.io/nibe/curve.html) | Bézier, Hermite, and Catmull–Rom curves, arc lengths, and parametric surfaces. | 🚫 |
| [Debug](https://phayes.github.io/nibe/debug.html) | Numerical diagnostics, diagnostic colour maps, and buffer instrumentation. | 🚫 |
| [Diff](https://phayes.github.io/nibe/diff.html) | Finite differences, gradients, Jacobians, divergence, curl, and Laplacians. | 🚫 |
| [Draw](https://phayes.github.io/nibe/draw.html) | Analytical shapes, strokes, fills, and antialiasing. | 🚫 |
| [Encoding](https://phayes.github.io/nibe/encoding.html) | Quantization, normalized integers, octahedral encoding, and compact numeric formats. | 🚧 |
| [Filter](https://phayes.github.io/nibe/filter.html) | Gaussian and bilateral filtering, edge detection, and morphology. | 🚫 |
| [Geom](https://phayes.github.io/nibe/geom.html) | Geometric primitives, bounding volumes, barycentric coordinates, distances, and intersections. | 🚧 |
| [Hash](https://phayes.github.io/nibe/hash.html) | Integer, floating-point, and vector hash functions. | 🚧 |
| [Light](https://phayes.github.io/nibe/light.html) | BRDFs, Fresnel functions, attenuation, and physically based shading. | 🚫 |
| [Linalg](https://phayes.github.io/nibe/linalg.html) | Linear algebra, matrix operations, decompositions, linear systems, and eigenvalues. | 🚫 |
| [Math](https://phayes.github.io/nibe/math.html) | Arithmetic, complex numbers, interpolation, numerical functions, vector operations, and reductions. | 🚧 |
| [Memory](https://phayes.github.io/nibe/memory.html) | Multidimensional indexing, strides, alignment, and buffer layout utilities. | 🚧 |
| [Noise](https://phayes.github.io/nibe/noise.html) | Perlin, simplex, Worley, and fractal noise. | 🚫 |
| [Numerics](https://phayes.github.io/nibe/numerics.html) | Root finding, numerical integration, optimization, and differential equation solvers. | 🚫 |
| [Rand](https://phayes.github.io/nibe/rand.html) | Pseudorandom generators, probability distributions, and low-discrepancy sequences. | 🚧 |
| [Sampling](https://phayes.github.io/nibe/sampling.html) | Texture interpolation, boundary handling, importance sampling, and reconstruction. | 🚫 |
| [SDF](https://phayes.github.io/nibe/sdf.html) | Signed distance functions, geometric primitives, composition, and smooth unions. | 🚫 |
| [Signal](https://phayes.github.io/nibe/signal.html) | Fourier transforms, convolution, correlation, and window functions. | 🚫 |
| [Spatial](https://phayes.github.io/nibe/spatial.html) | Morton codes, spatial hashing, grids, bounding volume hierarchies, and neighbourhood queries. | 🚧 |
| [Stats](https://phayes.github.io/nibe/stats.html) | Statistical moments, mean, variance, covariance, and online statistics. | 🚧 |
| [Trans](https://phayes.github.io/nibe/trans.html) | Quaternions, rotations, projections, affine transformations, and coordinate systems. | 🚫 |

✅ Done · 🚧 Work in progress · 🚫 Planned (not started).

## The Nibe Book

**[Read the Nibe Book](https://phayes.github.io/nibe/)**

The Nibe Book is the companion guide to the library, providing explanations, tutorials, examples, and technical reference material.

## Development and Tooling

Nibe includes Rust-based development tooling and a command-line interface for generating, validating, documenting, and testing its WESL shader modules.

### Command-Line Interface

From the repository root:

```bash
# Generate library artifacts
nibe generate

# Validate the library
nibe check

# Generate library documentation
nibe doc

# Run GPU tests (requires a GPU)
nibe test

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

Nibe is under active development, with the following broad priorities:

1. **Expand foundational functionality.** Complete library development for simple functions. Parallelism will only include workgroup and subgroup parallelism. 
2. **Better Memory Management.** Allow users to bring their own buffers (BYOB).  Requires naga to support [`unrestricted_pointer_parameters`](https://github.com/gfx-rs/wgpu/issues/5158). 
3. **Introduce kernel-level parallelism.** Extend Nibe beyond individual workgroups to device-wide algorithms and coordinated execution across compute dispatches.
