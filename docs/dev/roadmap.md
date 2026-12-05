# Nibe Roadmap

Delete sections and revise roadmap as tasks are completed.

## Next

The next work to start. Details are in the linked sections below.

The pure functions MOPMesh needs are in place (see the table under
[MOPMesh adoption](#mopmesh-adoption)). What still blocks MOPMesh from
switching over:

- [ ] **Packaging** (MOPMesh adoption A).
- [ ] **Workgroup configuration migration guide** (MOPMesh adoption B).

The workgroup sort is benchmarked on one Apple M1 Max (see the "which to use"
note in `collectives::sort`). Up to 64 lanes the counting ranks
(`count_sort_rank_u32`, `count_bucket_rank_u32`) are the fastest, and
`distinct_keys` adds about 20% when keys are known to differ. From 128 lanes
the crossover depends on key bits; the note gives the measured figures.

High-value library work to start soon: items 1 to 3 under
[Textures and grids](#textures-and-grids).

## Textures and grids

Functions for images and volumes treated as 2D and 3D grids, whether stored in
textures or in buffers laid out as grids. Items 1 to 3 are value-level: they
take values the caller has already loaded, so they need no texture parameters
and also work on buffer data. They are high value; start them soon. Item 4
comes later.

1. [ ] **Texel coordinate math** (new `sampling::texel`, plus `memory::stride`).
   - UV to continuous texel coordinate and back, with texel centres at +0.5.
   - Mip level size (`max(dim >> level, 1)`) and mip count.
   - Float UV address modes matching sampler addressing: repeat,
     mirror-repeat and clamp-to-edge.
   - `mirror_index_2d` and `mirror_index_3d` in `memory::stride`, beside the
     existing `wrap_index` and `clamp_index`.
2. [ ] **Manual filtering weights** (new module in `sampling`, plus `trilinear`
   in `math::interpolation` beside `bilinear`). From a continuous texel
   coordinate, return the corner texels and their weights for bilinear (2D),
   trilinear (3D), cubic B-spline and Catmull–Rom filtering, and the offsets
   and weights for bicubic filtering in 4 (2D) or 8 (3D) hardware-bilinear
   taps. For textures the hardware can't filter: `r32float`, integer formats,
   storage textures in compute, and volumes that need better than linear.
3. [ ] **Grid stencils** (the `diff` domain). From neighbour samples:
   central-difference gradient (6 samples in 3D; procgena stone
   `generate.wesl:156` has a copy), 5-point and 7-point Laplacian, divergence
   and curl; Sobel and Scharr edge kernels (or put those in `filter`).
4. [ ] **Later: functions that take textures.** These would be the first Nibe
   functions with resource parameters, for example `textureLoad`-based
   bilinear and trilinear filtering with a boundary mode on `texture_2d<f32>`
   and `texture_3d<f32>`, and bicubic filtering through a sampler. Decide the
   policy first: which texture types and formats to support, and how the
   templates name them (`src/types.toml` has no texture types). Follow the
   texture rules in the
   [contract guide](../contributing/contracts.md). Build them as thin
   wrappers over items 1 and 2.

Also later: a workgroup tile-with-halo loader for 2D convolution, as a
collective.

Not planned: storing large matrices in textures for linear algebra. Storage
buffers suit that better in WebGPU, where read-write storage textures support
only a few single-channel 32-bit formats.

## TODO

Decisions to revisit. None blocks the work above.

- [ ] **Review `src/shaders/identity.j2`.** This shared template file holds the
  identity table for `sum`, `product`, `min` and `max`, used by the reductions
  and the scans, and the one spelling of the largest finite `f32`, also used
  by `geom::box`. It replaced
  two copies of the same table. Decide whether a shared file is the right
  home, or whether each template should state its own identities. It also
  still defines `collective_identity_doc`, which nothing calls; remove it or
  use it, depending on the next item.
- [ ] **Explain the `bitcast` identity in the reduction and scan docs.** For
  `f32` minimum and maximum, the docs tell inactive lanes to pass
  `bitcast<f32>(0x7f7fffffu)`, with no word on what it is. The value is the
  largest finite `f32`, written from its bits because the `wesl` linker
  rewrites the decimal literal into one Chrome rejects (see the
  [draft known issue](issues/wesl-f32-max-known-issue.md)). Two things to
  settle together:
  - *The gloss.* Say "the largest finite `f32`" beside the expression, either
    inline or on a line of its own.
  - *Where the identity sits.* It is inline in the "caller must" list, so that
    list item differs per type and the reference repeats the whole list under
    every type. On its own line after the list, the list is identical across
    types and appears once per function family.
  Revert to a decimal literal once the linker is fixed; the
  [draft upstream issue](issues/wesl-f32-literal-upstream.md) is not yet
  posted.
- [ ] **Hexadecimal float literals in `wesl`.** `wgsl-parse` applies the `p`
  exponent as a power of 16 instead of 2 (see
  [known issues](../known_issues.md#hexadecimal-float-literals-in-wesl)). The
  [draft upstream issue](issues/wesl-hex-float-upstream.md) is not yet posted.
- [ ] **Sort rows longer than the workgroup, once callers can pass their own
  buffers.** The workgroup sort ranks one key per invocation. Rows longer than
  the workgroup need a separate function that sorts tiles and merges them in a
  caller-owned storage buffer. That needs storage pointer parameters (MOPMesh
  adoption C). Several keys per invocation was considered and dropped: it is a
  speed-up only, not worth the extra workgroup memory. Speed-ups already tried
  and dropped on M1 Max: 4-bit digit passes with `subgroupBallot` (a digit pass
  costs about four one-bit passes) and packing key and origin into one exchange
  (slower).
- [ ] **Apple Metal two-word workgroup exchanges.** The sort exchanges one word
  at a time to avoid a compiler defect at 17 to 31 lanes (see the
  [write-up](issues/metal-vec2-threadgroup-exchange/README.md)). Recheck on
  new macOS releases and remove the workaround once fixed.

## MOPMesh adoption

MOPMesh (`/opt/mopmesh`) is the first intended consumer. It uses the same WESL
and wgpu versions as Nibe but does not import Nibe yet. These are the
preconditions for bringing its utility functions into Nibe and switching
MOPMesh over, in order:

A. **Packaging.** `nibe package cargo` and `nibe package npm` build the
   packages (see the [architecture guide](../contributing/architecture.md#distribution-boundary)).
   Still to do: test that a clean consumer project can import `nibe_gpu::...`
   from each package, including that the npm per-module bundles link as one
   package, then publish. Blocks everything below.

B. **Workgroup configuration migration.** MOPMesh fixes workgroup sizes in the
   shader (`@workgroup_size(64)`, `PATCH_LANES`) and indexes with
   `local_invocation_index`. Nibe collectives need the `WORKGROUP_SIZE`
   override, `WorkgroupContext` and the scratch banks. Write a migration guide
   for consumer entry points. Core items 2 (`public import`) and 3 (1D-only
   subgroup context) also affect this.

C. **Policy for caller-owned storage.** MOPMesh's buffer helpers (the hash map
   in `patch_map.wesl`, bitset words, atomic claim loops) bind their buffers at
   fixed group and binding slots.

   Decided, temporarily, until Naga supports the
   `unrestricted_pointer_parameters` language feature: Nibe provides
   value-level helpers only (probe sequence, bit word and mask, slot math, the
   value transform inside a compare-and-exchange loop). The caller declares
   its own buffer and does the loads, stores and atomics.

   Once Naga supports the feature, add functions that take a storage pointer
   and do the loads, stores and atomics themselves (for example a complete
   hash-map insert or float atomic add), built on the value-level helpers.

   Done: the pattern is in the
   [contract guide](../contributing/contracts.md#storage-the-caller-owns), and
   `collections` follows it.

D. **Convention for device-wide algorithms.** Radix sort and multi-block scan
   and reduce need several kernels plus host scheduling. The
   [architecture guide](../contributing/architecture.md) keeps scheduling out
   of shader modules but defines no form for it: kernels with documented host
   steps, or a Rust host helper as well. Decide before porting MOPMesh's
   `radix_sort`, `scan` or `reduce`.

Once A lands, MOPMesh can replace these helpers with existing Nibe functions
(check that semantics match for each pair):

| MOPMesh | Nibe |
| --- | --- |
| `map_hash` | `hash::integer` `lowbias32_u32` (same constants) |
| `order_bits`, `unorder_bits` | `bits::float::ordered` `encode_ordered_f32`, `decode_ordered` |
| `exclusive_scan_64` (prefix and total) | `collectives::allocate` `allocate_ranges_ordered` |
| `broadcast` (`flip_pass`, `cavity_migrate`) | `collectives::broadcast` `broadcast` |
| `flat_index`, `flat_group` | `dispatch` `linear_invocation_index` |
| `normalize_or_zero` | `math::vector` `normalize_or_zero` (returns zero below a squared length of 2^-102, where MOPMesh only checks for exactly zero) |
| `morton_spread_10`, `morton_code_30` | `bits::interleave` `spread_bits_3d`, `interleave_3d` |
| `morton_cell` with `morton_code_30` | `spatial::morton` `morton_code_3d` (no 1e-30 extent floor, so very small boxes give different codes) |
| `reduce` (operation chosen by override) | `collectives::reduce` |
| `triangle_centroid`, `triangle_area_vector`, `triangle_normal`, `triangle_area` | `geom::triangle` |
| `edge_length` | the builtin `distance` |
| `same_coordinate`, `same_position` | `bits::float::compare` `same_value_bits` |
| `mask_word`, `mask_test`, `mask_words` | `collections::bitset` |
| `free_bit` (`flip.wesl`) | `collections::bitset` `bitset_first_clear` |
| `flip_priority` | `hash::integer` `lowbias32_u32(index ^ seed)` |
| `is_finite_position` | `all(is_finite_bits_vec3u(bits))` from `bits::float::classify` |
| `vv_clear`, `vv_count_edge`, `vv_plan`, `vv_scatter_edge` (`local_query.wesl`) | `collectives::histogram` `histogram_256_begin`, `_add`, `_finish`, `_read`, `_claim_start`, `_claim` |
| `CsrRow`, `row_from_count`, `row_length` | `collections::csr` |
| Probe sequence and entry offsets in `patch_map.wesl` | `collections::hash_probe` (the caller keeps its loads and atomics) |
| `count_digits` (`radix_sort.wesl`) | `collectives::histogram` `histogram_16` |
| `scatter` rank (`radix_sort.wesl`) | `collectives::sort` `count_bucket_rank_u32` up to 64 lanes, `bucket_rank_16` above |
| `sort_rows` (`build_patch_rows.wesl`), for rows that fit one workgroup | `collectives::sort` `count_sort_rank_u32` (`distinct_keys` when keys differ), or the radix ranks for large workgroups; see the module's "which to use" note |
| The opposite-angle rule in `examples/shaders/delaunay.wesl` | `geom::delaunay` `delaunay_flip_needed` (takes tan of the tolerance) |

Handles, `edge_group`, and the patch, flip and cavity topology code are
mesh-specific and stay in MOPMesh.

## Core

1. Benchmark and test the subgroup paths on backends other than Metal. All
   were tuned and tested only on one M1 Max, with 32-lane subgroups whose
   lanes always follow `ctx.index` order. Confirm these cutoffs elsewhere:
   - The reduction's second stage switches from a tree to reading every
     partial above 128 invocations.
   - `reduce_argmin` and `reduce_argmax` use their fused subgroup path from
     128 invocations.
   - Vector min and max scans use their subgroup path only above 128
     invocations (measured with `vec4f` only).

   Also exercise what the M1 can't: subgroups wider than 32 lanes (ballot
   words beyond the first, shuffle distances 32 and 64), subgroups whose
   active lanes don't lead them or aren't full, and out-of-order layouts.

2. Allow `public import` re-exports in generated modules. The pinned wgslfmt
   parser rejects them, so rendering fails; update the pin once upstream
   accepts them. Until then, `public import` appears only in doc examples and
   in the entry points that callers write.

3. Workgroup configuration follow-ups:

   - Extract `nibe_gpu::workgroup` into a standalone, dependency-free package
     that independent compute libraries can share. Preserve one shared instance
     of its declarations across all consumers.
   - Extend subgroup-context coverage beyond the pinned Naga toolchain's 1D
     restriction and validate on hardware Vulkan and DX12; CI covers only the
     lavapipe software Vulkan driver.
     Keep optional feature selection in the host; runtime subgroup topology comes
     from WorkgroupContext rather than size assumptions.

4. Oracle testing: check shader functions against established third-party Rust
   crates on many inputs, beyond the hand-picked literals in the shader tests.

   - Lives in its own Rust test module and runs as part of `cargo test`. The
     oracle crates are dev-dependencies only.
   - Use only existing, maintained crates that expose the same function. Where
     no crate does, don't write a Rust reimplementation as the oracle; rely on
     the shader tests.
   - First case: `hash` (xxHash32 and the other integer hashes where a crate
     provides them).
   - Later candidates: other modules with an exact or tightly bounded
     reference, such as the wide-integer arithmetic and `bits`.

5. Implement full lib, including porting shaders from bevy and other compatibly
   licensed sources.

    Port from [koole/wgsl-fns](https://github.com/koole/wgsl-fns): the
    [wgsl-fns porting plan](roadmap_wgsl-fns.md) sorts its catalogue into
    functions to port directly, functions to port from a reference
    implementation instead, and functions to skip, with licensing notes and the
    phase each one belongs to. When a phase below starts, take its rows from
    that page.

    Each phase lists what is left. The [library reference](../lib/README.md)
    lists what has shipped.

    ## Phase 1 — Fundamental basics

    Phase 1 is complete.

    Done: `math` (consts, float comparison, reciprocal, rounding, sign, stable
    arithmetic including `sigmoid` and its derivative, integer arithmetic, division, numeric and wide integer
    helpers including signed 64-, 128- and 192-bit arithmetic, `inverse_lerp`,
    `remap`, fade curves with derivatives, `smootherstep`, bilinear blending,
    vector helpers including `project`, `reject`, `perp` and 2D `cross`,
    complex numbers with roots of unity), `bits` (fields, masks,
    alignment, powers of two, interleaving, float classification, ordered
    floats), `hash` (integer, vector and float hashes, signed-cell hashes, the
    xxHash32 family, with oracle tests against `twox-hash` and `murmur3`) and
    `memory` (multidimensional indexing and strides).

    Operations WGSL already provides as builtins (`reverseBits`, `extractBits`, `insertBits`, `countOneBits`, `dot` for stride offsets) are not wrapped.

    ## Phase 2 — GPU basics

    Done in `dispatch` and `collectives`: dispatch indexing, workgroup reductions (sum, product,
    min, max in `collectives::reduce`, with sum, min and max also on vectors),
    bitwise AND, OR and XOR reductions, argmin and argmax (`reduce_argmin`,
    `reduce_argmax`), inclusive and exclusive scans (sum, min and max, on
    scalars and vectors), segmented scans and reductions
    (`collectives::segmented`), broadcast, vote predicates (`all_true`, `any_true`, `count_true`), range
    allocation in any order (`allocate_ranges`) and in lane order
    (`allocate_ranges_ordered`), a sum scan with its total
    (`inclusive_scan_sum_total_u32`), histograms with 16, 256 or
    `WORKGROUP_SIZE` bins (one-shot, or accumulated in steps with `_claim` to
    fill per-bin lists), bucket rank, the radix sort ranks (`sort_rank_u32`,
    `sort_rank_bits_u32`) and the counting ranks (`count_sort_rank_u32`,
    `count_bucket_rank_u32`). Under `subgroups`, scans, segmented scans,
    histogram totals, reductions and argmin/argmax have subgroup paths, checked
    against the lane layout where order matters.

    Remaining:

    - atomic — Compare-and-exchange utilities, atomic floating-point operations
      implemented through integer atomics, and synchronization contracts.
      Deferred: MOPMesh doesn't need them. `centroid_bounds` uses plain
      `atomicMin` and `atomicMax` on `encode_ordered` bits, and vertex normals
      are gathered without atomics.
    - Device-wide radix sort (MOPMesh `radix_sort.wesl`) needs MOPMesh
      adoption D. It spans several dispatches, so it is not a workgroup
      collective; choose its module when it is designed.

    ## Phase 3 — Math basics

    Done: `encoding` (quantization, normalized integers, octahedral encoding;
    ordered floats live in `bits::float::ordered`), `rand` (PCG32 generator,
    uniform and Gaussian distributions, low-discrepancy sequences including the
    Fibonacci sphere, triangle, disk and sphere sampling, stratified values, and
    categorical choice by weight or by conditional probability), `hash::integer`
    additions (XOR hash combine, a stateless counter stream, and rendezvous
    scores and slot choice), `stats`
    (online mean, variance, covariance, skewness and excess kurtosis with
    merging, and workgroup-wide combination of one accumulator per invocation)
    and `linalg` (2×2, 3×3
    and 4×4 inverse, cofactor and adjugate matrices, outer products, the
    cross-product matrix).

    Remaining:

    - linalg — Decompositions, linear systems and eigenvalues.
    - encoding — Compact numeric formats.
    - diff — Finite differences, gradients, Jacobians, divergence, curl and
      Laplacians. Grid stencils are planned under
      [Textures and grids](#textures-and-grids).

    ## Phase 4 — Geometry and data structures
    Done: `geom` (triangle centroid, area, signed area, quality, normal, corner
    angle and cotangent in 2D and 3D; the Delaunay edge test; axis-aligned
    boxes with a ray test, intersection, centre, half-extents, padding by a
    distance or by ULPs, and affine transforms; exact orient2d, incircle, orient3d and insphere on
    integer grid coordinates with `f32` estimates; barycentric coordinates,
    point in triangle, interpolation and plane height and gradient; segment
    closest points, distances and 2D intersection; circumcentre and
    circumradius; 2D line intersection and point–line distances), `transforms`
    (quaternions, rotations, orthonormal, tangent and look-at frames, similarity
    and affine transforms, normal transforms, projection matrices, linear depth
    and motion vectors), `math::vector` `angle_between`, `collections` (bitset,
    CSR rows, hash-table probing, a step-at-a-time binary search over sorted
    keys), `spatial` (bounded and unbounded grid cells and cell ranges,
    32-bit 2D and 3D and 64-bit 3D Morton codes with hierarchical cell
    ranges, shifted copies and box queries on codes, cell hashing,
    neighbourhood offsets, value-level LBVH node search over 32- and 64-bit
    keys), 64-bit bit interleaving in `bits::interleave`, ULP stepping in
    `bits::float::ulp`, circle tests in `geom::circle` and sphere tests in
    `geom::sphere` (exact on integers), planes and ray–plane intervals in
    `geom::plane`, frustum extraction and sphere and box culling in
    `geom::frustum`, watertight ray–triangle intersection and closest point
    on a triangle in `geom::triangle`, and exact fraction and lexicographic
    comparison in `math::integer`.

    Remaining:

    - geom — The rest of procgena area 3: segment–triangle crossing and BVH
      traversal steps (see the [procgena porting plan](roadmap_procgena.md)).
    - geom — A conservative ray–box test: widen the exit distance of
      `box_ray_interval` by a bounded relative error, as pbrt and Ize's
      robust BVH traversal do, so rounding can never miss a box the ray
      touches. Keep the current slab form, `(low - origin) / divisor`, which
      stays within 2 ULPs; a precomputed reciprocal with a fused multiply-add
      has unbounded error (Ize's 2015 correction), so don't switch to it.
    - geom — Frustum follow-ups for `geom::frustum`: an extra corner test to
      reject large boxes that pass every plane test while lying outside, a
      frustum test for oriented boxes, and `plane_transform` for moving planes
      by a matrix.
    - geom — Ray–triangle follow-ups: an exact fallback when an edge value
      rounds to zero (Woop et al. recompute in double precision, which WGSL
      lacks), and an error bound on `t` so secondary rays can avoid hitting
      the surface they start on.
    - collections — Hash sets, queues and sparse arrays. Pointer-taking
      versions once Naga supports them (adoption C).
    - spatial — Device-wide BVH build (needs adoption D) and traversal.

    At this stage, Nibe should provide most of the foundational functionality required by MOPMesh.

    ## Phase 5 — Advanced mathematical algorithms

    Done: `curve` (quadratic and cubic Bézier with derivatives and de Casteljau
    split, Hermite and Catmull–Rom, arc length by Gauss–Legendre quadrature,
    rotation-minimizing frames) and `noise` (split coordinates; gradient, value,
    seeded simplex, cellular and periodic noise; fBm, ridged, turbulence and
    derivative-damped fBm), and `colour` (sRGB transfer curves extended to
    negative values, Rec. 709 luminance, cosine palette). See the
    [procgena porting plan](roadmap_procgena.md) for deviations and what
    remains from procgena.

    Remaining:

    - numerics — Root finding, numerical integration, optimization and differential equation solvers.
    - signal — Fourier transforms, convolution, correlation and window functions.
    - curve — Parametric surfaces.
    - colour — Other colour spaces (HSL and others), blending and tone mapping.
      Follow-ups to `colour::transfer` and `colour::palette`: `vec4f` sRGB
      variants that leave alpha unchanged, faster sRGB approximations
      without `pow`, a band-limited cosine palette that takes the phase width
      as an argument, and a test sweeping all 256 8-bit codes for ordering
      and round trips.

    ## Phase 6 — Applied algorithms

    Done: `sampling::triplanar` (projection UVs, height-blended and
    direction-only weights, whiteout normal blending), `sdf::primitives`
    (circle, sphere, box, rounded box, line, plane, capsule, torus and capped
    cylinder) and `sdf::operators` (smooth and chamfer union, intersection and
    subtraction with blend factors, rounding, shells, infinite and limited
    repetition with cell indices, and mirroring).

    Remaining:

    - sampling — Texture interpolation, boundary handling, importance
      sampling and reconstruction. Texel math, filtering weights and texture
      sampling are planned under [Textures and grids](#textures-and-grids).
    - filter — Gaussian and bilateral filtering, edge detection and morphology.
    - sdf — More primitives and domain transformations. Follow-ups to
      `sdf::primitives`: property tests that don't depend on
      the formulas (gradient length near 1, and no change faster than the
      distance between two points), and more primitives: a cylinder between
      two endpoints, infinite and rounded cylinders, a 2D oriented box, a 2D
      rounded box with four corner radii, and the rest of the wgsl-fns
      primitive rows. Follow-ups to `sdf::operators`: a helper and example
      for checking neighbouring cells when a shape isn't symmetric, mirrored
      repetition, a rounded (fillet) union, and the remaining wgsl-fns operator rows
      (polar repetition, twist and bend).
    - animation — Easing, spring dynamics, spline interpolation and skinning.
    - light — BRDFs, Fresnel, attenuation and physically based shading.
    - draw — Analytical shapes, strokes, fills and antialiasing.

    ## Full Lib

    # Module catalogue: shared foundations

    **math —** Integer arithmetic, rounding, interpolation, constants,
    stable arithmetic and special functions, including `div_floor`,
    `normalize_or_zero` and `length_squared`.

    **bits —** Bit manipulation, masks, packing and alignment, including
    `next_power_of_two`, `encode_ordered_float`.

    **hash**  `hash` implementations

    **linalg —** Matrix inversion, determinants, decompositions, linear
    systems and eigenvalues.

    **rand —** Pseudorandom generators, distributions and sampling
    sequences.

    **geom —** Rays, triangles, planes, intersections, bounding volumes
    and barycentric coordinates, including `triangle_area`.

    **transforms —** Quaternions, projections, rotations, coordinate systems
    and affine transforms.

    **stats —** Mean, variance, covariance and online statistics.

    **memory —** Multidimensional indexing, strides, alignment and buffer
    layout utilities.

    **encoding —** Quantization, octahedral normal encoding, normalized
    integers and compact float formats.

    **diff —** Finite differences, gradients, Jacobians, divergence,
    curl and Laplacians.

    **curve —** Bezier, Hermite and Catmull-Rom curves, arc length and
    parametric surfaces.

    # Module catalogue: compute and graphics

    **dispatch —** Dispatch sizing and invocation indexing, including
    `flat_index`.

    **collectives —** Workgroup reductions, scans, votes, broadcasts,
    histograms, compaction and sorting, including `exclusive_scan`,
    `reduce_min` and `reduce_max`.

    **atomic —** Atomic utilities, compare-and-exchange patterns and ordered
    float encodings.

    **collections —** Bitsets, hash maps, queues, sparse arrays and CSR
    structures.

    **spatial —** Morton codes, spatial hashing, grids, BVH traversal and
    neighbor queries.

    **signal —** Fourier transforms, convolution and window functions.

    **numerics —** Root finding, integration, optimization and differential
    equation solvers.

    **colour —** Colour spaces, gamma, luminance, blending and tone mapping.

    **noise —** Perlin, simplex, Worley and fractal noise.

    **sampling —** Texture interpolation, boundary handling, importance
    sampling and reconstruction.

    **filter —** Gaussian and bilateral filters, edge detection and
    morphology.

    **sdf —** Signed distance functions, composition and smooth unions.

    **light —** BRDFs, Fresnel, attenuation and physically based shading.

    **animation —** Easing, splines, spring dynamics and skinning.

    **draw —** Analytical shapes, strokes, fills and antialiasing.
