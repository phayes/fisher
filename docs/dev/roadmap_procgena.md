# Porting plan: procgena

This page lists the general-purpose shader functions in procgena
(`/opt/procgena`) that Nibe doesn't ship yet, and groups them into task
areas. procgena is a set of procedural content generators (stones, trees,
plants, clumps, terrain, placement) built on WESL and wgpu. Asset-specific
code, Bevy bindings and buffer passes stay in procgena. Only reusable,
value-level functions come to Nibe.

- **Surveyed:** procgena at `ef9ddbd`, about 16,600 lines of WESL in 89 files,
  plus the CPU references that procgena's GPU code must agree with.
- **Licence:** procgena declares `MIT` in its workspace `Cargo.toml`, which is
  compatible with Nibe's `MIT OR Apache-2.0`. Code that procgena took from
  elsewhere keeps its own provenance. For example, `simplex3` in tree's wind
  shader is Ashima Arts / webgl-noise (MIT). Port it from webgl-noise with
  attribution, as the [wgsl-fns plan](roadmap_wgsl-fns.md#phase-5-noise)
  already does.

Paths below are relative to `/opt/procgena/`. Counts such as "4 copies" count
separate shader implementations across procgena, excluding worktrees and
`target/`.

## How the areas were chosen

Each candidate was sorted into one of three bins:

1. **Pure value-level functions.** Port now.
2. **Buffer-bound loops with a value core.** Port only the core. The caller
   keeps its loads, stores and atomics, as the
   [contract guide](../contributing/contracts.md#storage-the-caller-owns)
   requires.
3. **Multi-kernel pipelines.** Blocked on MOPMesh adoption D (the convention
   for device-wide algorithms, see the [roadmap](roadmap.md#mopmesh-adoption)).
   Listed under [Deferred](#deferred), not assigned.

Candidates in bins 1 and 2 were ranked by:

- how many copies procgena carries;
- whether a CPU twin exists that the shader has to match;
- whether procgena's current plans need it: the MopMesh terrain plan
  (`docs/procgena-mopmesh-terrain-plan.md`) and GPU placement (`docs/decisions/D2.md`);
- whether it's already on Nibe's roadmap.

## Parity with procgena's CPU code

Matching procgena's CPU results is a nice-to-have, not a requirement. Where a
more idiomatic or faster design gives different results, choose that design
and record the difference, so procgena can update its CPU twin or keep its
own copy. Nibe's existing functions already match procgena exactly for
these:

| procgena | Nibe |
| --- | --- |
| `core/.../hash.rs:15` `pcg`, `pcg3d` (and the shader copies in stone, clump, plant, mushroom, deadwood) | `hash::integer::pcg_u32`, `pcg3d_vec3u` |
| `hash.rs:53` `unit_float` (top 24 bits times 2^-24) | `hash::float::hash_to_unit_f32` |
| `hash.rs:58` `pcg3d_unit` | `hash_to_unit_vec3f(pcg3d_vec3u(v))` |

These don't match yet:

- **`pcg2(a, b) = pcg(a ^ pcg(b))`** (`core/.../hash.rs`, plant
  `common.wesl:255`). Nibe's `hash_combine_u32` adds instead of XORs, so it
  isn't a replacement.
- **Counter stream:** `Rng::next_u32` is `pcg3d(counter, seed, 0x5eed).x`
  (`core/.../rng.rs:20`, clump `hash.wesl:35`). It isn't Nibe's PCG32 stream.
- **Placement integer operations.** See [area 5](#5-sampling-and-placement).
  Their rounding, tie and boundary rules are exact.
- **Terrain noise** (`terrain/crates/procgena_terrain/src/noise.rs`). It uses
  a 16-direction gradient table, split `i64` cell and `f32` fraction
  coordinates, a quintic fade and a lacunarity of 2.03. The terrain plan
  compares GPU and CPU noise within a tolerance, not bit for bit.

Decided: ship general, idiomatic APIs. Add an exact procgena variant only
when it costs nothing extra, for example a rounding mode parameter on the
byte bilinear.

procgena's `derive_seed(seed, salt)` is `pcg3d(seed, salt, 0x7e44a1d5).x`,
and terrain's `hash2` folds each `i64` coordinate to 32 bits before calling
`pcg3d`. Neither uses the XOR combine, so noise doesn't depend on area 5.

## Task areas

Each area is a set of modules that one worker can own. Areas don't share
template files.

### 1. Noise

New domain `noise`. Already on Nibe's roadmap (phase 5); the wgsl-fns plan
covers the webgl-noise sources. This is procgena's highest-priority upcoming
GPU need: terrain construction (terrain plan, "Port sequence", and ROADMAP
GPU1) starts with derivative-aware gradient noise.

| Function | procgena source | Notes |
| --- | --- | --- |
| Gradient noise 2D with gradient and Hessian | `terrain/.../noise.rs:55` `gradient_noise`, `noise_hessian` (CPU only) | Takes a split coordinate (`vec2i` cell plus `vec2f` fraction), so detail doesn't degrade far from the origin. Never converts the cell to `f32`. Quintic fade with derivatives. Gradient chosen from a 16-entry table by hash. Also an `f32`-position version for small domains. |
| Fractal sums: fBm, ridged, derivative-damped ("eroded"), with gradients | `noise.rs:214` `fbm`, `fbm_gradient`, `ridged`; stone `shaders/noise.wesl:40` `fbm`; deadwood and mushroom variants | WGSL has no function pointers, so ship per-octave step helpers, or one fBm per base noise. Split-coordinate fBm uses lacunarity 2 so octave scaling stays exact; decorrelate octaves with per-octave seeds and fractional offsets instead of procgena's 2.03 and arbitrary rotation. The `f32` fBm takes lacunarity, gain and a `mat2x2f` rotation as parameters. |
| Value noise 2D and 3D | stone `noise.wesl:22` `value_noise` (CPU mirror `stone/.../noise.rs:31`); deadwood `deadwood_fragment.wesl:98` `noise2` | Built on `pcg3d_vec3u` and `hash_to_unit`. Cubic or quintic fade. Stone's version squares its output and has three channels; that part stays local. |
| Simplex 3D (and 2D) | tree `shaders/wind.wesl:128` `simplex3` (Rust reference `tree/.../tests/wind.rs:181`) | Decided: keep Gustavson's simplex geometry from webgl-noise (full MIT notice, pinned upstream commit), but hash the corner cells with `hash_cell` plus a `seed` instead of the float `mod289`/`permute`. This adds a seed, removes the 289-cell period, and matches the other noise. Squared kernel radius 0.5 in 2D and 3D: procgena's copy uses 0.6, which jumps across simplex faces. Output scale derived for the chosen gradients. 3D gradients are the 12 cube edges by `hash % 12`, shared with gradient noise. `f32` positions first; a split-coordinate version is deferred. Not bit-compatible with webgl-noise or procgena. |
| Cellular F1/F2 3D | mushroom `mushroom_fragment.wesl:117` `voronoi`; clump `field.wesl:120` `lump_height` (sphere caps over 27 cells) | State when a 3×3×3 search is exact: it depends on jitter amplitude. |
| Triplanar noise blend | stone `noise.wesl:58` | Weights come from area 6. Compose them; don't duplicate. |

### 2. Planar geometry

Adds modules to the `geom` domain. This is what MopMesh TIN construction and
point location need (terrain plan, "Numeric requirements"). Nibe's
`delaunay_flip_needed` has a documented rounding margin; it isn't an exact
incircle test.

| Function | Source or need | Notes |
| --- | --- | --- |
| `orient2d`, `incircle` | Terrain plan (CPU only so far) | Exact versions on integer grid coordinates, `orient2d_grid_i32` and `incircle_grid_i32`, returning −1, 0 or +1. They use signed 64-bit and 128-bit words; see [Enablers](#enablers-and-close-relatives). Fast `f32` estimates come separately and never claim certainty, because WGSL allows reassociation and flush-to-zero, which break the published error bounds. Cocircular tie-breaking stays with the caller. |
| Barycentric coordinates 2D and 3D; point in triangle | Terrain query service; clump `bvh.wesl:679` | State the degenerate-triangle result. |
| Point–segment closest point and distance 2D and 3D | clump `collapse.wesl:70` `near_segment` | Clamped projection. |
| Segment–segment intersection 2D | Terrain plan (feature constraints, clipping) | Report the parameter along each segment, and state how touching and collinear segments are handled. |
| Triangle quality `4√3·area / Σedge²` | clump `geometry.wesl:9` | Added to `geom::triangle`. |
| `vec2f` corner angle and cotangent | Nibe roadmap phase 4 | Added to `geom::triangle`. |

### 3. 3D queries and BVH traversal

Adds modules to the `geom` domain, plus `spatial::bvh`.

| Function | procgena source | Notes |
| --- | --- | --- |
| Watertight ray–triangle | clump `bvh.wesl:495,525,536` `make_ray`, `edge_side`, `ray_triangle` | Shared edges give opposite signs from the two triangles that share them, so a ray never falls through a crack. |
| Segment–triangle crossing | clump `geometry.wesl:21` `segment_crosses`, `:45` `triangles_cross` | The current versions exclude touching and coplanar cases. Document that as the contract or fix it. |
| Closest point on triangle (Ericson) | clump `bvh.wesl:679` | Return the barycentric coordinates and the squared distance. |
| Plane, sphere–frustum and AABB–frustum tests | core `instanced_cull.wesl:90`, `instanced_attach.wesl:107` `in_frustum`; plant `generate.wesl:117,126` | 4 copies. Frustum planes are passed in, with an optional plane mask. |
| BVH traversal steps | clump `bvh.wesl:568–760` (closest hit, any hit, nearest triangle, overlap) | Value-level stack and decision helpers on top of `spatial::lbvh`. The caller loads the nodes and triangles. |

### 4. Transforms and curves

New domains `transforms` and `curve`, both on Nibe's roadmap. This area owns the
shared frame and rotation primitives. Other areas use them rather than writing
their own.

| Function | procgena source | Notes |
| --- | --- | --- |
| Quaternion rotate, to `mat3x3`, from axis–angle, multiply | core `instanced.wesl:48`; tree `fruit_impostor_place.wesl:32` | XYZW order, unit-length precondition. |
| Axis–angle rotation (Rodrigues) | plant `plant.wesl:205` `turn_about` | 2 definitions. |
| 2D rotation | plant `blade.wesl:130`, related forms in `generate.wesl`, `look.wesl`, `wind.wesl` | |
| Rotation taking one unit vector to another | stone `place.wesl:154,172` (CPU twins in stone and deadwood) | Handle antiparallel inputs explicitly. Don't claim shortest-arc where it isn't. |
| Orthonormal basis from a unit normal | clump `scatter.wesl:412`; impostor `layout.wesl:51` | Branchless Duff et al. 2017 or an equivalent. |
| Frame from tangent and reference | plant `plant.wesl:226` `frame_at` | Procgena's `+X` fallback can be parallel to the tangent. Fix that. |
| Gram–Schmidt tangent frame (TBN) | deadwood `deadwood_fragment.wesl:236`, mushroom `:272` | |
| Affine transforms: uniform scale × quaternion × translation, rigid inverse, packed rows | core `instanced.wesl:41`, `instanced_attach.wesl:121`; plant `blade.wesl:196`, `generate.wesl:393`; tree `fruit_impostor_place.wesl:53` | |
| Normal transform (transpose or inverse-transpose) | stone `stone_material.wesl:41`, mushroom `:238,287`, clump `clump_material.wesl:46` | 4 copies. |
| Quadratic and cubic Bézier: point, derivative, tangent | plant `plant.wesl:192,198`; `blade.wesl:139` | 3 copies with the CPU mirror. Don't add procgena's fixed epsilon to the derivative. |
| Quadratic Bézier length estimate | plant `common.wesl:487` | Approximate. Document the error. |

### 5. Sampling and placement

Touches `rand`, `hash::integer`, `math::interpolation`, and new
`math::fixed` and `geom::circle`. This is what procgena's GPU placement
needs (D2 and ROADMAP GP), and that work gates streaming. The contracts below
are procgena's. Follow them where they're also the natural general design;
otherwise document the difference.

| Function | procgena source | Contract |
| --- | --- | --- |
| Fibonacci sphere directions | stone `place.wesl:132` (CPU twins in stone and deadwood) | 3 implementations. |
| Uniform triangle sampling | clump `scatter.wesl:177` | Square-root barycentrics. |
| Jittered stratified angles | plant `common.wesl:340` | |
| Categorical choice by conditional probabilities | plant `generate.wesl:250` | |
| Power-of-two affine permutation; toroidal shift of 16-bit points | plant `generate.wesl:257,416`; spike `place.wgsl:60` | |
| Rendezvous slot choice | `core/.../slot.rs:25` | Maximizes `pcg(key ^ pcg(slot))` over slots clamped to [1, 256]. Ties go to the lowest slot. |
| XOR hash combine | `core/.../hash.rs` `pcg2` | `pcg(a ^ pcg(b))`. |
| Counter stream | `core/.../rng.rs:20` | `pcg3d(counter, seed, salt).x`. |
| Float bilinear; `smootherstep` | plant `generate.wesl:284,336`; Nibe roadmap phase 1 | Moved to area 1, which owns `math::interpolation`. |
| Byte bilinear | `core/.../scatter/mask.rs:121`; spike `place.wgsl:92`; plant `generate.wesl:303` | Weights `floor(256·frac)` per axis. Result `floor((top·(256−wz) + bottom·wz) / 65536)` with no intermediate rounding. Plant's variant adds 32768 to round instead. |
| Normalized byte multiply | `mask.rs:107` | `floor(a·b / 255)`. |
| Integer disc overlap and coverage | `core/.../scatter/footprint.rs:31,37`; spike `place.wgsl:300` | Strict `<`: tangent discs don't overlap, and a zero radius covers nothing. State the coordinate bounds for 32-bit products. |
| Rank-ratio comparison | `core/.../scatter/lattice.rs:285`; spike `place.wgsl:170` | `a.rank·b.local` against `b.rank·a.local` with 64-bit products (Nibe's wide multiply), then ties broken by cell. |
| Lattice jitter and cell ownership | `lattice.rs:176–218` | Floor division for negative coordinates. A cell belongs to whoever owns its corner. |

### 6. Shading

New modules `sampling::triplanar`, `sampling::normal_map`, `draw::dither` and
`draw::lod`. procgena carries the most copies of these.

| Function | procgena source | Notes |
| --- | --- | --- |
| Triplanar projection UVs | core `triplanar.wesl:23`; stone, mushroom and clump `*_triplanar.wesl:63` | 4 copies. |
| Triplanar weights with height blending | core `triplanar.wesl:37`; stone, mushroom and clump `:26` | 4 copies. Make the facing factor (3.0) and blend depth (0.2) parameters. |
| Triplanar whiteout normals; top-projection normal | core `triplanar.wesl:56,66`; inline in stone, mushroom and clump | 4 copies. |
| Normal-map decode, whiteout and reoriented normal mapping (RNM) blends | `unpack_normal` in 4 files, plus deadwood inline | Decoding is only `rgb·2−1`. Document it; consider not shipping a wrapper. |
| Bayer 4×4 threshold and complementary crossfade | core `dither.wesl:52,63` | A pure coverage predicate. The caller decides whether to discard. |
| Distance-band LOD: quantized fade, band midpoint switch, dithered stochastic choice | core `dither.wesl:14–47`, `instanced_cull.wesl:137` (3 inline copies); plant `common.wesl:299` | |
| Distance falloff and density compensation | plant `common.wesl:265–318` | Optional. |

## Enablers and close relatives

**Enablers** are general functions the ports need underneath. **Close
relatives** finish an obvious set alongside a port. A relative is admitted
only if it lives in the same module file, shares the test scaffolding, and is
an inverse, a 2D or 3D sibling, a derivative, or already on Nibe's
roadmap. Everything else goes to [Later candidates](#later-candidates).
"Must" means it ships with the area; "optional" means it ships if time
allows.

### Shared modules and their owners

Enablers make some areas touch modules that already exist. Each shared
module gets one owner, who lands the shared piece as its first commit. The
other areas use it after that and don't copy it.

| Module | Owner | What the owner adds |
| --- | --- | --- |
| `math::interpolation` (existing) | Area 1, noise | Fade curves and their derivatives; `smootherstep`; float `bilinear`. Taken from area 5. |
| `hash::integer`, `hash::float` (existing) | Area 1, noise | Signed-cell hash; hash to signed unit; hash to gradient index. |
| `math::integer::wide` (existing) | Area 2, planar geometry | Signed 64-bit and 128-bit arithmetic. |
| `math::vector` (existing) | Area 4, transforms | `project`, `reject`, `perp_2d`, `cross_2d`. |
| `math::consts` (existing) | Area 4, transforms | `golden_angle`, `sqrt_2`, `sqrt_3`, `frac_1_sqrt_2`. Read the full list first; add only what's missing. |
| `linalg` (new) | Area 4, transforms | `mat2`, `mat3` and `mat4` inverse; cofactor (adjugate) matrix; outer product; cross-product (skew) matrix. |
| `testing/*.j2` helpers | Each area its own new file | Changes to existing helpers go through the coordinator. |

### Area 1: noise

Enablers, all must:

- Split coordinate `Split2` (and `Split3`): an integer cell plus a fraction
  in [0, 1). Construction from `f32`, `split_scale2` (doubling, carrying the
  fraction's floor into the cell), `split_translate`, and negation with floor
  semantics. State the cell headroom each octave needs.
- Fade curves in `math::interpolation`: cubic `3t²−2t³` and quintic
  `6t⁵−15t⁴+10t³`, each with first and second derivatives. The second
  derivative is needed for the Hessian.
- `smootherstep(edge0, edge1, x)`. Already on Nibe's phase 1 list.
- A hash of signed cells (`vec2i`, `vec3i`, plus a seed), built on
  `pcg3d_vec3u`, and hash-to-signed-unit `[-1, 1)` next to `hash_to_unit`.
- Gradient selection: a hash to one of 16 directions in 2D, or the 12 cube
  edges in 3D. Kept private to `noise`.

Close relatives:

- Must: 3D gradient noise with gradient; 2D and 3D value noise with
  derivatives; 2D cellular F1/F2; turbulence (sum of `abs`); returning the
  cell's feature id from cellular noise.
- Optional: 4D simplex (webgl-noise); periodic (tileable) gradient noise;
  domain warp built on fBm with offset parameters.

### Area 2: planar geometry

Enablers, all must, in `math::integer::wide`:

- Signed 64-bit numbers as `vec2u` (two's complement, low word first):
  `add_i64`, `sub_i64`, `neg_i64`, `cmp_i64`, `sign_i64`.
- `mul_wide_i64` and unsigned 64×64→128 multiply; sign extension.
- 128-bit numbers as `vec4u`: add, subtract, negate, sign.

Bit budget, where coordinates span fewer than 2^b grid steps on each axis:
`orient2d` fits signed 64 bits for b ≤ 31. `incircle` needs at most 4b + 5
bits, which is 125 bits at b = 30, so four words always suffice. The grid
contract must be stated: a power-of-two spacing, one global phase, and chunk
origins on whole grid steps.

Close relatives:

- Must: `orient3d` on grid coordinates (sign of a 3×3 determinant, which fits
  in 128 bits); triangle circumcentre and circumradius (MopMesh refinement
  inserts circumcentres); signed area of a triangle and of a polygon;
  barycentric interpolation of attributes; height and gradient of a plane
  over a triangle (terrain queries); closest points between two segments in
  3D.
- Optional: `insphere` on grid coordinates (needs 192 bits; defer if it
  grows the wide-integer work); line–line intersection; signed distance from
  a point to a line.

### Area 3: 3D queries (later wave)

Enablers:

- Must: a plane type (from a point and normal, or from three points),
  normalization and signed distance; extracting frustum planes from a
  view-projection matrix (Gribb–Hartmann).
- Must: a fixed-capacity traversal stack in function memory, value-level, in
  `collections::stack`.

Relatives: ray–plane. Nibe already has the ray–AABB interval
(`geom::box`), and ray–sphere and sphere–AABB overlap (`geom::circle`).

### Area 4: transforms and curves

Enablers (must): the `math::vector`, `math::consts` and `linalg` additions
in the owner table above. WGSL has `determinant` and `transpose` built in,
but no inverse.

Close relatives:

- Must: quaternion conjugate, inverse, normalize, nlerp, slerp; from two
  vectors; from a rotation matrix; to axis–angle. Affine compose and inverse.
  A look-at basis built from forward and up vectors.
- Must, curves: a cubic version of every quadratic Bézier function; second
  derivative; de Casteljau split; Hermite and Catmull–Rom (already on
  Nibe's roadmap); arc length by fixed Gauss–Legendre quadrature; a
  rotation-minimizing frame step (double reflection, Wang et al. 2008). The
  last is the general form of plant's `frame_at` and what GPU tree and
  deadwood limbs will need.
- Optional: projection helpers: perspective and orthographic matrices,
  linear depth, world units per pixel, motion vector. Three procgena sources:
  plant `widen_for`, plant `prepass_motion_vector`, and impostor
  `view_depth`.

### Area 5: sampling and placement (later wave)

Enablers:

- Must: a value-level binary-search step in the style of `lbvh_search_*`,
  in `collections::search`. It gives lower bound and upper bound over storage
  the caller owns. It enables CDF sampling and replaces the predecessor
  search procgena carries in 5 copies.
- Must: unsigned 64-bit compare, for comparing rank ratios via `mul_wide`.
  Area 2 adds it.

Relatives: uniform disk and spherical-cap sampling, next to the Fibonacci
sphere and triangle sampling; alias-free weighted choice by CDF.

### Area 6: shading (later wave)

Enablers: tangent-frame construction comes from area 4. Luminance and the sRGB
transfer functions go in a new `colour` module (needed for
average-preserving tint).

Relatives: reoriented normal mapping (RNM) next to whiteout; an 8×8 Bayer
matrix and interleaved gradient noise next to Bayer 4×4.

### Expected values in tests

- Each function is checked against literals or an independent closed form,
  never against itself or the function it calls.
- Analytic derivatives are checked against central finite differences of the
  value function, with a documented tolerance.
- Where procgena has a CPU reference, a worker may run it once in a scratch
  program to produce literals. Those literals are only checked where Nibe
  keeps procgena's algorithm.
- Workers run only the tests they write. The coordinator runs the full suite
  after merging.

## Progress, deviations and cleanup

### Progress

- **Areas 1, 2 and 4 are complete on master, optional relatives included.** Area 1 is noise; area 2 is planar geometry, including exact `insphere` and `geom::line`; area 4 is transforms and curves, including `transforms::projection`.
- **Area 5 is mostly done.**
  - Sampling rows are in `rand::sample` and `rand::sequence`: Fibonacci sphere directions, uniform triangle sampling, jittered stratified values and categorical choice, plus disk and sphere sampling.
  - `hash::integer` has the XOR hash combine, the counter stream, and rendezvous scores and slot choice.
  - `geom::circle` and `geom::sphere` have exact integer circle and sphere overlap and coverage, plus `f32` versions. Rank-ratio ordering is `math::integer::order::cmp_ratio_u32` with ties broken by `cmp_lexicographic` from the same module.
  - `collections::search` is the binary-search enabler.
  - Still open: the power-of-two affine permutation and toroidal shift, byte bilinear and normalized byte multiply (`math::fixed`, skipped for now), and lattice jitter and cell ownership.
- **Area 6 has started.** `sampling::triplanar` covers the three triplanar rows, plus direction-only weights. Still open: normal-map decode and blends, Bayer dither, and distance-band LOD.
- **Area 3 has started.** Watertight ray–triangle and closest point on a triangle are in `geom::triangle`; planes and ray–plane are in `geom::plane`; frustum extraction and sphere and box culling with plane masks are in `geom::frustum`. Still open: segment–triangle crossing, the traversal stack in `collections::stack`, and BVH traversal steps.
- **Noise's triplanar blend is unblocked.** Compose it from `sampling::triplanar::triplanar_weights` and `triplanar_uvs`.

### Deviations from this plan

- **Noise:**
  - 3D gradient noise and simplex use the 12 cube-edge gradients chosen by `hash % 12`, not Perlin's 16-entry table.
  - There is no 3D Hessian.
  - Gradient noise matches procgena's terrain noise only for cells with non-negative coordinates.
  - Simplex hashes its corners with `hash_cell` plus a seed. It uses squared kernel radius 0.5, and breaks ties between axes deterministically, which fixes upstream's duplicate corner on those tie sets. It doesn't match webgl-noise or procgena bit for bit.
- **More noise details:**
  - Simplex output scales are numerical estimates, labelled approximate: 99.2 in 2D, 107.6 in 3D and 108.5 in 4D.
  - 4D simplex uses squared radius 0.5, where current upstream uses 0.57.
  - Ridged, turbulence and eroded sums take split coordinates only.
  - Sums are normalised by total amplitude, without procgena's standard-deviation calibration.
- **Sampling (area 5):** chosen to follow published prior art over procgena parity, so the same inputs give different points from procgena.
  - Triangles use Heitz's low-distortion map (as in pbrt-v4), not square-root barycentrics.
  - Sphere directions and the Fibonacci sphere use `+z` as the polar axis, not procgena's `+y`, matching pbrt and `transforms::frame`.
  - Besides procgena's conditional choice (`categorical_conditional`), `categorical` adds the standard single-draw choice by weight.
- **Fractal sums:** `noise::fractal` has per-octave seed and offset helpers that work with any base noise. Complete fBm, ridged, turbulence and eroded functions exist only for 2D gradient noise, procgena's terrain base. Eroded fBm has an exact gradient, computed from the 2D Hessian.
- **Placement (area 5):**
  - Integer circle and sphere overlap and coverage are exact for every `i32` and `u32` input, so there are no coordinate bounds to state. Three-way versions report touching exactly.
  - Rank-ratio comparison calls procgena's `local` a weight. A weight of `0` is an infinite ratio, which comes last.
  - `rendezvous_slot_u32` matches procgena's `choose_slot` but accepts counts above 256 instead of clamping. procgena keeps its 256 limit in its own validation. `rendezvous_score_u32` is the building block for subsets and top-`k` stands.
  - The binary search takes a fixed number of probes for each range length, one more than the minimum when the length isn't a power of two.
- **Triplanar (area 6):**
  - Images are mirrored from the negative end of each axis in a right-handed space, and +y is up. Z-up callers rotate positions and normals first.
  - So every view reads the right way round from its positive end, the x view's UVs are `(-z, -y)` (procgena `(z, -y)`) and the y view's are `(x, z)` (procgena `(x, -z)`). The whiteout normals change sign to match.
  - A zero normal in the height weights, or a cancelled whiteout blend, gives a defined result where procgena gives NaN.
  - `triplanar_weights` requires a unit normal. procgena's noise blend accepts any length, so it needs to normalize first.
- **Polygon signed area:** there is no separate function. The docs say to sum `triangle_signed_area` over a fan of triangles, which is the shoelace sum.
- **`transforms::projection`:** the standard-depth perspective constructors require far/near ≤ 2^16, which rules out settings like near 0.1 m with far 10 km. Reversed-Z, or infinite reversed-Z, is the documented choice for larger ratios.
- **Names:** the 2D vector helpers are `perp_vec2f` and `cross_vec2f`, not `perp_2d`/`cross_2d`. The matrix module is `nibe_gpu::linalg::matrix`.
- **`incircle_grid_i32`:** keeps the full 2^31 − 1 span, backed by a written proof that `|det| ≤ L^4 < 2^124`.
- **Segment and circumcircle:**
  - They use the direct formulas with bounded domains, after a rescaling attempt was dropped.
  - Rescaling broke cases the direct formulas handle, and WGSL may reorder the arithmetic and undo it anyway.
- **Float contracts:** workers follow four review rules.
  - Don't claim exact results or error bounds that assume round-to-nearest.
  - Derive a two-sided domain from each function's highest-degree intermediate.
  - A domain implies every callee's domain, including its fallback thresholds.
  - Handle documented degenerate inputs first.

### Deduplication sweep

Done:

- `geom::barycentric`, `geom::segment`, `geom::line`, `geom::circumcircle` and `geom::triangle` use `math::vector::cross_vec2f` instead of private or written-out 2D cross products.
- `noise` (lattice gradients, ridged noise) and `geom::triangle` (quality) use `math::consts` `frac_1_sqrt_2`, `sqrt_2` and `sqrt_3` instead of written-out literals.

Left as they are, and why:

- **2^-126 cutoffs.** Each module keeps a private constant named for its role, as older modules already do (`min_divisor`, `min_angle_part`). A shared home for `f32` limits is an open decision; `identity.j2`'s place is already on the TODO list.
- **`geom::predicates` estimates.** They still write the 2D cross product out. They state no component bound, and `cross_vec2f` has one.
- **Repeated domain-text macros.** These are between `noise::gradient` and `noise::value`, and between `geom::line` and `geom::segment`. They stay inline, like the fast-math paragraphs, by the user's earlier choice.
- **Two expansions.** Gradient noise's written-out bilinear blend and the cubic Bézier derivative would change rounding or input ranges if replaced by the public functions.
- **`math::complex`'s `sqrt_half`.** Another session reviewed and landed that module.
- **Look-alike older functions.** `spatial::hash::cell_hash` (one unseeded `u32` for bucketing) and `spatial::grid::unbounded_grid_cell` (binning by cell size) do different jobs from `hash::vector::hash_cell_*` and `noise::split::split_from`.

## Later candidates

These are reusable but lower priority.

- **Isosurfaces and `linalg`:** marching cubes and dual contouring
  edge and corner tables (stone `tables.wesl`), case classification and edge
  crossings (stone `generate.wesl:233–280`), a regularized QEF vertex fit
  (stone `dc.wesl:37`), a 3×3 solve (stone `dc.wesl:25`), and quad
  triangulation by shortest diagonal.
- **SDF:** sphere with analytic gradient, polynomial smooth subtraction
  carrying the gradient (stone `field.wesl:52,58`), and a 2D rounded box with
  its normal (plant `trample.wesl:127`).
- **`diff`:** central-difference gradient from six samples (stone
  `generate.wesl:156`).
- **Encodings:** hemi-octahedral mapping and spherical-cap warps (impostor
  `layout.wesl:104–147`), magnitude-ordered vector packing for `atomicMax`
  (plant `common.wesl:519`), and quantized pair packing (`common.wesl:360`).
- **Sorted-offset predecessor search** (core `instanced_attach.wesl:200`,
  clump `batch.wesl:499–544`, 5 copies): moved into area 5 as
  `collections::search`.
- **Smoothstep with a hard-step fallback** when `hi <= lo` (clump
  `math.wesl:49`).
- **Filters:** 7-tap binomial with boundary renormalization (stone
  `place.wesl:394`).
- **Colour:** average-preserving tint (deadwood, mushroom) and luminance
  banding (plant `look.wesl:207`).
- **From the area 5 and 6 prior-art reviews:**
  - weighted rendezvous scores;
  - a 32-bit jump consistent hash for large consecutive slot sets (procgena D2 has an integer-only variant, exact for `N ≤ 2^15`);
  - a Philox counter-based generator;
  - a whole-workgroup sorted search, as a collective;
  - an Eytzinger key layout, if it measures well on GPUs;
  - unmirrored triplanar UVs;
  - triplanar normal blending by RNM and by surface gradient;
  - biplanar mapping.

## Deferred

These are multi-kernel pipelines. They need adoption D first.

- Mesh welding and edge incidence (clump `weld.wesl`).
- Vertex-to-triangle adjacency in CSR form (3 copies: clump `simplify.wesl`,
  `refine.wesl`, `close.wesl`).
- Adaptive refinement and subdivision (clump `refine.wesl`).
- Edge-collapse simplification and a deterministic maximal independent set
  (clump `simplify.wesl`, `collapse.wesl`).
- Boundary closing, fan splitting and extrusion (clump `close.wesl`).
- Area-weighted vertex normals (3 copies).
- BVH refit (clump `bvh.wesl:434`).
- Hierarchical scan and radix sort across blocks (clump and stone `scan.wesl`,
  clump `sort.wesl`).
- Minimum-distance rejection sampling (clump `scatter.wesl:230`) and the
  iterative spacing rounds (spike `place.wgsl:185,226`). Their value-level
  predicates are in area 5.

## Staying in procgena

Wind and flutter kernels with tuned constants, grass strip layout, impostor
atlas and billboard placement, trample stamps, stone's displacement recipe,
and everything bound to Bevy views or procgena records.
