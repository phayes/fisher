# `compute_config`

A minimal, dependency-free WESL module providing a shared pipeline configuration contract for portable compute libraries. Independent libraries can use the same workgroup and subgroup configuration without depending on the application's package name or entry point.

Implemented as `fisher::compute_config`, authored in `src/shaders/compute_config.wesl.j2` and generated into `shaders/compute_config.wesl`. Extraction into a standalone `compute_config` package is planned.

For application and library usage, see the [user guide](../compute_config.md).

## Public API

```wesl
/// Workgroup width in dimensional mode. The host must supply a positive value.
/// The zero default deliberately rejects missing dimensional configuration.
public override WORKGROUP_SIZE_X: u32 = 0u;

/// Workgroup height in dimensional mode. Defaults to one.
public override WORKGROUP_SIZE_Y: u32 = 1u;

/// Workgroup depth in dimensional mode. Defaults to one.
public override WORKGROUP_SIZE_Z: u32 = 1u;

/// Total invocations per workgroup. Supply this directly in scalar mode.
/// In dimensional mode, leave it unset so it derives the total from X, Y and Z.
public override WORKGROUP_SIZE: u32 =
    WORKGROUP_SIZE_X * WORKGROUP_SIZE_Y * WORKGROUP_SIZE_Z;

/// Subgroup size required by the algorithm, with no default.
/// Available with the WESL subgroups feature. Required only when statically
/// used; it does not configure the hardware size.
@if(subgroups)
public override SUBGROUP_SIZE: u32;

// Internal validation values. Keep division in override initializers: Naga 30
// does not reject division by zero in the equivalent function-body expression.
// The host must never set these overrides; doing so bypasses the requirements.
// Unreferenced requirements are removed by the linker.
override valid_workgroup: u32 = 1u / u32(WORKGROUP_SIZE > 0u);
override valid_dimensions: u32 = 1u / u32(WORKGROUP_SIZE_X > 0u);
override valid_power_of_two_workgroup: u32 = 1u / u32(
    WORKGROUP_SIZE > 0u &&
    (WORKGROUP_SIZE & (WORKGROUP_SIZE - 1u)) == 0u
);
@if(subgroups)
override valid_subgroup: u32 = 1u / u32(SUBGROUP_SIZE > 0u);

/// Require a positive WORKGROUP_SIZE, in either configuration mode.
/// A reachable call rejects missing or zero configuration at pipeline creation,
/// even when the entry point does not use WORKGROUP_SIZE in its attributes.
public fn require_workgroup_config() {
    _ = valid_workgroup;
}

/// Require dimensional configuration: WORKGROUP_SIZE_X must be positive.
/// Call in any function that needs X/Y/Z metadata, including internal helpers.
/// A reachable call rejects scalar-only configuration at pipeline creation.
public fn require_dimensional_config() {
    _ = valid_dimensions;
}

/// Require a positive power-of-two WORKGROUP_SIZE, in either configuration mode.
/// A reachable call rejects an incompatible total at pipeline creation.
public fn require_power_of_two_workgroup() {
    _ = valid_power_of_two_workgroup;
}

/// Require a supplied, positive SUBGROUP_SIZE at pipeline creation.
/// Available only with the WESL subgroups feature.
/// Hardware support, size control, power-of-two and divisibility requirements
/// remain the consumer's responsibility.
@if(subgroups)
public fn require_subgroup_config() {
    _ = valid_subgroup;
}
```

`WORKGROUP_SIZE` is the total number of invocations per workgroup. The X, Y and Z overrides describe its shape when dimensional configuration is used. `SUBGROUP_SIZE` is optional at the package level, but mandatory for pipelines that statically use it.

## Consumer configuration

The application selects exactly one workgroup configuration mode per pipeline. Its entry point and host must agree on that mode.

### Scalar mode

```wesl
public import fisher::compute_config::WORKGROUP_SIZE;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main() {
    // Invoke compute libraries.
}
```

The host supplies `WORKGROUP_SIZE`, for example `128`. It must not supply the dimensional overrides. X retains its invalid default of zero; scalar mode therefore does not provide usable dimensional metadata.

### Dimensional mode

```wesl
public import fisher::compute_config::{
    WORKGROUP_SIZE_X,
    WORKGROUP_SIZE_Y,
    WORKGROUP_SIZE_Z
};

@compute @workgroup_size(
    WORKGROUP_SIZE_X,
    WORKGROUP_SIZE_Y,
    WORKGROUP_SIZE_Z
)
fn main() {
    // Invoke compute libraries.
}
```

The host supplies X and optionally Y and Z (both default to one). Downstream libraries obtain the derived total through `WORKGROUP_SIZE`. Do not explicitly override the total in this mode. It need not be re-exported by the main module because it has a default initializer.

| Mode | Host overrides | Actual dimensions | Total |
| --- | --- | --- | ---: |
| Scalar | `WORKGROUP_SIZE = 128` | 128 x 1 x 1 | 128 |
| Dimensional | `WORKGROUP_SIZE_X = 128` | 128 x 1 x 1 | 128 |
| Dimensional | X = 16, Y = 8 | 16 x 8 x 1 | 128 |
| Dimensional | X = 8, Y = 4, Z = 4 | 8 x 4 x 4 | 128 |
| Either | None | Invalid | Pipeline error |

The zero default for X is intentional: omitting the required configuration produces an invalid workgroup dimension at pipeline creation. No conditional selection or runtime checks are needed in the entry point. The host enforces mutually exclusive configuration modes and device limits.

## Library usage

A dimension-independent library imports only the total:

```wesl
import fisher::compute_config::WORKGROUP_SIZE;

var<workgroup> scratch: array<f32, WORKGROUP_SIZE>;
```

A spatial algorithm can import X, Y and Z individually. Such a library requires dimensional mode, even for a one-dimensional workgroup.

All libraries must resolve their imports to the same package instance and declarations. The consumer's main module re-exports host-settable overrides using `public import`; libraries do not independently expose pipeline constants.

### Reusable pipeline validation

The configuration package exposes public, parameterless validation functions. A library calls whichever checks its algorithm requires; it does not need to declare its own assertion overrides or modify the consumer entry point.

```wesl
import fisher::compute_config::{
    WORKGROUP_SIZE_X,
    WORKGROUP_SIZE_Y,
    WORKGROUP_SIZE_Z,
    require_dimensional_config
};

public fn process() {
    require_dimensional_config();
    // Spatial algorithm.
}
```

| Function | Requirement |
| --- | --- |
| `require_workgroup_config()` | Total workgroup size must be positive, in either mode. |
| `require_dimensional_config()` | X must be positive; scalar-only configuration is rejected. |
| `require_power_of_two_workgroup()` | Total workgroup size must be a nonzero power of two. |
| `require_subgroup_config()` | Subgroup size must be supplied and positive. |

Checks can be composed by calling multiple functions from the same algorithm. The subgroup check does not by itself enforce a particular hardware subgroup size or enable subgroup size control; those remain consumer responsibilities.

The helpers reference four internal validation overrides (one conditional on `subgroups`). Their initializers evaluate the predicates at pipeline creation; a failed predicate produces integer division by zero and rejects the pipeline. Keeping the division in an override initializer is necessary on Naga 30: the equivalent expression directly inside a helper body does not reliably reject invalid values. This is a workaround for the absence of `override_assert`, not a runtime assertion or custom diagnostic mechanism.

Importing a helper alone is insufficient: it must be statically reachable from the selected entry point through a call. No runtime error buffers are needed. The four internal overrides are implementation details, but the pinned WESL linker exposes them under mangled names. The host must never set `valid_workgroup`, `valid_dimensions`, `valid_power_of_two_workgroup`, or `valid_subgroup`: substituting their values bypasses validation. The calls have no observable runtime effect when validation succeeds and can be optimized away; actual code elimination is compiler-dependent.

### Declare requirements wherever they apply

All four `require_*()` helpers are safe to call repeatedly. Treat them as declarative preconditions: place them directly inside any compute-library function that depends on the corresponding configuration, including internal helpers. There is no need to centralize calls in the entry point, deduplicate them across the call graph, or coordinate which library calls them first.

```wesl
import fisher::compute_config::{
    require_dimensional_config,
    require_power_of_two_workgroup
};
@if(subgroups)
import fisher::compute_config::require_subgroup_config;

fn spatial_index() {
    require_dimensional_config();
    // Spatial indexing.
}

fn spatial_reduce() {
    require_dimensional_config();
    require_power_of_two_workgroup();
    spatial_index();
    // Spatial reduction.
}

@if(subgroups)
fn subgroup_reduce() {
    require_power_of_two_workgroup();
    require_subgroup_config();
    // Subgroup reduction.
}
```

Repeated calls have no observable runtime side effects: they do not read or write memory, synchronize invocations, or depend on invocation-specific data. They may be placed in ordinary functions, branches, or loops without introducing barrier-uniformity requirements. The checks are pipeline-wide requirements, not conditional runtime checks: a statically referenced helper can cause pipeline creation to fail even if its call would never execute at runtime.

For valid configurations, the override expressions are resolved at pipeline creation, and an optimizing compiler is expected to eliminate the resulting unused expressions and empty calls, including duplicate calls. Zero generated runtime instructions is an optimization expectation, not a WGSL guarantee. The intended usage is to call the relevant helpers wherever the algorithm needs their guarantees, rather than manually minimizing the number of calls. Verify elimination and invalid-configuration rejection on supported toolchains before claiming zero runtime overhead.

For example, a spatial library called from a scalar-mode entry point must fail pipeline creation because X defaults to zero. A library that never calls the dimensional check can still use scalar mode normally.

## Reduction configuration

`reduce_sum_f32`, `reduce_sum_i32`, and `reduce_sum_u32` import `WORKGROUP_SIZE`
and call `require_workgroup_config()`. They support scalar and dimensional modes
with any positive total within device limits, including one and odd sizes. Each
retained type uses `4 * WORKGROUP_SIZE` bytes of scratch; all lanes participate
with `local_invocation_index`, and inactive logical lanes contribute zero.
The final barrier permits sequential reuse. Subgroup acceleration is future work.

## Optional subgroup configuration

`SUBGROUP_SIZE`, `valid_subgroup`, and `require_subgroup_config()` are guarded
by `@if(subgroups)`. Enable this WESL feature at link time with
`options.features.set("subgroups", true)`; it is disabled by default. Consumers
supporting both paths must also guard subgroup imports and calls. This does not
automatically enable WGSL subgroup operations or request GPU capabilities.
See the [user guide](../compute_config.md#subgroup-configuration)
for a conditional consumer example.

A consumer supporting both configurations guards subgroup imports and calls:

```wesl
public import fisher::compute_config::WORKGROUP_SIZE;
@if(subgroups)
public import fisher::compute_config::SUBGROUP_SIZE;
@if(subgroups)
import fisher::compute_config::require_subgroup_config;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main() {
    @if(subgroups)
    require_subgroup_config();
    // Invoke compute libraries.
}
```

The host supplies `SUBGROUP_SIZE` when the selected shader uses it. This value
does not select a hardware subgroup size. The host checks support, power-of-two
and divisibility requirements, and establishes any fixed-size guarantee needed
by the algorithm. `require_subgroup_config()` checks only positivity.

wgpu 30 reports subgroup size bounds but exposes no required-size pipeline
option. A fixed-size consumer can accept an adapter whose minimum and maximum
both equal its requested size; a range containing that size is insufficient.
See the [host example](../compute_config.md#setting-up-subgroups-in-rust).

## Scope and compatibility

- Configuration is resolved at pipeline creation, not at dispatch. Changing an override requires another pipeline.
- No runtime allocation, logging, or synchronization is introduced by the configuration package.
- The package cannot inspect or enforce the actual dimensions of an arbitrary consumer entry point; matching its attributes to the shared overrides is part of the consumer contract.
- WESL 0.6 mangles imported overrides, including `public import`s. Hosts using this linker must obtain the actual linked declaration names (for example through its mangler/reflection facilities); the source names shown in configuration examples are not literal pipeline constant keys. All imports must resolve to the same module instance.
- CPU tests in [`src/compute_config_tests.rs`](../../src/compute_config_tests.rs) cover configuration specialization and validation failures. GPU tests cover scalar and dimensional reductions. See [writing tests](../testing.md) for shader-test authoring and execution; GPU-specific Rust tests are opt-in with `cargo test --locked -- --ignored`.
- The `subgroups` WESL feature controls declarations. GPU subgroup operations require separate device capabilities; configuration alone enables neither operations nor hardware size control.
- Backend machine-code elimination has not been verified. The validation values resolve at pipeline creation, leaving unused constant reads in the helpers; an optimizing backend is expected to eliminate them and their calls. Zero runtime instructions remains an optimization expectation, not a portable guarantee.


## References

- [WESL visibility and pipeline visibility](https://wesl-lang.dev/spec/Visibility)
- [WESL imports](https://wesl-lang.dev/spec/Imports)
- [WGSL override expressions](https://www.w3.org/TR/WGSL/#override-expressions)
- [WGSL override declarations](https://www.w3.org/TR/WGSL/#override-decls)
- [WGSL workgroup size attribute](https://www.w3.org/TR/WGSL/#workgroup-size-attr)
- [WGSL specification (subgroup size and arithmetic expressions)](https://www.w3.org/TR/WGSL/)
