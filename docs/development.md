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

Templates receive `named_types` (lookup by name), `workgroup_sizes`
(`[32, 64, 128, 256]`), and `matrices`. `matrices` lists every f32 matrix type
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

Functions such as `reduce_sum_u32_64` need every lane (invocation) of a
workgroup to call them together. To test one, give the test one `u32`
argument, the lane's `local_invocation_index`, and end its name in `_N`, the
workgroup size:

```wesl
import fisher::compute::reduce_sum::reduce_sum_u32_64;

fn test_reduce_sum_lane_indices_u32_64(lane: u32) -> bool {
    // 0 + 1 + ... + 63, returned to every lane.
    return reduce_sum_u32_64(lane, lane) == 2016u;
}
```

The test runs on every lane of one workgroup of that size, and passes only if
every lane's assertions pass. The size must be between 1 and 256, the WebGPU
default limit. A test with a `u32` argument but no size suffix, any other
argument, or more than one argument fails to compile. Workgroup tests
must call collective functions in uniform control flow, as WGSL requires: every
lane reaches the call, not just some of them.

### Running tests

`fisher test` runs each test module as one dispatch per workgroup size used in
it: one invocation for the tests without arguments, plus one workgroup of each
size for the workgroup tests. It prints `PASS` or `FAIL` for each test, listing
the assertion numbers that failed and, for workgroup tests, which lanes failed.
It exits nonzero if any test fails. If no GPU adapter is available,
`fisher test` fails with "GPU tests NOT RUN", so CI doesn't run it; CI runs
`fisher check`, which compiles the tests without running them.

## Workgroup-size specialization example

`src/shaders/compute/reduce_sum.wesl.j2` loops over `types(lanes=1)` and
`workgroup_sizes` to produce `shaders/compute/reduce_sum.wesl`: sums for f32, i32 and
u32 at 32, 64, 128 and 256 invocations. For example:

```wesl
import fisher::compute::reduce_sum::reduce_sum_u32_64;

@group(0) @binding(0) var<storage, read_write> sums: array<u32>;

@compute @workgroup_size(64)
fn main(@builtin(local_invocation_index) lane: u32) {
    // Logical lanes 0..49 contribute one; all 64 physical lanes participate.
    let total = reduce_sum_u32_64(select(0u, 1u, lane < 50u), lane);
    if lane == 0u {
        sums[0] = total;
    }
}
```

Each function requires exactly the named number of invocations, unique local
indices and uniform participation. All lanes receive the sum. Each variant uses
`4 * size` bytes of scratch; multiple retained variants consume separate arrays.
A final barrier permits sequential calls to reuse scratch. Integer sums wrap
modulo 2^32; floating-point sums depend on reduction order and may lose precision
or overflow. This is a compilation-validated example, not a GPU-tested or
benchmarked kernel. The tree algorithm requires power-of-two workgroup sizes.

The fixture resolver verifies namespace imports, not distribution installation.
Compilation is not algorithmic correctness: the GPU suite is explicitly
reported as NOT RUN. Add an adapter-aware execution harness, independent CPU
reference results, boundary cases and repeated collective calls before shipping
GPU primitives. Release CI must require suitable GPU hardware.

Run `cargo fmt --check`, `cargo clippy --locked --all-targets -- -D warnings`,
`cargo test --locked`, and `cargo run --locked -- check` before submitting changes.

## Remaining architecture milestones

- Implement Cargo staging and archives with exported WESL package integration;
  compile an import in a clean downstream crate without tooling dependencies.
- Verify JavaScript WESL packaging APIs and implement npm staging, tarballs and
  a clean JavaScript import test. No cross-toolchain support is claimed yet.
- Both packaging implementations must preserve the existing freshness and
  validation gate, ship both licenses, share shader content and version metadata,
  and only create local artifacts under `dist/`. Publishing is separate.
- Add numerical and GPU correctness tests, then the compute and geometry modules
  from the release plan. Audit licensing before importing MOPMesh code.

Compiler API reference: https://docs.rs/wesl/0.6.0/wesl/struct.Compiler.html.
Template API reference: https://docs.rs/minijinja/2.24.0/minijinja/struct.Environment.html.
