# Device-wide GPU collectives in Nibe

**Technical design note — WESL / WGSL / WebGPU**  
**Scope:** single-device parallel algorithms, GPU-resident data, portable synchronization, and composition with Nibe's existing workgroup primitives.

## 1. Recommended architecture

Build device-wide collectives by composing invocation-, subgroup-, and workgroup-local operations, communicating through storage buffers between ordered compute dispatches. Use global atomics selectively when the operation permits independent updates and no same-dispatch global synchronization is required.

The choice is not between workgroup collectives and VRAM. Both are necessary: storage buffers hold the large input, output and intermediate arrays, while registers and workgroup memory make local cooperation efficient. On unified-memory devices, storage buffers need not correspond to discrete physical VRAM.

```text
Host records an execution plan (Rust / JavaScript)
    |
    v
Device-wide WESL dispatches
    |  storage-buffer intermediates, ordered dispatches
    v
Existing Nibe workgroup collectives
    |  workgroup memory and barriers
    v
Subgroup operations / register-local accumulation
```

Design objectives:

- Keep all intermediate data on the GPU; no CPU readback between stages.
- Minimize global memory traffic and atomic contention, not dispatch count in isolation.
- Reuse Nibe's existing collectives instead of duplicating local algorithms.
- Support caller-owned input, output and scratch buffers.
- Provide a portable, deterministic where applicable, reference implementation before introducing specialized single-pass algorithms.

Nibe's README and roadmap currently distinguish workgroup/subgroup functionality from planned device-wide algorithms and bring-your-own-buffer support [1, 2]. The APIs in this note are proposed, not existing Nibe APIs.

## 2. Memory hierarchy and execution model

| Scope | Communication mechanism | Typical role |
|---|---|---|
| Invocation | Registers / private values | Map, local accumulation, multiple elements per lane |
| Subgroup | Shuffle, ballot, scan, reduction | Low-overhead cooperation among active lanes |
| Workgroup | Workgroup memory, barriers | Tile reduction, scan, sorting, histogram |
| Device | Storage buffers, storage atomics, ordered dispatches | Global aggregation, redistribution and scheduling |

A good initial tile layout assigns adjacent invocations adjacent elements. For a workgroup of W lanes and E elements per lane, a tile has T = W × E elements. A striped load uses `tile_base + lane + k * W` for iteration k, generally enabling coalesced accesses. Register accumulation reduces shared-memory traffic before calling a workgroup collective. Tune W and E by measurement: increasing E may reduce intermediate writes but increase register pressure or reduce occupancy.

Do not assume a particular hardware subgroup width. Honor Nibe's subgroup feature configuration and workgroup collective contracts. Workgroup barriers and collective calls must be reached by all required participants; tail invocations contribute identity values rather than returning before a barrier.

## 3. Synchronization: the WebGPU portability boundary

WGSL `workgroupBarrier()` synchronizes workgroup memory and `storageBarrier()` synchronizes relevant storage-memory operations among invocations in the same workgroup. Neither is a general device-wide barrier. Storage atomics can operate across workgroups but have relaxed memory semantics; a flag written atomically does not automatically publish unrelated non-atomic payload writes to a different workgroup [3].

A global counter followed by a spin-wait is not a safe portable global barrier. Resident groups may occupy all available execution resources waiting for groups that have not been scheduled. Do not assume workgroup execution order or an arbitrary cross-workgroup forward-progress guarantee.

Use ordered compute dispatches for general producer/consumer phases. WebGPU provides the necessary execution and resource synchronization for dependent dispatches [4]. A dispatch boundary is a logical dependency boundary, not a requirement to wait on the CPU, begin another compute pass, or submit a new command buffer.

Exceptions must have their own correctness argument: independent atomic updates, disjoint writes, or a validated specialized protocol such as decoupled fallback. In particular, do not port a CUDA global last-arriver or acquire/release protocol directly to WGSL without checking both memory visibility and progress.

## 4. Device reduction

A reduction is the simplest device-wide collective and a good first implementation. Given an associative operator and identity, reduce each tile independently, write one partial per workgroup, and repeat until one result remains. Commutativity is required if the implementation freely reorders operands (for example, striped per-lane accumulation); otherwise preserve logical input order. Floating-point addition is not mathematically associative in finite precision, so document the reduction tree and reproducibility expectations.

```text
N input elements
    | dispatch 0: map + local accumulation + workgroup reduce
ceil(N/T) partials
    | dispatch 1: reduce partials
ceil(ceil(N/T)/T) partials
    | ...
1 output element
```

### Example: reduce one million AABBs

For W = 256, E = 4, T = 1024, and a 32-byte AABB layout:

| Stage | Input records | Output records | Output bytes |
|---|---:|---:|---:|
| First reduction | 1,000,000 | 977 | 31,264 |
| Final reduction | 977 | 1 | 32 |

Only two dispatches are required. The original 32 MB input is read once; the intermediate 31,264 bytes are written and read once. These are logical traffic estimates, not measured physical memory transactions.

### WESL-oriented kernel skeleton

The following is schematic. `WORKGROUP_SIZE`, `reduce_aabb_union`, and `Aabb` stand for the selected Nibe configuration, a suitable workgroup reduction adapter, and a typed AABB. Use the real Nibe signatures and collective contracts when integrating [1, 5].

```wgsl
struct Aabb {
    low: vec3f,
    high: vec3f,
}

@group(0) @binding(0) var<storage, read> src: array<Aabb>;
@group(0) @binding(1) var<storage, read_write> dst: array<Aabb>;
@group(0) @binding(2) var<uniform> count: u32;

const W = 256u;
const E = 4u;

fn empty_aabb() -> Aabb {
    let m = 3.402823466e+38;
    return Aabb(vec3f(m), vec3f(-m));
}

fn union_aabb(a: Aabb, b: Aabb) -> Aabb {
    return Aabb(min(a.low, b.low), max(a.high, b.high));
}

@compute @workgroup_size(W)
fn reduce_stage(
    @builtin(workgroup_id) group: vec3u,
    @builtin(local_invocation_index) lane: u32,
) {
    var acc = empty_aabb();
    let base = group.x * W * E;
    for (var k = 0u; k < E; k++) {
        let i = base + k * W + lane;
        if i < count {
            acc = union_aabb(acc, src[i]);
        }
    }
    // Proposed adapter: all lanes participate; returns union to lane 0.
    let result = reduce_aabb_union(acc, lane);
    if lane == 0u {
        dst[group.x] = result;
    }
}
```

For the example, input AABBs must be finite and valid, or use the exact empty sentinel shown. Nibe's existing typed AABB union supports its own empty-box semantics; prefer that contract over assuming every inverted box is an identity. A production kernel also validates buffer capacities, avoids u32 index overflow and supports dispatch flattening when one dispatch dimension is insufficient.

For N = 0, explicitly write the identity (or document a no-result contract). For N = 1, copy or alias as permitted by the API. Never launch an empty reduction expecting a shader to produce an identity.

## 5. Dispatch orchestration and scratch memory

The host builds the dispatch schedule from the element count, selected tile size and device limits. All dispatches can be encoded together and submitted once. Each stage uses its own input/output bindings and logical element count. Store per-stage parameters in distinct uniform slices or immutable parameter buffers; do not overwrite one uniform location between encoded dispatches and expect different values to be observed.

Illustrative Rust / wgpu orchestration:

```rust
{
    let mut pass = encoder.begin_compute_pass(&descriptor);
    pass.set_pipeline(&reduce_pipeline);
    pass.set_bind_group(0, &stage_0_bindings, &[]);
    pass.dispatch_workgroups(977, 1, 1);
    pass.set_bind_group(0, &stage_1_bindings, &[]);
    pass.dispatch_workgroups(1, 1, 1);
}
queue.submit([encoder.finish()]);
```

There is no intervening readback or queue submission. Use distinct non-overlapping source and destination ranges for a reduction stage unless in-place safety has been explicitly established. Ping-pong scratch buffers, or allocate disjoint levels inside one arena with compatible binding offsets and usage rules. The final stage writes directly into the caller's result buffer.

For N elements the first partial level contains `ceil(N/T)` records, the second `ceil(ceil(N/T)/T)`, and so on. A simple ping-pong implementation can reserve the first and second intermediate levels (when needed), reusing them for smaller levels. A packed-level implementation reserves the sum of intermediate levels plus alignment padding. Report actual byte requirements and adapter-specific alignment.

For GPU-generated element counts, use capacity-bounded execution or an indirect-dispatch planning kernel. Indirect dispatch arguments are three u32 workgroup counts in a buffer with the appropriate `INDIRECT` usage. Write arguments in a prior dispatch; enforce device limits and ensure the subsequent shader guards against logical and physical capacity. No CPU readback is needed.

## 6. When to use global atomics

A second dispatch is unnecessary for some final aggregations. Reduce locally, then have one elected invocation atomically update a global result. For example:

```wgsl
// Schematic: all lanes call the local collective.
let total = workgroup_reduce_add(flag);
if lane == 0u && total != 0u {
    atomicAdd(&global_count, total);
}
```

Initialize the counter before the dispatch and consume it after that dispatch, not by spinning on it within another workgroup. For 1,000,000 invocations and 256 lanes per workgroup, the maximum number of global additions falls from 1,000,000 to 3,907 (about 256× fewer). The throughput benefit depends on contention, cache behavior and the cost of local reduction.

Good applications: integer sum/count, integer min/max, boolean any/all, modest histograms, and unordered output allocation. Core WGSL atomics support integer types; use a hierarchical reduction for floating-point AABB union rather than relying on float-bit tricks with tricky NaN, sign and zero semantics.

For unordered compaction, each tile computes an exclusive local rank and count, reserves a contiguous global range with one `atomicAdd`, broadcasts the base inside the workgroup, and writes its passing elements at `base + rank`. Across workgroups the output order is unspecified. Bound all stores by output capacity, prevent counter overflow, and expose the attempted count or an overflow flag. The reservation counter is not a same-dispatch completion indicator for payload writes.

## 7. Device scan: local work plus global offsets

Unlike reduction, scan must return information to each tile. Use the work-efficient hierarchical baseline:

1. Scan each tile locally, producing local results and tile totals.
2. Recursively scan tile totals to compute exclusive offsets.
3. Add each tile's offset to its local outputs (or apply the operator with the offset on the left for a noncommutative ordered scan).

Example, inclusive sum:

```text
Input          3  1  4  2 |  5  2  1  3 |  2  4  1  5
Local scan     3  4  8 10 |  5  7  8 11 |  2  6  7 12
Tile totals          10           11           12
Tile offsets          0           10           21
Global scan    3  4  8 10 | 15 17 18 21 | 23 27 28 33
```

A reduce-then-scan variant first computes tile totals, scans them, then rereads the input and produces globally offset local scans in one final pass. This can avoid writing and rereading provisional local scan outputs. Compare both traffic models and benchmark; the best choice depends on data type and fusion opportunities.

For stable compaction, scan predicate flags globally and scatter successful elements using exclusive ranks. Where practical, fuse predicate evaluation or local rank generation with other stages to avoid materializing an entire flags array. Stable compaction preserves input order; atomic reservation does not.

## 8. Device-wide radix sort and other collectives

| Collective | Portable starting architecture |
|---|---|
| Reduce / argmin / argmax | Local accumulation, tile reduction, recursive aggregation |
| Any / all | Local vote then integer atomic or hierarchical reduction |
| Histogram | Tile-private histogram, aggregate global bins |
| Scan | Tile totals, recursive scan, offset propagation |
| Unordered compact | Local scan + one atomic reservation per nonempty tile |
| Stable compact | Global scan + scatter |
| Radix sort | Tile histograms + global offsets + stable scatter, per digit |
| Merge | Partition sorted inputs into independent output ranges |
| Segmented reduce / scan | Local segmented operations + resolution of cross-tile segments |
| Spatial join | Candidate range generation + independent tests + compaction |
| BVH | Sort + topology construction + ordered bound propagation |

For a stable LSD radix sort, each digit pass has three conceptual phases:

- Count each digit per tile with Nibe's histogram primitives.
- Determine digit bases and exclusive per-tile digit offsets across the device. Preserve logical tile order.
- Scatter key/payload records at `digit_base + tile_digit_offset + local_stable_rank`.

Ping-pong record buffers between passes. For 32-bit keys and four-bit digits there are eight digit passes. Wider digits reduce pass count but increase histogram storage and potentially shared-memory pressure. Choose digit width and records per invocation using measured throughput. Nibe already has local digit histograms and bucket ranking [5]; they are building blocks rather than a complete device radix sort.

A general device collective is not simply a reduction at the end of every kernel. Scan and sort also require global offsets or redistribution, which flow back into later stages.

## 9. Advanced optimization: decoupled fallback

Scan is an especially important target for optimization because it is commonly limited by global memory bandwidth and underpins radix sorting, sparse structures and compaction.

Merrill and Garland's decoupled look-back algorithm [6] performs a single primary pass over the input and output, approaching the minimum of one read and one write per element. It uses inter-workgroup prefix propagation and a bounded amount of redundant look-back work in its intended execution model. However, the conventional protocol depends on synchronization and progress assumptions that cannot simply be transferred to portable WGSL. Levien describes these limitations in detail [7].

Smith, Levien and Owens introduced **decoupled fallback** in 2025 [8]. A workgroup that cannot obtain a preceding tile's aggregate after bounded waiting can compute that aggregate itself, using a coordinated atomic publication protocol. This removes reliance on a particular scheduling order for that dependency. The published implementation demonstrates that a carefully designed single-pass scan can be practical on WebGPU; its reported performance is hardware- and workload-specific.

| Architecture | Main advantage | Implementation concern |
|---|---|---|
| Hierarchical multipass scan | Simple portable reference, clear phase boundaries | Additional input or intermediate traffic |
| Decoupled fallback | Potentially near-copy bandwidth, fewer full-data passes | Atomic protocol, state encoding, redundant work, portability testing |

Recommended sequence:

1. Ship the hierarchical scan first as the reference backend.
2. Implement decoupled fallback as a separately testable backend based on the published algorithm and reference code [8, 9].
3. Verify that the exact atomic state/payload representation is valid under the WGSL memory model. Do not substitute an unrelated non-atomic payload and relaxed ready flag.
4. Benchmark against the hierarchical implementation on several GPU vendors and browser/native backends before choosing a default.

Treat fallback as a specialized scan protocol, not a generic device-wide barrier or a blanket solution for arbitrary data structures. State packing, arithmetic overflow, noncommutative operators, floating-point behavior, and multiword payloads may restrict which scan types are supported.

## 10. Nibe API and module organization

Keep the current workgroup collectives intact. Introduce a device execution layer that composes them into dispatch sequences.

```text
Existing WESL modules
    nibe_gpu::collectives::reduce
    nibe_gpu::collectives::scan
    nibe_gpu::collectives::histogram
    nibe_gpu::collectives::sort

Proposed WESL modules / kernel families
    device::reduce
    device::scan
    device::compact
    device::histogram
    device::radix_sort
    device::merge
    device::dispatch

Proposed host layer
    plan creation / pipeline specialization
    scratch layout and binding validation
    encode into caller-owned command encoder
```

The shader layer should remain usable without a particular host language. A machine-readable dispatch plan and documented buffer ABI could be shared by Rust and JavaScript helpers. The plan describes required entry points, buffer bindings, dispatch sizes, dependency order and specialization constants. It need not take ownership of the application's device, queue or memory allocator.

Illustrative Rust API (not existing Nibe code):

```rust
let plan = DeviceReduce::new(
    &device,
    ReduceOp::Sum,
    element_count,
)?;

let requirements = plan.scratch_requirements();
// Caller allocates or suballocates compatible scratch memory.

plan.encode(
    &mut encoder,
    &input,
    &output,
    &scratch,
)?;
```

### Contract requirements

- **Operation:** supported element types, operator, identity, operand-order requirements, inclusive/exclusive scan semantics, tie handling for argmin/argmax.
- **Buffers:** element count, element stride, minimum capacities, storage/uniform/indirect usage flags, offset alignment, aliasing restrictions and scratch lifetime.
- **Execution:** workgroup configuration, subgroup feature requirements, dispatch limits, pass ordering and empty-input behavior.
- **Results:** ordering, determinism, floating-point error/reproducibility, overflow policy, output count and truncation behavior.
- **Integration:** no implicit submission, CPU wait or readback; reusable pipelines and caller-owned scratch; record into an existing encoder (or compatible pass where the operation permits).

For a portable WebGPU implementation, global arrays can initially be module-level storage bindings, with the host selecting their ranges. More flexible pointer-based APIs can follow the portability and compiler support described in Nibe's roadmap [2].

## 11. Application: shifted Morton indices and BVHs

Both spatial indexing systems can share the same device infrastructure.

| Stage | Execution strategy |
|---|---|
| Compute actual or conservative AABBs | Invocation-local map |
| Determine scene bounds | Device AABB reduction |
| Encode spatial keys | Invocation-local Morton map, including shifts where used |
| Sort key/index records | Device radix sort |
| Build shifted index ranges | Sorted array, optional prefix/cell directory |
| Select containing query prefix | Invocation-local integer arithmetic |
| Locate candidate interval | Binary searches over sorted keys |
| Test candidate AABBs | Independent map, subgroup/workgroup tiling |
| Return intersecting pairs | Device compaction or stable scan/scatter |
| Build LBVH topology | Independent radix-tree node construction |
| Propagate BVH bounds | Ordered hierarchy aggregation; validate memory model |

For a shifted index, a range can contain very few candidates or thousands. Schedule small queries per lane or subgroup, and split large ranges into independently processed tiles. A device scan over tile counts can construct a flattened work queue without CPU intervention. Use bounded output allocation and exact AABB tests after conservative spatial filtering. For all-to-all self-collision, a consistent object-ID ordering suppresses symmetric duplicates when every object is queried against a complete index.

For dynamic scenes, dirty-object compaction and parallel merge can support incremental updates. Full radix rebuild remains a useful reference. A BVH refit may avoid sorting while maintaining correctness, provided every parent conservatively encloses its updated children. Measure complete frame cost, including build, update, traversal and output generation, rather than isolated key encoding or scan throughput.

## 12. Implementation roadmap

| Priority | Deliverable | Why |
|---|---|---|
| 1 | Hierarchical device reduction | Establish dispatch plans and scratch ABI |
| 2 | Hierarchical device scan | Foundation for offsets and redistribution |
| 3 | Stable and unordered compaction | Sparse processing and GPU-generated queues |
| 4 | Device histogram | Foundation for radix sorting |
| 5 | Stable device radix sort | Spatial indices, BVHs and general key/value sorting |
| 6 | Parallel merge | Incremental index maintenance |
| 7 | Decoupled fallback scan | Optimize bandwidth-intensive pipelines |
| 8 | GPU-driven dispatch helpers | Compose variable-size pipelines without readbacks |

Indirect dispatch support can be introduced earlier if needed by compaction consumers. The roadmap is dependency-oriented, not a rigid release sequence.

## 13. Correctness and benchmarking

Use Nibe's existing shader generation, compiler validation, and GPU tests [1, 5]. Maintain a CPU reference for integer reductions, scans, histograms, compaction, stable sorting and spatial joins.

### Correctness matrix

- Empty and singleton input, exact tile boundaries, and partial final tiles.
- Sizes around every recursive reduction/scan boundary: T−1, T, T+1, T²−1, T², T²+1, where practical.
- Duplicate keys, all-identical values, all predicates false/true, skewed digit distributions, and empty histograms.
- Stable order for equal sort keys and stable compaction; set/multiset equality for unordered compaction.
- Signed/unsigned extrema, counter overflow and output-capacity exhaustion; define float NaN and signed-zero behavior where relevant.
- Scratch alignment, disjoint bindings, nonzero buffer offsets, reused buffers and consecutive encoded plans.
- Supported workgroup configurations, subgroup-enabled and fallback paths, multiple GPU vendors and native/browser implementations.
- For decoupled fallback, oversubscribed dispatches, repeated contention, stress tests and protocol-specific progress/visibility review. Passing tests alone does not establish a portable memory-model proof.

### Performance matrix

Measure GPU timestamp intervals where supported, separating setup/pipeline compilation from steady-state execution. Warm pipelines and buffers; compare identical input and output semantics. Report the device, driver/backend, feature set, tile configuration, data type, distribution and number of repetitions.

Useful metrics include elements/s, logical GB/s, dispatch count, scratch bytes, output count, and complete pipeline latency. For an integer scan, a useful effective bandwidth metric is `2 * N * sizeof(element) / elapsed_seconds`, which counts compulsory input/output bytes, not actual memory traffic. Compare against a simple GPU copy kernel and against the hierarchical baseline. Benchmark small inputs (dispatch-dominated) through large inputs (bandwidth-dominated). For spatial workloads, also track candidate counts, actual hits and build/update costs.

## 14. Summary

The default Nibe device-wide design should be hierarchical: accumulate in registers, cooperate in subgroups and workgroups, communicate via storage buffers, and coordinate through ordered dispatches. Global atomics are appropriate for independent aggregation and allocation, not a portable global barrier. Maintain a clean boundary between reusable shader functions and host-side execution plans. Optimize global scans and sorts with specialized protocols only after the reference implementations are correct and measured.

The goal is **local cooperation, global coordination, GPU-resident data, and minimal memory traffic**.

## References

1. Nibe repository and project overview. <https://github.com/phayes/nibe>
2. Nibe development roadmap. <https://phayes.github.io/nibe/dev/roadmap.html>
3. W3C. *WebGPU Shading Language (WGSL)*, memory model and synchronization built-ins. <https://www.w3.org/TR/WGSL/#memory-model> and <https://www.w3.org/TR/WGSL/#sync-builtin-functions>
4. W3C. *WebGPU*, programming model, resource usages and compute dispatches. <https://www.w3.org/TR/webgpu/>
5. Nibe collectives reference. <https://phayes.github.io/nibe/lib/collectives.html>
6. Merrill, D., and Garland, M. (2016). *Single-pass Parallel Prefix Scan with Decoupled Look-back*. NVIDIA Technical Report NVR-2016-002. <https://research.nvidia.com/index.php/publication/2016-03_single-pass-parallel-prefix-scan-decoupled-look-back>
7. Levien, R. (2021). *Prefix sum on portable compute shaders*. <https://raphlinus.github.io/gpu/2021/11/17/prefix-sum-portable.html>
8. Smith, T., Levien, R., and Owens, J. D. (2025). *Decoupled Fallback: A Portable Single-Pass GPU Scan*. SPAA 2025, pp. 255–268. <https://doi.org/10.1145/3694906.3743326>. Open-access copy: <https://escholarship.org/uc/item/0bk9z4bt>.
9. GPU Prefix Sums, portable shader implementations and example code. <https://github.com/b0nes164/GPUPrefixSums>

---

*Implementation status:* This is an architectural proposal. Kernel skeletons and host API examples are illustrative, not compiled or benchmarked implementations. Numerical examples are analytical record counts. Consult the linked specifications and Nibe's actual function contracts when implementing.
