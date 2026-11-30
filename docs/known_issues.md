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
| `reduce_sum`, `reduce_product` (`f32`) | `math::reduction::workgroup` | Not affected beyond the contract: the order of a tree reduction is already unspecified. |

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

**Impact.** One failure has been observed:
`lcm_u32(4294967291u, 4294967279u)` returns `34` and should return `85`. Inside
`lcm`, the division `4294967291u / 1u` evaluates to `4294967294`. The four
unsigned `lcm` tests for this case fail on the affected adapter, and are kept
because the expected value is correct.

The failure appeared with a dividend close to 2^32 that the compiler can see
as a constant, together with a divisor computed at run time. Other divisions
with the same dividend were correct, so the conditions are not fully known.

| Function | Module | Status |
| --- | --- | --- |
| `lcm` (unsigned variants; signed variants call them) | `math::integer::numeric` | Wrong result observed for the inputs above. |
| `gcd` | `math::integer::numeric` | Uses `u32` remainder. No failure observed. |
| `div_ceil`, `div_floor` (unsigned variants) | `math::integer::division` | Use `u32` division and remainder. No failure observed. |
| `align_down`, `align_up` | `bits::mask` | Use `u32` remainder. No failure observed. The `_pow2` variants use masks and are not affected. |
| `unflatten_2d`, `unflatten_3d` | `memory::index` | Use `u32` division. No failure observed. |
| `unflatten_4d`, `wrap_index_2d`, `wrap_index_3d` | `memory::stride` | Use `u32` division or remainder. No failure observed. |

**What callers can do.** Update to macOS 26.6 or later. On earlier versions,
treat `u32` division and remainder with operands near 2^32 as unreliable on
Apple Silicon, in Fisher functions and in your own shader code alike.
