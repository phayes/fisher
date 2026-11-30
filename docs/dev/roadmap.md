# Fisher Roadmap

Delete sections and revise roadmap as tasks are completed.

## Wave 1 integration

Implemented in three isolated agent worktrees, then integrated on
`codex/wave-1` on November 30, 2026:

- Math contracts now use public documentation and `@must_use`; `approx_eq`
  documents its finite-input absolute-tolerance contract without changing its
  signatures. `div_floor` covers all eight integer scalar/vector types.
- `fisher doc` generates the [library reference](../lib/README.md), including
  parsed signatures, validated family/type metadata, matrix variants, and
  shared paragraphs. Production templates carry the metadata, and the
  contributor guide explains authoring and regeneration.
- GPU tests retain the baseline sizes through 256 and add optional sizes 257,
  511, 512, 1023, and 1024 according to device limits. The runner checks scratch
  and result-buffer requirements and reports omitted coverage explicitly.
- Integration completed the compute contract and template-literal sweep,
  corrected stale contributor links, and regenerated shaders and reference docs.

Validation after integration: formatting, Clippy, all 43 standard Rust tests,
shader compilation checks (481 cases), and deterministic shader/documentation
regeneration passed. Native GPU execution on Apple M1 Max / Metal passed 546
shader cases across all 17 selected workgroup sizes through 1024. All four
GPU-specific Rust tests also passed, including the CLI reporting fixture updated
for adapter-dependent sizes. This is validation on one adapter/backend, not a
cross-platform portability result.

## Next parallel work

Use separate worktrees and assign shared-file ownership before dispatch:

1. **Documentation publishing:** configure the GitHub Pages workflow for the
   existing mdBook build. Local HTML rendering and progressive type tabs are
   implemented in `book.toml`, `docs/SUMMARY.md`, and `docs/assets/`. Keep the
   rendered `target/book/` output out of Git.
2. **Formatter integration:** first verify wgslfmt preserves WESL imports,
   visibility, conditional attributes, and doc metadata. Own generator wiring,
   dependency updates, and the coordinated template-formatting sweep. Do not
   run other template-editing agents during that sweep.
3. **Distribution design and implementation:** create Cargo/npm artifacts with
   clean-consumer import tests. Keep CLI dependencies out of consumer packages.
   Decide the shared `compute_config` package identity and dependency model
   before extraction. Coordinate Cargo manifest and CLI wiring edits with the
   formatter agent; these are shared integration points.

After those foundations, establish reproducible workgroup benchmarks before
subgroup acceleration. Expand Phase 1 families according to concrete consumer
needs rather than implementing the entire catalogue at once.

## Core

1. Publish the mdBook to GitHub Pages. Local Markdown/HTML generation and
   accessible type tabs are implemented; no-JavaScript and print views show all
   variants.

2. Decide whether to add relative/combined tolerance and whole-value comparison
   APIs alongside the existing elementwise absolute `approx_eq` API. Define
   overflow, subnormal, and tolerance behavior before implementation. Add
   subgroup support to `reduce_sum` only after baseline benchmarks exist.

3. Integrate wgslfmt. Run it on all generated code before writing wesl files. Update contributing.md to note that templates should be written to be readable for template authors, and that wgslfmt is used to normalize things on the wesl side. Sweep existing wesl template to adhere to good readable formatting at the template layer.
  
  - Extract `fisher::compute_config` into a standalone, dependency-free package
    that independent compute libraries can share. Preserve one shared instance
    of its declarations across all consumers.
  - Validate future subgroup-accelerated reductions against the workgroup
    baseline. Gate subgroup declarations with `@if(subgroups)` and keep hardware
    support, size selection, and divisibility checks in the host application.
    The current wgpu API cannot request a fixed hardware subgroup size.

4. Benchmarking. Introduce reproducible benchmarks across GPU architectures, recording device, backend, workgroup size, input distribution and timing method.

5. Distribution — Finish Cargo and npm packaging of generated WESL
without pulling in CLI dependencies. 

6. Implement full lib, including porting shaders from bevy and other sources compatible licensed sources.

    TODO: We need an alysis of the most helpful first set, likely this:

    ## Phase 1 - fundemental basics

    - math — Constants, integer division, rounding, interpolation, approximate equality, safe normalization, squared length, squared distance, reciprocal operations and stable arithmetic.
    - bits — Bit masks, alignment, bit reversal, bit interleaving, power-of-two calculations, rotations and bit-field operations.
    - memory — Multidimensional indexing, index flattening, index reconstruction, strides and offset calculations.
    - hash — Integer mixing, hash combining, scalar and multidimensional hashing.

    ## Phase 2 - GPU basics

    - atomic — Compare-and-exchange utilities, atomic floating-point operations implemented through integer atomics, and synchronization contracts.
    - compute — Dispatch indexing, reductions, inclusive and exclusive scans, broadcast, predicates, workgroup histograms, compaction and workgroup sorting.

    ## Phase 3 - Math basics

    - linalg — Matrix construction, determinants, inversion, decompositions, linear systems and eigenvalues.
    - encoding — Quantization, normalized integers, ordered floating-point representations, octahedral encoding and compact numeric formats.
    - rand — Pseudorandom generators, uniform distributions, Gaussian distributions and low-discrepancy sequences.
    - stats — Mean, variance, covariance, moments and online statistics.
    - diff — Finite differences, gradients, Jacobians, divergence, curl and Laplacians.

    ## Phase 4 — Geometry and data structures
    - geom — Lines, rays, triangles, planes, bounding volumes, barycentric coordinates, distances and intersections.
    - trans — Quaternions, rotations, projections, affine transformations and coordinate systems.
    - collections — Bitsets, hash maps, hash sets, queues, sparse arrays and CSR structures.
    - spatial — Morton codes, spatial hashing, grids, bounding volume hierarchies and neighborhood queries.
    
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
