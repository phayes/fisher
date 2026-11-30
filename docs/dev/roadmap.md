# Fisher Roadmap

Delete sections and revise roadmap as tasks are completed.

## Core

1. `fisher doc` command

  - parse the generated .wesl with the WGSL parser the wesl crate already pulls in, to get each function's signature;

  - take the raw /// and //! text straight from the source, much as wesldoc does;

  - write one .md file per section (eg math, compute, etc) into docs/lib, plus docs/lib/README.md as the index, and ship docs/assets/fisher-docs.css and docs/assets/fisher-docs.js.

  - Output shape: one section per family, each variant wrapped in a <div>

        ## div_ceil

        Ceiling division: `value / divisor`, rounded up toward positive infinity…

        <div class="fisher-variants" data-family="div_ceil" data-axes="type">

        <div class="fisher-variant" data-type="i32">

        #### `div_ceil_i32`

        ​```wgsl
        fn div_ceil_i32(value: i32, divisor: i32) -> i32
        ​```

        The one quotient that doesn't fit in `i32`, `-2147483648 / -1`, returns `-2147483648`…

        </div>

        <div class="fisher-variant" data-type="u32">

    Plain Markdown viewers ignore or pass through the <div>s and show every variant one after another: your goal 1.

    With our CSS and JS, the script reads data-axes, builds a row of tabs per axis and shows one variant at a time. reduce_sum would get two rows: Type (f32, i32, u32) and Size (32 to 256).
   
    Hiding is opt-in. The CSS only hides variants once the JS adds a class to the page. If only the CSS loads, or the JS fails, everything stays visible.

    The blank lines around each <div> matter. Without them, CommonMark won't render the Markdown inside.
    
  - Annotations: structured tags, written through a template helper

        Each generated function carries machine-readable tags in its doc comment:

        /// Ceiling division: …
        ///
        /// @family div_ceil
        /// @variant type=u32
        public fn div_ceil_u32(…)

        - reduce_sum would use @variant type=u32 workgroup_size=64.

        - Templates wouldn't type these by hand. A MiniJinja helper, {{ variant("div_ceil", type=t) }}, would emit them, the same way literal() and types() work. That keeps the syntax consistent and lets the generator reject a mistyped axis or a duplicate variant.

        - The tags replace today's Type: / Workgroup size: lines. Tab order follows the type registry. A family with only some types, such as div_euclid (signed only), just gets fewer tabs.

  - Splitting shared text from type-specific text: automatic

      - Split each variant's doc into paragraphs:

      - A paragraph that is identical in every variant of the family goes once in the shared description.
      
      - Any other paragraph goes inside that variant's tab.

      - This will need a new section in the contributors guide that explains how to write comments that work with this system

  - Finally, mdBook rendering:

     - Render the docs as mdBook
     - include custom css and js
     - css and js allows users of the mdbook to get tabs to select through each individual function by type
     - plain mmarkdown users dont get the tabs and tats fine
     - mdbook is not commited to the repo. It'll become a github page

2. Rewrite contributors guide.  Write now it's dense claude slop. Needs to be re-written for clarity for human readers with sections and examples. A bunch of architecture.md gets moved into contributing.md.
  
   - **Execution contracts —**  Ensure document has details on how to classify functions as invocation-local, subgroup collective, workgroup collective or device-wide algorithms. Standards to Record shader-stage restrictions independently. Specify uniform control flow, participation, workgroup size, scratch requirements and
   synchronization.

  - **Resource contracts —** Ensure document has details on how to document buffer layout, alignment, texture formats, atomic semantics, scratch ownership, aliasing and resource lifetime. Device-wide algorithms may require multiple dispatches and explicit host coordination.

  - **Numerical correctness —** Ensure document has details on how document  floating-point NaN and infinity behavior against WGSL guarantees rather than assuming IEEE behavior in every implementation. Preserve integer edge-case tests, including overflow and signed division.

3. Do a sweep of existing wesl against the new contributing standards.

4. Clarify, in either contributing.md or architecture.md that the literal() function is for when you cannot simply write down the literal. If you can simply write the literal, do so!  Sweep all wesl to adhere to this pattern. 

5. Extend workgroup test coverage above 256 invocations on adapters that support
larger groups. The CLI exercises selected sizes up to 256, including odd and
prime sizes. See [writing tests](../testing.md#testing-a-workgroup) for the
current configurations and test-writing conventions.

5. Finish up existing wesl - approx_eq variants, and div_floor. Add sub-group support (conditional compilation) to reduce_sum. All pure functions must be @must_use. 

6. Fix up documentation 

7. Integrate wgslfmt. Run it on all generated code before writing wesl files. Update contributing.md to note that templates should be written to be readable for template authors, and that wgslfmt is used to normalize things on the wesl side. Sweep existing wesl template to adhere to good readable formatting at the template layer.
  
  - Add a small compute_config that will eventually be spun out into it's own crate / package
  - compute_config - THATS IT:

    public override WORKGROUP_SIZE_X: u32 = 0u;
    public override WORKGROUP_SIZE_Y: u32 = 1u;
    public override WORKGROUP_SIZE_Z: u32 = 1u;

    public override WORKGROUP_SIZE: u32 =
        WORKGROUP_SIZE_X *
        WORKGROUP_SIZE_Y *
        WORKGROUP_SIZE_Z;
    public override SUBGROUP_SIZE: u32;
 
  - Downstream packages:
    import compute_config::{
        WORKGROUP_SIZE,
        SUBGROUP_SIZE
    };

    var<workgroup> scratch: array<f32, WORKGROUP_SIZE>;

  - Entry points:

    ```wesl
    public import compute_config::{
        WORKGROUP_SIZE,
        SUBGROUP_SIZE
    };

    @compute
    @workgroup_size(WORKGROUP_SIZE)
    @subgroup_size(SUBGROUP_SIZE)
    fn main() {
        // Invoke library functions.
    }

    // Or they can use the X, Y, Z directly
    @compute @workgroup_size(
        WORKGROUP_SIZE_X,
        WORKGROUP_SIZE_Y,
        WORKGROUP_SIZE_Z
    )
    fn main() {
        // Invoke library functions.
    }
    ```
  - When supported, the pipeline validates that:
    - WORKGROUP_SIZE, or WORKGROUP_SIZE_X, Y, Z are supplied but not both (unless the math matches)
    - SUBGROUP_SIZE is a power of two.
    - SUBGROUP_SIZE falls within the device's supported range.
    - WORKGROUP_SIZE is a multiple of SUBGROUP_SIZE.

8. Benchmarking. Introduce reproducible benchmarks across GPU architectures, recording device, backend, workgroup size, input distribution and timing method.

9. Distribution — Finish Cargo and npm packaging of generated WESL
without pulling in CLI dependencies. 

10. Implement full lib, including porting shaders from bevy and other sources compatible licensed sources.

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
