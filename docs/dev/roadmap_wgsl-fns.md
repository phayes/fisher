# Porting plan: wgsl-fns

This page sorts every function in [koole/wgsl-fns](https://github.com/koole/wgsl-fns)
into one of four groups:

- already in Taadle;
- port directly;
- port from a reference implementation instead, because the upstream code is
  wrong, unsuitable or of unclear provenance;
- skip.

It supports item 4 of the [roadmap](roadmap.md), which asks for a review of the
wgsl-fns catalogue. Each function is listed under the roadmap domain it belongs
to, so a domain's wave can take its rows as a starting point.

- **Commit surveyed:** `e1068da8c1ad213842c6332440fe1308def091cc` (2025-07-25).
- **Catalogue size:** 110 functions.

| Group | Count |
| --- | --- |
| Already in Taadle | 4 |
| Port directly | 29 |
| Port from a reference instead | 39 |
| Skip | 38 |

Every port still follows the [contributor guide](../contributing/index.md):
generic types where they make sense, a documented contract covering valid
inputs and edge cases, and GPU tests. "Port directly" means the upstream
algorithm is correct and can be the starting point. It doesn't mean copying the
code unchanged.

## Licensing

Read this before porting anything.

- **The repository has no LICENSE file.** GitHub detects no licence, and
  `LICENSE` returns 404. MIT is declared only in `package.json` and in the
  README, neither of which names a copyright holder or includes the MIT text.
  Taadle's existing `pcg3d_vec3u` and `pcg4d_vec4u` attribution ("ported from
  `wgsl-fns`, which is licensed MIT") rests on that declaration.
- **Recommendation:** ask upstream to add a LICENSE file before porting more
  code. Until then, attribute direct ports as "koole/wgsl-fns, MIT as declared
  in `package.json`", and prefer the primary sources listed below wherever one
  exists.
- **Notices on individual functions in upstream:**
  - Perlin noise 2D/3D, value noise 3D, `mod289`, `perm4` and `taylorInvSqrt4`:
    "MIT License. © Stefan Gustavson, Munrocket".
  - Value noise 1D/2D: "WTFPL License". The code comes from a gist by Patricio
    Gonzalez Vivo that upstream doesn't credit. We rebuild these anyway, so no
    WTFPL code enters Taadle.
  - Simplex noise 2D/3D/4D: no notice, although the code is Ashima Arts and
    Stefan Gustavson's
    [webgl-noise](https://github.com/stegu/webgl-noise) (MIT).
  - `hash22`, `hash31` and `hash3D`: no notice, although the code is Dave
    Hoskins' "Hash without Sine" (MIT). We skip all three.
  - xxHash32: links to the xxHash repository (BSD-2-Clause) and to a Shadertoy
    snippet whose licence is unverified. Port it from the primary sources
    instead.
  - SDF primitives and operators: no notice. Most come from Inigo Quilez's
    distance-function articles; the chamfer operators come from Mercury's
    `hg_sdf`.
- **Reference sources to check before porting from them:**

  | Source | Used for | Licence |
  | --- | --- | --- |
  | [stegu/webgl-noise](https://github.com/stegu/webgl-noise) | Perlin and simplex noise | MIT (confirmed in its `LICENSE`) |
  | [xxHash](https://github.com/Cyan4973/xxHash) and Jarzynski and Olano, JCGT 9(3), 2020 | xxHash32 | BSD-2-Clause for xxHash. For JCGT, follow the precedent of the existing `pcg3d` port |
  | [Inigo Quilez's distance functions](https://iquilezles.org/articles/distfunctions/) | SDF primitives, smooth operators, twist, bend, repetition | Not verified. His Shadertoy versions usually carry MIT headers; confirm per function |
  | Mercury `hg_sdf` | Chamfer operators | Not verified |
  | Robert Penner's easing equations | Elastic and back easing | Not verified; commonly distributed under BSD |
  | IEC 61966-2-1 (sRGB) | sRGB transfer functions | A standard's formula; nothing to attribute |

## Already in Taadle

| Function | Taadle equivalent | Notes |
| --- | --- | --- |
| `pcg` | `hash::integer` `pcg_u32` | Same constants. |
| `pcg2d` | `hash::vector` `pcg2d_vec2u` | Identical. |
| `pcg3d` | `hash::integer` `pcg3d_vec3u` | Identical; ported from wgsl-fns. |
| `pcg4d` | `hash::integer` `pcg4d_vec4u` | Identical; ported from wgsl-fns. |

## Port directly

The upstream algorithm is correct. The notes list the contract decisions and
preconditions to add while porting.

### Phase 4: trans

| Function | Notes |
| --- | --- |
| `rotate2D` | Consider adding a `mat2x2` rotation constructor alongside it. |
| `sdfRotate` | Inverse Euler XYZ rotation about a pivot. The order isn't documented upstream: the code applies the inverse of `Rx·Ry·Rz`. Document the convention, or fold it into quaternion and matrix constructors. |

### Phase 5: signal

| Function | Notes |
| --- | --- |
| `triangleWave` | Low priority. Needs a contract for negative and very large `x`, where `fract` loses precision. |

### Phase 5: curve

| Function | Notes |
| --- | --- |
| `bezierCubic` | Generalize to `f32`/`vec2f`/`vec3f` control points, and return the derivative from a separate function. Decide whether to clamp `t`. |

### Phase 5: colour

| Function | Notes |
| --- | --- |
| `palette` | Inigo Quilez's cosine palette. Use a correctly rounded 2π constant. |

### Phase 6: sdf primitives

| Function | Notes |
| --- | --- |
| `sdfSphere` | Document what negative `r` means. |
| `sdfCircle` | 2D counterpart of `sdfSphere`. |
| `sdfBox` | Upstream has 2D only. Add the 3D exact box from Quilez. |
| `sdfRoundBox` | Upstream grows the box by `radius`, whereas Quilez keeps the outer size. Choose one contract and document it. |
| `sdfBoxFrame` | Matches Quilez. |
| `sdfTorus` | Matches Quilez. |
| `sdfCappedTorus` | Matches Quilez. |
| `sdfCylinder` | Matches Quilez. |
| `sdfRoundedCylinder` | Matches Quilez. Document that `roundness` larger than `radius` or `height / 2` inverts the shape. |
| `sdfPlane` | Add an offset parameter. Require a unit normal instead of calling `normalize`, which gives NaN for a zero normal. |
| `sdfEllipsoid` | Document it as a bound, not an exact distance. Handle the origin, where upstream computes 0/0. |
| `sdfGyroid` | Not a true SDF. Document its Lipschitz bound (about √3) and require `scale ≠ 0`. |

### Phase 6: sdf operators and domain transforms

| Function | Notes |
| --- | --- |
| `sdfSmoothUnion` | Require `k > 0` or branch to `min`; `k = 0` with `a = b` gives 0/0. |
| `sdfSmoothSubtract` | Same precondition as `sdfSmoothUnion`. |
| `sdfSmoothIntersect` | Same precondition as `sdfSmoothUnion`. |
| `sdfInfiniteRepeat` | Require `s ≠ 0`. Add `vec2`/`vec3` variants. |
| `sdfMirror` | Require a unit normal instead of calling `normalize`. |

### Phase 6: animation

| Function | Notes |
| --- | --- |
| `easeIn` | Require `power > 0`; `pow(0, p)` with `p ≤ 0` is undefined in WGSL. |
| `easeOut` | Same precondition as `easeIn`. |
| `easeInOut` | Same precondition as `easeIn`. |
| `backIn` | Make the overshoot (1.70158) a parameter. |
| `backOut` | Same as `backIn`. |

### Phase 6: draw

| Function | Notes |
| --- | --- |
| `sdfToSmoothSolid` | Require a non-zero smoothing width; `smoothstep(e, e, x)` is undefined in WGSL. Add a fragment-stage variant that takes the antialiasing width from `fwidth`. |
| `sdfToSmoothStroke` | Same as `sdfToSmoothSolid`. |

## Port from a reference instead

These functions are worth having, but don't copy the upstream code. Each row
says what's wrong upstream and which source to implement from.

### Phase 1: math

| Function | Problem upstream | Implement from |
| --- | --- | --- |
| `logisticCurve` | `exp(z)` overflows for large `z`, so the derivative becomes NaN. It also silently clamps steepness. | A numerically stable `sigmoid` that branches on the sign of its argument, plus a separate derivative function. |

### Phase 1: hash

These are a small, self-contained item that could be done before Phase 5.

| Function | Problem upstream | Implement from |
| --- | --- | --- |
| `xxhash32` | The code is fine, but its Shadertoy provenance is unverified. | xxHash32's avalanche step from the xxHash source (BSD-2-Clause) or the JCGT 2020 listing. Name it `xxhash32_u32`. |
| `xxhash322d` | Same as `xxhash32`. | Same; becomes `xxhash32_vec2u`. |
| `xxhash323d` | Same as `xxhash32`. | Same; becomes `xxhash32_vec3u`. |
| `xxhash324d` | Same as `xxhash32`. | Same; becomes `xxhash32_vec4u`. |

### Phase 5: noise

Port gradient noise from stegu/webgl-noise. Rebuild value noise and fBm on
Taadle's integer hashes, so noise needs no sine hashes or permutation
polynomials of its own.

| Function | Problem upstream | Implement from |
| --- | --- | --- |
| `perlinNoise2D` | Uses WGSL `%`, which truncates toward zero, where the reference's `mod289` floors. Results diverge from the reference for negative coordinates and lose the 289-cell period across zero. | webgl-noise `classicnoise2D`. Document precision at large coordinates. |
| `perlinNoise3D` | **Gradient sign bug:** `gx0` and `gy0` add `sz0 * (step(0, ·) - 0.5)` where the reference subtracts, so half the lattice uses skewed gradients. Same `%` problem as `perlinNoise2D`. | webgl-noise `classicnoise3D`. |
| `simplexNoise2D` | Same `%` problem as `perlinNoise2D`, and no attribution. | webgl-noise `noise2D`. |
| `simplexNoise3D` | Same as `simplexNoise2D`. | webgl-noise `noise3D`. |
| `simplexNoise4D` | Correct apart from missing attribution, a WGSL name (`snoise`) likely to collide, and a harmless read before write in `snoise_grad4`. | webgl-noise `noise4D`. |
| `valueNoise1D` | Uses a sine hash, interpolates linearly (C0 only), and is WTFPL. | Rebuild on `pcg_u32` and `hash_to_unit` with a selectable fade. |
| `valueNoise2D` | Uses a sine hash; WTFPL. | Rebuild on `pcg2d_vec2u` and `hash_to_unit`. |
| `valueNoise3D` | Uses a mod-289 permutation polynomial instead of a real hash. | Rebuild on `pcg3d_vec3u` and `hash_to_unit`. |
| `fbm2D` | Hard-wired to the defective `noise2D`, with fixed gain and lacunarity. | One fBm per base noise, or a templated fBm, with octaves, lacunarity and gain as parameters. WGSL has no function pointers. |
| `fbm3D` | The JSDoc documents an `octaves` parameter, but the signature takes `seed` and hard-codes 5 octaves. | The same fBm design as `fbm2D`. |
| `warpNoise3D` | Built on the fBm above, with magic channel offsets. | Rebuild on the new fBm, with the offsets as parameters. |

### Phase 5: colour

| Function | Problem upstream | Implement from |
| --- | --- | --- |
| `linearToSrgb` | Uses gamma 2.2, a different transfer function from sRGB. `pow` of a negative input is undefined in WGSL. | IEC 61966-2-1: piecewise, linear below 0.0031308. |
| `srgbToLinear` | Same as `linearToSrgb`. | IEC 61966-2-1: linear below 0.04045. |
| `hslToRgb` | The hue wrap corrects only one period, so hue outside [−1, 2] gives wrong colours. | The branchless form built on `fract`. |

### Phase 6: sdf primitives

| Function | Problem upstream | Implement from |
| --- | --- | --- |
| `sdfCapsule` | **Subtracts `radius` twice**, so the shape is roughly twice as thick as asked and the distance is wrong. | Quilez `sdCapsule` / `sdVerticalCapsule`. |
| `sdfCone` | Neither Quilez's exact cone nor a documented bound; sign convention unclear. | Quilez `sdCone` (exact). |
| `sdfHexagonalPrism` | No reflection step, and the length term is wrong. | Quilez `sdHexPrism`. |
| `sdfTriangularPrism` | Matches no known reference; likely wrong. | Quilez `sdTriPrism`. |
| `sdfOctahedron` | Wrong coordinate permutations, and the result is never negative inside, so it isn't a signed distance. | Quilez `sdOctahedron` (exact). |
| `sdfPyramid` | Doesn't match Quilez; contains dead code. | Quilez `sdPyramid`. |
| `sdfTetrahedron` | No known reference; likely not a correct SDF. | A verified exact construction (to be sourced). |
| `sdfRhombus` | Its `h` term has no geometric meaning. | Quilez `sdRhombus`. |
| `sdfRoundedCone` | Doesn't match Quilez; divides by zero when `radius1 == roundness`. | Quilez `sdRoundCone`. |
| `sdfIcosahedron` | **Returns a sphere** of radius φ·`size`; every intermediate value is unused. | A verified exact construction (to be sourced). |

### Phase 6: sdf operators and domain transforms

| Function | Problem upstream | Implement from |
| --- | --- | --- |
| `sdfChamferUnion` | Uses the factor 0.5 where `hg_sdf` uses √0.5, so the chamfer doesn't preserve distance. | `hg_sdf` `fOpUnionChamfer`. |
| `sdfChamferSubtract` | Same factor problem as `sdfChamferUnion`. | `hg_sdf`. |
| `sdfChamferIntersect` | Same factor problem as `sdfChamferUnion`. | `hg_sdf`. |
| `sdfFiniteRepeat` | An even `count` gives `count + 1` copies. | Quilez's limited repetition. |
| `sdfPolarRepeat` | Takes any axis but only works about Z; divides by zero when `count = 0`. | An axis-local frame. Require `count ≥ 1`. |
| `sdfTwist` | NaN on the axis; doesn't document the Lipschitz factor callers must divide by. | Quilez `opTwist`, with the factor documented. |
| `sdfBend` | Non-standard mapping, unverified. | Quilez `opCheapBend`, with the factor documented. |

### Phase 6: animation

| Function | Problem upstream | Implement from |
| --- | --- | --- |
| `elasticIn` | **Uses `sin(13π·t)` where the standard form uses 13π/2**, so `elasticIn(1)` is about 0, not 1. | Penner's elastic easing. |
| `elasticOut` | Same bug: `elasticOut(0)` is about 1, not 0. | Penner's elastic easing. |
| `springPhysics` | Detects critical damping with an exact `zeta == 1.0` test, so values near 1 lose precision. Silently clamps parameters. | The analytic damped oscillator, with a tolerance band or series form near critical damping, and documented parameter ranges. |

## Skip

| Function | Domain | Reason |
| --- | --- | --- |
| `smoothStep` | math | Duplicates the `smoothstep` builtin, and divides by zero when the edges are equal. |
| `smoothStepVec2` | math | The `smoothstep` builtin already accepts vectors. |
| `exponentialRamp` | math | Application-specific. Silently replaces a base near 1 with e; a negative base gives NaN. |
| `hash1D` | hash | Taadle's `lowbias32_u32` with `hash_to_unit` is better. Upstream can return exactly 1.0, and gives different results for 0.0 and −0.0. |
| `hash22` | hash | `fract`-based hash whose quality collapses for large or integer-valued inputs. **Licensing:** uncredited Hoskins code (MIT). |
| `hash31` | hash | Same as `hash22`. |
| `hash3D` | hash | Same as `hash22`. |
| `rand11Sin` | hash | Sine hash: depends on the platform's `sin` precision and degrades as inputs grow. No licence stated. |
| `rand22Sin` | hash | Same as `rand11Sin`. |
| `sawtoothWave` | signal | A one-line `fract`. |
| `squareWave` | signal | A one-line `fract` and `select`. |
| `pulseWave` | signal | Application-specific shape. |
| `chirpWave` | signal | Mixes units in its phase, and jumps at each period wrap. |
| `elasticWave` | signal | Application-specific one-liner with silent clamping. |
| `noise2D` | noise | All gradients point into one quadrant, so the pattern is biased. Superseded by Perlin and simplex. |
| `noise3D` | noise | Trilinear with no fade (C0 only). Superseded by the value-noise rebuild. |
| `noiseWave` | noise | Duplicates 1D value noise and inherits `hash1D`'s 1.0 result. |
| `mod289` | noise | Internal helper of the noise ports. |
| `perm4` | noise | Internal helper of the noise ports. |
| `taylorInvSqrt4` | noise | Internal helper; inaccurate outside a narrow range. |
| `hueToRgb` | colour | Internal helper of `hslToRgb`. |
| `sdfJulia` | sdf | A fractal demo, too application-specific. Takes a float iteration count; `log(0)` gives −inf. |
| `sdfOpUnion` | sdf | Wraps `min`. Show the idiom in the module docs. |
| `sdfOpIntersect` | sdf | Wraps `max`. |
| `sdfOpSubtract` | sdf | Wraps `max(a, -b)`. Its argument order is the opposite of `sdfSubtraction`'s. |
| `sdfUnion` | sdf | Duplicates `sdfOpUnion`. |
| `sdfIntersection` | sdf | Duplicates `sdfOpIntersect`. |
| `sdfSubtraction` | sdf | Documented as A minus B, but computes B minus A. |
| `sdfTranslate` | sdf | A one-line subtraction. |
| `sdfScale` | sdf | Unsafe as published: callers must also scale the distance, and it doesn't say so. Document the idiom instead. |
| `sdfCylindricalRepeat` | sdf | Combines two other functions and inherits `sdfPolarRepeat`'s Z-only bug. |
| `sdfSphericalRepeat` | sdf | Not distance-preserving. Flips sign for negative θ. |
| `sdfTaper` | sdf | Non-standard. Its offset also moves the geometry; no Lipschitz bound. |
| `sdfDisplace` | sdf | Displaces by white noise, so the field isn't continuous. Rebuild as displacement by smooth noise after noise lands. |
| `sdfDomainRepeat` | sdf | An application-specific combination of two other functions. |
| `stepSequence` | animation | Its "next step" is always 0, and `steps = 1` divides by zero. |
| `sdfToSolid` | draw | Wraps `step`. |
| `sdfToStroke` | draw | A one-line `select`. |

## When to port

- **Near term, any wave:** the xxHash32 family (hash) and the stable `sigmoid`
  (math). Both are small and need nothing else first.
- **With Phase 4 (trans):** `rotate2D` and the Euler rotation, folded into the
  rotation and quaternion design.
- **With Phase 5:** noise depends on the hash module and should be ported as one
  unit (gradient noise, value noise, fBm, domain warp). Also colour and the
  cubic Bézier.
- **With Phase 6:** sdf, then draw (its coverage functions consume SDF
  results), and animation. Rebuild `sdfDisplace` after noise.

No wgsl-fns function targets bits, memory, compute, atomic, linalg, encoding,
rand, stats, diff, geom, collections, spatial, numerics, sampling, filter, light
or debug. These domains, including most of what MOPMesh needs, have to be
written fresh or ported from other sources.
