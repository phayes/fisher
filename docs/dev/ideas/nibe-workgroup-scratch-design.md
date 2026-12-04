# Nibe workgroup scratch memory design

## 1. Decision

Provide a shared, pipeline-configurable workgroup scratch workspace with a **2 KiB minimum default**, automatically growing with the number of workgroup invocations. Nibe owns the internal scratch layout and lifetime contracts. An optional host-side utility calculates the minimum sufficient allocation for a particular shader entry point and pipeline configuration.

The shader library must work without the utility, without experimental WESL generics, and without capacity-specific shader variants. This is a greenfield design.

## 2. Goals

- Decouple scratch capacity from workgroup geometry while retaining a useful lane-dependent default.
- Support algorithms whose workspace requirements depend on element count, bucket count, or other parameters rather than invocation count.
- Reuse scratch storage across sequential algorithms and non-overlapping internal lifetimes.
- Preserve portable WGSL/WESL output usable by both Rust and JavaScript linkers.
- Allow manual and automatically calculated pipeline overrides.
- Keep allocation requirements explicit, verifiable, and documented.

## 3. Workspace declaration

```wesl
import nibe_gpu::workgroup::WORKGROUP_SIZE;

/// Capacity of the shared workgroup scratch workspace in bytes.
public override SCRATCH_BYTES: u32 =
    max(2048u, 20u * WORKGROUP_SIZE);

const WORD_BYTES: u32 = 4u;

var<workgroup> scratch: array<u32, SCRATCH_BYTES / WORD_BYTES>;
```

`SCRATCH_BYTES` is measured in bytes, consistent with WebGPU device limits. The default is at least 2,048 bytes (512 words), or 20 bytes per invocation (five words), whichever is larger. The capacity must be positive and divisible by four; internal array indexing, offsets and slice lengths remain in 32-bit words. A host-provided override replaces this entire default expression and may be smaller or larger, subject to algorithm requirements and device limits.

Allocation is fixed when the compute pipeline is created. It cannot grow during a dispatch. `WORKGROUP_SIZE` must reflect the total number of invocations across all three workgroup dimensions. A separate pipeline may choose different workgroup geometry or scratch capacity.

The workspace is one allocation per workgroup, shared by its invocations; it is not a per-invocation array and is not shared between workgroups.

### Why not BYOB with arbitrary arrays?

WGSL fixed-size workgroup arrays encode their capacity in their type. Pointers to different capacities are not interchangeable, and runtime-sized arrays are restricted to storage memory. Override-sized workgroup arrays can instead be accessed through their module-level declaration, avoiding capacity-specific signatures and experimental const generics.

## 4. Default sizing rationale

Existing Nibe scratch contracts provide evidence for the initial growth factor. The current scratch bank widths are 1, 1, 2, 2, 4 and 4 words per invocation. Representative generated modules declare the following requirements:

| Algorithm family | Existing banks | Words per invocation |
|---|---|---:|
| Scalar reduce and scan | `1a` | 1 |
| Vector reduce and scan | `4a` | 4 |
| Sort and bucket rank | `1a` | 1 |
| Segmented operations | `1a` | 1 |
| Ordered allocation and vote | `1a` | 1 |
| Selected workgroup statistics | `1a`, `4a` | 5 |
| Histogram and broadcast | No declared shared bank | 0* |

*No shared-bank tag does not imply zero total workgroup memory. Histogram and other dedicated globals may require additional storage. The five-word factor is a conservative initial estimate based on inspected contracts, not a proof of the peak requirements of all future implementations.*

### Default capacity by workgroup size

| Workgroup invocations | Default scratch allocation |
|---:|---:|
| 32 | 2 KiB |
| 64 | 2 KiB |
| 128 | 2.5 KiB |
| 256 | 5 KiB |
| 512 | 10 KiB |
| 1,024 | 20 KiB |

The 2 KiB floor provides spare capacity for small workgroups and lane-independent workloads while limiting unnecessary shared-memory reservation.

WebGPU's baseline `maxComputeWorkgroupStorageSize` is 16,384 bytes **per workgroup**, including other reachable workgroup variables and applicable layout accounting. Larger device limits may be requested when supported. The 20 KiB allocation at 1,024 invocations exceeds the baseline; neither this workgroup size nor the corresponding allocation is universally supported. A separate invocation-count limit applies. No automatic clamp should silently reduce scratch below what an algorithm needs.

## 5. GPU occupancy

Physical shared memory is typically provisioned per compute unit or streaming multiprocessor, not per entire GPU. The API's per-workgroup storage limit is distinct from that physical pool.

A simplified upper bound on resident workgroups is:

```text
min(
    floor(shared_memory_per_compute_unit / shared_memory_per_workgroup),
    floor(max_resident_invocations / invocations_per_workgroup),
    max_resident_workgroups
)
```

Registers, allocation granularity, other workgroup allocations, architecture-specific scheduling and shared-memory configuration may further reduce this bound. The actual compiler may optimize physical allocations; the declared reachable workspace is the conservative resource model.

For illustration, assume 1,536 resident invocations, a maximum of 24 resident workgroups, and no other limiting resources. The allocations include the five-word growth factor.

| Physical memory per compute unit | Invocations per workgroup | Resident workgroups with default allocation |
|---|---:|---:|
| 16 KiB | 32 | 8 |
| 16 KiB | 64 | 8 |
| 16 KiB | 128 | 6 |
| 32 KiB | 32 | 16 |
| 32 KiB | 64 | 16 |
| 32 KiB | 128 | 12 |
| 64 KiB | 64 | 24 |
| 64 KiB | 128 | 12 |
| 100 KiB | 64 | 24 |
| 100 KiB | 128 | 12 |

Values are modeled resident workgroups, not measurements or claims about a particular GPU. Higher occupancy can improve latency hiding but does not guarantee higher throughput. Optimizing scratch capacity is most useful when workgroup memory is the actual occupancy bottleneck. It also frees capacity for other workgroup globals and permits larger algorithm configurations.

## 6. Manual scratch layout and lifetime contracts

Nibe is a self-contained library. General-purpose compiler lifetime inference, interference graphs, or dynamic allocators are unnecessary.

Each scratch-consuming algorithm owns a documented internal layout. Manually assign word offsets to regions with overlapping lifetimes and reuse offsets where lifetimes do not overlap. A simple logical slice can be represented by an offset and length when useful:

```wesl
struct ScratchSlice {
    offset: u32,
    len: u32,
}

fn scratch_read(s: ScratchSlice, i: u32) -> u32 {
    return scratch[s.offset + i];
}

fn scratch_write(s: ScratchSlice, i: u32, value: u32) {
    scratch[s.offset + i] = value;
}
```

These internal helpers require callers to ensure `i < s.len` and that the region fits the workspace. Offsets are in words. Scalar and vector representations may be packed and unpacked with WGSL bitcasts; multiword accesses are not automatically atomic.

### Lifetime contract

- A public scratch-consuming collective borrows the required region for the duration of its call and does not retain scratch-backed state after returning.
- The implementation accounts explicitly for overlapping internal regions and nested calls.
- The implementation synchronizes workgroup invocations before reusing regions whenever required by WGSL memory semantics. A workgroup barrier must be reached in valid uniform control flow; returning from a function does not itself synchronize invocations.
- Independent sequential public calls can reuse the same workspace under this contract.
- If an API deliberately exposes persistent scratch state, its separate ownership and sizing contract must be explicit; it is outside the simple maximum-of-calls analysis.

Example: a hypothetical sorting algorithm needs 256 words for keys, 128 words for a histogram during the first phase, and 128 words for scatter during a later phase. If the histogram and scatter lifetimes do not overlap, the same 128-word region may be reused, giving a peak requirement of 384 words rather than 512.

Atomic scratch, if required, needs a separately typed `array<atomic<u32>>` workspace or dedicated globals. Do not alias ordinary `u32` scratch as atomic storage. Account for both allocations in device-limit checks. Retain dedicated workgroup globals where required by WGSL semantics or justified by performance.

## 7. Declarative scratch requirements

Every public scratch-consuming function declares a symbolic upper bound on its internal peak scratch usage, including all nested calls and overlapping lifetimes. Requirements are in bytes, consistent with the public override and analyzer interface. Internal offsets and lengths remain in words.

Illustrative metadata syntax (a Nibe convention, not a WESL language feature):

```wesl
/// @scratch_bytes 4 * WORKGROUP_SIZE
public fn reduce_sum_u32(...) { ... }

/// @scratch_bytes 16 * WORKGROUP_SIZE
public fn reduce_sum_vec4f(...) { ... }

/// @scratch_bytes 20 * WORKGROUP_SIZE
public fn workgroup_statistics_example(...) { ... }
```

Requirements may also depend on compile-time constants, pipeline overrides or runtime values unrelated to lane count. The analyzer should resolve as much of each requirement as possible through constant propagation, call-site argument substitution, and conservative bound analysis. When an exact value or sufficient static upper bound cannot be established, preserve the unresolved runtime dependencies and report a symbolic capacity formula in bytes. Do not require a host-supplied upper bound merely to produce an analysis result.

For example, if an algorithm requires `4 * bucket_count` bytes and `bucket_count` is runtime-dependent, report that formula. If another reachable algorithm requires 1,024 bytes, report the combined requirement as `max(1024, 4 * bucket_count)`. Resolve known arguments and constants before reporting the formula; identify the remaining runtime inputs and their provenance wherever possible. If a sufficient symbolic expression cannot be derived or mapped to meaningful runtime inputs, report the requirement as indeterminate rather than inventing a bound.

Since allocation is fixed at pipeline creation, the consumer must evaluate the formula against a sufficient bound for all dispatches using that pipeline, or select a suitably sized pipeline for each workload. Runtime-dependent formulas do not imply dynamic workgroup memory allocation.

Use a small, validated expression grammar or structured metadata representation, with checked arithmetic and explicit units. Define which identifiers are permitted and how conditional features alter requirements. Reject invalid expressions. Preserve valid unresolved runtime expressions as symbolic results; never silently treat them as zero or return an unverified numeric capacity. Metadata may be emitted as a machine-readable manifest alongside the shader library, keyed by canonical module path and public function name. Documentation and the analyzer should use the same source of truth.

The minimum allocation for sequential calls obeying the lifetime contract is the maximum of their declared peak requirements, not their sum. For example, calls requiring 256, 1,024, 2,048 and 512 bytes need only 2,048 bytes (2 KiB) of shared scratch. Overlap within a public call is already reflected in its declared requirement.

## 8. Optional scratch analysis utility

The utility is a **resource requirement calculator**, not a memory allocator or optimizing compiler. It does not infer scratch lifetimes; Nibe supplies them through its algorithm contracts.

### Inputs

- Consumer WESL module and module resolver/package configuration.
- Selected compute entry point.
- WESL conditional compilation flags, including subgroup configuration.
- Effective pipeline override values and workgroup dimensions.
- Nibe scratch metadata matching the library version.
- Optional device limits and upper bounds for runtime-dependent requirements.

### Analysis pipeline

1. Link the consumer shader with the `wesl` Rust crate, using the same module resolution and feature configuration as the actual pipeline.
2. Identify functions reachable from the selected compute entry point. Use linked syntax or Naga's IR and call relationships; account for conditional compilation and transitive calls.
3. Map linked function identifiers to canonical Nibe declarations and look up their scratch contracts. Nibe's existing use of WESL `EscapeMangler` provides a precedent; the actual configured mangler must be respected.
4. Resolve symbolic requirements using effective override values and call-site arguments. Attempt conservative static bound analysis for runtime-dependent inputs. Compute the maximum peak among reachable public scratch contracts, retaining unresolved runtime terms in the resulting formula. Avoid adding nested requirements twice.
5. Determine the linked identifier or numeric override ID for `SCRATCH_BYTES`. Return a numeric pipeline constant when a sufficient capacity is resolved; otherwise return the simplified symbolic capacity formula and its unresolved inputs, or an explicit indeterminate diagnostic. If no scratch is reachable, omit the override rather than producing an invalid zero-length array.
6. Validate total reachable workgroup storage, including dedicated and atomic globals, with the proposed overrides and device limits. Report unresolved formulas, indeterminate requirements and unsatisfied limits explicitly; defer numeric validation where runtime bounds remain unknown.

The `wesl` crate handles linking and exposes linked syntax. Naga is suitable for IR and resource analysis. Existing Nibe `scratch_banks_used()` code in `src/check.rs` demonstrates transitive global-use detection with Naga `ModuleInfo`; this alone does not enumerate callees, so the new utility must also identify the reachable function declarations to evaluate individual contracts. No compiler modifications or experimental generics are required.

### Proposed interface

```sh
nibe analyze shader.wesl --entry-point main --constant WORKGROUP_SIZE=64
```

Example output (illustrative):

```text
Entry point: main
Workgroup invocations: 64
Reachable scratch requirements:
  reduce_sum_u32      256 bytes
  reduce_sum_vec4f   1024 bytes
  example_histogram  2048 bytes
Required scratch:    2048 bytes
Default scratch:     2048 bytes
Pipeline constant:  SCRATCH_BYTES = 2048
```

Provide a Rust library API and machine-readable CLI output for JavaScript consumers. Return the final linked override key, required bytes or symbolic capacity formula, unresolved runtime inputs, default allocation, other workgroup storage, total storage where resolvable, and diagnostics. Distinguish exact values, conservative upper bounds, symbolic results and indeterminate results. The host may use the result to create a pipeline with precisely provisioned scratch capacity. The utility must not be a mandatory runtime dependency.

## 9. Consumer usage and correctness

| Mode | Behavior |
|---|---|
| Default | Use `max(2048u, 20u * WORKGROUP_SIZE)` without additional tooling. |
| Manual | Supply a sufficient `SCRATCH_BYTES` pipeline override. |
| Automatic | Use the analysis utility to calculate and validate the allocation. |

The default is a convenience, not a universal capacity guarantee. Lane-independent algorithms can exceed it, even at small workgroup sizes. Insufficient scratch must not silently corrupt results or depend on out-of-bounds behavior.

Pipeline-time validation is mandatory for requirements expressible using pipeline constants. Reject non-positive or non-word-aligned capacities and insufficient capacity for any reachable algorithm. Nibe can use its existing override-expression division-by-zero guard pattern, with an algorithm-specific bound and a reachable validation expression. Internal validation overrides must not be supplied by consumers. This is a pipeline-creation error, not necessarily a shader-module compilation error. The guard mechanism must be verified on target backends; an unused guard may be eliminated and a host override could bypass an internal validation override. For example, a vector reduction requires `SCRATCH_BYTES >= 16u * WORKGROUP_SIZE`, whereas a scalar reduction requires only `4u * WORKGROUP_SIZE`. Do not enforce the default growth factor as a universal minimum. For runtime-dependent requirements, report the symbolic capacity formula when static resolution is insufficient. The host must provision capacity sufficient for all relevant runtime values, and the algorithm must define an explicit error/status contract or require host validation of a conservative bound. Any shader-side capacity checks must preserve collective uniformity and synchronization; an individual invocation must not return early while others reach a barrier. Diagnostic features may supplement, but must not replace, the documented capacity preconditions.

## 10. Verification and acceptance criteria

- Standard WGSL/WESL linking and pipeline creation succeed without generic extensions.
- Verify the override expression and array declaration in the actual Rust and JavaScript linking toolchains and target GPU backends.
- Verify default capacity for scalar and multidimensional workgroups and manual smaller/larger overrides.
- Test pipeline-time rejection of zero, non-word-aligned and insufficient capacities, including guards surviving linking and validation for each reachable algorithm.
- Test each algorithm against its declared scratch bound, including nested calls, branch-dependent usage, subgroup and non-subgroup paths, and the largest valid configuration.
- Validate all reachable scratch and dedicated workgroup allocations against the actual device limits, including layout and alignment requirements.
- Test the analyzer with multiple entry points, unused functions, conditional imports, linked-name mangling, constant propagation, call-site argument substitution, runtime bound inference, partially resolved symbolic formulas, indeterminate requirements and pipelines without scratch usage.
- Benchmark representative scalar, vector, histogram and sorting workloads at 32, 64, 128 and 256 invocations where supported. Compare default and exact allocations on desktop, integrated and mobile hardware where available.

## 11. References and verification status

- [Nibe repository](https://github.com/phayes/nibe)
- [Nibe scratch metadata](https://github.com/phayes/nibe/blob/master/src/scratch.rs)
- [Nibe scratch contract checks](https://github.com/phayes/nibe/blob/master/src/check.rs)
- [Nibe collective shaders](https://github.com/phayes/nibe/tree/master/shaders/collectives)
- [Nibe workgroup statistics](https://github.com/phayes/nibe/blob/master/shaders/stats/workgroup.wesl)
- [Nibe workgroup configuration](https://github.com/phayes/nibe/blob/master/src/shaders/workgroup.wesl.j2)
- [WGSL specification](https://www.w3.org/TR/WGSL/)
- [WebGPU limits](https://www.w3.org/TR/webgpu/#limits)
- [wesl Rust crate](https://docs.rs/wesl/)
- [Naga](https://docs.rs/naga/)

The recommendation is based on inspection of principal collective modules, workgroup statistics, scratch metadata and validation code. It is not an exhaustive shader audit. The proposed metadata syntax, CLI, workspace helpers and override declaration have not been compiler-tested as a complete implementation. The five-word multiplier is an initial design decision that should be confirmed against the final manually mapped layouts. Occupancy calculations are illustrative and have not been benchmarked.
