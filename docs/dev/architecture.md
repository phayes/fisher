# Fisher Architecture

## 1. Purpose

Fisher is an experimental portable, engine-independent library of reusable shader primitives for WESL, with an initial emphasis on general-purpose GPU computation. 

Fisher aims to distinguish itself by providing compute primitives, numerical utilities, data structures, explicit synchronization contracts, and permissive licensing.

## 2. Type system and specialization

### Numeric and Boolean types

| Scalar | 2 components | 3 components | 4 components |
|---|---|---|---|
| `f32` | `vec2f` | `vec3f` | `vec4f` |
| `i32` | `vec2i` | `vec3i` | `vec4i` |
| `u32` | `vec2u` | `vec3u` | `vec4u` |
| `f16` | `vec2h` | `vec3h` | `vec4h` |
| `bool` | `vec2<bool>` | `vec3<bool>` | `vec4<bool>` |

### Matrix Types

Matrices support f32 and f16, with two to four columns and rows.

| Columns / Rows | 2         | 3         | 4         |
|----------------|-----------|-----------|-----------|
| 2              | `mat2x2f` | `mat2x3f` | `mat2x4f` |
| 3              | `mat3x2f` | `mat3x3f` | `mat3x4f` |
| 4              | `mat4x2f` | `mat4x3f` | `mat4x4f` |

Not every operation applies to every type. For example, integer ceiling division should be specialized for appropriate integer types, while normalization applies to floating-point vectors. 

## 3. Jinja2 as an offline specialization tool

Jinja templates provide author-time monomorphization: one maintained algorithm can produce multiple concrete WESL implementations. 

### Example: numeric functions

`src/shaders/math/powers.wesl.j2`:

```jinja2
// Generated file. Edit the corresponding Jinja template instead.
{% for t in types %}
public fn square_{{ t.name }}(x: {{ t.wgsl }}) -> {{ t.wgsl }} {
    return x * x;
}

public fn cube_{{ t.name }}(x: {{ t.wgsl }}) -> {{ t.wgsl }} {
    return x * x * x;
}
{% endfor %}
```

For a context containing `f32`, `u32`, and `vec3f`, the output includes:

```wesl
public fn square_f32(x: f32) -> f32 {
    return x * x;
}

public fn square_u32(x: u32) -> u32 {
    return x * x;
}

public fn square_vec3f(x: vec3f) -> vec3f {
    return x * x;
}
```

### Example: workgroup reductions

Jinja specializes reductions by scalar type. `fisher::compute_config` supplies
pipeline overrides for the total workgroup size and optional dimensions; the
host keeps those values consistent with the entry point. Each retained type
uses `4 * WORKGROUP_SIZE` bytes of scratch, and the reduction accepts any
positive total within device limits. See the [configuration design](compute_config.md).


`src/shaders/compute/reduce_sum.wesl.j2`:

```jinja2
import fisher::compute_config::{WORKGROUP_SIZE, require_workgroup_config};

{% for t in types(lanes=1) %}
var<workgroup> scratch_sum_{{ t.name }}: array<{{ t.wgsl }}, WORKGROUP_SIZE>;

/// Tree reduction returning the sum to every lane.
{% if t.kind == "float" -%}
/// Floating-point sums are order-dependent and can overflow or lose precision.
{% else -%}
/// Integer sums wrap modulo 2^32.
{% endif -%}
/// Requires a positive WORKGROUP_SIZE matching the entry point's total invocations.
/// Supports arbitrary sizes, including one and non-powers of two.
/// All lanes must call in uniform control flow, using their local_invocation_index.
/// Inactive logical lanes must participate with {{ t.zero }}.
/// Uses 4 * WORKGROUP_SIZE bytes of scratch for this type.
/// The final barrier allows sequential reuse; overlapping calls are unsupported.
///
/// Type: {{ t.name }}
public fn reduce_sum_{{ t.name }}(value: {{ t.wgsl }}, lane: u32) -> {{ t.wgsl }} {
    require_workgroup_config();
    scratch_sum_{{ t.name }}[lane] = value;
    workgroupBarrier();

    var remaining_count = WORKGROUP_SIZE;
    while remaining_count > 1u {
        // Keep the unpaired element in the lower half when remaining_count is odd.
        // Source and destination ranges are disjoint within each round.
        let pairs = remaining_count / 2u;
        let remaining = remaining_count - pairs;
        if lane < pairs {
            scratch_sum_{{ t.name }}[lane] += scratch_sum_{{ t.name }}[lane + remaining];
        }
        workgroupBarrier();
        remaining_count = remaining;
    }

    let result = scratch_sum_{{ t.name }}[0];
    workgroupBarrier();
    return result;
}
{% endfor %}
```

## 6. Central type registry

Keep type properties in one source of truth, rather than repeating type lists and literal spellings in templates.

`src/types.toml` (excerpt):

```toml
[types.f32]
wgsl = "f32"
kind = "float"
bits = 32
lanes = 1
signed = true
zero = "0.0"
one = "1.0"

[types.u32]
wgsl = "u32"
kind = "integer"
bits = 32
lanes = 1
signed = false
zero = "0u"
one = "1u"

[types.i32]
wgsl = "i32"
kind = "integer"
bits = 32
lanes = 1
signed = true
zero = "0i"
one = "1i"

[types.vec3f]
wgsl = "vec3f"
kind = "float"
bits = 32
lanes = 3
signed = true
scalar = "f32"
zero = "vec3f(0.0)"
one = "vec3f(1.0)"
```

Here `bits` describes the scalar element width, not the size of a vector's memory representation. Additional metadata can describe matrix dimensions, optional capabilities, and valid operations. Keep function-specific policy in templates or an operation manifest rather than trying to encode every semantic constraint in the type registry.

## 7. Repository and CLI architecture

```text
fisher/
├── Cargo.toml                    # Rust CLI crate
├── Cargo.lock
├── LICENSE-MIT
├── LICENSE-APACHE
├── src/
│   ├── main.rs                   # fisher binary and clap dispatch
│   ├── cli.rs                    # CLI argument and subcommand definitions
│   ├── generate.rs               # Template discovery and rendering
│   ├── types.rs                  # TOML type registry and validation
│   ├── check.rs                  # Freshness check; compile and validate fixtures and tests
│   ├── shader.rs                 # Shared WESL linking and Naga validation
│   ├── test/                     # Public Rust test API: compile, expectations, GPU, reports
│   ├── test_command.rs           # Fisher test setup and CLI reporting
│   ├── package.rs                # Cargo and npm package assembly
│   ├── types.toml                # Source of truth for concrete shader types
│   └── shaders/                  # Jinja2-compatible authoring templates
│       ├── compute_config.wesl.j2 # Shared pipeline configuration
│       ├── math/
│       ├── geometry/
│       ├── bits/
│       ├── spatial/
│       ├── compute/
│       └── collections/
├── shaders/                      # Generated, committed WESL source
│   ├── compute_config.wesl
│   ├── math/
│   ├── geometry/
│   ├── bits/
│   ├── spatial/
│   ├── compute/
│   └── collections/
├── tests/                        # Rust integration tests (and optional shader fixtures)
├── docs/
├── wesl.toml                     # WESL metadata; root = "shaders"
└── dist/                         # Generated distribution artifacts (ignored)
```

The four core paths are fixed: `src/` contains the Rust binary implementation, `src/shaders/` contains authoring templates, `src/types.toml` defines the types, and `shaders/` contains generated WESL. The remaining filenames are implementation proposals. `shaders/` is generated-only: even a module with no substitutions is authored as a template under `src/shaders/`. This gives every output one authoritative source and avoids accidentally overwriting handwritten files.

### Rust implementation

Use `clap` with its derive API for command parsing, `minijinja` for Jinja2-compatible rendering, `serde` and `toml` for loading the type registry, and the Rust WESL compiler plus Naga for shader validation. GPU tests use `wgpu`. Cargo.lock pins the implementation dependencies. The binary should not spawn Python or require a Python installation.

```rust
use clap::{Parser, Subcommand};

#[derive(Parser)]
#[command(name = "fisher", version, about = "WESL standard library tooling")]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Subcommand)]
enum Command {
    Generate,
    Check,
    Test,
    Package {
        #[command(subcommand)]
        target: PackageTarget,
    },
}

#[derive(Subcommand)]
enum PackageTarget {
    Cargo,
    Npm,
}

fn main() -> anyhow::Result<()> {
    let cli = Cli::parse();
    let root = repository::discover(&std::env::current_dir()?)?;
    match cli.command {
        Command::Generate => generate::run(&root),
        Command::Check => check::run(&root),
        Command::Test => test_command::run(&root),
        Command::Package { target } => package::run(&root, target),
    }
}
```

The snippet illustrates the CLI contract; module declarations, error handling and the command implementations are omitted.

### Command contract

| Command | Responsibility | Output |
|---|---|---|
| `fisher generate` | Render templates using the type registry and validate generation inputs. | Updated `shaders/` tree. |
| `fisher check` | Check generated-source freshness and compile and validate shader tests and consumer fixtures. No GPU required. | Check report and nonzero exit on failure. |
| `fisher test` | Run shader tests on the GPU; see [writing tests](../testing.md). | Test report and nonzero exit on failure. |
| `fisher package cargo` | Assemble and verify a Cargo-consumable WESL package. | Cargo package staging directory and package archive under `dist/`. |
| `fisher package npm` | Assemble and verify an npm-consumable WESL package. | npm package staging directory and tarball under `dist/`. |

Commands operate on the Fisher repository root (discover it from the current directory and its ancestors, or fail with a clear diagnostic). Commands return nonzero on failure. Packaging builds local artifacts only; registry publication is a separate, explicit release action. Optional flags can be added later without changing the five core commands.

### Generation pipeline

1. Load `src/types.toml` into typed Rust structures; reject invalid or duplicate type definitions and unsupported specialization parameters.
2. Recursively discover `.wesl.j2` templates under `src/shaders/`. Resolve Jinja includes relative to that source root; shared include files must not be emitted as shader modules.
3. Construct a deterministic template context from the type registry, including named types and ordered type families. Each template selects applicable types. Workgroup sizes are supplied at pipeline creation through `fisher::compute_config`. Avoid relying on unspecified map iteration order.
4. Render with strict undefined-variable handling, stable whitespace and UTF-8/LF output. Do not include timestamps or machine-specific paths in the result. Validate that every output path is unique and stays within the output tree.
5. Map each template to the corresponding `.wesl` file, preserving its relative directory. For example, `src/shaders/compute/reduce_sum.wesl.j2` becomes `shaders/compute/reduce_sum.wesl`.
6. Render into a temporary tree before updating `shaders/`, so template errors do not leave partial output. Remove stale generated files and avoid rewriting unchanged files. Commit the resulting WESL to version control.

Generated modules use a source header such as `// Generated by fisher generate from src/shaders/compute/reduce_sum.wesl.j2. Do not edit.` The templates and registry are the canonical inputs. Fisher can use template-specific contexts or explicit specialization manifests later if individual templates become difficult to maintain.

### Packaging pipeline

Both package targets consume the same generated `shaders/` tree. They must refuse stale generation output and failed required validation, rather than silently packaging divergent sources.

- **Cargo:** create a separate shader-library crate in a staging directory, with the generated WESL, the required WESL package metadata/build artifact integration, license files, and Rust package exports. The consumer-facing crate must not build or depend on the Fisher CLI or its generation and GPU testing dependencies. Verify that a clean downstream Rust project can register the exported package and compile an import from `fisher`.
- **npm:** stage the generated WESL and the package metadata/artifacts expected by the JavaScript WESL linker. Verify that a clean JavaScript consumer can resolve and compile imports from the same `fisher` namespace. The npm package must not require Rust or the CLI at installation or link time.

Keep the release version, license expression, shader namespace and source content consistent between both outputs. The root CLI crate and generated consumer package must have distinct build identities if their names would otherwise collide; exact registry names and package metadata are to be verified against current WESL tooling and registry availability. The shader namespace remains `fisher` in both targets.

## 8. MOPMesh as the first consumer

The existing MOPMesh architecture already separates reusable WESL modules from runtime shader entry points. Extracting generic functionality would reduce mesh-specific code ownership and give the standard library a real integration test.

| MOPMesh source | Candidate standard library feature | Priority |
|---|---|---|
| [`shaders/parallel/grid.wesl`](https://github.com/phayes/mopmesh/blob/master/shaders/parallel/grid.wesl) | Dispatch indexing | High |
| [`shaders/parallel/scan.wesl`](https://github.com/phayes/mopmesh/blob/master/shaders/parallel/scan.wesl) | Workgroup prefix sums | High |
| [`shaders/geometry/triangle.wesl`](https://github.com/phayes/mopmesh/blob/master/shaders/geometry/triangle.wesl) | Vector normalization and triangle geometry | High |
| [`shaders/build/morton.wesl`](https://github.com/phayes/mopmesh/blob/master/shaders/build/morton.wesl) | Morton codes and spatial quantization | High |
| [`runtime_shaders/build_split.wesl`](https://github.com/phayes/mopmesh/blob/master/runtime_shaders/build_split.wesl) | Ordered float encoding for atomic min/max | High |
| [`runtime_shaders/reduce.wesl`](https://github.com/phayes/mopmesh/blob/master/runtime_shaders/reduce.wesl) | Workgroup reductions | High |
| [`shaders/topology/patch_map.wesl`](https://github.com/phayes/mopmesh/blob/master/shaders/topology/patch_map.wesl) | Integer hashing; eventually concurrent maps | Medium |
| [`shaders/topology/csr.wesl`](https://github.com/phayes/mopmesh/blob/master/shaders/topology/csr.wesl) | Compressed sparse row ranges | Medium |
| [`runtime_shaders/radix_sort.wesl`](https://github.com/phayes/mopmesh/blob/master/runtime_shaders/radix_sort.wesl) | Workgroup histogram and rank primitives; device-wide radix sort | Later |
| [`runtime_shaders/scan.wesl`](https://github.com/phayes/mopmesh/blob/master/runtime_shaders/scan.wesl) | Hierarchical device-wide scans | Later |

### Generalization requirements

- **Dispatch indexing:** use the shared workgroup dimensions where needed; specify flattening order and overflow preconditions.
- **Scans:** use `WORKGROUP_SIZE` for scratch and participation counts. Declare any power-of-two requirement with `require_power_of_two_workgroup()`; consider work-efficient or optional subgroup algorithms.
- **Reductions:** separate the collective from mesh-specific ownership filtering, scratch buffers and output writes.
- **Geometry:** document finite-input assumptions and numerical overflow/underflow; provide robust normalization where needed.
- **Ordered floats:** define behavior for signed zero, infinities and NaNs; a bitwise total ordering is not identical to ordinary floating-point comparison.
- **Concurrent maps:** remove fixed mesh bindings and headers, define storage and synchronization contracts, and audit concurrency before exposing a general API. Keep the integer hash independent of the map implementation.
- **Radix sorting:** extract useful workgroup primitives before attempting a general device-wide implementation.

MOPMesh's topology, patch/ribbon traversal and mesh-edit operations remain in MOPMesh.

## 9. Distinguish shader primitives from host orchestration

A pure shader library should not depend on a particular host GPU API. Some algorithms can be expressed as single-invocation functions or workgroup collectives; others require multiple dispatches, temporary buffers, and host scheduling.

| Proposed package | Responsibility |
|---|---|
| `fisher` | Portable, importable WESL functions and workgroup collectives |
| Separate host-side compute package (optional, later) | Rust/wgpu host orchestration for device-wide scans, reductions, sorts and compaction |

Multi-dispatch algorithms may also have reusable shader kernels, but their orchestration should not become a mandatory dependency of `fisher`. Other runtimes, including JavaScript/WebGPU, could implement their own orchestration over the same kernels.

## 10. Testing and publishing

### Generation and build checks

See [Writing Fisher tests](../testing.md) for test authoring and execution.
`fisher check` validates sources without GPU execution; `fisher test` runs
shader correctness tests. The current CI runs formatting, Clippy, Rust tests,
and `fisher check`. GPU correctness execution is a release requirement that
still needs CI infrastructure.

The public Rust API in `src/test/` owns compilation, explicit expectations,
isolated test dispatches, and typed reports. `src/test_command.rs` is its CLI
client and supplies repository rendering and Fisher-specific configuration.
The API remains a module in the existing binary target.

1. Pin the authoring dependencies and regenerate source deterministically.
2. Run generation in CI and reject differences or stale generated files.
3. Compile a downstream consumer for every supported specialization or specialization family, ensuring generated functions are actually referenced.
4. Validate the linked WGSL with Naga, and test the JavaScript WESL toolchain separately before claiming cross-toolchain support.
5. Verify package imports, visibility, transitive dependencies, and dead-code elimination/resource usage.
6. Build and smoke-test both packaged libraries without Fisher or a template engine in the downstream project.

MOPMesh's [`tests/wesl_package.rs`](https://github.com/phayes/mopmesh/blob/master/tests/wesl_package.rs) and [`build.rs`](https://github.com/phayes/mopmesh/blob/master/build.rs) provide starting patterns for package generation and downstream validation.

### GPU correctness and performance

- Compare GPU results against independent CPU reference implementations, including randomized inputs and boundary cases.
- Test zero values, extreme values, overflow, degenerate geometry, partial logical workgroups, and repeated collective calls.
- Test collective composition and workgroup scratch memory requirements.
- Document supported workgroup sizes, barriers, uniform-control-flow requirements, optional capabilities and memory constraints.
- Test across available Metal, Vulkan, D3D12 and browser WebGPU implementations before making portability guarantees.
- Benchmark representative algorithms and distinguish correctness-oriented portable baselines from optimized implementations.

### Licensing and release

Fisher is dual-licensed under either the MIT license or Apache License, Version 2.0, at the recipient’s option. Use the SPDX expression `MIT OR Apache-2.0` in both Cargo and npm metadata and include `LICENSE-MIT` and `LICENSE-APACHE` in both distributions. This applies to original Fisher code, templates and generated shader source; third-party material remains subject to its applicable terms.

Review MOPMesh's BSD-2-Clause license, third-party notices and any upstream RXMesh-derived code before moving implementations into a differently licensed package. Preserve required notices and confirm relicensing rights where applicable.

Publish generated source with documentation, examples, tests or test references, and a changelog. Verify package names and current Cargo/npm WESL packaging conventions before release.

## 11. Initial release plan

1. Establish the Rust CLI using clap, the type registry, Jinja generation pipeline, and package validation tests.
2. Extract dispatch indexing, vector/triangle geometry, integer hashing, Morton codes and ordered float encoding from MOPMesh where licensing permits.
3. Extend workgroup collectives with type-specialized scans and reductions using shared pipeline configuration.
4. Integrate Fisher into MOPMesh and verify downstream linking and GPU behavior.
5. Build Cargo and npm artifacts with `fisher package cargo` and `fisher package npm`; smoke-test, then publish an experimental release and solicit feedback from the WESL community.
6. Expand into bitsets, CSR, histograms, compaction and concurrent collections as real consumers require them.

The initial success criterion is a small, tested library that MOPMesh genuinely uses, not the number of functions generated. Offline Jinja specialization provides a straightforward route to a broad concrete API while preserving ordinary WESL distribution and avoiding experimental language features. Standardized generics can be evaluated when widely supported.

## References and review scope

- [WESL specification](https://wesl-lang.dev/spec/README)
- [WGSL specification](https://www.w3.org/TR/WGSL/)
- [LYGIA repository](https://github.com/patriciogonzalezvivo/lygia)
- [LYGIA design guidelines](https://github.com/patriciogonzalezvivo/lygia/blob/main/DESIGN.md)
- [MOPMesh repository](https://github.com/phayes/mopmesh)
- [Jinja documentation](https://jinja.palletsprojects.com/)
- [MiniJinja](https://docs.rs/minijinja/)
- [clap](https://docs.rs/clap/)

This proposal synthesizes the preceding design discussion and the review of selected MOPMesh files on its `master` branch. The Fisher name, core directory layout, command surface, clap usage and dual license are established design decisions. MiniJinja and the test module decomposition are implemented; packaging and broader shader scope remain proposals. The illustrative CLI and shader templates have not been compiled, benchmarked or tested on a GPU as part of this write-up. Exact Cargo/npm packaging APIs, registry names and toolchain-specific language support remain to be verified during implementation.
