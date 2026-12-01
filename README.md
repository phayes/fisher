<p align="center">
  <img src="misc/logo_256.png" alt="Fisher logo" width="128" height="128">
</p>

# Fisher

**A general-purpose GPU compute shader library built with WESL.**

Fisher is an open-source shader library providing reusable algorithms, data structures, and computational primitives for general-purpose GPU computing.

Built using [WESL](https://wesl-lang.dev/), Fisher aims to make GPU computation more modular, composable, and portable. It provides a growing collection of shader functions that can be imported into GPU compute programs, reducing the need to implement common computational algorithms from scratch.

## Design Philosophy

Fisher is designed around five principles:

- **General-purpose computing:** Reusable algorithms applicable across a broad range of GPU workloads.
- **Shader-level composability:** Modular WESL functions that can be combined into larger programs.
- **Portability:** Compatibility with WebGPU-oriented shader technologies.
- **Workgroup-level parallelism:** Efficient computation and coordination within GPU workgroups.
- **Extensibility:** Foundations for increasingly sophisticated parallel algorithms.

## Parallel Computing Model

Fisher currently focuses on **workgroup-level parallelism**, providing reusable primitives for:

- Shared-memory computation
- Synchronization and collective operations
- Parallel reductions
- Workgroup configuration
- Optional subgroup acceleration

Fisher's compute configuration system supports configurable workgroup dimensions, invocation contexts, and optional subgroup functionality.

Kernel-level parallelism is a future development priority, extending Fisher toward higher-level coordination and composition of GPU computations.

## Computational Domains

Fisher organizes its functionality into computational domains, each containing reusable WESL shader modules.

The following table summarizes the domains currently represented in the library. Domain names link to their corresponding chapters in the Fisher Book.

| Domain | Description | Status |
|---|---|---|
| [Bits](https://phayes.github.io/fisher/bits.html) | Bit manipulation and binary operations. | Work in progress |
| [Collections](https://phayes.github.io/fisher/collections.html) | Data structures and collection algorithms. | Work in progress |
| [Compute](https://phayes.github.io/fisher/compute.html) | Parallel computation and workgroup primitives. | Work in progress |
| [Core](https://phayes.github.io/fisher/core.html) | Fundamental types and shared utilities. | Work in progress |
| [Encoding](https://phayes.github.io/fisher/encoding.html) | Data encoding, decoding, and representation. | Work in progress |
| [Geometry](https://phayes.github.io/fisher/geom.html) | Geometric calculations and primitives. | Work in progress |
| [Hashing](https://phayes.github.io/fisher/hash.html) | Hash functions and related operations. | Work in progress |
| [Mathematics](https://phayes.github.io/fisher/math.html) | Mathematical functions and numerical algorithms. | Work in progress |
| [Memory](https://phayes.github.io/fisher/memory.html) | Memory operations and shared-memory utilities. | Work in progress |
| [Random](https://phayes.github.io/fisher/rand.html) | Random number generation. | Work in progress |
| [Spatial](https://phayes.github.io/fisher/spatial.html) | Spatial algorithms and data structures. | Work in progress |
| [Statistics](https://phayes.github.io/fisher/stats.html) | Statistical calculations and analysis. | Work in progress |

### Development Status

Each domain is assigned one of three statuses:

- **Planned:** Identified for future development.
- **Work in progress:** Implementation has begun, but the domain is not yet complete.
- **Finished:** The planned functionality has been implemented.

The status of each domain will be updated as development progresses.

For detailed functions, signatures, and contracts, see the [generated library reference](docs/lib/README.md).

## Using Fisher

Fisher provides WESL modules that can be imported into compute shaders.

For example, a shader can use Fisher's workgroup reduction functionality:

```wesl
public import fisher::compute_config::WORKGROUP_SIZE;

import fisher::compute_config::WorkgroupContext;
import fisher::math::reduction::workgroup::reduce_sum_u32;

@group(0) @binding(0)
var<storage, read_write> output: array<u32>;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext) {
    output[ctx.index] = reduce_sum_u32(1u, ctx);
}
```

This example computes a workgroup reduction and writes the result to a storage buffer.

See the [compute configuration guide](docs/compute_config.md) for details.

## The Fisher Book

**[Read the Fisher Book](https://phayes.github.io/fisher/)**

The Fisher Book is the companion guide to the library, covering:

- Library architecture and design principles
- General-purpose GPU computing
- Workgroup-level parallel algorithms
- Computational domains and their APIs
- Practical shader examples
- Performance and implementation considerations

The book complements Fisher's generated API reference with explanations, examples, and guidance for using its computational primitives.

## Development

Fisher uses Rust-based development tooling to generate, validate, document, and test its WESL shader modules.

### Common commands

```bash
# Generate library artifacts
cargo run --locked -- generate

# Validate the library
cargo run --locked -- check

# Generate documentation
cargo run --locked -- doc

# Run GPU tests (requires a GPU)
cargo run --locked -- test

# Run Rust tooling tests
cargo test
```

### Build the documentation book

```bash
cargo install mdbook --version 0.5.4 --locked
cargo run --locked -- doc
mdbook build --open
```

For development guidance, consult:

- [Contributor Guide](docs/contributing/index.md)
- [Testing Guide](docs/contributing/testing.md)
- [Compute Configuration](docs/compute_config.md)

## Roadmap

Fisher's development priorities are:

1. **Expand computational domains:** Implement and refine reusable shader algorithms across the library.
2. **Strengthen workgroup-level parallelism:** Improve collective operations, shared-memory algorithms, and subgroup support.
3. **Improve documentation:** Expand the Fisher Book, API reference, and examples.
4. **Introduce kernel-level parallelism:** Support higher-level composition and coordination of GPU compute operations.

## Project Status

Fisher is an experimental, evolving shader library. APIs and implementations may change as development progresses.

Contributions and feedback are welcome.

## Resources

- [GitHub Repository](https://github.com/phayes/fisher)
- [The Fisher Book](https://phayes.github.io/fisher/)
- [Library Reference](docs/lib/README.md)
- [Compute Configuration](docs/compute_config.md)
- [Contributor Guide](docs/contributing/index.md)
- [Testing Guide](docs/contributing/testing.md)
