<p align="center">
  <img src="misc/nibe.svg" alt="Nibe logo" width="250">
</p>

<p align="center">
  <a href="https://github.com/phayes/nibe/actions/workflows/ci.yml"><img src="https://github.com/phayes/nibe/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://crates.io/crates/nibe_gpu"><img src="https://img.shields.io/crates/v/nibe_gpu?logo=rust" alt="crates.io"></a>
  <a href="https://www.npmjs.com/package/nibe_gpu"><img src="https://img.shields.io/npm/v/nibe_gpu?logo=npm" alt="npm"></a>
  <a href="https://docs.rs/nibe_gpu"><img src="https://img.shields.io/docsrs/nibe_gpu?logo=docs.rs" alt="docs.rs"></a>
  <a href="https://phayes.github.io/nibe/"><img src="https://img.shields.io/badge/book-Nibe-blue?logo=mdbook" alt="The Nibe Book"></a>
  <a href="#license"><img src="https://img.shields.io/crates/l/nibe_gpu" alt="License: MIT OR Apache-2.0"></a>
</p>

**A general-purpose GPU compute shader library built with [WESL](https://wesl-lang.dev/).**

Nibe is a toolkit providing reusable algorithms, data structures, and computational primitives for general-purpose GPU computing.

Nibe aims to make GPU programming more modular, composable, and portable through a comprehensive collection of shader modules that can be imported directly into WESL kernels.

## Getting Started

- [The Nibe Book](https://phayes.github.io/nibe/) - Comprehensive documentation, concepts, and examples.
- [Getting Started](https://phayes.github.io/nibe/getting-started.html) - Add Nibe to your project and write your first shader.
  - [First Shaders](https://phayes.github.io/nibe/tutorial/first_shaders.html) - Hashes, random number generators, and noise.
  - [Workgroup Configuration](https://phayes.github.io/nibe/tutorial/workgroups.html) - Cooperate across a workgroup and set its size from the host.
  - [Subgroups](https://phayes.github.io/nibe/tutorial/subgroups.html) - Turn on subgroups from the host so Nibe's collectives can use them.
- [Library Reference](https://phayes.github.io/nibe/lib/) - Detailed function signatures, documentation, and API contracts.
- [Workgroup Integration](https://phayes.github.io/nibe/workgroup.html) - Configure workgroup dimensions, invocation contexts, and subgroup functionality.
- [Known Issues](https://phayes.github.io/nibe/known_issues.html) - Floating-point rules and platform defects that can affect results.

## Design Philosophy

Nibe is built around several principles:

- **General-purpose computing:** Algorithms and computational primitives applicable across a broad range of GPU workloads.
- **Composability:** Reusable WESL modules that can be combined into larger shader programs.
- **Portability:** Built on WebGPU-compatible shader technologies. Should work on almost any GPU, including on the web.
- **Performance:** Efficient algorithms designed around GPU parallelism and hierarchical memory.
- **Explicit contracts:** Clearly documented requirements for correctness.
- **Extensibility:** A shared foundation for increasingly sophisticated GPU kernels.

## Library Structure

| Domain | Description | Status |
|---|---|:---:|
| Animation | Easing, spring dynamics, spline interpolation, and skinning. |  |
| Atomic | Atomic operations, compare-and-exchange utilities, and synchronization patterns. |  |
| [Bits](https://phayes.github.io/nibe/lib/bits.html) | Bit manipulation, masks, packing, alignment, and interleaving. | ✅ |
| [Collections](https://phayes.github.io/nibe/lib/collections.html) | Bitsets, hash maps, hash sets, queues, sparse arrays, and CSR structures. | 🚧 |
| [Collectives](https://phayes.github.io/nibe/lib/collectives.html) | Workgroup reductions, argmin and argmax, scans, segmented scans, votes, broadcasts, sorting, histograms, and compaction. | ✅ |
| [Colour](https://phayes.github.io/nibe/lib/colour.html) | Colour spaces, transfer functions, luminance, blending, and tone mapping. | 🚧 |
| [Core](https://phayes.github.io/nibe/lib/core.html) | Workgroup configuration, dispatch indexing, and shared shader functionality. | ✅ |
| [Curve](https://phayes.github.io/nibe/lib/curve.html) | Bézier, Hermite, and Catmull–Rom curves, arc lengths, and parametric surfaces. | 🚧 |
| Diff | Finite differences, gradients, Jacobians, divergence, curl, and Laplacians. |  |
| Draw | Analytical shapes, strokes, fills, and antialiasing. |  |
| [Encoding](https://phayes.github.io/nibe/lib/encoding.html) | Quantization, normalized integers, octahedral encoding, and compact numeric formats. | 🚧 |
| Filter | Gaussian and bilateral filtering, edge detection, and morphology. |  |
| [Geom](https://phayes.github.io/nibe/lib/geom.html) | Geometric primitives, bounding volumes, barycentric coordinates, distances, and intersections. | 🚧 |
| [Hash](https://phayes.github.io/nibe/lib/hash.html) | Integer, floating-point, and vector hash functions. | ✅ |
| Light | BRDFs, Fresnel functions, attenuation, and physically based shading. |  |
| [Linalg](https://phayes.github.io/nibe/lib/linalg.html) | Linear algebra, matrix operations, decompositions, linear systems, and eigenvalues. | 🚧 |
| [Math](https://phayes.github.io/nibe/lib/math.html) | Arithmetic, complex numbers, interpolation, numerical functions, and vector operations. | ✅ |
| [Memory](https://phayes.github.io/nibe/lib/memory.html) | Multidimensional indexing, strides, alignment, and buffer layout utilities. | ✅ |
| [Noise](https://phayes.github.io/nibe/lib/noise.html) | Perlin, simplex, Worley, and fractal noise. | 🚧 |
| Numerics | Root finding, numerical integration, optimization, and differential equation solvers. |  |
| [Rand](https://phayes.github.io/nibe/lib/rand.html) | Pseudorandom generators, probability distributions, shape sampling, and low-discrepancy sequences. | ✅ |
| [Sampling](https://phayes.github.io/nibe/lib/sampling.html) | Texture interpolation, boundary handling, importance sampling, and reconstruction. | 🚧 |
| [SDF](https://phayes.github.io/nibe/lib/sdf.html) | Signed distance functions, geometric primitives, composition, and smooth unions. | 🚧 |
| Signal | Fourier transforms, convolution, correlation, and window functions. |  |
| [Spatial](https://phayes.github.io/nibe/lib/spatial.html) | Morton codes, spatial hashing, grids, bounding volume hierarchies, and neighbourhood queries. | 🚧 |
| [Stats](https://phayes.github.io/nibe/lib/stats.html) | Statistical moments, mean, variance, covariance, and online statistics. | ✅ |
| [Transforms](https://phayes.github.io/nibe/lib/transforms.html) | Quaternions, rotations, projections, affine transformations, and coordinate systems. | 🚧 |

✅ Done · 🚧 Work in progress · Blank: not started.

## Development and Tooling

Nibe includes Rust-based development tooling and a command-line interface for generating, validating, documenting, and testing its WESL shader modules.

### Command-Line Interface

From the repository root:

```bash
# Generate library artifacts
nibe generate

# Validate the library
nibe check

# Also compile every shader with a local build of Tint, Chrome's WGSL compiler
nibe check --tint

# Generate library documentation
nibe doc

# Run GPU tests (requires a GPU)
nibe test

# Export every module as plain WGSL for other shader compilers
nibe emit-wgsl

# Build the WESL package for Cargo or npm under target/nibe-package/
nibe package

# Run Rust tooling tests
cargo test
```

### Contributing

For information about the library's architecture, shader development conventions, function contracts, and testing requirements, see:

- [Contributor Guide](https://phayes.github.io/nibe/contributing/index.html)
- [Writing Shaders](https://phayes.github.io/nibe/contributing/writing_shaders.html)
- [Writing Collectives](https://phayes.github.io/nibe/contributing/collectives.html)
- [Function Contracts](https://phayes.github.io/nibe/contributing/contracts.html)
- [Style Guide](https://phayes.github.io/nibe/contributing/style_guide.html)
- [Testing Guide](https://phayes.github.io/nibe/contributing/testing.html)
- [Architecture](https://phayes.github.io/nibe/contributing/architecture.html)

## Roadmap

Nibe is under active development, with the following broad priorities (see the [full roadmap](https://phayes.github.io/nibe/dev/roadmap.html) for details):

1. **Expand foundational functionality.** Complete library development for simple functions. Parallelism will only include workgroup and subgroup parallelism.
2. **Better Memory Management.** Allow users to bring their own buffers (BYOB). Requires naga to support [`unrestricted_pointer_parameters`](https://github.com/gfx-rs/wgpu/issues/5158).
3. **Introduce kernel-level parallelism.** Extend Nibe beyond individual workgroups to device-wide algorithms and coordinated execution across compute dispatches.

## License

Licensed under either of [Apache License, Version 2.0](LICENSE-APACHE) or
[MIT license](LICENSE-MIT) at your option. Some modules port third-party code;
their notices are in the module sources.
