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
Workgroup sizes are pipeline overrides from `fisher::compute_config`.
`matrices` lists every f32 matrix type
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
vectors). See [writing tests](../testing.md) for examples using these types.
Integer records also have `min` and `max`, the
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

`fisher check` checks generated-source freshness and compiles shader tests and
consumer fixtures without a GPU. It does not execute shader tests. The
[testing guide](../testing.md) covers the commands and their results.

Every new specialization needs a test that calls it: imported library code
that is unused can be removed before validation. Use `.wesl` fixtures under
`tests/shaders/` for consumer shaders that need resource bindings or entry
points. Fixtures import the generated library through `fisher::...`.

## GPU tests

See [Writing Fisher tests](../testing.md) for test files, required `@expects`
attributes, comparisons, workgroup tests, templates, and failure reports.

For changes to the runner itself, the public Rust API is documented in
[`src/test/mod.rs`](../../src/test/mod.rs), with client examples in
[`tests/test_api.rs`](../../tests/test_api.rs). The module owns compilation,
GPU execution, and structured reports; `src/test_command.rs` supplies Fisher
repository setup and terminal output. It remains in the existing binary target.

## Pipeline-configured reduction

The reduction template specializes only by type, producing `reduce_sum_f32`,
`reduce_sum_i32`, and `reduce_sum_u32`. Scratch arrays use `WORKGROUP_SIZE`,
and `require_workgroup_config()` rejects a missing or zero total.

Use `///` for public contracts and `//` for implementation comments. Document
participation, scratch size, and the required relationship between configuration
and entry-point dimensions. Only algorithms that need a power-of-two total
should call `require_power_of_two_workgroup()`; sum reduction supports odd sizes.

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
For shader changes, also run the GPU tests described in the
[testing guide](../testing.md).

