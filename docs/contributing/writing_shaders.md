# Writing shaders

[Contributor guide](index.md)

Write shaders as MiniJinja templates in `src/shaders/`. Nibe generates
ordinary WESL under `shaders/`; edit the templates and commit both.

## Choose a module

Use `domain/topic/module.wesl.j2`, or `domain/module.wesl.j2` when a topic
would add no useful grouping. Shared infrastructure such as
`workgroup.wesl.j2` can live at the root.

For example, `math/integer/division.wesl.j2` groups ceiling, floor, and
Euclidean division. Callers import its functions as
`nibe_gpu::math::integer::division::div_ceil_u32`.

Library modules import each other by the same path, `nibe_gpu::...`, not
`package::...`. The npm packager links each module's bundle to the bundles it
imports only through imports that name the package.

- Group related operations by purpose. They can have separate implementations,
  supported types, and test files.
- Use specific names. Avoid catch-all `utils` modules; split modules whose
  responsibilities become unrelated or hard to navigate.
- Start each module with a `//!` introduction, following the
  [style guide](style_guide.md#module-level-documentation).
- Share template code through `.j2` includes or macros. Paths resolve from
  `src/shaders/`; files ending only in `.j2` produce no shader module.

## Write a function

Select the types the operation supports, then use each record's `name` for
function suffixes and `wgsl` for WESL types:

```jinja2
//! Squares of floating-point scalars and vectors.

{% for t in types(kind="float") %}

/// Returns the square of `value`.
{{ variant("square", type=t) }}
@must_use
public fn square_{{ t.name }}(value: {{ t.wgsl }}) -> {{ t.wgsl }} {
    return value * value;
}
{% endfor %}
```

This produces `square_f32`, `square_vec2f`, `square_vec3f`, and `square_vec4f`.
Use `@must_use` on pure functions to catch discarded results. Write the
[caller's contract](contracts.md) above the function and explain implementation
details in ordinary `//` comments.

For workgroup operations, use the shared [workgroup configuration](../workgroup.md).
Follow [writing collectives](collectives.md) when using Nibe's scratch banks.

## Follow the geometry conventions

Functions that work with positions, shapes or directions share these
conventions, so callers can combine modules without converting between them.

- **Axes.** World coordinates are right-handed with +y up, so the ground is
  the xz plane, as in glTF and Bevy. View coordinates are right-handed with
  +x right, +y up and the camera looking down −z. After perspective division,
  depth runs from 0 to 1, as WebGPU defines it (see `transforms::projection`).
  A shape with an axis of symmetry, such as a cylinder, cone or torus, has
  that axis along y. Say so in the contract of any function that depends on
  which way is up. Local frames, parameterizations and encodings may use other
  axes, as tangent space and octahedral encoding put their pole on z; document
  how they map to these.

  To bring a right-handed z-up scene into this convention, rotate positions,
  directions and normals with `vec3f(v.x, v.z, -v.y)`, and convert back with
  `vec3f(v.x, -v.z, v.y)`. Don't use the swizzle `v.xzy`: it mirrors the
  scene.
- **Shape names.** Use the usual name of the shape: `circle` in 2D and
  `sphere` in 3D. Keep one name when it fits both dimensions, as `box`,
  `capsule`, `segment` and `triangle` do. A 3D function about an actual circle,
  such as the circumcircle of a 3D triangle, still says `circle`.
- **Planes.** Write a plane as `dot(normal, p) + offset`: positive on the side
  the normal points to, negative on the other side, and zero on the plane.
- **Rays.** Pass a ray as separate `origin`, `direction`, `t_min` and `t_max`
  arguments, covering the points `origin + t * direction` for `t` from `t_min`
  to `t_max` inclusive. A function that returns the range of `t` inside a shape
  is named `*_ray_interval` and returns `vec2f(t_enter, t_exit)`, with
  `vec2f(1.0, 0.0)` for every miss, as `box_ray_interval` does.

## Use types and literals

Keep shared type facts in `src/types.toml` and supported-type choices in the
template. The numeric registry contains `f32`, `i32`, and `u32`, plus their
two-, three-, and four-component vectors. It excludes booleans and `f16`.

### Select types

`types()` returns scalar and vector records in name order. Combine these
filters to select a subset:

- `kind="float"` or `kind="integer"`.
- `signed=true` or `signed=false`.
- `lanes=1`, `2`, `3`, or `4`.

Filters match exactly. Unknown arguments, invalid values, and queries with no
matches fail rendering. Use `named_types.vec3u` to select a single record.

### Read type properties

- `name` and `wgsl`: the suffix and WESL type spelling.
- `kind`, `signed`, `lanes`, and `bits`: numeric category, signedness, component
  count, and bits per component. `bits` is not the type's memory size.
- `scalar`: the component type's name.
- `zero` and `one`: typed WESL expressions, including vector splats.
- `mask`: the comparison result type, `bool` or `vecN<bool>`.
- `min` and `max`: integer component bounds, also shared by vectors of that
  integer type. Accessing these on a float record fails rendering.

`matrices` contains the nine `f32` shapes, ordered by columns then rows, from
2×2 through 4×4. Each record has `name`, `wgsl`, `columns`, `rows`, and
`column`; `column` is the full vector type record.

### Write literals

Write fixed constants directly: `32u`, `0.5`, or `vec3u(1u, 2u, 3u)`.
Use `t.zero` and `t.one` for typed constants. Use `literal(type, value)` when
the type, shape, or value depends on template data:

```jinja2
{% for t in types(kind="integer") %}

const upper_half_{{ t.name }} = {{ literal(t, t.max // 2 + 1) }};
{% endfor %}
```

The type can be a numeric record, matrix record, or supported type-name string.

- For vectors, a scalar splats to every component; a list must match the lane
  count. `literal(t, [1, 2, 3, 4][:t.lanes])` supplies distinct components.
- For matrices, pass a list of columns, each with the required row count.
  `literal("mat2x3f", [[1, 2, 3], [4, 5, 6]])` has two columns of three values.
- Integers must be integral and in range. Floating-point fractions round to
  `f32`; whole numbers must be exactly representable.
- Non-numeric or non-finite values, overflow, underflow to zero, unsupported
  types, and mismatched dimensions fail rendering.

The helper preserves signed zero in the literal spelling and writes the
`i32` minimum as `(-2147483647i - 1i)`.

## Document families and structs

`nibe doc` combines public comments, parsed declarations, and template
metadata into the reference under `docs/lib/`. Follow the
[style guide](style_guide.md) for wording and the [contract guide](contracts.md)
for what to document.

### Group variants

Place `{{ variant("family_name", type=t) }}` at the end of a specialized
function or struct's doc comment, as in the square example above.

- The helper accepts numeric records, matrix records, or registered type names.
  It emits validated `@family` and `@variant` tags; use it instead of raw tags.
- Each family/type pair must be unique. Struct and function families cannot
  share a name within a module.
- Workgroup sizes are pipeline configuration, not variant axes.
- Public functions without tags appear as standalone families.

Use blank `///` lines between paragraphs. Identical paragraphs across variants
appear once in the family overview. Keep shared wording identical and put
requirements that vary by type in separate paragraphs. See
[type-specific paragraphs](style_guide.md#write-type-specific-paragraphs).

Functions that use shared scratch also need a `scratch(...)` tag. See
[declare scratch banks](collectives.md#declare-scratch-banks).

### Document fields

Put field comments directly above the field's attributes, with no blank line
between them:

```jinja2
/// A running total with the number of values added to it.
{{ variant("Total", type=t) }}
public struct Total_{{ t.name }} {
    /// Sum of the values added so far.
    sum: {{ t.wgsl }},

    /// Number of values added so far.
    @align(16)
    count: u32,
}
```

Describe fields here rather than in the module introduction. Field comments
cannot contain `variant(...)` or `scratch(...)` tags. Scratch tags apply only
to functions.

## Format and generate

Write templates for people reading the algorithm and Jinja control flow.
Nibe formats every rendered library and test module with wgslfmt.

- Put Jinja block tags on their own lines, indented to match the surrounding
  code. The formatter removes leftover blank lines and fixes indentation.
- Keep a blank line before each declaration in a loop body. The formatter
  does not add separation between declarations.
- Use whitespace control (`{%-`, `-%}`) only when it changes meaningful text,
  such as preventing an empty line from splitting a doc comment.
- Keep comments readable as written; the formatter does not rewrap them.

Rendering errors name the template and offending WESL line. The pinned
formatter does not support `public import` re-exports in generated modules.
Consumer fixtures in `tests/shaders/` are not formatted and may use them.

After editing templates or the registry:

1. Add or update [tests](testing.md) for each supported specialization.
2. Run `cargo run --locked -- generate` and inspect the generated WESL.
3. Run `cargo run --locked -- doc` when public contracts or variants change.
   Commit the generated reference too.
4. Run the [contributor checks](index.md#check-your-change).

Library `.wesl.j2` files map to `.wesl` files under `shaders/`, preserving
subdirectories. Test templates render separately and stay out of that tree.

Add new top-level reference sections to `docs/SUMMARY.md`. To preview the
book, install the mdBook version listed in the repository README and run
`mdbook build`; the output is in `target/book/`.
