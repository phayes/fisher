# GPU AABB intersection collectives in WESL

Technical design note | 2026-12-03

## 1. Axis-aligned bounding boxes

An axis-aligned bounding box (AABB) encloses geometry using intervals along the coordinate axes. A 3D box is represented by two points, `min` and `max`, with `min <= max` component-wise. Its edges remain aligned with the chosen coordinate system, even when the underlying object rotates.

Two boxes intersect if their intervals overlap on every axis. This requires six scalar comparisons in 3D (four in 2D). AABBs that do not overlap rule out intersection of their enclosed geometry; overlapping AABBs indicate only a possible geometric intersection.

The bounding box of a set of points is obtained by component-wise minimum and maximum. An enclosing AABB of several boxes can be computed using the same reduction. For a rotated rectangular box with half-extents `e` and rotation matrix `R`, the new axis-aligned half-extents are `abs(R) * e`, where the absolute value is component-wise.

### Geometry module

`geometry/aabb.wesl`

```wgsl
struct Aabb {
    min: vec3f,
    max: vec3f,
}

fn intersects(a: Aabb, b: Aabb) -> bool {
    return all(a.min <= b.max) && all(b.min <= a.max);
}

// Precondition: the boxes intersect.
fn intersection(a: Aabb, b: Aabb) -> Aabb {
    return Aabb(max(a.min, b.min), min(a.max, b.max));
}

// Smallest AABB enclosing both boxes, not their exact set union.
fn merge(a: Aabb, b: Aabb) -> Aabb {
    return Aabb(min(a.min, b.min), max(a.max, b.max));
}
```

Assumptions: finite, valid coordinates; boxes use a common coordinate system; touching boundaries count as intersections. For strictly positive-volume intersections, test `all(max(a.min, b.min) < min(a.max, b.max))` instead, which also excludes degenerate intersections.

A WGSL `vec3f` has size 12 bytes and alignment 16 bytes. Consequently `Aabb` has alignment 16, member offsets 0 and 16, size 32 and array stride 32 bytes. Host buffers must respect that layout [2].

WESL provides module imports and linking; the execution model and subgroup operations are those of WGSL/WebGPU [1–3]. The examples use standard WGSL constructs with WESL imports. The package root is assumed to be the shader directory.

## 2. Query patterns and results

An individual predicate is cheap enough that the default mapping is one invocation per candidate pair. GPU collectives are useful for sharing operands and aggregating results, rather than splitting the six comparisons of one pair across lanes.

| Pattern | Meaning | Pairwise tests |
|---|---|---:|
| One-to-one | One pair | 1 |
| Many-to-one (also one-to-many) | One query against N candidates | N |
| Many-to-many | M queries against N candidates | M × N |
| All-to-all within one set | Unique unordered pairs, excluding self | N(N−1)/2 |
| Pair-list | Test K already-selected pairs | K |

For many-to-many, define `R[i,j] = intersects(Q[i], B[j])`. This is a Cartesian product of the operands with an intersection predicate instead of multiplication.

Result requirements are independent of the mapping:

| Result | Collective operation | Scope |
|---|---|---|
| Any hit | Boolean OR (`subgroupAny`) | Subgroup, then larger reduction if needed |
| All hit | Boolean AND (`subgroupAll`) | Subgroup, then larger reduction if needed |
| Count | Integer sum (`subgroupAdd`) | Subgroup, then larger reduction if needed |
| Mask | `subgroupBallot` | Subgroup lane IDs |
| Compact list | Exclusive scan + allocation + scatter | Subgroup or workgroup |
| Enclosing AABB | Min/max reduction | Subgroup or workgroup |

A subgroup collective does not automatically reduce across the entire workgroup or dispatch. A workgroup barrier cannot synchronize different workgroups. Use additional dispatches, atomics, or hierarchical reductions for global results.

## 3. Many-to-one: subgroup collectives

Each participating lane holds a different candidate. Every lane tests the same query.

```text
                    Q
         broadcast / shared load
       /     /     |     \     \
      B0    B1    B2    B3    ...
       |     |     |     |
      test  test  test  test
       \     \     |    /
          reduce / ballot / scan
```

`collectives/aabb_reduce.wesl`

```wgsl
import package::geometry::aabb::{Aabb, intersects};

enable subgroups;

fn subgroup_intersects_any(query: Aabb, candidate: Aabb) -> bool {
    return subgroupAny(intersects(query, candidate));
}

fn subgroup_intersects_count(query: Aabb, candidate: Aabb) -> u32 {
    return subgroupAdd(select(0u, 1u, intersects(query, candidate)));
}

fn subgroup_intersects_mask(query: Aabb, candidate: Aabb) -> vec4u {
    return subgroupBallot(intersects(query, candidate));
}

fn subgroup_broadcast_aabb(a: Aabb) -> Aabb {
    return Aabb(
        subgroupBroadcastFirst(a.min),
        subgroupBroadcastFirst(a.max)
    );
}

fn subgroup_merge_aabbs(a: Aabb) -> Aabb {
    return Aabb(subgroupMin(a.min), subgroupMax(a.max));
}
```

The reduction and ballot results are common to the participating lanes. Ballot bits are indexed by subgroup invocation ID, not global invocation ID; the `vec4u` ballot accommodates up to 128 lane positions [2]. Do not assume a subgroup size of 32 or infer its lane mapping from workgroup-local indices.

`subgroupBroadcastFirst` is appropriate when the first active lane owns the query. If all lanes can load a shared query directly, benchmark both approaches. Hardware caching can make broadcast unnecessary.

### Example: eight illustrative lanes

```text
Lane:             0 1 2 3 4 5 6 7
Intersection:     1 0 1 0 0 1 1 0
Exclusive rank:   0 1 1 2 2 2 3 4
```

- Any hit: `true`.
- Count: `4`.
- Ballot: `0b01100101` in the low word.
- Compact output: `[0, 2, 5, 6]` (lane IDs here, not necessarily candidate indices).

For incomplete input tiles, keep lanes participating in collectives, but set invalid candidates' hit flags to false. For an all-hit reduction, use true for invalid candidates instead (the AND identity). For merge reductions, use neutral extrema appropriate to the validated input domain.

## 4. Many-to-many: dense intersection matrix

A simple baseline is a two-dimensional dispatch with one invocation per pair. Each writes to a distinct row-major result slot. No barriers, atomics or subgroup features are necessary.

`kernels/intersect_matrix.wesl`

```wgsl
import package::geometry::aabb::{Aabb, intersects};

@group(0) @binding(0)
var<storage, read> queries: array<Aabb>;
@group(0) @binding(1)
var<storage, read> candidates: array<Aabb>;
@group(0) @binding(2)
var<storage, read_write> results: array<u32>;

@compute @workgroup_size(8, 8)
fn intersect_matrix(@builtin(global_invocation_id) id: vec3u) {
    let m = arrayLength(&queries);
    let n = arrayLength(&candidates);
    let i = id.y;
    let j = id.x;
    if i >= m || j >= n {
        return;
    }
    results[i * n + j] = select(0u, 1u, intersects(queries[i], candidates[j]));
}
```

Host dispatch: `dispatchWorkgroups(ceil(N / 8), ceil(M / 8), 1)`.

The host must allocate at least `M × N` output elements, prevent `u32` indexing overflow, and check device buffer and dispatch limits. The example assumes the entire bound input arrays are logical inputs; otherwise pass explicit counts. Skip dispatch when either logical input is empty.

For self-joins, suppress pairs with `j <= i`. A rectangular dispatch still launches the lower-triangle invocations, so a triangular tile schedule can reduce that wasted work. A pair-list dispatch is useful if an acceleration structure has already eliminated most candidates.

## 5. Many-to-many: workgroup tiling

A tile of 8 queries by 8 candidates requires only 16 distinct boxes to compute 64 results. Load those operands once into shared workgroup memory, then reuse them.

```text
             B0 B1 B2 B3 ... B7
          +----------------------+
       Q0 |  x  x  x  x      x  |
       Q1 |  x  x  x  x      x  |
       Q2 |  x  x  x  x      x  |
       .. |         ...         |
       Q7 |  x  x  x  x      x  |
          +----------------------+
               8 x 8 tile
```

`kernels/intersect_tiled.wesl` (same three bindings as the dense kernel):

```wgsl
import package::geometry::aabb::{Aabb, intersects};

@group(0) @binding(0)
var<storage, read> queries: array<Aabb>;
@group(0) @binding(1)
var<storage, read> candidates: array<Aabb>;
@group(0) @binding(2)
var<storage, read_write> results: array<u32>;

var<workgroup> query_tile: array<Aabb, 8>;
var<workgroup> candidate_tile: array<Aabb, 8>;

@compute @workgroup_size(8, 8)
fn intersect_tiled(
    @builtin(workgroup_id) wg: vec3u,
    @builtin(local_invocation_id) lid: vec3u,
) {
    let i = wg.y * 8u + lid.y;
    let j = wg.x * 8u + lid.x;
    let m = arrayLength(&queries);
    let n = arrayLength(&candidates);

    if lid.x == 0u && i < m {
        query_tile[lid.y] = queries[i];
    }
    if lid.y == 0u && j < n {
        candidate_tile[lid.x] = candidates[j];
    }

    // All invocations reach the barrier, including edge lanes.
    workgroupBarrier();

    if i < m && j < n {
        let hit = intersects(query_tile[lid.y], candidate_tile[lid.x]);
        results[i * n + j] = select(0u, 1u, hit);
    }
}
```

For a full tile:

- 64 invocations and 64 comparisons.
- 16 explicit input box loads instead of 128 in the naive source-level implementation.
- 512 bytes of workgroup storage for the two tiles.
- Each loaded box is reused eight times.

This is not a guaranteed eightfold bandwidth or speed improvement. Hardware caches, memory coalescing, shared-memory access patterns, barriers and occupancy determine real performance. For larger tiles, a lane can also process several comparisons rather than allocating a distinct invocation to every tile cell.

## 6. Stream compaction: return only intersecting pairs

For sparse intersections, a dense matrix wastes output bandwidth and storage. Instead, compute a flag for each pair, use a subgroup-exclusive scan to give each hit a local rank, reserve a contiguous output range using one atomic operation, and scatter the hits.

```text
Flags:      1 0 1 0 0 1 1 0
Rank:       0 1 1 2 2 2 3 4
Count:      4
Output:     [B0, B2, B5, B6]
```

If the elected lane obtains `base` from an atomic add, hit lanes write to `base + rank`. A nonempty subgroup makes one global allocation rather than one per hit. The scan is geometry-agnostic and reusable for frustum culling, visibility, BVH traversal and other predicates.

### Reusable allocation collective

`collectives/stream_compact.wesl`

```wgsl
enable subgroups;

struct CompactRange {
    base: u32,
    rank: u32,
    count: u32,
}

fn subgroup_reserve(
    flag: u32,
    counter: ptr<storage, atomic<u32>, read_write>,
) -> CompactRange {
    let count = subgroupAdd(flag);
    let rank = subgroupExclusiveAdd(flag);
    var base = 0u;
    let leader = subgroupElect();
    if leader && count > 0u {
        base = atomicAdd(counter, count);
    }
    base = subgroupBroadcastFirst(base);
    return CompactRange(base, rank, count);
}
```

**Portability note:** passing storage pointers to user functions can require WGSL's `unrestricted_pointer_parameters` language feature, depending on the target validator. The complete baseline kernel below inlines the reservation logic to avoid that dependency. `flag` must be 0 or 1. Call uniformly; do not call only from hit lanes.

### Complete many-to-one / many-to-many kernel

`kernels/intersect_collect.wesl`

```wgsl
import package::geometry::aabb::{Aabb, intersects};

enable subgroups;

struct IntersectionPair {
    query_index: u32,
    candidate_index: u32,
}

@group(0) @binding(0)
var<storage, read> queries: array<Aabb>;
@group(0) @binding(1)
var<storage, read> candidates: array<Aabb>;
@group(0) @binding(2)
var<storage, read_write> pairs: array<IntersectionPair>;
@group(0) @binding(3)
var<storage, read_write> pair_count: atomic<u32>;

@compute @workgroup_size(64)
fn intersect_collect(@builtin(global_invocation_id) id: vec3u) {
    let i = id.y;
    let j = id.x;
    let valid = i < arrayLength(&queries) && j < arrayLength(&candidates);
    var hit = false;
    if valid {
        hit = intersects(queries[i], candidates[j]);
    }

    // Invalid lanes contribute zero rather than returning early.
    let flag = select(0u, 1u, hit);
    let count = subgroupAdd(flag);
    let rank = subgroupExclusiveAdd(flag);
    var base = 0u;
    let leader = subgroupElect();
    if leader && count > 0u {
        base = atomicAdd(&pair_count, count);
    }
    // Elect and broadcastFirst select the same first active lane.
    base = subgroupBroadcastFirst(base);

    if hit {
        let dst = base + rank;
        if dst < arrayLength(&pairs) {
            pairs[dst] = IntersectionPair(i, j);
        }
    }
}
```

Dispatch:

```text
Many-to-one:  dispatchWorkgroups(ceil(N / 64), 1, 1)
Many-to-many: dispatchWorkgroups(ceil(N / 64), M, 1)
```

The latter maps one query to each workgroup row, so a subgroup never needs multiple query operands. Ensure the device supports and enables `subgroups`. For example, on the WebGPU JavaScript host:

```js
const adapter = await navigator.gpu.requestAdapter();
if (!adapter) throw new Error('No WebGPU adapter');
const hasSubgroups = adapter.features.has('subgroups');
const device = await adapter.requestDevice({
    requiredFeatures: hasSubgroups ? ['subgroups'] : [],
});
// Select a matching linked WESL kernel for the available features.
```

### Output contract and limitations

- Clear `pair_count` before each independent dispatch. Give the counter buffer the appropriate usage flags (including `COPY_DST` for `clearBuffer`).
- Each pair occupies 8 bytes. The counter is the number of attempted writes, not the number actually stored. The readable length is `min(pair_count, capacity)`, provided the counter did not wrap.
- If the attempted count exceeds capacity, the output is truncated and the retained subset is nondeterministic. Retry with a larger buffer or process in batches if no hits may be lost.
- Prevent 32-bit counter overflow (including cumulative count across multiple dispatches). A conservative guarantee is at most `2^32 - 1` candidate pairs per counter reset.
- Order within a subgroup follows its scan order. Global ordering across subgroups and workgroups is unspecified.
- Do not consume the global output from other workgroups in the same dispatch without a separately justified synchronization protocol. Read or process it after the producing dispatch.
- Check `maxComputeWorkgroupsPerDimension`, buffer binding sizes and all other relevant device limits. Split oversized workloads with explicit base indices.
- When subgroups are unavailable, use a per-hit atomic baseline or a workgroup scan in shared memory with uniform barriers.

### Alternative: stable, per-query output (CSR)

For deterministic grouping and ordering, use a multi-pass approach instead of the single global append counter:

1. Count intersections per query or per query tile.
2. Exclusive-scan the counts to construct row offsets.
3. Recompute hits (or read saved masks), then scatter them to each row in candidate order.

For M queries, store M+1 row offsets and K candidate indices, where K is the number of hits. This compressed sparse row (CSR) format is useful when subsequent processing needs each query's neighbors independently. It trades additional passes or temporary data for structured output and reduced global atomic contention. Stable ordering requires stable tile offsets and a defined candidate order within each tile; subgroup lane order alone does not establish candidate order across a workgroup.

## 7. Register-resident many-to-many within a subgroup

Suppose every lane owns an A box and a B box. Shuffling B operands between lanes allows a subgroup of size S to evaluate S² pairs in S rounds without workgroup memory.

For four lanes:

| Round | Lane 0 (A0) | Lane 1 (A1) | Lane 2 (A2) | Lane 3 (A3) |
|---|---|---|---|---|
| 0 | B0 | B1 | B2 | B3 |
| 1 | B1 | B2 | B3 | B0 |
| 2 | B2 | B3 | B0 | B1 |
| 3 | B3 | B0 | B1 | B2 |

`collectives/aabb_cartesian.wesl`

```wgsl
import package::geometry::aabb::{Aabb, intersects};

enable subgroups;

// Precondition: every lane ID in [0, size) is active.
// lane and size come from subgroup_invocation_id and subgroup_size.
fn subgroup_cartesian_count(
    a: Aabb,
    b: Aabb,
    lane: u32,
    size: u32,
) -> u32 {
    var count = 0u;
    for (var k = 0u; k < size; k++) {
        let src = (lane + k) % size;
        let other = Aabb(
            subgroupShuffle(b.min, src),
            subgroupShuffle(b.max, src)
        );
        count += select(0u, 1u, intersects(a, other));
    }
    return count;
}
```

Each lane returns its A box's intersection count. Applying `subgroupAdd(count)` uniformly yields the total for the subgroup's Cartesian product.

**Critical precondition:** a uniformly called shuffle can still refer to an inactive source lane in a partially populated subgroup. WGSL returns an indeterminate value in that case [2]. Workgroup padding alone is not a general proof of full subgroup occupancy. Establish the full-active-lane condition for the target pipeline or use a partial-subgroup-safe algorithm.

### Partial-subgroup-safe variant

Enumerate active source lanes using the ballot, with a safe source fallback for invalid slots. Keep a fixed iteration count to avoid relying on subgroup-size-dependent control flow being accepted by every validator. This variant is illustrative and prioritizes correctness over shuffle count; a target-specific implementation can enumerate only set bits when the uniformity rules permit it.

```wgsl
fn subgroup_cartesian_count_safe(
    a: Aabb,
    b: Aabb,
    a_valid: bool,
    b_valid: bool,
    lane: u32,
) -> u32 {
    let mask = subgroupBallot(b_valid);
    var count = 0u;
    for (var src = 0u; src < 128u; src++) {
        let bit = 1u << (src % 32u);
        let usable = (mask[src / 32u] & bit) != 0u;
        // The current invocation is always an active source.
        let safe_src = select(lane, src, usable);
        let other = Aabb(
            subgroupShuffle(b.min, safe_src),
            subgroupShuffle(b.max, safe_src)
        );
        count += select(0u, 1u,
            a_valid && usable && intersects(a, other));
    }
    return count;
}
```

Supply initialized finite dummy AABBs to invalid lanes. This computes all pairs between valid A and B operands held in the participating subgroup, even if some lane IDs are absent. It requires every participating invocation to call the function uniformly. The subgroup ballot describes those participants, not the whole dispatch.

The register-resident approach avoids explicit shared-memory staging, but shuffles consume instructions and the S rounds are sequential within each invocation. It is most relevant when operands already reside in registers or when fusing a spatial traversal with intersection tests. Benchmark against workgroup tiling and the ordinary parallel baseline.

## 8. Scaling and spatial acceleration

Parallelization reduces elapsed time but does not change the number of brute-force pairwise tests.

| N = M | Many-to-one tests | Unique self-pairs | Many-to-many tests | Dense u32 output | Packed bit output* |
|---:|---:|---:|---:|---:|---:|
| 1,000 | 1,000 | 499,500 | 1,000,000 | 4 MB | 0.125 MB |
| 10,000 | 10,000 | 49,995,000 | 100,000,000 | 400 MB | 12.5 MB |
| 100,000 | 100,000 | 4,999,950,000 | 10,000,000,000 | 40 GB | 1.25 GB |

*Decimal units; tightly packed across the full matrix. A packed-bit output needs a race-free word ownership scheme or atomic bit updates. Row padding can increase the allocation. Large rows or matrices require chunking to satisfy WebGPU limits and avoid `u32` overflow.

For large or sparse workloads, reduce the candidate set before testing pairs:

| Algorithm | Appropriate workload / constraint |
|---|---|
| Brute-force subgroup | Small sets already resident in registers |
| Tiled Cartesian product | Moderate-sized dense joins |
| Uniform grid / spatial hash | Similar-scale objects and reasonably uniform distribution; deduplicate multi-cell pairs |
| Sweep and prune | Coherent moving objects with useful separation along a sweep axis |
| Linear BVH (LBVH) | Large or irregular spatial distributions; amortize build cost across queries |
| Dual-BVH traversal | Many-to-many spatial joins when both sets have hierarchies |

A BVH stores enclosing AABBs at internal nodes. If a query fails to overlap an internal node, its descendants can be pruned. A dual traversal similarly rejects entire pairs of subtrees. Worst-case intersection workloads may still be quadratic, particularly if most boxes overlap.

Karras [5] describes a highly parallel construction technique for BVHs based on sorted spatial keys. Le Grand [4] discusses broad-phase GPU collision detection and spatial subdivision. The intersection collective is the local predicate/compaction building block within these larger algorithms, not a replacement for them.

## 9. Suggested WESL library layout

```text
shaders/
  geometry/
    aabb.wesl
  collectives/
    aabb_reduce.wesl
    aabb_cartesian.wesl
    stream_compact.wesl
  spatial/
    grid.wesl
    lbvh.wesl
    traversal.wesl
  kernels/
    intersect_matrix.wesl
    intersect_tiled.wesl
    intersect_collect.wesl
    intersect_any.wesl
    intersect_count.wesl
    intersect_all_pairs.wesl
```

This is a proposed package organization, not a complete source tree. WESL imports must match the configured package root. Keep subgroup-requiring entry points separate from portable fallbacks. The emitted WGSL module must contain the relevant `enable subgroups;` directive; check how the chosen WESL linker handles directives across imports [1].

The geometry layer should stay independent of bindings, workgroup sizes and collective strategy. In the collective layer, expose building blocks such as broadcast, reduce, ballot, scan and scatter rather than hard-wiring each algorithm to an output format.

## 10. Validation and benchmark plan

Use a CPU reference implementation with identical boundary semantics. Compare outputs as sets for unordered append kernels, and as ordered rows for stable CSR kernels.

Correctness cases:

- Disjoint, touching faces/edges/corners, containment, identical and degenerate boxes.
- Negative coordinates and finite extreme coordinates; explicitly reject or define malformed and nonfinite input handling.
- Zero, one and non-multiple-of-workgroup-size logical counts.
- Zero hits, all hits, random sparse hits, and highly skewed query distributions.
- Different subgroup sizes and partial active subgroups.
- Self-join uniqueness, output truncation, buffer bounds, and counter overflow prevention.
- Compare shuffle-based and tiled results with the dense reference.

Benchmark identical workloads using the naive matrix, tiled matrix, per-hit atomic append, subgroup append, and (if required) CSR. Vary query count, candidate count, hit density, workgroup size and operand layout. Measure GPU execution time separately from upload, acceleration-structure construction and readback. Use WebGPU timestamp queries when the device supports the optional feature. Report test hardware, backend, driver/browser, WESL linker and compiler versions, and output mode. Do not compare dense output versus compact output without accounting for different output volumes.

## 11. Design recommendation

Start with a pure pairwise AABB predicate and a naive parallel reference kernel. Add subgroup reduction and generic compaction for one-to-many queries and sparse many-to-many queries. Use tiled input reuse or register shuffles when the measured workload benefits from them. Use an acceleration structure when brute-force Cartesian products become too large.

The central distinction is between **geometry** (whether two boxes overlap), **mapping** (which invocation tests which pair), and **aggregation** (how results are shared, reduced or stored).

## References

1. WESL specification, [Imports and Modules](https://wesl-lang.dev/spec/Imports). Module resolution, import syntax, linking and directive considerations. See also the [WESL specification repository](https://github.com/webgpu-tools/wesl-spec).
2. W3C, [WebGPU Shading Language (WGSL)](https://www.w3.org/TR/WGSL/), Candidate Recommendation Draft, 28 November 2026. In particular [alignment and size](https://www.w3.org/TR/WGSL/#alignment-and-size), [uniformity analysis](https://www.w3.org/TR/WGSL/#uniformity), [subgroup built-in functions](https://www.w3.org/TR/WGSL/#subgroup-builtin-functions), and [synchronization built-in functions](https://www.w3.org/TR/WGSL/#sync-builtin-functions).
3. W3C, [WebGPU](https://www.w3.org/TR/webgpu/), Candidate Recommendation Draft, 16 November 2026. Device features, limits, dispatch and buffer APIs; see [subgroups](https://www.w3.org/TR/webgpu/#subgroups).
4. Scott Le Grand, [Broad-Phase Collision Detection with CUDA](https://developer.nvidia.com/gpugems/gpugems3/part-v-physics-simulation/chapter-32-broad-phase-collision-detection-cuda), *GPU Gems 3*, chapter 32, 2007.
5. Tero Karras, [Maximizing Parallelism in the Construction of BVHs, Octrees, and k-d Trees](https://research.nvidia.com/publication/2012-06_maximizing-parallelism-construction-bvhs-octrees-and-k-d-trees), *High Performance Graphics*, 2012. [DOI: 10.2312/EGGH/HPG12/033-037](https://doi.org/10.2312/EGGH/HPG12/033-037).

### Verification status

The WESL import syntax, WGSL memory layout and subgroup operation semantics were checked against the linked specifications. The examples are original design/reference snippets, not an implementation extracted from those references. They have not been compiled, linked, executed on a GPU, or benchmarked. Workgroup dimensions and algorithms are illustrative starting choices, not experimentally established optima. The interactive diagrams from the chat are represented here by static text diagrams and tables to keep the Markdown file portable.
