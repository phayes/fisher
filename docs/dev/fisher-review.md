# Fisher: architecture and implementation review

**Repository:** [phayes/fisher](https://github.com/phayes/fisher)  
**Reviewed:** `master`, November 28, 2026  
**Status:** Work in progress; recommendations are intended to inform design before API stabilization.

## Executive summary

Fisher has a coherent architecture for a portable, engine-independent WESL computational library. Offline specialization, committed generated shaders, a central type registry, explicit execution contracts and an integrated shader test runner are appropriate foundations.

The main risk is expanding the catalogue before settling numerical semantics, public API conventions, collective composition and downstream distribution. Aim for a small, dependable GPU foundational library first, with MOPMesh as a real consumer. Expand into domain-specific algorithms after the foundational interfaces are established.

## 1. Implementation findings

| Priority | Finding | Recommended action |
| --- | --- | --- |
| High | Approximate equality documents unconditional NaN and infinity behaviour that is not a safe portable WGSL guarantee. | Establish finite-input semantics as the portable baseline; document limitations of non-finite inputs. |
| High | The current CI workflow validates shaders but does not run the GPU correctness suite. | Add GPU execution to CI when practical; evaluate a software Vulkan adapter for routine tests and use real hardware for release validation. |
| Medium | Approximate equality returns different kinds of masks for scalars, vectors and matrices. | Decide whether whole-value comparisons and elementwise comparisons should be separate public API families. |
| Medium | GPU test execution uses an indefinite device poll. | Consider configurable timeouts and process isolation as concurrent algorithms become more complex. |
| Deferred | Each reduction specialization owns a separate module-level workgroup scratch array. | Retain internal scratch allocation and document composition contracts. Defer caller-provided scratch until `unrestricted_pointer_parameters` is more widely available; review NVIDIA CUB for design ideas. |

### 1.1 Approximate equality

Source: [approx_eq.wesl.j2](https://github.com/phayes/fisher/blob/master/src/shaders/math/approx_eq.wesl.j2).

The current implementation uses an equality check combined with absolute tolerance. Its comments promise that equal infinities match and NaNs never match. WGSL's floating-point model does not justify these as unconditional portable guarantees. Document supported finite inputs, tolerance requirements, and limitations around non-finite values and overflow.

Current return types differ by shape:

- Scalars return `bool`.
- Vectors return boolean vectors.
- Matrices return floating-point matrices containing zeroes and ones, reflecting WGSL's lack of boolean matrices.

Before stabilizing the API, consider separating whole-value equality (always returning `bool`) from elementwise comparisons (returning a mask). Also consider making absolute and relative tolerance distinct, with a combined comparison where useful. Suggested function families:

| Family | Possible semantics |
| --- | --- |
| `approx_eq_abs` | Absolute tolerance |
| `approx_eq_rel` | Relative tolerance |
| `approx_eq` | Combined absolute and relative tolerance |
| `approx_eq_each` | Elementwise comparison |

A common combined tolerance criterion is `abs(a - b) <= max(abs_tol, rel_tol * max(abs(a), abs(b)))`. Its implementation still needs an explicit policy for overflow, underflow, non-finite inputs and tolerance validity. Do not adopt the formula mechanically as a guarantee for all floating-point inputs.

### 1.2 Integer division

Sources: [div_ceil.wesl.j2](https://github.com/phayes/fisher/blob/master/src/shaders/math/div_ceil.wesl.j2), [div_euclid.wesl.j2](https://github.com/phayes/fisher/blob/master/src/shaders/math/div_euclid.wesl.j2).

The ceiling division implementation avoids overflow in the common `(value + divisor - 1) / divisor` idiom. Euclidean remainder also addresses the minimum signed integer divisor through wrapping arithmetic. These are useful examples of the care required for foundational shader functions.

Establish a consistent library-wide policy for integer operations:

- Ordinary overflow follows the documented WGSL semantics unless a function explicitly provides checked or saturating arithmetic.
- Division by zero is a documented precondition violation for the division helpers.
- The minimum signed integer divided by `-1` is an explicitly documented exceptional quotient.
- Vector operations are componentwise unless stated otherwise.

Use algebraic invariants and host-library comparisons for test cases. For Euclidean division, check `a = b*q + r` and `0 <= r < abs(b)` in a sufficiently wide host integer type, handling the unrepresentable signed quotient separately.

### 1.3 Workgroup reduction

Sources: [reduce_sum.wesl.j2](https://github.com/phayes/fisher/blob/master/src/shaders/compute/reduce_sum.wesl.j2), [reduce_sum.test.wesl.j2](https://github.com/phayes/fisher/blob/master/src/shaders/compute/reduce_sum.test.wesl.j2).

The halving-stride tree is a reasonable portable baseline. The final barrier protects sequential scratch reuse by ensuring all invocations have read the result before any invocation reuses the allocation. Existing tests cover inactive logical lanes, repeated calls, negative values and integer overflow.

The main design issue is composition: separate live scratch arrays across different collective functions and specializations can increase workgroup memory consumption. Actual consumption depends on which declarations survive linking and compilation. Verify this with real consumer shaders rather than assuming every generated variant consumes memory.

Keep the convenient self-contained collective API with module-level scratch allocation. Explicitly defer caller-provided scratch and related scratch-sharing interfaces until the WGSL language extension [`unrestricted_pointer_parameters`](https://www.w3.org/TR/WGSL/#language-extension-unrestricted_pointer_parameters) is more widely available across Fisher’s target toolchains and implementations, and real consumer workloads justify the additional complexity.

Review [NVIDIA CUB](https://nvidia.github.io/cccl/cub/) for design ideas, particularly its block-level collectives, internally allocated versus caller-provided temporary storage, storage reuse, and synchronization contracts. Treat CUB as an API design reference rather than a direct implementation model, since CUDA and WGSL have different memory and pointer capabilities.

The current workgroup sizes are 32, 64, 128 and 256, corresponding to 128, 256, 512 and 1,024 bytes of scratch per scalar reduction specialization. Consider centralizing these sizes if more collective families or capability profiles need them. Avoid treating any particular size as universally optimal.

## 2. Architecture and public API

Source: [architecture.md](https://github.com/phayes/fisher/blob/master/docs/dev/architecture.md).

Retain the following architectural decisions:

- MiniJinja as an offline authoring and specialization tool, not a consumer dependency.
- Committed generated WESL, with templates as the authoritative source.
- A central type registry and predictable concrete names such as `div_ceil_u32`, `div_ceil_vec3i` and `reduce_sum_f32_64`.
- Separation of portable shader functions from host-specific orchestration.
- A baseline without mandatory optional GPU capabilities; optimized subgroup variants can be added later.

Formalize the naming grammar (`{operation}_{type}[_{specialization}]`) and how execution scope is distinguished when several implementations of the same operation exist. Keep specialization policy consistent without introducing an unnecessarily elaborate template DSL.

Classify execution independently from shader stage:

| Scope | Contract |
| --- | --- |
| Invocation-local | No collective participation required; applicable shader stages documented. |
| Subgroup collective | Subgroup participation and optional capability requirements documented. |
| Workgroup collective | Workgroup dimensions, uniform control flow, lane participation, barriers and scratch requirements documented. |
| Device-wide algorithm | Dispatch boundaries, resource lifetime and host coordination explicitly specified. |

Do not make multi-dispatch host orchestration a mandatory part of the core WESL library.

## 3. Testing strategy

Sources: [test.rs](https://github.com/phayes/fisher/blob/master/src/test.rs), [check.rs](https://github.com/phayes/fisher/blob/master/src/check.rs), [shader.rs](https://github.com/phayes/fisher/blob/master/src/shader.rs), [CI workflow](https://github.com/phayes/fisher/blob/master/.github/workflows/ci.yml).

### Native WESL tests

The existing framework discovers `test_` functions, generates compute entry points, and interprets scalar, vector and matrix results as assertions. This is a valuable low-friction testing model. Preserve it.

Allow normal compiler optimization of native tests.

Prioritize representative examples, edge cases, mathematical invariants, scalar/vector consistency and collective participation. For floating-point reductions, add cancellation, fractional values and mixed-magnitude cases in addition to exactly representable integer-valued floats.

### Host-backed tests

Add `src/test/lib` with host-backed tests using the Rust standard library and appropriate dev dependencies as independent oracles. Select dependencies based on their numerical contracts, maintenance, licensing and relevance; reference libraries may intentionally implement different overflow or tolerance policies.

A shared execution helper can compile/link the test shader, upload input buffers as needed, dispatch, and read back typed results. Leave case generation, reference calculations, tolerances and assertions to individual Rust tests. Avoid building a second independent GPU test framework.

Use `#[cfg(test)]` and `cargo test` for host-backed tests if they depend on Cargo dev dependencies. Running them through the ordinary `fisher test` binary would require a different dependency or target arrangement.

Deterministic randomized testing, multiple-workgroup dispatches, adapter selection and better diagnostics are useful incremental improvements as algorithms require them. Do not require all of this before adding straightforward reference comparisons.

### CI and portability

Current CI checks formatting, Clippy, Rust tests and shader validation. It does not invoke `fisher test`. Compilation and Naga validation are necessary but cannot establish numerical or synchronization correctness on hardware.

Evaluate routine software-adapter GPU testing and separate real-hardware validation. Report unavailable GPU execution as not run, not passed. Before claiming broad portability, verify representative shaders across actual supported backends and both Rust and JavaScript WESL toolchains.

Targeted runtime-only tests for compiler and hardware numerical discrepancies can be added later if needed.

## 4. Documentation and metadata

Source: [roadmap.md](https://github.com/phayes/fisher/blob/master/docs/dev/roadmap.md).

The planned generated documentation, family/variant annotations and progressive enhancement for specialization tabs are sensible. Extend metadata selectively to include execution and resource contracts where useful. An illustrative format:

```wgsl
/// Workgroup sum reduction.
/// @family reduce_sum
/// @variant type=f32 workgroup_size=64
/// @scope workgroup
/// @stage compute
/// @uniform_control_flow required
/// @scratch_bytes 256
```

Use WESL conditional compilation for optional capabilities rather than introducing separate capability metadata. Start with the fields required for reliable documentation. Avoid over-engineering a metadata schema before it has consumers. Human-readable contracts should remain authoritative and complete enough to explain resource layout, aliasing, participation, synchronization and numerical assumptions.

The current [README](https://github.com/phayes/fisher/blob/master/README.md) mainly addresses contributors. Add a consumer-facing description, experimental status, supported toolchains and a minimal import example once packaging is available:

```wesl
import fisher::math::div_ceil::div_ceil_u32;

fn groups_for_elements(count: u32) -> u32 {
    return div_ceil_u32(count, 64u);
}
```

## 5. Distribution and roadmap

Move minimal Cargo and npm packaging earlier than currently planned. Even a small package establishes namespace, import paths, visibility, transitive dependencies, resource reachability and toolchain compatibility before the API grows. Test consumption from clean downstream projects that do not require the Fisher CLI or template engine.

Use MOPMesh as the first real consumer to drive priorities. Preserve third-party licensing and notices when extracting code, especially where MOPMesh or upstream sources use different licenses.

Suggested scope progression:

| Phase | Scope |
| --- | --- |
| Foundation | Math, bits, memory/indexing, hashing, encoding, workgroup reductions and scans. |
| Computational infrastructure | Atomics, collections, spatial primitives, geometry, linear algebra, random generation. |
| Applied algorithms | Statistics, numerical solvers, signal processing, filtering, graphics and other specialized domains. |

The broader existing roadmap is a useful catalogue, but should not become a prerequisite for initial release. Prefer a small library used by MOPMesh over a broad collection of unconsumed functions.

## 6. Recommended priorities

| Priority | Task |
| --- | --- |
| P0 | Establish numerical semantics and public API naming conventions. |
| P0 | Add host-backed tests using established Rust reference libraries and native test assertions. |
| P1 | Add GPU correctness execution to CI when a suitable environment is available. |
| P1 | Establish collective execution and resource contracts. |
| P1 | Implement minimal Cargo and npm distribution and clean-consumer smoke tests. |
| P1 | Migrate initial MOPMesh functionality and validate actual usage. |
| P1 | Generate documentation and minimal function metadata. |
| P2 | Expand cross-backend testing, failure diagnostics and reproducible benchmarks. |
| P2 | Expand foundational modules based on consumer needs. |
| Stretch | Caller-managed collective scratch, once `unrestricted_pointer_parameters` is more widely available and consumer needs justify it; review NVIDIA CUB for API ideas. |
| Stretch | Explicit runtime-only inputs for compiler/hardware numerical edge cases; advanced subgroup optimizations and device-wide algorithms as warranted. |

## Review scope and limitations

This is a static review of selected repository files on `master`, including architecture, roadmap, generation, validation, CI, test harness and representative shader templates. The compiler, GPU tests and benchmarks were not run. Not every Rust source file was audited. Current WESL packaging APIs and backend-specific behaviour were not independently verified. Proposed API names are illustrative. Resource composition and portability concerns are design risks, not experimentally reproduced failures.
