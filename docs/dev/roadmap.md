# Fisher Roadmap

Delete sections and revise roadmap as tasks are completed.
## Core

2. Benchmark subgroup reductions against the workgroup baseline across
   backends and sizes; measure whether a different second-stage algorithm
   improves performance.

3. Allow `public import` re-exports in generated modules. The pinned wgslfmt
   parser rejects them, so rendering fails; update the pin once upstream
   accepts them.

   Compute configuration follow-ups:

  - Extract `fisher::compute_config` into a standalone, dependency-free package
    that independent compute libraries can share. Preserve one shared instance
    of its declarations across all consumers.
  - Extend subgroup-context coverage beyond the pinned Naga toolchain's 1D
    restriction and validate on hardware Vulkan and DX12; CI covers only the
    lavapipe software Vulkan driver.
    Keep optional feature selection in the host; runtime subgroup topology comes
    from WorkgroupContext rather than size assumptions.


6. Implement full lib, including porting shaders from bevy and other sources compatible licensed sources.

    Port from [koole/wgsl-fns](https://github.com/koole/wgsl-fns) (MIT): review
    its catalogue against the phases below and port the functions that fit,
    generalizing them to Fisher's contracts and tests and preserving the
    required attribution.

    TODO: We need an alysis of the most helpful first set, likely this:

    ## Phase 1 - fundemental basics

    - math — Constants, integer division, rounding, interpolation, approximate equality, safe normalization, squared length, squared distance, reciprocal operations and stable arithmetic.
    - bits — Bit masks, alignment, bit interleaving, power-of-two calculations, rotations, byte swapping, reversal of the low n bits, parity and lowest-set-bit isolation and clearing. Operations WGSL already provides as builtins (`reverseBits`, `extractBits`, `insertBits`, `countOneBits`) are not wrapped.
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
