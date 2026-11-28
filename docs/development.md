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

Only `.wesl.j2` files produce modules. Shared includes use `.j2` and are resolved
relative to `src/shaders/`. Undefined variables fail rendering. Output is UTF-8
with LF endings and a generated-source header. No Python runtime is needed.

Templates receive `named_types` (lookup by name) and `workgroup_sizes`
(`[32, 64, 128, 256]`). To loop over registered types, call `types(...)`. With
no arguments it returns every type, sorted by name. Keyword arguments keep only
the types whose field matches exactly: `kind` (`"float"` or `"integer"`),
`signed` (`true` or `false`), and `lanes` (`1` for scalars, `2`–`4` for
vectors). For example, `{% for t in types(kind="integer", signed=false) %}`
loops over `u32` and the unsigned vectors. Rendering fails on an unknown
argument name, an invalid value, or a query that matches nothing. Each record
exposes `name` plus its registry fields. Select applicable families explicitly;
queries are not a Cartesian product.
The initial registry supports f32/i32/u32 and their 2–4 component vectors.
Matrix registry entries, Boolean utilities, half precision and operation
manifests are deferred.

### Literal helper

Use `literal(type, value)` for constants beyond the registry's `zero` and `one`.
The type can be a registry record (`t` or `named_types.vec3u`) or a type-name
string. Scalar/vector names must exist in the registry. The helper additionally
supports all `matCxRf` matrix aliases with 2–4 columns and rows; these do not yet
belong to registry type families. Half precision and Boolean literals are deferred.

```jinja2
{{ literal(named_types.u32, 32) }}                 {# 32u #}
{{ literal("vec3u", 32) }}                        {# vec3u(32u) #}
{{ literal("vec3u", [1, 2, 3]) }}                 {# vec3u(1u, 2u, 3u) #}
{{ literal("mat2x2f", [[1, 1], [2, 2]]) }}         {# mat2x2f(vec2f(1.0, 1.0), vec2f(2.0, 2.0)) #}
```

Vectors accept a scalar splat or a list of exactly the required number of
components. Matrices require a list of columns, each with exactly the required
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
the resulting WGSL with Naga and no optional capabilities. Fixtures import the
generated tree through the `fisher` namespace and must reference every new
specialization so dead-code elimination cannot hide it. The initial fixture
covers all four unsigned ceiling-division specializations. Reduction fixtures
cover all 12 scalar/size combinations, including sequential calls to the same
scratch storage and zero contributions from inactive logical lanes.

## Workgroup-size specialization example

`src/shaders/compute/reduce.wesl.j2` loops over `types(lanes=1)` and
`workgroup_sizes` to produce `shaders/compute/reduce.wesl`: sums for f32, i32 and
u32 at 32, 64, 128 and 256 invocations. For example:

```wesl
import fisher::compute::reduce::reduce_sum_u32_64;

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
