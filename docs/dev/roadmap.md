# Fisher Roadmap

Delete sections and revise roadmap as tasks are completed.

DECIDE ON NEW NAME: waniken
nibe
kikinim

## Next

The next work to start. Details are in the linked sections below.

- [ ] **Value-level helpers for caller-owned storage** (MOPMesh adoption C).
  First write the pattern into the [contract guide](../contributing/contracts.md)
  with a module example of a caller's loop around the helpers. Then:
  - collections — bitset word index and mask (from MOPMesh `mask_word`,
    `mask_test`), CSR row (`CsrRow`), and open-addressing hash map probe
    sequence and slot math (from `patch_map.wesl`).
  - atomic — the value transforms for a compare-and-exchange loop: float
    add, and ordered-float min and max (from `centroid_bounds`).
- [ ] **Workgroup radix sort** (Phase 2, compute).
- [ ] **geom** (Phase 4): port MOPMesh's `triangle_centroid`,
  `triangle_area_vector`, `triangle_normal`, `triangle_area` and `edge_length`
  (`shaders/geometry/`).
- [ ] **spatial** (Phase 4): `morton_cell` (point to grid cell) and a Morton
  code built on `bits::interleave`.

## TODO

Decisions to revisit. Neither blocks the work above.

- [ ] **Review `src/shaders/identity.j2`.** This shared template file holds the
  identity table for `sum`, `product`, `min` and `max`, used by the reductions
  and the scans, and the one spelling of the largest finite `f32`. It replaced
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

## MOPMesh adoption

MOPMesh (`/opt/mopmesh`) is the first intended consumer. It uses the same WESL
and wgpu versions as Fisher but does not import Fisher yet. These are the
preconditions for bringing its utility functions into Fisher and switching
MOPMesh over, in order:

A. **Packaging.** `fisher package cargo` validates and then reports that
   packaging is unimplemented. Ship a cargo package (or at least a documented
   path dependency) and test that a clean consumer project can import
   `fisher::...`. Blocks everything below.

B. **Workgroup configuration migration.** MOPMesh fixes workgroup sizes in the
   shader (`@workgroup_size(64)`, `PATCH_LANES`) and indexes with
   `local_invocation_index`. Fisher collectives need the `WORKGROUP_SIZE`
   override, `WorkgroupContext` and the scratch banks. Write a migration guide
   for consumer entry points. Core items 2 (`public import`) and 3 (1D-only
   subgroup context) also affect this.

C. **Policy for caller-owned storage.** MOPMesh's buffer helpers (the hash map
   in `patch_map.wesl`, bitset words, atomic claim loops) bind their buffers at
   fixed group and binding slots.

   Decided, temporarily, until Naga supports the
   `unrestricted_pointer_parameters` language feature: Fisher provides
   value-level helpers only (probe sequence, bit word and mask, slot math, the
   value transform inside a compare-and-exchange loop). The caller declares
   its own buffer and does the loads, stores and atomics.

   Once Naga supports the feature, add functions that take a storage pointer
   and do the loads, stores and atomics themselves (for example a complete
   hash-map insert or float atomic add), built on the value-level helpers.
   Design the value-level helpers now so they can serve as those functions'
   building blocks.

   Still to do: write this pattern into the
   [contract guide](../contributing/contracts.md), with a module example
   showing a caller's loop around the helpers, before starting `atomic` or
   `collections`.

D. **Convention for device-wide algorithms.** Radix sort and multi-block scan
   and reduce need several kernels plus host scheduling. The
   [architecture guide](../contributing/architecture.md) keeps scheduling out
   of shader modules but defines no form for it: kernels with documented host
   steps, or a Rust host helper as well. Decide before porting MOPMesh's
   `radix_sort`, `scan` or `reduce`.

Once A lands, MOPMesh can replace these helpers with existing Fisher functions
(check that semantics match for each pair):

| MOPMesh | Fisher |
| --- | --- |
| `map_hash` | `hash::integer` `lowbias32_u32` (same constants) |
| `order_bits`, `unorder_bits` | `bits::float::ordered` `encode_ordered_f32`, `decode_ordered` |
| `exclusive_scan_64` | `compute::workgroup::scan` `exclusive_scan_sum_u32` |
| `broadcast` (`flip_pass`, `cavity_migrate`) | `compute::workgroup::vote` `broadcast` |
| `flat_index`, `flat_group` | `compute::dispatch` `linear_invocation_index` |
| `normalize_or_zero` | `math::vector` `normalize_or_zero` |
| `morton_spread_10`, `morton_code_30` | `bits::interleave` `spread_bits_3d`, `interleave_3d` |
| `reduce` (operation chosen by override) | `math::reduction::workgroup` |

Handles, `edge_group`, and the patch, flip and cavity topology code are
mesh-specific and stay in MOPMesh.

## Core

1. Benchmark subgroup reductions against the workgroup baseline across
   backends and sizes; measure whether a different second-stage algorithm
   improves performance.

2. Allow `public import` re-exports in generated modules. The pinned wgslfmt
   parser rejects them, so rendering fails; update the pin once upstream
   accepts them. Until then, `public import` appears only in doc examples and
   in the entry points that callers write.

3. Compute configuration follow-ups:

   - Extract `fisher::compute_config` into a standalone, dependency-free package
     that independent compute libraries can share. Preserve one shared instance
     of its declarations across all consumers.
   - Extend subgroup-context coverage beyond the pinned Naga toolchain's 1D
     restriction and validate on hardware Vulkan and DX12; CI covers only the
     lavapipe software Vulkan driver.
     Keep optional feature selection in the host; runtime subgroup topology comes
     from WorkgroupContext rather than size assumptions.

4. Implement full lib, including porting shaders from bevy and other compatibly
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

    Done: `math` (consts, float comparison, reciprocal, rounding, sign, stable
    arithmetic, integer arithmetic, division, numeric and wide integer
    helpers, `inverse_lerp`, `remap`, vector helpers), `bits` (fields, masks,
    alignment, powers of two, interleaving, float classification, ordered
    floats), `hash` (integer, vector and float hashes) and `memory`
    (multidimensional indexing and strides).

    Remaining:

    - math — Further interpolation helpers such as `smootherstep` and bilinear
      interpolation; a numerically stable `sigmoid` (from wgsl-fns
      `logisticCurve`, see the porting plan).
    - hash — The xxHash32 family (`xxhash32_u32` to `xxhash32_vec4u`), ported
      from the primary sources listed in the porting plan.

    Operations WGSL already provides as builtins (`reverseBits`, `extractBits`, `insertBits`, `countOneBits`, `dot` for stride offsets) are not wrapped.

    ## Phase 2 — GPU basics

    Done in `compute`: dispatch indexing, workgroup reductions (sum, product,
    min, max in `math::reduction::workgroup`), inclusive and exclusive scans,
    broadcast, vote predicates (`all_true`, `any_true`, `count_true`) and
    order-free range allocation (`allocate_ranges`).

    Remaining:

    - atomic — Compare-and-exchange utilities, atomic floating-point operations implemented through integer atomics, and synchronization contracts.
      Needs MOPMesh adoption C. MOPMesh needs float add through
      compare-and-exchange (vertex normal scatter), ordered-float atomic
      min and max (`centroid_bounds` in `build_split.wesl`) and the claim loop
      inside `map_claim`.
    - compute — Workgroup radix sort, first. A workgroup collective
      built on `exclusive_scan_sum_u32`: each invocation passes one key and
      gets back its stable destination index (for example
      `sort_rank_u32(ctx, key) -> u32`); the caller loads keys and writes
      the results to its own buffer. Capacity is `WORKGROUP_SIZE` keys; several
      keys per invocation can come later. It replaces MOPMesh's `sort_rows`
      (`build_patch_rows.wesl`), whose cost grows with the square of the row
      length, for rows that fit (longer rows need a tile-merge fallback). It is
      also the block-local step of a device-wide sort.
    - compute — Workgroup histograms and order-preserving compaction.
      Device-wide radix sort (MOPMesh `radix_sort.wesl`) needs MOPMesh
      adoption D.

    ## Phase 3 — Math basics

    Done: `encoding` (quantization, normalized integers, octahedral encoding;
    ordered floats live in `bits::float::ordered`), `rand` (PCG32 generator,
    uniform and Gaussian distributions, low-discrepancy sequences) and `stats`
    (online mean, variance and covariance with merging).

    Remaining:

    - linalg — Matrix construction, determinants, inversion, decompositions, linear systems and eigenvalues.
    - encoding — Compact numeric formats.
    - stats — Higher moments.
    - diff — Finite differences, gradients, Jacobians, divergence, curl and Laplacians.

    ## Phase 4 — Geometry and data structures
    - geom — Lines, rays, triangles, planes, bounding volumes, barycentric coordinates, distances and intersections.
      First wave (see Next): port MOPMesh's `triangle_centroid`,
      `triangle_area_vector`, `triangle_normal`, `triangle_area` and
      `edge_length` (`shaders/geometry/`).
    - trans — Quaternions, rotations, projections, affine transformations and coordinate systems.
    - collections — Bitsets, hash maps, hash sets, queues, sparse arrays and CSR structures.
      Needs MOPMesh adoption C. Sources in MOPMesh: bitset word and mask
      (`mask_word`, `mask_test`), `CsrRow`, and the open-addressing hash map in
      `patch_map.wesl`.
    - spatial — Morton codes, spatial hashing, grids, bounding volume hierarchies and neighborhood queries.
      The bit interleaving behind Morton codes is done (`bits::interleave`).
      First wave (see Next): MOPMesh's `morton_cell` (point to grid cell) and a
      Morton code built on `bits::interleave`.

    At this stage, Fisher should provide most of the foundational functionality required by MOPMesh.

    ## Phase 5 — Advanced mathematical algorithms
    - numerics — Root finding, numerical integration, optimization and differential equation solvers.
    - signal — Fourier transforms, convolution, correlation and window functions.
    - curve — Bézier, Hermite and Catmull–Rom curves, arc lengths and parametric surfaces.
    - noise — Perlin, simplex, Worley and fractal noise.
    - colour — Colour spaces, transfer functions, luminance, blending and tone mapping.

    ## Phase 6 — Applied algorithms
    - sampling — Texture interpolation, boundary handling, importance sampling and reconstruction.
    - filter — Gaussian and bilateral filtering, edge detection and morphology.
    - sdf — Signed distance primitives, composition, transformations and smooth unions.
    - animation — Easing, spring dynamics, spline interpolation and skinning.
    - light — BRDFs, Fresnel, attenuation and physically based shading.
    - draw — Analytical shapes, strokes, fills and antialiasing.
    - debug — Diagnostic colour maps, numerical visualization and buffer instrumentation. Basic numerical diagnostics can be introduced much earlier.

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

    **trans —** Quaternions, projections, rotations, coordinate systems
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

    **debug —** Numerical diagnostics, diagnostic color maps and buffer
    instrumentation.

    # Module catalogue: compute and graphics

    **compute —** Dispatch indexing, reductions, scans, histograms,
    compaction and sorting, including `flat_index`, `exclusive_scan`,
    `reduce_min` and `reduce_max`.

    **atomic —** Atomic utilities, compare-and-exchange patterns and ordered
    float encodings.

    **collections —** Bitsets, hash maps, queues, sparse arrays and CSR
    structures.

    **spatial —** Morton codes, spatial hashing, grids, BVH traversal and
    neighbor queries, including `morton_encode`.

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
