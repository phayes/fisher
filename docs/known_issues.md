# Known issues

This page lists platform behavior that can make a Nibe function miss its
documented contract even though the shader source is correct. Each affected
function also carries a note in its own documentation in the
[library reference](lib/README.md).

An issue is listed here when the cause lies outside Nibe: in a shader
compiler, a driver, or a host library. Limits that are part of a function's
contract, such as an unsupported input range, are documented with the function
instead.

| Issue | Platforms | Affects |
| --- | --- | --- |
| [Fast math on Metal](#fast-math-on-metal) | Metal through wgpu | Accuracy of floating-point functions |
| [Unsigned division and remainder on Apple Silicon](#unsigned-division-and-remainder-on-apple-silicon) | Metal on Apple Silicon; observed on macOS 26.5.2 and 26.7.3 | `u32` division and remainder in your own shaders; Nibe's functions work around it |
| [Hexadecimal float literals in WESL](#hexadecimal-float-literals-in-wesl) | Every backend, when shaders are parsed by `wesl` 0.6.0 | Hexadecimal float literals in your own shaders; Nibe uses none |
| [Two-word workgroup exchanges on Apple Silicon](#two-word-workgroup-exchanges-on-apple-silicon) | Metal on Apple Silicon; observed on macOS 26.7.3 | `vec2` values passed between lanes through workgroup memory in your own shaders, in workgroups of 17 to 31 invocations |
| [`select` on an override `let` in Naga](#select-on-an-override-let-in-naga) | Every backend, when Naga specializes overrides; found in Naga 30.0.2 | Pipeline creation for your own shaders that use the pattern; Nibe's library doesn't |

## Fast math on Metal

**Platforms:** Metal, when shaders are compiled through wgpu. Checked against
wgpu 30.0.2, the version pinned in `Cargo.lock`.

**Status:** open. There is no setting in Nibe that avoids it.

Metal compiles shaders with fast math enabled unless the host turns it off, and
wgpu leaves it enabled. Under fast math the compiler may rewrite floating-point
arithmetic in ways that change the rounded result. It may:

- reorder additions and multiplications, and combine arithmetic inside a
  function with arithmetic in its caller;
- replace a division with multiplication by a reciprocal;
- assume that no value is a NaN or an infinity;
- treat positive and negative zero as the same value.

A `let` declaration or a function call does not stop these rewrites. WGSL itself
permits an implementation to reassociate operations and to fuse a multiply with
an add, so the first item is not specific to Metal; Metal is where it has been
observed.

**Impact.** Functions that get their accuracy from the order of operations can
lose it. A function may still return a good result on its own, while an
expression that uses the result is rewritten together with the function's last
step.

One case has been observed on an Apple M1 Max. With a direct `exp(x) - 1.0`
standing in for `expm1`, the comparison
`approx_eq_rel_f32(exp(x) - 1.0, expected, tol)` reported a match for
`x = 2^-30` although the left side evaluates to zero on its own: the compiler
merged the subtraction with the comparison's arithmetic. The other entries in
the table come from reading each function's arithmetic, not from an observed
failure. Every listed function passes its tests on that adapter as written.

| Function | Module | What can go wrong |
| --- | --- | --- |
| `hypot` | `math::float::stable` | The scaling that prevents overflow and underflow can be reordered away. The documented error bound is not guaranteed; results for very large or very small inputs can overflow or lose accuracy as the direct formula does. |
| `log1p`, `expm1` | `math::float::stable` | The small-input path can be recombined with later arithmetic. The documented error bound is not guaranteed for results that feed further arithmetic. |
| `sigmoid`, `sigmoid_derivative` | `math::float::stable` | The division can become a reciprocal multiply, and the result can be recombined with later arithmetic. The documented error bounds are not guaranteed. The capped `exp` argument, which prevents overflow, is not affected. This risk is inferred from the arithmetic; no failure has been observed. |
| `floor_to_multiple`, `ceil_to_multiple`, `round_to_multiple` | `math::float::rounding` | A reciprocal in place of the division can put the step count further off than the correction covers, and a recombined distance can miss an exact tie. A result can be one multiple away from the documented one near a multiple or a halfway point. |
| `approx_eq`, `approx_eq_abs`, `approx_eq_rel`, `approx_eq_each` | `math::float::comparison` | When an argument is an expression, the compiler can merge it with the subtraction inside the comparison. The comparison can report a match for values that differ when each is rounded on its own. This is the observed case. |
| `recip_or`, `recip_or_zero`, `div_or`, `div_or_zero` | `math::float::reciprocal` | The 2.5 ULP division accuracy is not guaranteed if the division becomes a reciprocal multiply. The choice between dividing and using the fallback is not affected. |
| `inverse_lerp`, `remap`, `smootherstep` | `math::interpolation` | The quotient can be evaluated through a reciprocal, and the result can be recombined with later arithmetic. Expect a few ULP of extra error. |
| `length_squared`, `distance_squared`, `normalize_or`, `normalize_or_zero`, `angle_between`, `project`, `reject`, `cross` | `math::vector` | Sums of products can be fused or reordered, and the division in `project` and `reject` can become a reciprocal multiply. Expect differences in the last bits. The fallback threshold in `normalize_or` and the zero-length threshold in `project` and `reject` are not affected. |
| `complex_mul`, `complex_div`, `complex_scale`, `complex_dot` (all variants), `complex_recip`, `complex_arg`, `complex_exp`, `complex_log`, `complex_sqrt`, `complex_pow` | `math::complex` | Products and sums can be fused or reordered, and divisions can become reciprocal multiplies. Expect differences in the last bits. The documented error bounds of `complex_arg`, `complex_log`, `complex_sqrt` and `complex_pow` are not guaranteed: their accuracy near the unit circle and for very large or small inputs depends on the order of operations. `complex_abs` inherits the `hypot` entry above. This risk is inferred from the arithmetic; no failure has been observed. |
| `cofactor`, `adjugate`, `inverse` (3×3 and 4×4; `inverse` also 2×2) | `linalg::matrix` | Products and sums can be fused or reordered, and the division by the determinant is already a reciprocal multiply. Expect differences in the last bits of the result. This risk is inferred from the arithmetic; no failure has been observed. |
| `delaunay_flip_needed` | `geom::delaunay` | The dot and cross products and the final comparison can be fused or reordered. This can change the result only within the documented rounding margin around π + δ and 2π. This risk is inferred from the arithmetic; no failure has been observed. |
| `triangle_centroid`, `triangle_area_vector`, `triangle_normal`, `triangle_area`, `triangle_signed_area`, `triangle_quality`, `triangle_corner_angle`, `triangle_corner_cotangent` | `geom::triangle` | `triangle_centroid`'s three divisions can be combined into one division of the sum, which can overflow to infinity for corners whose sum exceeds the `f32` range; its tests pass on an Apple M1 Max. The cross product and sum of squares can be fused or reordered, changing the last bits of inexact results. For nearly collinear corners, this can also decide whether `triangle_normal` returns zero or a unit normal, and whether `triangle_corner_cotangent` returns 0 or a very large value: with `corner` at the origin and `p` = `q` = (1 + 2^-23, 1 + 2^-23, 0), fusing one cross-product term can leave a residual of 2^-46 instead of 0. These risks are inferred from the arithmetic; no failure has been observed. |
| `is_nan_bits`, `is_inf_bits`, `is_finite_bits` (`f32` and float vector variants) | `bits::float::classify` | The compiler may assume a float is never a NaN or an infinity before the function sees it. The `u32` variants classify stored bits and are not affected. |
| `copysign` | `math::float::sign` | A sign taken from a zero may be either sign. The contract already leaves the sign of zero unspecified. |
| `normal_pair`, `pcg32_next_normal_pair_vec2f` | `rand::distribution`, `rand::pcg` | The logarithm, square root and angle products can be fused or reordered. Expect differences in the last bits; the documented error bound is not guaranteed. The result stays finite, because the logarithm's argument is never zero. |
| `radical_inverse_base3`, `radical_inverse_base5`, `radical_inverse_base7`, `halton` | `rand::sequence` | The final division can become a reciprocal multiply. Expect a few ULP of extra error; the documented error bound is not guaranteed. Results stay below `1.0`. The base 2 component of `halton` is exact and not affected. |
| `reduce_sum`, `reduce_product` (`f32`) | `math::reduction::workgroup` | Not affected beyond the contract: the order of a tree reduction is already unspecified. |
| `dequantize_unorm`, `dequantize_snorm`, `unpack_unorm`, `unpack_snorm` | `encoding::quantize` | Fast math may replace division with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not guaranteed. Exact results at zero and at the clamped endpoints are unaffected. Quantization uses integer arithmetic for exact rounding and is unaffected. This risk is inferred from the arithmetic, not an observed failure. |
| `octahedral_encode`, `octahedral_decode`, `octahedral_pack`, `octahedral_unpack` | `encoding::octahedral` | Fast math may reorder calculations or multiply by a reciprocal instead of dividing. Results can differ in their last bits from calculations in source order. When two stored codes recover nearly equally accurate directions, this can change which code `octahedral_pack` chooses. The documented error bounds were observed on an Apple M1 Max through Metal with fast math enabled; they are not guarantees for every input or device. The documented exact-zero behavior and the [-1, 1] range of encoded coordinates still hold. These risks are inferred from the arithmetic; no failure has been observed. |
| `online_stats_push`, `online_stats_merge`, `online_stats_population_variance`, `online_stats_sample_variance`, `online_covariance_push`, `online_covariance_merge`, `online_covariance_population`, `online_covariance_sample` | `stats::online` | Updates can be reordered or fused, and divisions can become reciprocal multiplies. Expect differences in the last bits. The module promises no error bound. The exact results for empty and single-sample accumulators, and for merges with an empty side, are not affected. |
| Point, derivative, tangent, split and length functions; `cubic_hermite_point`, `cubic_hermite_derivative`, `catmull_rom_point`, `catmull_rom_derivative`; `quadratic_bezier_arc_length`, `cubic_bezier_arc_length` | `curve::bezier`, `curve::hermite`, `curve::arc_length` | Products and sums can be fused or reordered. Expect differences in the last bits. The end points returned at `t` = 0 and 1 are not affected, since the other terms are products with zero. This risk is inferred from the arithmetic; no failure has been observed. |
| `rotation_minimizing_step` | `curve::frame` | The reflections can be fused or reordered, changing the last bits of the result. Near either fallback threshold, this can decide whether the fallback is used. The result stays unit length and perpendicular to `t1` within a few ULP. This risk is inferred from the arithmetic; no failure has been observed. |
| `orthonormal_basis`, `frame_from_tangent`, `tangent_frame`, `look_at_basis` | `trans::frame` | The cross products and normalization can be fused or reordered, changing the last bits of the result. Near the documented fallback angle, this can decide whether the fallback frame is used. The columns stay unit length and perpendicular to within a few ULP. This risk is inferred from the arithmetic; no failure has been observed. |
| `quat_mul`, `quat_inverse`, `quat_rotate`, `quat_to_mat3`, `quat_from_mat3`, `quat_slerp`, `quat_from_to` | `trans::quaternion` | Products and sums can be fused or reordered, and divisions can become reciprocal multiplies. Expect differences in the last bits. The fallback choices in `quat_slerp` and `quat_from_to`, and the branch in `quat_from_mat3`, can change only for inputs within rounding of their thresholds. This risk is inferred from the arithmetic; no failure has been observed. |
| `similarity_point`, `similarity_vector`, `similarity_compose`, `similarity_inverse`, `affine_rows_point`, `affine_rows_vector`, `affine_rows_compose`, `rigid_inverse`, `affine_inverse`, `transform_normal` | `trans::affine` | Products and sums can be fused or reordered, and divisions can become reciprocal multiplies. Expect differences in the last bits. For a nearly singular matrix, `transform_normal` can also see the determinant's sign flip, reversing the normal. This risk is inferred from the arithmetic; no failure has been observed. |
| `perspective_matrix`, `perspective_matrix_reversed`, `perspective_matrix_infinite_reversed`, `orthographic_matrix`, `orthographic_matrix_reversed`, `linear_depth`, `world_units_per_pixel`, `clip_to_uv`, `motion_vector` | `trans::projection` | Divisions can become reciprocal multiplies, and products and sums can be fused or reordered. Expect differences in the last bits; the larger error from `sin` and `cos` in the perspective scales is unaffected. This risk is inferred from the arithmetic; no failure has been observed. |
| `rotate_2d`, `rotate_axis_angle`, `rotation_matrix_axis_angle`, `rotation_matrix_from_to` | `trans::rotation` | Products and sums can be fused or reordered. Expect differences in the last bits; the larger error from `sin` and `cos` is unaffected. This risk is inferred from the arithmetic; no failure has been observed. |
| `aabb_distance_squared`, `aabb_ray_interval` | `geom::aabb` | The sum of squares can be fused or reordered, and the ray's divisions can become reciprocal multiplies. Expect differences in the last bits. Hit and miss results away from grazing contact, the fixed miss result, and the parallel-axis handling are not affected. This risk is inferred from the arithmetic; no failure has been observed. |
| `gradient_noise`, `gradient_noise_grad`, `gradient_noise_hessian`, `gradient_noise_split`, `gradient_noise_split_grad`, `gradient_noise_split_hessian`, `gradient_noise_periodic`, `gradient_noise_periodic_grad`, `gradient_noise_periodic_split`, `gradient_noise_periodic_split_grad` | `noise::gradient` | The blends of corner ramps and gradients can be fused or reordered. Expect differences in the last bits. The value of zero at lattice points, the range bound and the choice of lattice gradients are not affected. This risk is inferred from the arithmetic; no failure has been observed. |
| `value_noise`, `value_noise_grad`, `value_noise_split`, `value_noise_split_grad` | `noise::value` | The blend of corner values can be fused or reordered. Expect differences in the last bits. The lattice values, and the zero gradient at lattice points, are not affected. This risk is inferred from the arithmetic; no failure has been observed. |
| `barycentric`, `point_in_triangle`, `barycentric_interpolate`, `triangle_height`, `triangle_gradient` | `geom::barycentric` | Cross products, dot products and the weighted sums can be fused or reordered, and divisions can become reciprocal multiplies. Expect differences in the last bits. For points within a few ULP of an edge, this can change the result of `point_in_triangle`, and for nearly degenerate triangles whether the zero-area fallback applies. This risk is inferred from the arithmetic; no failure has been observed. |
| `segment_closest_parameter`, `segment_closest_point`, `segment_distance_squared`, `segment_distance`, `segment_closest_parameters`, `segment_intersection` | `geom::segment` | Dot and cross products can be fused or reordered, and divisions can become reciprocal multiplies. Expect differences in the last bits of parameters and distances. `segment_intersection` can change `hit` for nearly parallel segments and for crossings within a few ULP of an endpoint. `segments_intersect_grid_i32` uses integer arithmetic and is not affected. This risk is inferred from the arithmetic; no failure has been observed. |
| `circumcentre`, `circumradius` | `geom::circumcircle` | Dot and cross products can be fused or reordered, and divisions can become reciprocal multiplies. Expect differences in the last bits. For nearly degenerate triangles, it can decide whether the smallest enclosing circle is used instead. This risk is inferred from the arithmetic; no failure has been observed. |
| `cellular_noise`, `cellular_noise_split` | `noise::cellular` | Feature positions and squared distances can be fused or reordered. Expect differences in the last bits of the distances and offset. Where two features are within rounding of equally near, this can change which one is reported as nearest, and so the offset, cell and id. This risk is inferred from the arithmetic; no failure has been observed. |
| `simplex_noise`, `simplex_noise_grad` | `noise::simplex` | The corner sums can be fused or reordered, and so can the skew and unskew. Expect differences in the last bits. Near a simplex face or cell boundary this can change which simplex a sample falls in; the noise is continuous there, so the result still changes only in its last bits. This risk is inferred from the arithmetic; no failure has been observed. |
| `line_intersection`, `line_signed_distance`, `line_distance` | `geom::line` | Cross and dot products can be fused or reordered, and divisions can become reciprocal multiplies. Expect differences in the last bits of parameters and distances. For nearly parallel lines this can decide whether they count as parallel or coincident, and for points very close to a line it can change the sign of `line_signed_distance`. This risk is inferred from the arithmetic; no failure has been observed. |
| `fbm_gradient`, `fbm_gradient_grad`, `fbm_gradient_split`, `fbm_gradient_split_grad`, `ridged_gradient_split`, `ridged_gradient_split_grad`, `turbulence_gradient_split`, `turbulence_gradient_split_grad`, `eroded_gradient_split`, `eroded_gradient_split_grad`, `warp_gradient_split`, `warp_gradient_split_grad` | `noise::fractal` | The octave sums, and the `f32` versions' octave positions, can be fused or reordered. Expect differences in the last bits. Where an octave's noise is within rounding of zero, this can decide whether the ridged and turbulence gradients include that octave's slope. The octave seeds and offsets, and the split versions' exact doubling, are not affected. This risk is inferred from the arithmetic; no failure has been observed. |
| `grid_cell_2d`, `grid_cell_3d`, `unbounded_grid_cell_2d`, `unbounded_grid_cell_3d`, `grid_cell_range_2d`, `grid_cell_range_3d`, `unbounded_grid_cell_range_2d`, `unbounded_grid_cell_range_3d`, `morton_code_2d`, `morton_code_3d` | `spatial::grid`, `spatial::morton` | The division can become a reciprocal multiply and be reordered, so the documented bound of at most one cell of rounding error near a cell boundary is not guaranteed, and a cell range may miss a cell next to its edges. The 3x3 and 3x3x3 block search condition in `spatial::neighbourhood` is not guaranteed either. For the bounded grid, points at or beyond `low` and `high`, and flat axes, still get their documented cells. This risk is inferred from the arithmetic; no failure has been observed. |
| `inclusive_scan_sum`, `exclusive_scan_sum` (`f32`) | `compute::workgroup::scan` | Fast math can reorder additions or combine them with the caller's arithmetic, changing rounding and the returned sum. The contract provides no fixed error bound or guarantee of matching other backends. This risk is inferred from the arithmetic; no scan failure was observed. |

Functions that use only integer operations on bit patterns, and
`hash_to_unit`, whose single multiplication by a power of two is exact, are not
affected.

**What callers can do.** Treat the accuracy bounds of the listed functions as
not guaranteed on Metal through wgpu. A native host that creates its own Metal
shader libraries can turn fast math off in its compile options. Where exact
handling of every bit pattern matters, use the `u32` variants of the bit
functions.

## Unsigned division and remainder on Apple Silicon

**Platforms:** Metal on Apple Silicon. Observed on an Apple M1 Max running
macOS 26.5.2 and macOS 26.7.3 (build 25G342). No macOS version is known to fix
it. Other Apple GPUs have not been tested.

**Status:** open in Apple's compiler. Nibe works around it in its own
functions; `u32` division in your own shader code is still affected.

Apple's Metal shader compiler can produce a wrong result for `u32` division
(`/`) and remainder (`%`).

The defect is in Apple's compiler, not in wgpu or Naga:

- Compiling the MSL that wgpu generates directly through Metal, without wgpu,
  gives the same wrong results.
- Hand-written MSL with a plain `/` fails the same way.
- Turning fast math off does not change the result.

**Relation to Dawn's workaround.** Dawn, the WebGPU implementation in Chromium,
has a `metal_fix_u32_div_mod` toggle for a `u32` division defect on Apple
Silicon (Chromium issue 517225032). It adds a zero, read while the shader runs,
to every `u32` dividend. Dawn's source states that Apple fixed that defect in
macOS 26.6 and turns the toggle off from macOS 26.6.1. That claim does not cover
this case:

- Dawn's regression test divides a value computed at run time by the constant
  `3u`. That pattern gives correct results on macOS 26.7.3.
- The constant-dividend case below still fails on macOS 26.7.3.
- Adding a run-time zero to the dividend, as Dawn's toggle does, gives correct
  results.

Naga 30.0.2, which wgpu uses, has no equivalent of this toggle.

**Trigger, as observed.** A `u32` `/` or `%` can return a wrong value when the
dividend is a constant the compiler can see, `4294967168` or more, and the
divisor is known only at run time.

- Scalars and all vector sizes are affected, for both `/` and `%`.
- The wrong values depend on the surrounding code. In a shader with a single
  division, `4294967295` gave correct results and only divisors up to `255`
  failed. In a shader with several divisions, `4294967295` failed too, and so
  did divisors up to at least `42350`.
- No failure has been observed with a divisor of `65537` or more, or with a
  constant dividend below `4294967168`.
- A dividend computed at run time gave correct results for every constant in
  the range and every divisor tested. `i32` division is correct.

The smallest failing shader is `result = 4294967291u / d;` with `d` equal to `1`
at run time, which returns `4294967294`.

A constant reaches a function when the caller passes a literal or a `const`
and the compiler inlines the call.

**How Nibe works around it.** Nibe's unsigned divisions halve the dividend
before dividing, then correct the quotient by at most one. The division then
never sees a dividend of 2^31 or more, where no failure has been observed. The
result is exact for every input, on every platform, at the cost of a few extra
integer operations per division. Tests that divide constants in the affected
range by run-time divisors pass on the affected adapter.

| Function | Module | Status |
| --- | --- | --- |
| `div_ceil`, `div_floor` (unsigned variants) | `math::integer::division` | Worked around. Without it, `div_floor_u32(4294967291u, 1u)` returned `4294967294`. |
| `lcm` (unsigned variants) | `math::integer::numeric` | Worked around. Without it, `lcm_u32(4294967291u, 4294967279u)` returned `34` instead of `85`. |
| `align_down`, `align_up` | `bits::mask` | Worked around. Without it, `align_down_u32(4294967291u, 7u)` returned `4294967292`, expected `4294967285`. The `_pow2` variants use masks and were never affected. |
| `unflatten_2d`, `unflatten_3d`, `unflatten_4d` | `memory::index` | Worked around, for every division. Without it, `unflatten_2d(4294967291u, vec2u(7u, 1u))` returned `(4294967295, 613566756)`, expected `(6, 613566755)`. |
| `complex_root_of_unity` | `math::complex` | Worked around through `div_floor_u32`, for both the remainder of `k` and the octant division, because a caller can pass a constant `k` in the affected range with a run-time `n`. Not observed: with plain `%` and `/`, a constant `k` of `4294967291` and a run-time `n` of 8, 16, 32 or 64 gave correct results on an Apple M1 Max. A test covers that pattern. |
| `dispatch_size_1d` | `compute::dispatch` | Worked around through `div_ceil_u32`. Without it, `dispatch_size_1d(4294967168u, 1u, 7u)` returned `(7, 7, 87652394)`, expected `(7, 7, 87652392)`. |
| `gcd` (unsigned variants) | `math::integer::numeric` | Not worked around. Uses `u32` remainder, but no wrong result has been observed, with a run-time or constant second argument, for scalars and `vec4u`. The signed variants work on magnitudes of at most `2147483648` and are not affected. |
| `lcm` (signed variants) | `math::integer::numeric` | Not affected: they divide magnitudes of at most `2147483648`, outside the range. |
| `wrap_index_2d`, `wrap_index_3d` | `memory::stride` | Not affected, and none observed: the remainder whose result is returned always has a dividend below 2^31. |
| `gradient_noise`, `gradient_noise_grad`, `gradient_noise_split`, `gradient_noise_split_grad` (3D variants); `simplex_noise`, `simplex_noise_grad` (3D variants) | `noise::gradient`, `noise::simplex` | Not affected: the one remainder, `hash % 12u`, has a constant divisor. The 4D simplex variants use a mask instead. |
| `pcg32_next_bounded_u32` | `rand::pcg` | Not affected, and none observed with a run-time or constant `bound`. Its one remainder is `(0 - bound) % bound`: the dividend is a constant only when `bound` is, and then the divisor is a constant too. |
| `radical_inverse_base3`, `radical_inverse_base5`, `radical_inverse_base7`, `halton` | `rand::sequence` | Not affected: every division and remainder has a constant divisor. A constant index in the range gave the expected results with fast math off. |

**What callers can do.** Nibe's functions need nothing from callers. In
your own shader code on Apple Silicon, avoid using a constant of `4294967168`
or more as the dividend of a `u32` `/` or `%`. If the value must be a constant,
use one of these:

- Call `div_floor_u32` or `div_ceil_u32` from `math::integer::division`
  instead of `/`, and compute a remainder as `value - div_floor_u32(value, d) * d`.
- Add a zero that the shader reads while it runs, such as a zero from a
  uniform buffer: `(4294967291u + zero) / d`.

Both gave correct results for scalars and vectors in testing. No macOS update
is known to fix the defect.

These conditions come from probes on one adapter, not from a diagnosis of the
compiler, so treat them as observed, not exhaustive. The
[investigation](dev/issues/metal-u32-divmod/README.md) has the reproductions
and the probe results.

## Hexadecimal float literals in WESL

**Platforms:** every backend, when shaders are parsed by the `wesl` crate.
Found in `wesl` 0.6.0, whose parser is `wgsl-parse` 0.6.0, the versions pinned
in `Cargo.lock`. No fixed version is known.

**Status:** open in `wgsl-parse`. Nibe's library uses no hexadecimal float
literals, so its functions are not affected.

A hexadecimal float literal such as `0x1p-20f` gives the wrong value. WGSL
defines the number after `p` as a power of 2, but `wgsl-parse` applies it as a
power of 16:

| Literal | Correct value | Value after parsing |
| --- | --- | --- |
| `0x1p4f` | 16 | 65536 (2^16) |
| `0x1p-20f` | 2^-20 | 2^-80 |
| `0x1p-20` | 2^-20 | 2^-80 |

The cause is the hexadecimal float format in `wgsl-parse`'s lexer
(`src/lexer.rs`), which sets the exponent base to 16. It affects `f32`, `f16`,
`f64`, and abstract float literals alike. The values in the table were observed
through Nibe's test runner on an Apple M1 Max; because the literal is wrong
before any backend sees it, other backends are expected to behave the same.

**What callers can do.** In shaders that `wesl` parses, including your own
code that imports Nibe, write float constants in decimal. Every power of two
in the `f32` range has an exact decimal spelling: 2^-20 is
`9.5367431640625e-7`.

The [investigation](dev/issues/wesl-hex-float-literals/README.md) has the
probe and the details of the cause.

## Two-word workgroup exchanges on Apple Silicon

**Platforms:** Metal on Apple Silicon. Observed on an Apple M1 Max running macOS
26.7.3 (build 25G342). Other Apple GPUs and macOS versions have not been tested.

**Status:** open in Apple's compiler. Nibe's functions avoid the pattern; your
own shaders can still hit it.

When lanes pass `vec2<u32>` values to each other through a workgroup array, a lane
can read the right first word and a wrong second word. Any workgroup array of
two-word elements can be affected, including arrays your own shaders declare and
Nibe's two-word scratch banks. The defect is in Apple's compiler, not in wgpu or
Naga: hand-written Metal fails the same way.

**Trigger, as observed.**

- The workgroup has 17 to 31 invocations. Sizes up to 16 and from 32 up were
  correct, and so was every other size tested.
- A lane writes a two-word element at another lane's index, and that lane reads it
  after a barrier. Lanes that only write their own index were not affected.
- Elements of one or four words were not affected.
- WESL's `subgroups` setting makes no difference.

The smallest failing shader exchanges values one slot down in a workgroup of 31:
lane 16 reads `(117, 0)` instead of `(117, 17)`.

**How Nibe works around it.** Nibe exchanges such values one word at a time,
through one-word workgroup arrays.

| Function | Module | Status |
| --- | --- | --- |
| `bucket_rank_16`, `bucket_rank_256`, `bucket_rank_lanes` | `compute::workgroup::sort` | Worked around. With a two-word exchange, `bucket_rank_lanes` gave a wrong rank at 31 invocations. |
| `sort_rank_u32`, `sort_rank_bits_u32` | `compute::workgroup::sort` | Worked around, with the same exchange as `bucket_rank`. |

The [investigation](dev/issues/metal-vec2-threadgroup-exchange/README.md) has the
reproductions and the probe results.

## `select` on an override `let` in Naga

**Platforms:** every backend, when Naga specializes pipeline overrides, as wgpu
does when it creates a pipeline. Found in Naga 30.0.2, the version pinned in
`Cargo.lock`. No fixed version is known.

**Status:** open in Naga, as part of
[gfx-rs/wgpu#7793](https://github.com/gfx-rs/wgpu/issues/7793). Nibe's library
doesn't use the pattern, so its functions are not affected.

Pipeline creation fails for a valid shader that binds an override expression to
a `let` and passes that `let` to a `select` whose condition is a constant:

```wgsl
let evens = (WORKGROUP_SIZE + 1u) / 2u;
let one_bin = 15u == 0u;
let ok = out[2] == select(evens, 0u, one_bin);
```

The shader parses and validates, then fails when the override is specialized:

```text
Expression [N] can't be introduced - it's already in scope
```

Not every placement fails; the failure depends on the order of the
expressions in the function.

**What callers can do.** Write the override expression inside the `select`
instead of binding it to a `let`, or make the condition depend on a runtime
value.

The [investigation](dev/issues/naga-select-override-let/README.md) has the
reduced shader and the cases that fail.
