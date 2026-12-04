# Shifted Morton indices for GPU spatial queries

**Technical design note — WESL / WebGPU**

## 1. Recommended architecture

Use a small family of deterministically translated Morton indices, built over the same points or AABB centroids. For each query, identify the smallest hierarchical cell in any index that contains the entire conservative query region. Search only that index's contiguous Morton-key interval, then apply exact geometric predicates to its candidates.

- **2D:** three indices, translated diagonally by 0, 1/3 and 2/3 of the normalized domain width.
- **3D:** five indices, translated diagonally by 0, 1/5, 2/5, 3/5 and 4/5. This is the odd-denominator generalization of the one-third trick.
- Store a sorted `(u32 key, u32 object_id)` array per shift; keep the original geometry in a shared buffer.
- Generate keys independently, radix-sort each array, select a prefix range for each query, and compact the exact hits using GPU scans and scatter.

The principal advantage is **deterministic boundary avoidance without querying every neighboring cell or merging results across shifted indices**. This is an exact candidate-generation scheme when the indexed points and query envelope are constructed conservatively. Its speed is workload-dependent; it does not guarantee a particular GPU speedup or sublinear candidate counts.

## 2. Morton codes and hierarchical ranges

A Morton code interleaves integer coordinate bits. In 2D it encodes the path through a quadtree; in 3D it encodes the path through an octree. With the X coordinate in the least significant bit position:

```text
2D: ... y2 x2 y1 x1 y0 x0
3D: ... z2 y2 x2 z1 y1 x1 z0 y0 x0
```

All points inside a hierarchical cell share a prefix, and their keys occupy a contiguous integer interval. For a key with `B` meaningful bits, dimension `d` and depth `l`, the number of unconstrained bits is `t = B - d*l`. A prefix `P` therefore covers the inclusive interval

```text
first = P << t
last  = first | (2^t - 1)
```

Two binary searches in a sorted key array identify the candidate range. No explicit tree is required. The prefix can be computed from the keys of opposite corners of an axis-aligned query envelope: their deepest common whole-cell ancestor contains the entire envelope. This follows from the monotonic subdivision of each coordinate axis, not from a claim that numeric Morton distance equals geometric distance.

Morton is the recommended encoder here because its bit spreading and decoding are inexpensive. Hilbert ordering can improve arbitrary range clustering [8], but cannot improve the one-cell/one-interval containment property: the translated hierarchical partitions are identical. The shift lemma is about geometry, not curve order. See [1, 2, 3].

### 2.1 When Hilbert is worth using

**Recommendation:** retain shifted Morton for the single-containing-cell query path. Treat Hilbert as a separately selectable encoder for workloads that exploit ordering *between* cells, or that benefit from spatially coherent processing *within* a cell. Do not construct both families in production unless they serve distinct, measured needs.

A recursive Hilbert curve traverses the same dyadic cells as Morton, but rotates and reflects its traversal within each subdivision to preserve continuity. In a complete regular grid, consecutive Hilbert keys correspond to face-adjacent cells. Consecutive Morton keys can jump across a subdivision boundary. This is a one-way locality property: nearby spatial points can still have very different Hilbert keys, and consecutive occupied records in a sparse Hilbert-sorted dataset need not be spatial neighbors. Hilbert does not remove the need for the one-third trick or exact geometric filtering.

#### What shifting changes (and what it does not)

For a fixed translated grid, both encoders produce one contiguous integer range per complete dyadic cell. For any conservative query envelope, the deepest cell containing its opposite corners is identical geometrically for both encoders. With identical quantization, shifts and tie-breaking, both therefore select the same index, depth and candidate IDs. The numeric range endpoints and the order of the IDs inside that range differ. Neither curve reduces the number of candidate tests merely by changing the encoding.

The common-prefix calculation in Section 5.2 also works for a hierarchical Hilbert encoding with the same meaningful key width and one group of d bits per level. Its correctness does not require numeric monotonicity along each axis: sharing a whole-cell prefix means that both endpoints belong to the same axis-aligned cell, which also contains their entire coordinate-wise envelope. Do not mistake the Hilbert keys of the opposite corners for the minimum and maximum keys of an arbitrary rectangle. Expand to the common ancestor interval first, or use an orientation-aware recursive range decomposition.

#### Workloads that can benefit

| Workload | Why Hilbert may help | What to measure |
|---|---|---|
| Arbitrary windows spanning multiple cells | Exact coverage of the window can break into fewer consecutive integer ranges; fewer binary searches and scans may be needed [8]. | Range count, planning time, candidate count and total latency. |
| Repeated neighborhood processing, particle simulations | Spatially coherent record order may improve geometry cache reuse across nearby queries [9]. | Cache/traffic counters where available, kernel time, total time including rebuild. |
| Fixed-size contiguous workgroup tiles or sequential sweeps | Fewer traversal jumps may produce more spatially coherent tiles, improving reuse or reducing divergence in more expensive predicates. | Tile spatial diameter, active lanes, memory transactions, predicate time. |
| Packed spatial hierarchies or LBVHs | Changing the linear ordering can change groups of nearby primitives and tree bounds. Better curve locality alone does not guarantee better hierarchy quality [10]. | Node visits, bounding-volume overlap, traversal and build time. |

In the primary shifted-index architecture, the first row applies only if the query planner is deliberately extended to retrieve multiple intervals rather than one enclosing prefix. A long, thin window is an example where the single enclosing square/cube can be wasteful; a tighter range cover may reduce candidate tests at the cost of additional interval planning and searches. Hilbert can reduce fragmentation of such a cover, but a complete exact cover must still include every relevant cell. A fixed key-distance window is not a safe replacement for this coverage in an exact intersection algorithm.

For the other rows, cache benefits depend on the storage layout. Sorting only key/ID records leaves the geometry buffer in its original order, so each candidate fetch is indirect. Hilbert may improve reuse across successive queries or candidate tiles, but it does not automatically make geometry reads contiguous. A shared reordered geometry buffer can be useful for a stable primary ordering; duplicating all geometry for each shifted index is generally an expensive first step. Keep the baseline layout unchanged when measuring the encoder alone.

#### Evidence and a small reproducible check

Moon et al. [8] analyze the number of contiguous curve segments needed to cover spatial windows and show better clustering for Hilbert than Z-order. Their result concerns range fragmentation, not WebGPU execution time. To illustrate this distinction, a CPU enumeration of every nonempty grid-aligned rectangle in a fully occupied 16 x 16 grid (18,496 rectangles, equally weighted) yielded:

| Metric | Morton | Hilbert |
|---|---:|---:|
| Mean number of maximal contiguous key runs per rectangle | 9.287 | 5.595 |
| Runs per complete dyadic cell (all depths) | 1 | 1 |

Hilbert had fewer runs for 15,423 rectangles (83.38%), tied for 2,738 and had more runs for 335. The mean run count was about 39.8% lower. This is a finite exhaustive geometric example, not a timing benchmark or a result about sparse or shifted data. It uses an X-low-bit Morton encoder and a standard recursive 2D Hilbert orientation. Reproduce it by enumerating all four inclusive integer rectangle endpoints, mapping every covered cell to its key, sorting the keys and counting `1 + number_of_nonconsecutive_successor_pairs`. Repeating the check on complete aligned dyadic squares confirms that both curves require exactly one range.

Carensac, Pronost and Bouakaz [9] provide an application-level GPU example in CUDA particle-fluid simulation. Their Table 2 reports 302.8 ms (Morton) versus 285.7 ms (Hilbert) on GeForce, and 2343.7 ms versus 2170.0 ms on Quadro, for the sorted-neighbor rows. These are approximately 5.6% and 7.4% reductions relative to Morton, respectively. The authors emphasize hardware and workload dependence. These are computation timings for their application, not isolated key-generation measurements or benchmarks of shifted indices. Haverkort and van Walderveen [10] also distinguish curve locality from bounding-box quality; optimizing one does not automatically optimize the other.

#### Integration into WESL

Keep quantization, integer translation, prefix selection, binary search, and exact intersection independent of the curve. Bind one encoder implementation at build/link time, rather than choosing the curve per lane. For example, move the existing `morton(q)` implementation behind `encode(q)` in an encoder module and call that function in `shifted_key`. The optional Hilbert implementation must map the same translated lattice to a hierarchical d-bit-per-level u32 key, with 32 meaningful bits in 2D or 30 in 3D. Skilling [11] describes efficient multidimensional Hilbert bit transformations; a GPU implementation can use a fixed-depth bitwise or orientation-state routine and should be benchmarked for instruction cost, register pressure and divergence. No explicit Hilbert decoding is necessary for the one-prefix lookup path.

```text
quantize -> integer shift -> encode(q) -> sort
                              |
                 Morton (default) or Hilbert (optional)

query corners -> same shift + encoder -> common prefix
              -> binary search -> exact predicate -> compact
```

Use the same encoder in build and query passes. Verify uniqueness of fine-cell keys (within the lattice, before duplicate object positions), correct hierarchical prefixes, continuity for the chosen Hilbert variant, and identical selected candidate ID sets for the two encoders. Exact hit sets must match brute force. Use the same tie-breaking, key widths, sort implementation, geometry layout and tile sizes for a controlled comparison. Separately test a multi-interval query planner if range fragmentation is the target.

For R query batches per index build, measure `T_total = T_build + R*T_query`. If Hilbert has a larger build time but a smaller query-batch time, its break-even reuse is `(T_build,H - T_build,M) / (T_query,M - T_query,H)` batches. Here build time includes all shifted key-generation and sort passes. Query time includes planning, candidate fetches, predicates and output handling. If there is no measured query saving, there is no amortization benefit. This comparison should use end-to-end GPU timings and representative scene distributions rather than isolated bit-operation counts.

**Decision rule:** ship shifted Morton first for the single-prefix exact query. Add Hilbert when the actual workload is limited by range fragmentation, spatial access coherence or hierarchy quality, and retain it only if the total measured cost improves. The one-third containment guarantee and finite-precision considerations in the rest of this note apply equally to either hierarchical encoder.

## 3. The one-third trick

Let the original normalized spatial domain be `[0,1)^d`. Construct translated copies inside a common nonperiodic root `[0,2)^d`. In 2D, use the translation vectors

```text
v0 = (0,   0  )
v1 = (1/3, 1/3)
v2 = (2/3, 2/3)
```

Translate both the indexed points and the query corners by the same vector for a given index. The grid itself stays fixed in translated coordinates. In original coordinates its boundaries appear shifted by the negative of that vector.

At dyadic cell width `h = 2^-k` (k >= 0), the three boundary phases, modulo h, are exactly `0`, `h/3` and `2h/3`, possibly permuted. This is because multiplication by 2 permutes the residues modulo 3. Thus the boundaries stay staggered at every binary subdivision level.

```text
At any such level, in one dimension (schematic):

phase 0:       |-----------|-----------|
phase h/3:         |-----------|-----------|
phase 2h/3:            |-----------|-----------|
               <---- h ---->
```

A half-domain translation would instead align with the original grid at every sufficiently fine dyadic level. One-third translations do not have this defect.

### Containment guarantee

Let Q be a closed axis-aligned query rectangle and w its maximum side length (L-infinity diameter). At any level with `w < h/3`, each coordinate interval can contain a grid boundary from at most one of the three grids. There are two axes, so at most two grids can fail. At least one grid contains the entire rectangle in a single cell.

The strict inequality avoids ambiguity for a query whose endpoints lie exactly on cell boundaries. Use half-open cells and inclusive query predicates consistently.

Choose the smallest available dyadic h strictly greater than `3*w`. When that level exists, `3*w < h <= 6*w`. The chosen cell has area at most `36*w^2`. If the required scale exceeds the available fine levels, the padded root contains the entire translated query; if the query is smaller than the quantization resolution, the finest representable level is the limit. These are bounds on cell size, not the number of points or the ratio to the actual query area (which can be arbitrarily thin).

### Generalization to 3D

Choose an odd integer m greater than d, and use the m translations

```text
v_j = (j/m, j/m, ..., j/m),    j = 0,...,m-1
```

Because m is odd, 2^k is invertible modulo m. At every level with h <= 1, the m grid boundary phases remain evenly spaced by h/m. If each side of Q is strictly less than h/m, each axis can invalidate at most one grid. At most d grids fail, so at least one remains.

| Dimension | Recommended m | Translations | Sufficient per-axis extent | Continuous cell-size bound* |
|---|---:|---|---|---|
| 2 | 3 | 0, 1/3, 2/3 | w < h/3 | h <= 6w |
| 3 | 5 | 0, 1/5, 2/5, 3/5, 4/5 | w < h/5 | h <= 10w |

\*For positive w and an available dyadic level with h > m*w. The padded root provides a fallback when needed. The integer implementation below has an additional finite-resolution qualification.

Three diagonal shifts are not sufficient for the same deterministic guarantee in 3D: each of the three axes could invalidate a different grid. Five is a straightforward odd-denominator choice, not a claim that no other construction can use fewer indices. The containment argument is a specialized application of shifted-quadtree techniques; [1] also develops stronger locality-sensitive orderings, which are not needed for this design.

## 4. Finite-precision implementation

Use one scalar physical scale for all axes so cells remain square or cubic in world space. Select an origin and side length L for a cube containing all indexed points. The root for translated coordinates spans twice this length. Do not wrap coordinates with `fract()`; periodic wrapping introduces a seam that is unnecessary for Cartesian geometry.

Use a common integer lattice for all shifts:

| Dimension | Bits per translated axis | Meaningful Morton bits | Original lattice G | Number of shifts |
|---|---:|---:|---:|---:|
| 2D | 16 | 32 | 32768 | 3 |
| 3D | 10 | 30 | 512 | 5 |

Normalize and quantize each coordinate into `[0,G-1]`, using the same monotone map for points and query endpoints. The integer translation for shift j is `floor(j*G/m)`. All translated coordinates fit into `[0,2G-1]`. Integer addition avoids floating-point translations independently rounding differently in the build and query phases.

The integer shifts approximate the continuous fractions by less than one lattice unit. At a dyadic integer cell width H <= G, their phases are a permutation of `floor(j*H/m)`; the smallest cyclic gap is `floor(H/m)` (which can be zero at fine levels). Consequently `max_axis_span < floor(H/m)` is a sufficient containment condition in quantized coordinates. The implementation does not depend on this bound to establish correctness: it computes the actual containing prefix for every shift, including the root if necessary.

Quantization deliberately permits duplicate keys. Keep every object ID and use lower/upper bounds that include every duplicate. The finest cell is not a unique-object identifier.

For robust floating-point inputs, reject NaN/infinity and invalid boxes; rebase large world coordinates before f32 conversion; clip query envelopes to the indexed domain; use identical normalization parameters and arithmetic for build and query. If bounds or transformed coordinates have numerical uncertainty, enlarge the query outward using a justified error bound. Do not assume that an arbitrary epsilon guarantees correctness. Exact integer coordinates are preferable when available.

## 5. WESL implementation

The following core is ordinary WGSL syntax suitable for a WESL module. Specialize the dimension at link/build time. A 2D specialization uses `vec3u` as a convenience and ignores Z; a production 2D implementation can use `vec2u` throughout. The code is illustrative, not a compiled shader package.

### 5.1 Encoding and translation

`spatial/shifted_morton.wesl`

```wgsl
// Set DIM to 2u or 3u at build time.
const DIM: u32 = 2u;
const AXIS_BITS: u32 = select(10u, 16u, DIM == 2u);
const GRID: u32 = 1u << (AXIS_BITS - 1u);
const SHIFT_COUNT: u32 = select(5u, 3u, DIM == 2u);

fn spread2(x: u32) -> u32 {
    var v = x & 0x0000ffffu;
    v = (v | (v << 8u)) & 0x00ff00ffu;
    v = (v | (v << 4u)) & 0x0f0f0f0fu;
    v = (v | (v << 2u)) & 0x33333333u;
    v = (v | (v << 1u)) & 0x55555555u;
    return v;
}

fn spread3(x: u32) -> u32 {
    var v = x & 0x000003ffu;
    v = (v | (v << 16u)) & 0x030000ffu;
    v = (v | (v << 8u)) & 0x0300f00fu;
    v = (v | (v << 4u)) & 0x030c30c3u;
    v = (v | (v << 2u)) & 0x09249249u;
    return v;
}

fn morton(q: vec3u) -> u32 {
    if DIM == 2u {
        return spread2(q.x) | (spread2(q.y) << 1u);
    }
    return spread3(q.x) | (spread3(q.y) << 1u)
        | (spread3(q.z) << 2u);
}

// p is finite, normalized relative to the original cube.
// Clamp is intended for endpoints of already-clipped queries
// and for the closed upper boundary of the index domain.
fn quantize(p: vec3f) -> vec3u {
    let scaled = clamp(p, vec3f(0.0), vec3f(1.0)) * f32(GRID);
    return min(vec3u(scaled), vec3u(GRID - 1u));
}

fn shifted_key(q: vec3u, shift_id: u32) -> u32 {
    let offset = (shift_id * GRID) / SHIFT_COUNT;
    return morton(q + vec3u(offset));
}
```

`select` is used only for scalar constants; there are no runtime divisions other than translation by a compile-time constant. Precomputing the three or five integer offsets is also straightforward. For real world input, compute `p = (world - origin) / L` with a positive finite L.

### 5.2 Choose one containing prefix interval

Compute two keys per shifted index from the quantized minimum and maximum query corners. Count the differing low bits and round up to a whole quadtree/octree level. The shift with the smallest number of free bits gives the smallest containing cell.

```wgsl
struct KeyRange {
    shift_id: u32,
    first: u32,
    last: u32,       // inclusive
    free_bits: u32,
}

fn low_mask(n: u32) -> u32 {
    // Avoid shifts by the full u32 width.
    if n == 32u { return 0xffffffffu; }
    return (1u << n) - 1u;
}

fn containing_range(lo: vec3u, hi: vec3u, s: u32) -> KeyRange {
    let a = shifted_key(lo, s);
    let b = shifted_key(hi, s);
    let diff_bits = 32u - countLeadingZeros(a ^ b);
    let free = ((diff_bits + DIM - 1u) / DIM) * DIM;
    let mask = low_mask(free);
    let first = a & ~mask;
    return KeyRange(s, first, first | mask, free);
}

fn choose_range(lo: vec3u, hi: vec3u) -> KeyRange {
    var best = containing_range(lo, hi, 0u);
    for (var s = 1u; s < SHIFT_COUNT; s++) {
        let r = containing_range(lo, hi, s);
        if r.free_bits < best.free_bits { best = r; }
    }
    return best;
}
```

`countLeadingZeros(0u)` is 32, so a single finest-cell query has zero free bits. In 3D the unused top two bits are automatically excluded: the XOR has at most 30 meaningful bits and rounding is to multiples of three. `low_mask` explicitly handles the 32-bit root case in 2D. Equal-sized cells use a deterministic first-shift tie-breaker.

Selecting the smallest cell minimizes the geometric side length, not necessarily its occupancy. It is a cheap default without measuring all candidate counts; dense or skewed data may merit evaluating occupancy in a future optimization.

### 5.3 Locate the interval in a sorted buffer

Store each shift's N records consecutively; sort each segment by key. A `KeyId` record has an eight-byte stride. The following kernel helpers operate on this layout.

```wgsl
import package::spatial::shifted_morton::{KeyRange, choose_range};

struct KeyId {
    key: u32,
    object_id: u32,
}

@group(0) @binding(0)
var<storage, read> sorted: array<KeyId>;

// upper=false: first key >= target
// upper=true:  first key > target
fn bound(base: u32, n: u32, target: u32, upper: bool) -> u32 {
    var lo = 0u;
    var hi = n;
    while lo < hi {
        let mid = lo + (hi - lo) / 2u;
        let k = sorted[base + mid].key;
        if k < target || (upper && k == target) {
            lo = mid + 1u;
        } else {
            hi = mid;
        }
    }
    return base + lo;
}

fn candidate_range(r: KeyRange, n: u32) -> vec2u {
    let base = r.shift_id * n;
    return vec2u(
        bound(base, n, r.first, false),
        bound(base, n, r.last, true)
    );
}
```

The returned range is half-open `[begin,end)`. Use the inclusive upper key directly rather than incrementing it: `0xffffffffu + 1u` would overflow. An empty index or empty range works without special loads. Require all segment offsets, buffer lengths and sums to fit the supported u32 indexing range and WebGPU device limits. An empty or clipped-out query should be identified before invoking these functions.

## 6. Conservative AABB intersection queries

A centroid key does not encode an object's dimensions. Searching only the query box would miss candidates with centroids outside it whose geometry nevertheless intersects it.

Let C be the indexed box centroid, E its nonnegative half-extents and Q the query AABB. For every intersecting box,

```text
Q.min - E <= C <= Q.max + E  (component-wise)
```

Maintain a conservative component-wise upper bound `Emax` over all indexed half-extents. Then use the expanded envelope

```text
R.min = Q.min - Emax
R.max = Q.max + Emax
```

Clip R to the original centroid domain, quantize its two corners, and run the single-index prefix query on R. Every intersecting object's centroid is contained in R, so no intersecting AABB is lost by the candidate-generation stage under the stated arithmetic contract. Test the original unexpanded query against the original candidate box:

```wgsl
struct Aabb {
    min: vec3f,
    max: vec3f,
}

fn intersects(a: Aabb, b: Aabb) -> bool {
    return all(a.min <= b.max) && all(b.min <= a.max);
}
```

For 2D use `vec2f` or ignore Z in the predicate. The above uses inclusive boundaries. Compute centroids and half-extents consistently and ensure `Emax` conservatively bounds the actual distance from the indexed centroid to either box face, including rounding. Reject invalid AABBs; handle overflow or nonfinite results before dispatch.

For point queries Emax is zero. For a radius query use an axis-aligned envelope of the radius and a squared-distance final test. For AABB collections with widely varying sizes, a global Emax may make the index nonselective. A practical extent-aware extension is to partition objects into disjoint size classes, maintain a conservative Emax per class and build the same shifted index family within each class. Query each class once; no cross-class deduplication is required. Reserve this extension for workloads where the global bound produces excessive candidates. Arbitrarily large boxes do not admit a guaranteed efficient centroid-only query.

## 7. GPU build and query pipeline

```text
Original AABBs / points
    |
    +--> reduce: domain and conservative maximum extents
    |
    +--> map: quantize centroid once, emit m shifted keys
    |
    +--> segmented integer radix sort (one segment per shift)
    |
    +--> immutable sorted index family
             |
Queries --> conservative envelope + clipping
             |
             +--> choose smallest containing prefix across m shifts
             +--> two binary searches in selected segment
             +--> schedule candidate range in GPU tiles
             +--> exact intersection predicate
             +--> count / scan / scatter
             +--> compact intersection results
```

### Build

Use a reduction to obtain scene bounds and maximum half-extents. Keep normalization stable across rebuilds when the domain is known in advance. Generate all shifted keys in a single map pass, writing to shift-major output segments; each shift's records are sorted independently. A segmented GPU radix sort with histogram, prefix scan and scatter is a natural fit [4]. Keep only key/ID pairs in the sort, not full geometry. Rebuild or invalidate the index whenever objects move outside the assumptions of the current snapshot.

### Many-to-one and many-to-many

For a single large query, distribute its candidate range across multiple workgroups. For many queries, generate one descriptor `(query_id, begin, end)` per query, then split long ranges into fixed-size tiles (e.g., 64 or 128 candidates; benchmark on the target GPU). Small ranges can be batched to improve utilization. The tile scheduler avoids assigning a single invocation to scan an arbitrarily long range.

A candidate lane loads the object ID from the selected index, fetches its original AABB and evaluates the intersection predicate. Neighboring lanes read consecutive key/ID records; geometry fetches are indirect and may be less coherent. Only introduce geometry reordering or duplication if measurements justify the extra memory.

For exact output collection, use a two-pass count/scan/scatter pipeline: count hits per tile, exclusive-scan tile counts to allocate output intervals, then repeat the predicate and scatter each hit to its assigned slot. Organize tiles in query order to produce CSR-style query offsets if needed. It avoids global per-hit atomics and provides an exact required output capacity before scattering. Ensure the data remains unchanged between passes; if output exceeds capacity, report overflow and resize or batch rather than silently dropping pairs. For count-only or any-hit workloads, reduce flags rather than materializing pairs.

When the WebGPU `subgroups` feature is enabled, `subgroupAdd` and `subgroupExclusiveAdd` can implement local counts and ranks, followed by workgroup aggregation for multi-subgroup tiles. Every participating invocation must reach the collective in valid control flow, with invalid lanes contributing zero. Do not assume a fixed subgroup width or a global in-dispatch barrier. Portable workgroup scans are the fallback. See [5, 6].

For all-to-all collision detection with the same object set on both sides, emit only pairs satisfying `candidate_id > query_id`. Since each object appears once in the selected index and every query is processed once, this eliminates self-pairs and symmetric duplicates without a separate deduplication pass.

## 8. Complexity and resource cost

Let N be the number of indexed objects, M the number of queries, m the fixed shift count, B the key width, and C_i the number of candidates selected for query i.

| Operation | Work / storage |
|---|---|
| Key generation | O(mN) |
| Fixed-width radix sort | O(mN) for a fixed number of radix passes; bandwidth and scratch dependent |
| Index storage | 8mN bytes for packed u32 key/ID records |
| Query planning | O(m + log N) per query |
| Exact candidate testing | O(sum C_i) |
| Output | O(K), where K is the number of reported hits |

For one million objects, the three 2D indices require approximately 24 MB; the five 3D indices require 40 MB (decimal MB). These figures exclude geometry, radix-sort scratch, staging buffers, and outputs. A second full-sized ping-pong index buffer alone would double the index allocation during sorting.

Worst-case candidate work remains O(MN), for example with highly clustered centroids, a very large query, or a large global extent bound. The one-third trick guarantees a containing spatial cell of bounded side length at the appropriate scale; it does not guarantee low occupancy or output-sensitive time. The algorithm is most attractive when index build cost is amortized across many selective queries and the object size distribution is reasonably bounded.

## 9. Validation and acceptance criteria

Before integrating into a GPU spatial library:

1. Compare the returned exact hit sets to brute force for random, clustered, degenerate and adversarial scenes.
2. Exhaustively test a small integer lattice: verify that every point in every query rectangle lies in the selected prefix interval. Verify the integer shift phase spacing and root handling.
3. Exercise queries touching dyadic boundaries, the normalized upper endpoint, identical keys, zero-width dimensions, empty datasets and the maximum u32 key. Test 3D separately, including a scene where three diagonal shifts would fail.
4. Include AABBs with far-away centroids that intersect the query through large extents. Validate conservative expansion with extreme sizes and near-touching floating-point inputs.
5. Verify exact output counts, capacity checks, CSR offsets and uniqueness for self-joins. Test across supported subgroup widths and a subgroup-free implementation.
6. Measure build time, candidate counts (including percentiles), query planning time, predicate throughput, output compaction time, peak allocation and end-to-end throughput. Record the number of queries per rebuild. Establish acceptance thresholds using representative workloads, not only uniform random distributions.

Suggested WESL layout:

```text
spatial/
    shifted_morton.wesl       # quantize, translate, encode, prefix
    index_build.wesl          # key generation and sort orchestration
    index_query.wesl          # range lookup and query descriptors
    aabb.wesl                # conservative envelopes and exact tests
collectives/
    reduce.wesl
    radix_sort.wesl
    scan.wesl
    compact.wesl
kernels/
    generate_keys.wesl
    plan_queries.wesl
    count_hits.wesl
    scatter_hits.wesl
```

**Design conclusion:** use the one-third family in 2D and its five-shift counterpart in 3D, a padded nonperiodic root, integer translations, and a single selected hierarchical prefix interval per query. Combine conservative centroid envelopes with exact predicates and GPU compaction. The technique is a compact, deterministic spatial-index design rather than a universal replacement for BVHs. The performance recommendation requires benchmarking on the intended GPU and workloads.

## References

1. Chan, T. M., Har-Peled, S., & Jones, M. (2020). *On Locality-Sensitive Orderings and Their Applications*. SIAM Journal on Computing, 49(3), 583–600. [DOI](https://doi.org/10.1137/19M1246493) · [Open manuscript, especially shifting lemma and its proof](https://arxiv.org/html/1809.11147). Establishes the shifted-quadtree containment technique and develops stronger orderings. The GPU pipeline and integer implementation in this note are engineering adaptations, not results benchmarked in that paper.
2. Morton, G. M. (1966). *A Computer Oriented Geodetic Data Base and a New Technique in File Sequencing*. IBM technical report. [Bibliographic entry in the references of the Chan et al. open manuscript](https://arxiv.org/html/1809.11147#bib.bib32). Original Z-order spatial indexing background.
3. Karras, T. (2012). *Thinking Parallel, Part III: Tree Construction on the GPU*. NVIDIA Developer Blog. [Article](https://developer.nvidia.com/blog/thinking-parallel-part-iii-tree-construction-gpu/). Practical Morton bit expansion and common-prefix analysis on GPUs.
4. Merrill, D., & Grimshaw, A. (2010). *Revisiting Sorting for GPGPU Stream Architectures*. Proceedings of PACT. [DOI](https://doi.org/10.1145/1854273.1854344). GPU integer sorting background; not a WebGPU performance claim.
5. W3C. *WebGPU Shading Language (WGSL)*. [Specification](https://www.w3.org/TR/WGSL/). Integer bit operations, `countLeadingZeros`, subgroup operations, control-flow and memory requirements.
6. W3C. *WebGPU*. [Specification](https://www.w3.org/TR/webgpu/). Optional feature negotiation, buffers, device limits and dispatch execution model.
7. WESL project. *Imports*. [Language specification](https://wesl-lang.dev/spec/Imports). Module paths and import syntax used by the illustrative shader organization.
8. Moon, B., Jagadish, H. V., Faloutsos, C., & Saltz, J. H. (2001). *Analysis of the Clustering Properties of the Hilbert Space-Filling Curve*. IEEE Transactions on Knowledge and Data Engineering, 13(1), 124–141. [DOI](https://doi.org/10.1109/69.908985) · [Open technical report](https://hdl.handle.net/1903/804). Range fragmentation and clustering comparison with Z-order.
9. Carensac, S., Pronost, N., & Bouakaz, S. (2023; online 2022). *Optimizations for predictive–corrective particle-based fluid simulation on GPU*. The Visual Computer, 39, 983–995. [DOI](https://doi.org/10.1007/s00371-021-02379-w) · [Author manuscript record](https://hal.science/hal-03542639). Table 2 compares particle-ordering strategies in CUDA; not shifted-index or WebGPU performance evidence.
10. Haverkort, H., & van Walderveen, F. (2010). *Locality and Bounding-Box Quality of Two-Dimensional Space-Filling Curves*. Computational Geometry, 43(2), 131–147. [DOI](https://doi.org/10.1016/j.comgeo.2009.06.002) · [Open manuscript](https://arxiv.org/abs/0806.4787). Distinguishes locality metrics from bounding-box quality.
11. Skilling, J. (2004). *Programming the Hilbert Curve*. AIP Conference Proceedings, 707, 381–387. [DOI](https://doi.org/10.1063/1.1751381). Compact multidimensional Hilbert encoding and decoding using bit transformations.
