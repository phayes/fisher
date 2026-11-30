# Developing Fisher

The skeleton uses clap, MiniJinja, Serde/TOML, WESL 0.6 and Naga. Cargo.lock pins
the complete dependency graph. WESL 0.6 requires Rust 1.97.1 or later.
The WESL manifest follows the current `2026_pre` edition and fixes `root` to
`shaders`: https://wesl-lang.dev/spec/WeslToml.

## Generation

`fisher generate` validates the registry, loads templates, renders all modules
into a temporary directory, then updates changed files and removes obsolete
generated files. Render errors leave the output untouched; the final filesystem
update is not a transaction against I/O failures or concurrent generators.
Unchanged files retain their modification times. Symlinks are rejected in
template and output trees. The entire output tree is generator-owned.

Each module holds one function family, and is named after it. For example,
`src/shaders/math/div_ceil.wesl.j2` generates `div_ceil_u32`,
`div_ceil_vec2i` and the other specializations, imported as
`fisher::math::div_ceil::div_ceil_u32`. The module name repeats in the
function name, but that makes every function easy to find from its name.

Functions that are defined in terms of each other can share a module.
Examples are `div_euclid` and `rem_euclid` (where
`div_euclid(a, b) * b + rem_euclid(a, b) == a`), a struct and the functions
that operate on it, or matching `encode_*`/`decode_*` functions. Name the
module after the function the others are defined in terms of: the quotient
for division (`math/div_euclid.wesl.j2` also holds `rem_euclid`), `encode`
for an encode/decode pair, the struct for a struct and its functions. Start
the template with a comment that lists every function family it contains, so
readers can find the ones not in the file name. The rule of
thumb: **if you'd test them together, they live together.** Functions that are
only related by topic, such as `div_ceil` and `div_floor`, each get their own
module. Don't create topic modules like `integer` or `math_utils`.

To share implementation code between families, use a `.j2` include or macro
rather than merging the modules. To import from several families at once, use
a grouped import:
`import fisher::math::{div_ceil::div_ceil_u32, div_floor::div_floor_u32};`.

Only `.wesl.j2` files produce modules. Shared includes use `.j2` and are resolved
relative to `src/shaders/`. Undefined variables fail rendering. Output is UTF-8
with LF endings and a generated-source header. No Python runtime is needed.

Templates receive `named_types` (lookup by name) and `matrices`.
Workgroup sizes come from `fisher::compute_config`, not Jinja. `matrices` lists every f32 matrix type
from 2×2 to 4×4, in the order 2×2, 2×3, …, 4×4. Each entry has `name` and
`wgsl` (such as `mat2x3f`), `columns`, `rows`, and `column`. `column` is the
full registry record of the column vector type, so `m.column.name`,
`m.column.zero` and `literal(m.column, 1)` all work:

```jinja2
{% for m in matrices %}
fn identity_like_{{ m.name }}() -> {{ m.wgsl }} {
    return {{ m.wgsl }}({% for c in range(m.columns) %}{{ m.column.one }}{{ ", " if not loop.last }}{% endfor %});
}
{% endfor %}
```

To loop over registered types, call `types(...)`. With
no arguments it returns every type, sorted by name. Keyword arguments keep only
the types whose field matches exactly: `kind` (`"float"` or `"integer"`),
`signed` (`true` or `false`), and `lanes` (`1` for scalars, `2`–`4` for
vectors). For example, `{% for t in types(kind="integer", signed=false) %}`
loops over `u32` and the unsigned vectors. Rendering fails on an unknown
argument name, an invalid value, or a query that matches nothing. Each record
exposes `name`, its registry fields, and `mask`: the type a `==` comparison of
two values of that type produces (`bool` for scalars, `vecN<bool>` for
vectors). Test functions use it as their return type, for example
`fn test_x() -> {{ t.mask }}`. Integer records also have `min` and `max`, the
smallest and largest value of one component, as plain numbers: `t.min` is
`-2147483648` for `i32` and `vec3i`, and `0` for `u32`. Pass them through
`literal()` for WGSL, for example `{{ literal(t, t.max // 2 + 1) }}`. Float
records have no `min` or `max`, so using them on a float type fails to render. Select applicable families explicitly;
queries are not a Cartesian product.
The initial registry supports f32/i32/u32 and their 2–4 component vectors.
Matrix registry entries, Boolean utilities, half precision and operation
manifests are deferred.

### Literal helper

Use `literal(type, value)` for constants beyond the registry's `zero` and `one`.
The type can be a registry record (`t` or `named_types.vec3u`), a matrix record
from `matrices`, or a type-name string. Names must be a registered scalar or
vector, or one of the matrices listed in `matrices`. Half precision and Boolean literals are deferred.

```jinja2
{{ literal(named_types.u32, 32) }}                 {# 32u #}
{{ literal("vec3u", 32) }}                        {# vec3u(32u) #}
{{ literal("vec3u", [1, 2, 3]) }}                 {# vec3u(1u, 2u, 3u) #}
{{ literal("mat2x2f", [[1, 1], [2, 2]]) }}         {# mat2x2f(vec2f(1.0, 1.0), vec2f(2.0, 2.0)) #}
```

Vectors accept a scalar splat or a list of exactly the required number of
components. Any list works, including slices such as `[1, 2, 3, 4][:t.lanes]`
and `range(...)`. Matrices require a list of columns, each with exactly the required
number of rows. For example, `mat2x3f` accepts two lists of three numbers.

Integer components must be integral and in range. Floating-point fractions round
to f32; whole numbers must be exactly representable. Non-numeric values,
non-finite values, floating-point overflow, underflow to zero, unsupported types
and mismatched dimensions fail rendering before generated output is updated.
The i32 minimum uses `(-2147483647i - 1i)` to avoid an invalid positive literal
token. Floating-point output preserves signed zero.

## Validation

`fisher check` compares a fresh temporary rendering to committed output without
writing it, links every `.wesl` fixture under `tests/shaders/`, and validates
the resulting WGSL with Naga and no optional capabilities. It also renders
every `.test.wesl.j2` template and compiles and validates it together with its
test harness, without running it (see [GPU tests](#gpu-tests)). This needs no
GPU, so CI catches broken tests and broken library code that only tests use.

Code is only validated if a test or a fixture calls it. Dead-code elimination
removes anything unused before Naga sees it. So every new specialization needs
a GPU test that calls it. Fixtures are optional: use a `.wesl` file under
`tests/shaders/` only for code a GPU test can't reach, such as a shader that
needs a resource binding. Fixtures import the generated tree through the
`fisher` namespace. There are none today.

## GPU tests

`fisher test` runs shader tests on the GPU. Write tests as templates next to
the code they test, named `<module>.test.wesl.j2`, for example
`src/shaders/math/div_ceil.test.wesl.j2`. `fisher generate` never writes them
to `shaders/`, and `fisher check` compiles them but doesn't run them. `fisher test`
renders the library and the tests into temporary directories, so it always
tests the current templates; you don't need to run `fisher generate` first.

A test module imports what it tests through the `fisher` namespace. Every
function in it whose name starts with `test_` is a test. A test takes no
arguments (or one, for [workgroup tests](#workgroup-tests)), and each component
of its return value is one assertion:

| Return type | Passes when |
|---|---|
| `bool` | `true` |
| `vecN<bool>` | every component is `true` |
| `f32`, `i32`, `u32` | exactly 1 |
| numeric vectors | every component is exactly 1 |
| f32 matrices | every element is exactly 1 |

A test passes only when all of its assertions pass. Comparing vectors with
`==` gives a `vecN<bool>`, so vector tests usually return one. WGSL has no
Boolean matrices, so a matrix test returns a numeric mask: 1 where an element
is correct and 0 where it isn't. The report numbers matrix assertions in
column-major order.

```wesl
import fisher::math::div_ceil::div_ceil_vec2u;

fn test_div_ceil_rounds_up_vec2u() -> vec2<bool> {
    return div_ceil_vec2u(vec2u(10u), vec2u(3u)) == vec2u(4u);
}
```

For floating-point results, compare with the `fisher::math::approx_eq` helpers
instead of `==`. `approx_eq_f32` and `approx_eq_vecNf` return `bool` or
`vecN<bool>`. `approx_eq_matCxRf` returns a 1.0/0.0 mask matrix, which you can
return from a test as it is. Each helper takes `(a, b, epsilon)`. A component
matches when `abs(a - b) <= epsilon`, or when the values are equal, so equal
infinities match. NaN never matches.

```wesl
fn test_inverse() -> mat4x4f {
    return approx_eq_mat4x4f(m * inverse(m), identity(), 1e-6);
}
```

### Workgroup tests

A workgroup test takes one `u32` argument, its `local_invocation_index`.
Its name needs no size suffix. Import `WORKGROUP_SIZE` when the expected result
depends on the configuration:

```wesl
import fisher::compute_config::WORKGROUP_SIZE;
import fisher::compute::reduce_sum::reduce_sum_u32;

fn test_reduce_sum_lane_indices_u32(lane: u32) -> bool {
    let expected = WORKGROUP_SIZE * (WORKGROUP_SIZE - 1u) / 2u;
    return reduce_sum_u32(lane, lane) == expected;
}
```

The Rust runner executes each workgroup test at sizes 1, 2, 3, 7, 8, 31, 32, 64,
127, 128, 255, and 256. Every lane's assertions must pass. Keep expected values
valid for small and odd sizes, and call collectives in uniform control flow.

### Running tests

`fisher test` runs no-argument tests once, separately from workgroup tests. Each
workgroup configuration gets a pipeline with a matching `WORKGROUP_SIZE`
override, one dispatch, and a report identifying its size and any failing lanes.
The runner checks device limits and exits nonzero on failure. Without an adapter,
it reports "GPU tests NOT RUN".

`fisher check` validates the same pipeline configurations through Naga override
specialization without executing them. CI runs this check and Rust tests; GPU
correctness requires running `fisher test` on a suitable adapter. The ignored
Rust GPU tests also cover dimensional reductions and failure reporting.

## Pipeline-configured reduction

The reduction template specializes only by type, producing `reduce_sum_f32`,
`reduce_sum_i32`, and `reduce_sum_u32`. Scratch arrays use `WORKGROUP_SIZE`,
and `require_workgroup_config()` rejects a missing or zero total.

```wesl
public import fisher::compute_config::WORKGROUP_SIZE;
import fisher::compute::reduce_sum::reduce_sum_u32;

@group(0) @binding(0) var<storage, read_write> sums: array<u32>;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(@builtin(local_invocation_index) lane: u32) {
    // With WORKGROUP_SIZE = 64, 50 lanes contribute one; all 64 participate.
    let total = reduce_sum_u32(select(0u, 1u, lane < 50u), lane);
    if lane == 0u {
        sums[0] = total;
    }
}
```

The host supplies the size at pipeline creation; see the
[compute configuration guide](../compute_config.md). The configured total must
match the entry point. Dimensional workgroups use the same reduction with
`local_invocation_index`.

All positive sizes are supported within device limits, including one and odd
sizes. Every lane receives the sum. Each retained type uses
`4 * WORKGROUP_SIZE` bytes of scratch, with a final barrier allowing sequential
reuse. Integer sums wrap modulo 2^32; floating-point sums depend on reduction
order and may lose precision or overflow. Subgroup acceleration is not yet
implemented.

Run `cargo fmt --check`, `cargo clippy --locked --all-targets -- -D warnings`,
`cargo test --locked`, and `cargo run --locked -- check` before submitting changes.

