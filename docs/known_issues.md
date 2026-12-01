# Known issues

This page lists platform behavior that can make a Fisher function miss its
documented contract even though the shader source is correct. Each affected
function also carries a note in its own documentation in the
[library reference](lib/README.md).

An issue is listed here when the cause lies outside Fisher: in a shader
compiler, a driver, or a host library. Limits that are part of a function's
contract, such as an unsupported input range, are documented with the function
instead.

| Issue | Platforms | Affects |
| --- | --- | --- |
| [Fast math on Metal](#fast-math-on-metal) | Metal through wgpu | Accuracy of floating-point functions |
| [Unsigned division and remainder on Apple Silicon](#unsigned-division-and-remainder-on-apple-silicon) | Metal on Apple Silicon before macOS 26.6 | `u32` division and remainder |

## Fast math on Metal

**Platforms:** Metal, when shaders are compiled through wgpu. Checked against
wgpu 30.0.2, the version pinned in `Cargo.lock`.

**Status:** open. There is no setting in Fisher that avoids it.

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
| `floor_to_multiple`, `ceil_to_multiple`, `round_to_multiple` | `math::float::rounding` | A reciprocal in place of the division can put the step count further off than the correction covers, and a recombined distance can miss an exact tie. A result can be one multiple away from the documented one near a multiple or a halfway point. |
| `approx_eq`, `approx_eq_abs`, `approx_eq_rel`, `approx_eq_each` | `math::float::comparison` | When an argument is an expression, the compiler can merge it with the subtraction inside the comparison. The comparison can report a match for values that differ when each is rounded on its own. This is the observed case. |
| `recip_or`, `recip_or_zero`, `div_or`, `div_or_zero` | `math::float::reciprocal` | The 2.5 ULP division accuracy is not guaranteed if the division becomes a reciprocal multiply. The choice between dividing and using the fallback is not affected. |
| `inverse_lerp`, `remap` | `math::interpolation` | The quotient can be evaluated through a reciprocal, and the result can be recombined with later arithmetic. Expect a few ULP of extra error. |
| `length_squared`, `distance_squared`, `normalize_or`, `normalize_or_zero` | `math::vector` | Sums of products can be fused or reordered. Expect differences in the last bits. The fallback threshold in `normalize_or` is not affected. |
| `is_nan_bits`, `is_inf_bits`, `is_finite_bits` (`f32` and float vector variants) | `bits::float::classify` | The compiler may assume a float is never a NaN or an infinity before the function sees it. The `u32` variants classify stored bits and are not affected. |
| `copysign` | `math::float::sign` | A sign taken from a zero may be either sign. The contract already leaves the sign of zero unspecified. |
| `normal_pair`, `pcg32_next_normal_pair_vec2f` | `rand::distribution`, `rand::pcg` | The logarithm, square root and angle products can be fused or reordered. Expect differences in the last bits; the documented error bound is not guaranteed. The result stays finite, because the logarithm's argument is never zero. |
| `radical_inverse_base3`, `radical_inverse_base5`, `radical_inverse_base7`, `halton` | `rand::sequence` | The final division can become a reciprocal multiply. Expect a few ULP of extra error; the documented error bound is not guaranteed. Results stay below `1.0`. The base 2 component of `halton` is exact and not affected. |
| `reduce_sum`, `reduce_product` (`f32`) | `math::reduction::workgroup` | Not affected beyond the contract: the order of a tree reduction is already unspecified. |
| `dequantize_unorm`, `dequantize_snorm`, `unpack_unorm`, `unpack_snorm` | `encoding::quantize` | Fast math may replace division with multiplication by a reciprocal, so the 2.5 ULP accuracy bound is not guaranteed. Exact results at zero and at the clamped endpoints are unaffected. Quantization uses integer arithmetic for exact rounding and is unaffected. This risk is inferred from the arithmetic, not an observed failure. |
| `octahedral_encode`, `octahedral_decode`, `octahedral_pack`, `octahedral_unpack` | `encoding::octahedral` | Fast math may reorder calculations or multiply by a reciprocal instead of dividing. Results can differ in their last bits from calculations in source order. When two stored codes recover nearly equally accurate directions, this can change which code `octahedral_pack` chooses. The documented error bounds were observed on an Apple M1 Max through Metal with fast math enabled; they are not guarantees for every input or device. The documented exact-zero behavior and the [-1, 1] range of encoded coordinates still hold. These risks are inferred from the arithmetic; no failure has been observed. |
| `online_stats_push`, `online_stats_merge`, `online_stats_population_variance`, `online_stats_sample_variance`, `online_covariance_push`, `online_covariance_merge`, `online_covariance_population`, `online_covariance_sample` | `stats::online` | Updates can be reordered or fused, and divisions can become reciprocal multiplies. Expect differences in the last bits. The module promises no error bound. The exact results for empty and single-sample accumulators, and for merges with an empty side, are not affected. |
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

**Platforms:** Metal on Apple Silicon. Seen on an Apple M1 Max running macOS
26.5.2. Reported fixed in macOS 26.6.

**Status:** open on affected macOS versions. Fisher does not work around it.

Apple's Metal shader compiler can produce a wrong result for `u32` division
(`/`) and remainder (`%`). The WGSL that Fisher generates is correct. Dawn
works around the same defect with its `metal_fix_u32_div_mod` toggle
(Chromium issue 517225032); Naga 30.0.2, which wgpu uses, has no equivalent.
The fix in macOS 26.6 is taken from that issue and has not been checked here.

**Trigger, as observed.** A `u32` `/` or `%` returns a wrong value when the dividend is a
constant the compiler can see, from `4294967168` to `4294967294`, and the
divisor is known only at run time. Scalars and vectors behave the same. These
cases were checked and are correct: a dividend computed at run time, a constant
dividend outside that range (including `4294967295`), and `i32` division. The
smallest failing shader is `result = 4294967291u / d;` with `d` equal to `1` at
run time, which returns `4294967294`.

A constant reaches these functions when the caller passes a literal or a
`const` and the compiler inlines the call.

**Impact.** The unsigned `lcm` tests for one case fail on the affected adapter:
`lcm_u32(4294967291u, 4294967279u)` returns `34` and should return `85`. The
tests are kept because the expected value is correct. Probes with a constant in
the affected range and a run-time divisor gave these results:

| Function | Module | Status |
| --- | --- | --- |
| `lcm` (unsigned variants) | `math::integer::numeric` | Wrong result observed: `lcm_u32(4294967291u, 3u)` returned `4294967290`, expected `4294967281`. |
| `lcm` (signed variants) | `math::integer::numeric` | Not affected: they divide magnitudes of at most `2147483648`, outside the range. |
| `gcd` (unsigned variants) | `math::integer::numeric` | Uses `u32` remainder. No wrong result observed. The signed variants work on magnitudes of at most `2147483648` and are not affected. |
| `div_ceil`, `div_floor` (unsigned variants) | `math::integer::division` | Wrong result observed: `div_floor_u32(4294967291u, 1u)` returned `4294967294`; `div_ceil_u32` returned `4294967295`. |
| `align_down`, `align_up` | `bits::mask` | Wrong result observed: `align_down_u32(4294967291u, 7u)` returned `4294967292`, expected `4294967285`. The `_pow2` variants use masks and are not affected. |
| `unflatten_2d`, `unflatten_3d` | `memory::index` | Wrong result observed: `unflatten_2d(4294967291u, vec2u(7u, 1u))` returned `(4294967295, 613566756)`, expected `(6, 613566755)`. |
| `unflatten_4d` | `memory::index` | Uses the same division as `unflatten_3d`. Not probed. |
| `dispatch_size_1d` | `compute::dispatch` | Uses `div_ceil_u32` on `item_count` and on the workgroup count derived from it. Not probed. |
| `wrap_index_2d`, `wrap_index_3d` | `memory::stride` | Not affected: the remainder whose result is returned always has a dividend below 2^31. |
| `pcg32_next_bounded_u32` | `rand::pcg` | Not affected, by reading its arithmetic; not probed. Its one remainder is `(0 - bound) % bound`: the dividend is a constant only when `bound` is, and then the divisor is a constant too. |
| `radical_inverse_base3`, `radical_inverse_base5`, `radical_inverse_base7`, `halton` | `rand::sequence` | Not affected, by reading their arithmetic; not probed. Every division and remainder has a constant divisor. |

**What callers can do.** Update to macOS 26.6 or later. On earlier versions,
avoid passing a constant from `4294967168` to `4294967294` as the dividend of a
`u32` division or remainder on Apple Silicon, in Fisher functions and in your
own shader code alike. Values computed while the shader runs were not affected
in testing. These conditions come from probes on one adapter, not from a
diagnosis of the compiler, so treat them as observed, not exhaustive.
