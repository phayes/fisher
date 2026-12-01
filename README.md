<p align="center">
  <img src="misc/logo_256.png" alt="Fisher logo" width="128" height="128">
</p>

# Fisher

# Fisher

**A general-purpose GPU compute shader library built with [WESL](https://wesl-lang.dev/).**

Fisher is a toolkit providing reusable algorithms, data structures, and computational primitives for general-purpose GPU computing.

Fisher aims to make GPU computation more modular, composable, and portable through a comprehensive collection of shader modules that can be imported directly into GPU programs.

## Getting Started

- [The Fisher Book](https://phayes.github.io/fisher/) — Comprehensive documentation, concepts, and examples.
- [Getting Started & Tutorials](https://phayes.github.io/fisher/getting-started.html) — Learn how to integrate Fisher into your project and write your first compute shader.
- [Library Reference](docs/lib/README.md) — Detailed function signatures, documentation, and API contracts.
- [Compute Configuration](docs/compute_config.md) — Configure workgroup dimensions, invocation contexts, and subgroup functionality.

## Design Philosophy

Fisher is built around several principles:

- **General-purpose computing:** Algorithms and computational primitives applicable across a broad range of GPU workloads.
- **Composability:** Reusable WESL modules that can be combined into larger shader programs.
- **Portability:** Built on WebGPU-compatible shader technologies.
- **Performance:** Efficient algorithms designed around GPU execution and memory architectures. 
- **Explicit contracts:** Clearly documented requirements for correctness, numerical behaviour, memory usage, and parallel execution.
- **Extensibility:** A shared foundation for increasingly sophisticated GPU computation.

## Parallel Computing Model

Fisher currently focuses on workgroup-level parallelism, enabling GPU invocations to cooperate efficiently within individual workgroups. 
Future development will focus on cross-kernel parallelism. 

## Library Structure

| Domain | Description | Status |
|---|---|:---:|
| [Animation](https://phayes.github.io/fisher/animation.html) | Easing, spring dynamics, spline interpolation, and skinning. | 🚫 |
| [Atomic](https://phayes.github.io/fisher/atomic.html) | Atomic operations, compare-and-exchange utilities, and synchronization patterns. | 🚫 |
| [Bits](https://phayes.github.io/fisher/bits.html) | Bit manipulation, masks, packing, alignment, and interleaving. | 🚧 |
| [Collections](https://phayes.github.io/fisher/collections.html) | Bitsets, hash maps, hash sets, queues, sparse arrays, and CSR structures. | 🚧 |
| [Colour](https://phayes.github.io/fisher/colour.html) | Colour spaces, transfer functions, luminance, blending, and tone mapping. | 🚫 |
| [Compute](https://phayes.github.io/fisher/compute.html) | Dispatch indexing, parallel reductions, scans, sorting, histograms, and compaction. | 🚧 |
| [Core](https://phayes.github.io/fisher/core.html) | Fundamental types, utilities, and shared shader functionality. | 🚧 |
| [Curve](https://phayes.github.io/fisher/curve.html) | Bézier, Hermite, and Catmull–Rom curves, arc lengths, and parametric surfaces. | 🚫 |
| [Debug](https://phayes.github.io/fisher/debug.html) | Numerical diagnostics, diagnostic colour maps, and buffer instrumentation. | 🚫 |
| [Diff](https://phayes.github.io/fisher/diff.html) | Finite differences, gradients, Jacobians, divergence, curl, and Laplacians. | 🚫 |
| [Draw](https://phayes.github.io/fisher/draw.html) | Analytical shapes, strokes, fills, and antialiasing. | 🚫 |
| [Encoding](https://phayes.github.io/fisher/encoding.html) | Quantization, normalized integers, octahedral encoding, and compact numeric formats. | 🚧 |
| [Filter](https://phayes.github.io/fisher/filter.html) | Gaussian and bilateral filtering, edge detection, and morphology. | 🚫 |
| [Geom](https://phayes.github.io/fisher/geom.html) | Geometric primitives, bounding volumes, barycentric coordinates, distances, and intersections. | 🚧 |
| [Hash](https://phayes.github.io/fisher/hash.html) | Integer, floating-point, and vector hash functions. | 🚧 |
| [Light](https://phayes.github.io/fisher/light.html) | BRDFs, Fresnel functions, attenuation, and physically based shading. | 🚫 |
| [Linalg](https://phayes.github.io/fisher/linalg.html) | Linear algebra, matrix operations, decompositions, linear systems, and eigenvalues. | 🚫 |
| [Math](https://phayes.github.io/fisher/math.html) | Arithmetic, complex numbers, interpolation, numerical functions, vector operations, and reductions. | 🚧 |
| [Memory](https://phayes.github.io/fisher/memory.html) | Multidimensional indexing, strides, alignment, and buffer layout utilities. | 🚧 |
| [Noise](https://phayes.github.io/fisher/noise.html) | Perlin, simplex, Worley, and fractal noise. | 🚫 |
| [Numerics](https://phayes.github.io/fisher/numerics.html) | Root finding, numerical integration, optimization, and differential equation solvers. | 🚫 |
| [Rand](https://phayes.github.io/fisher/rand.html) | Pseudorandom generators, probability distributions, and low-discrepancy sequences. | 🚧 |
| [Sampling](https://phayes.github.io/fisher/sampling.html) | Texture interpolation, boundary handling, importance sampling, and reconstruction. | 🚫 |
| [SDF](https://phayes.github.io/fisher/sdf.html) | Signed distance functions, geometric primitives, composition, and smooth unions. | 🚫 |
| [Signal](https://phayes.github.io/fisher/signal.html) | Fourier transforms, convolution, correlation, and window functions. | 🚫 |
| [Spatial](https://phayes.github.io/fisher/spatial.html) | Morton codes, spatial hashing, grids, bounding volume hierarchies, and neighbourhood queries. | 🚧 |
| [Stats](https://phayes.github.io/fisher/stats.html) | Statistical moments, mean, variance, covariance, and online statistics. | 🚧 |
| [Trans](https://phayes.github.io/fisher/trans.html) | Quaternions, rotations, projections, affine transformations, and coordinate systems. | 🚫 |

✅ Done · 🚧 Work in progress · 🚫 Planned (not started).

## Applications

Fisher is intended to provide reusable computational foundations across a wide range of GPU applications, including:

- Scientific and numerical computing.
- Computational geometry and mesh processing.
- Physical simulation.
- Data processing and analysis.
- Image and signal processing.
- Procedural generation.
- Graphics and visualization.
- Statistical computing.

## The Fisher Book

**[Read the Fisher Book](https://phayes.github.io/fisher/)**

The Fisher Book is the companion guide to the library, providing explanations, tutorials, examples, and technical reference material.

It covers:

- [Getting started and tutorials](https://phayes.github.io/fisher/getting-started.html).
- Fisher's architecture and design principles.
- GPU computation and workgroup-level parallelism.
- Compute configuration and integration.
- Computational domains and their algorithms.
- Function contracts and numerical considerations.
- Practical examples and reusable computational patterns.

## Development and Tooling

Fisher includes Rust-based development tooling and a command-line interface for generating, validating, documenting, and testing its WESL shader modules.

The tooling supports:

- Shader generation and template expansion.
- Library validation.
- Documentation generation.
- GPU-based testing.
- Library packaging and distribution development.

### Command-Line Interface

From the repository root:

```bash
# Generate library artifacts
fisher generate

# Validate the library
fisher check

# Generate library documentation
fisher doc

# Run GPU tests (requires a GPU)
fisher test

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

Fisher is under active development, with the following broad priorities:

1. **Expand foundational functionality.** Develop the mathematical, geometric, numerical, and data structure primitives across Fisher's computational domains.
2. **Complete workgroup-level parallelism.** Expand parallel algorithms, including sorting, histograms, compaction, and collective operations.
3. **Better Memory Management.** Allow users to bring their own buffers to the party (BYOB). 
4. **Introduce kernel-level parallelism.** Extend Fisher beyond individual workgroups to device-wide algorithms and coordinated execution across compute dispatches.

See the [development roadmap](docs/dev/roadmap.md) for a more detailed breakdown of planned functionality and implementation priorities.
