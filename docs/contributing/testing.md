# Writing Fisher tests

Write shader tests next to the code they exercise, then run them with
`fisher test`. Every test declares its expected return value with
`@expects(...)`, including tests that return a boolean predicate.

Test files may cover a whole module or individual function families. Keep them
in the same topic directory as the library code; functions do not need joint
tests to share a library module. For example, the division module has separate
`div_ceil`, `div_floor`, and `div_euclid` test files.

## Your first test

Create a file ending in `.test.wesl.j2` under `src/shaders/`, such as
`src/shaders/math/integer/div_ceil.test.wesl.j2`:

```wesl
import fisher::math::integer::division::div_ceil_u32;

@expects(4u)
fn test_div_ceil_rounds_up() -> u32 {
    return div_ceil_u32(10u, 3u);
}
```

Import library functions through `fisher::...` and name each test function
with a `test_` prefix. Helpers can live in the same file; give them names
without that prefix. Each test file must contain at least one test.

Reuse test helpers by importing Jinja macros from plain `.j2` files in
`src/shaders/testing/`. These files produce no shader module; each macro adds
one helper function to the test file that calls it. `testing/f32_bits.j2`
provides:

- `f32_from_bits`: builds an `f32` from its bits at runtime. Normal values keep
  their bits. A subnormal may become zero, and a zero may take either sign, so
  [accept each permitted outcome](contracts.md#subnormals-and-the-sign-of-zero)
  for those inputs.
- `bits_within` and `bits_within_{type}`: check result bits against a range.

Import the macros you need, then call each once at module scope:

```jinja
{% from "testing/f32_bits.j2" import define_f32_from_bits, define_bits_within %}
{{ define_f32_from_bits() }}
{{ define_bits_within() }}
```

To add `bits_within_{type}` for each float type, call
`{{ define_bits_within_for(t) }}` inside a `{% for t in types(kind="float") %}` loop.

From the Fisher repository, run:

```sh
fisher test
```

If you are running directly from the source checkout, use:

```sh
cargo run --locked -- test
```

Both commands run all shader tests and require a GPU. They use the current
templates, so you do not need to run `fisher generate` first. Tests are not
written into the generated `shaders/` library.

To choose the adapter, set `WGPU_BACKEND` to limit the backends searched (for
example `vulkan`, `metal`, `dx12`, or `gl`) and `WGPU_POWER_PREF` to `low` or
`high` to prefer an integrated or discrete GPU. CI runs the suite with
`WGPU_BACKEND=vulkan` on Mesa's lavapipe, a software Vulkan driver that runs on
the CPU.

To check that tests compile without executing them, use `fisher check`
(`cargo run --locked -- check` from source). If it reports stale generated
library files, run `fisher generate` first. A successful check does not mean
the tests have passed on a GPU.

## Expecting a value

Use `@expects` to set the expected return value from a test. Return the actual result from the
function so a failure can show both the expected and received values.

```wesl
import fisher::math::integer::division::div_ceil_vec2u;

@expects(vec2u(4u, 3u))
fn test_div_ceil_components() -> vec2u {
    return div_ceil_vec2u(vec2u(10u, 9u), vec2u(3u));
}
```

Supported results are `bool`, `i32`, `u32`, `f32`, vectors of those types,
and `f32` matrices. Arrays, structs, and functions without a return value are
not supported as test results.

The expectation must match the result's type and shape. Every component must
match for the test to pass. For example, use `@expects(vec2u(4u))` to expect
two components equal to four; `@expects(4u)` does not automatically expand
to a vector. Matrix constructors list columns.

`@expects` takes exactly one expression made from literals and scalar,
vector, or matrix constructors. For example:

```wesl
@expects(-3i)
@expects(vec3f(1.0, 2.0, 3.0))
@expects(mat2x2f(vec2f(1.0, 0.0), vec2f(0.0, 1.0)))
```

Named constants, arithmetic such as `@expects(2u + 2u)`, and calls to ordinary
functions are not supported in the attribute. Use a boolean predicate when
the expected result needs a calculation.

Boolean expectations include `@expects(true)`,
`@expects(false)` or `@expects(vec2<bool>(true, false))`.

## Checking multiple values

Return a boolean vector to check several values in one test. Each component
is a separate comparison, and `@expects(vec2<bool>(true))` requires both
comparisons to succeed.

```wesl
import fisher::math::integer::division::div_ceil_u32;

@expects(vec2<bool>(true))
fn test_div_ceil_rounding() -> vec2<bool> {
    let rounded_up = div_ceil_u32(10u, 3u);
    let exact = div_ceil_u32(9u, 3u);
    return vec2(rounded_up == 4u, exact == 3u);
}
```

A boolean vector keeps each check visible in the failure report: component
zero checks rounding up, and component one checks exact division.

## Floating-point comparisons

Choose inputs and tolerances that support the documented accuracy. Explain
the tolerance; do not loosen it just to silence a failure. For reductions,
cover cancellation and mixed magnitudes, allowing for differences in addition
order against an independent reference.

For subnormals and zeros passed through `f32`, accept every
[permitted outcome](contracts.md#subnormals-and-the-sign-of-zero) using literal
expected values. Keep exact expectations for normal bit patterns and integer
variants. A separate probe of whether bits survived cannot supply the expected
result: separate expressions may produce different permitted outcomes.
Use the runtime bit helpers from [your first test](#your-first-test) to avoid
creation errors from non-finite constant expressions.

`@expects` uses exact equality, with no implicit tolerance. Positive and
negative zero compare equal; NaN never matches.

For calculations that need a tolerance, use the
`fisher::math::float::comparison` helpers and expect their boolean result to be true:

```wesl
import fisher::math::float::comparison::approx_eq_abs_f32;

@expects(true)
fn test_float_sum() -> bool {
    return approx_eq_abs_f32(0.1 + 0.2, 0.3, 0.000001);
}
```

Choose the helper and tolerance that suit the calculation:

- `approx_eq_abs(a, b, tol)` accepts differences of at most `tol`.
- `approx_eq_rel(a, b, tol)` accepts differences of at most `tol` times the
  larger magnitude. At zero it accepts only exact equality.
- `approx_eq(a, b, abs_tol, rel_tol)` accepts a difference within either bound,
  so `abs_tol` acts as a floor for results near zero.

These return a single `bool` for scalars, vectors, and matrices: true only when
every component matches. Swapping `a` and `b` never changes the result, so
argument order doesn't matter.

To see which components failed, use `approx_eq_each(a, b, abs_tol, rel_tol)`.
It returns a boolean vector for vectors. For matrices it returns a numeric
mask, `1.0` for a match and `0.0` otherwise, so a failure report names each
mismatched element. Expect an all-ones matrix when using one:

```wesl
import fisher::math::float::comparison::approx_eq_each_mat2x2f;

@expects(mat2x2f(vec2f(1.0), vec2f(1.0)))
fn test_matrix_product() -> mat2x2f {
    let a = mat2x2f(vec2f(1.0, 2.0), vec2f(3.0, 4.0));
    let identity = mat2x2f(vec2f(1.0, 0.0), vec2f(0.0, 1.0));
    return approx_eq_each_mat2x2f(a * identity, a, 0.000001, 0.0);
}
```

## Testing a workgroup

Tests with no arguments run once. To test a cooperative workgroup operation,
give the test one `lane: u32` argument. Fisher calls it on every lane at
workgroup sizes **1, 2, 3, 7, 8, 31, 32, 64, 127, 128, 255, and 256**.
Every lane must pass at every baseline size. `fisher check` compiles these
baseline configurations without a GPU, with subgroups both disabled and enabled.
`fisher test` executes both modes when the adapter supports `SUBGROUP`; otherwise
it reports the subgroup mode as `SKIP` and still runs the baseline. Subgroup
sizes are implementation-selected, not pipeline overrides. The reusable API's
`CompileOptions.enable_subgroups` enables Naga's subgroup capability and marks
tests as requiring `SUBGROUP`; WESL feature flags are configured separately in
`CompileOptions.features`. Caller-owned devices must enable that device feature.

On a capable adapter, `fisher test` also selects **257, 511, 512, 1023, and
1024** invocations, subject to the device's invocation and X-dimension limits.
The runner requests the adapter's compute and buffer limits, then checks each
specialized test's workgroup storage and result-buffer requirements. Optional
configurations that exceed those limits are reported as `SKIP`; baseline
configurations remain mandatory and resource failures are errors. The output
identifies the adapter/backend and the workgroup sizes actually executed.
Skipped configurations do not establish correctness at those sizes.

```wesl
import fisher::compute_config::{WORKGROUP_SIZE, WorkgroupContext};
import fisher::math::reduction::workgroup::reduce_sum_u32;

@expects(true)
fn test_reduce_sum_lane_indices(ctx: WorkgroupContext) -> bool {
    let expected = WORKGROUP_SIZE * (WORKGROUP_SIZE - 1u) / 2u;
    return reduce_sum_u32(ctx.index, ctx) == expected;
}
```

A workgroup test can instead take one builtin input struct, such as
`ctx: WorkgroupContext`. The harness receives the struct directly as an
entry-point parameter and passes it unchanged to the test. Every member must have a builtin attribute,
and the struct must contain `local_invocation_index` for result indexing. The
runner does not depend on Fisher's type name or module path.

`lane` (or `ctx.index`) is the local invocation index, starting at zero. The `@expects` value
applies independently to each lane.

Include behavior at size one and at odd sizes in your expectations. All lanes
must reach collective operations and barriers in uniform control flow; do not
call a reduction only inside `if lane == 0u`.

Cover logically partial groups and result visibility on every promised lane.
Use consumer fixtures under `tests/shaders/` when dimensions or resource
bindings require an entry point that this test format cannot express.

Tests start with fresh private and workgroup state. If you want to check that
an operation can safely reuse scratch storage, call it more than once inside
the same test, and call it back to back with other collectives that share its
`fisher::scratch` bank. Do not rely on a previous test having run first.

For nested algorithms, write distinctive parent state into bank **B**, call a real
collective using bank **A**, and read the preserved state afterward, preferably
from a neighbouring lane. Verify both the collective result and preserved
state against independent expected values. Repeat the composed call to check
reuse. A test must fail if the child accidentally uses the parent's bank;
merely checking array sizes or calling two functions sequentially is insufficient.

Write ordinary functions, not `@compute` entry points. Test modules cannot
declare resource bindings. See the [compute configuration guide](../compute_config.md)
for more about workgroup configuration.

## Testing several types

Test files are Jinja templates, just like library files. Use `types(...)` and
`literal(...)` to write the same test for several supported types:

```jinja
{% for t in types(kind="integer") %}
import fisher::math::integer::division::div_ceil_{{ t.name }};
{% endfor %}

{% for t in types(kind="integer") %}
@expects({{ literal(t, 4) }})
fn test_div_ceil_rounds_up_{{ t.name }}() -> {{ t.wgsl }} {
    return div_ceil_{{ t.name }}({{ literal(t, 10) }}, {{ literal(t, 3) }});
}
{% endfor %}
```

Include the type name in each generated test name to keep names unique and
failures recognizable. `literal` formats scalars and vectors for the selected
type. The [template guide](writing_shaders.md) describes the available
template helpers.

## Reading failures

The output identifies the test module, configuration, and function. For
example, a vector test expecting `vec2u(4u, 3u)` but returning `vec2u(4u, 2u)`
reports:

```text
  FAIL test_div_ceil_components (failed assertions [1] of 2)
    lane 0 Vector(1): expected 3u, received 2u
```

Indices start at zero. A matrix mismatch identifies its column and row;
numbered matrix assertions run down each column before moving to the next.
For workgroup tests, the report also identifies the workgroup size and failing
lanes. Long failure lists are abbreviated.

`fisher test` exits nonzero for failed tests or errors that prevent execution.
If no GPU is available, it reports `GPU tests NOT RUN`; that is not a passing
test run. Fix compilation errors before investigating numerical failures.
