# Writing shader templates

[Contributor guide](index.md)

Fisher uses MiniJinja to turn one maintained algorithm into concrete WESL
functions. The templates are the source of truth; callers use ordinary WESL
and do not need a template engine.

## Organize modules by domain

Use three levels when a domain benefits from topic grouping: `domain/topic/module.wesl`, authored as
`domain/topic/module.wesl.j2` under `src/shaders/`. The domain identifies a broad
area, the topic narrows it, and the module groups related operations. For example,
`math/integer/division.wesl` contains `div_ceil`, `div_floor`, `div_euclid`, and
`rem_euclid`, with imports such as
`fisher::math::integer::division::div_ceil_u32`. Floating-point comparisons live
in `math/float/comparison.wesl`; workgroup reductions live in
`math/reduction/workgroup.wesl`, grouping sum, product, minimum, and maximum
by their shared operation category and execution scope.

Fundamental operations that belong directly under a domain can use two levels:
`domain/module.wesl`. For example, `math/consts.wesl` holds basic mathematical
constants without an extra topic directory, imported as
`fisher::math::consts::pi`. Choose the extra level when it improves navigation; do not invent
an intermediate topic just to make every path the same depth. Shared
infrastructure such as the root `compute_config.wesl` can live outside this
domain hierarchy.

Choose module boundaries using judgment about function domain, caller needs,
and readability. Related functions can share a module even when they do not
call each other, share implementation, or need joint tests. A module can contain
several function families, each with its own types, contract, and tests. A
single-family module is also appropriate when no other existing operations fit.

Use specific topic and module names that help callers find operations. Avoid
catch-all `utils` modules and split a module when its responsibilities become
unrelated or hard to navigate. Start each module with a `//!` introduction
explaining its purpose and the families it contains. Test files can be grouped
by module or kept separate by family; their boundaries do not determine library
module boundaries.

To share implementation text, use a `.j2` include or macro. Includes resolve
relative to `src/shaders/`, and files ending only in `.j2` do not produce shader
modules.

## Select the types the operation supports

The registry in `src/types.toml` contains `f32`, `i32`, and `u32`, plus their
two-, three-, and four-component vectors. Boolean and half-precision types are
not numeric registry entries. The template context also provides `f32` matrices
through `matrices`.

Call `types()` to iterate over registered scalar and vector types in name
order. Filter with `kind` (`"float"` or `"integer"`), `signed` (`true` or
`false`), and `lanes` (`1` through `4`). Filters match exactly and combine;
unknown arguments, invalid values, and queries with no matches fail rendering.

For example, this template defines a square operation for floating-point
scalars and vectors:

```jinja2
{% for t in types(kind="float") %}
/// Returns the component-wise square of `value`.
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires finite inputs whose squares remain in the finite `f32` range.
@must_use
public fn square_{{ t.name }}(value: {{ t.wgsl }}) -> {{ t.wgsl }} {
    return value * value;
}
{% endfor %}
```

This produces `square_f32`, `square_vec2f`, `square_vec3f`, and `square_vec4f`.
Use `@must_use` on pure functions so accidentally discarding the result is
reported. Public comments describe the caller's contract; ordinary `//`
comments explain the implementation. See [shader contracts](contracts.md).

## Read type properties from the registry

Each type record exposes `name`, `wgsl`, `kind`, `bits`, `lanes`, `signed`,
`scalar`, `zero`, and `one`. `bits` is the width of a component, not a vector's
memory size. Vectors name their component type in `scalar`. `zero` and `one`
are ready-to-use WESL expressions of the correct shape.

The derived `mask` field is the result type of an equality comparison: `bool`
for a scalar or `vecN<bool>` for a vector. Integer records also expose numeric
`min` and `max` component values. For example, both `i32` and `vec3i` have
`min = -2147483648`. Float records have no `min` or `max`; accessing either
fails rendering.

Use `named_types` when you need one particular record, such as
`named_types.vec3u`. Do not duplicate registry facts in each template or assume
that every operation applies to every registered type.

## Write literals directly when you can

Write a fixed WESL constant directly when its spelling is already known:
`32u`, `0.5`, or `vec3u(1u, 2u, 3u)`. Use `t.zero` and `t.one` for the
registry's typed constants. Use `literal(type, value)` when the type, shape,
or value depends on template data.

```jinja2
{% for t in types(kind="integer") %}
const upper_half_{{ t.name }} = {{ literal(t, t.max // 2 + 1) }};
{% endfor %}
```

The helper accepts a registry record, a matrix record, or a supported type-name
string. A scalar value splats across a vector; a list supplies its components.
For a vector type `t`, `literal(t, [1, 2, 3, 4][:t.lanes])` constructs one
value per lane. The component count must match the type.

Integer values must be integral and in range. Floating-point fractions round
to `f32`, while whole numbers must be exactly representable. The helper rejects
non-numeric and non-finite values, overflow, underflow to zero, unsupported
types, and mismatched dimensions. It preserves floating-point signed zero and
spells the `i32` minimum as `(-2147483647i - 1i)` to avoid an invalid positive
literal token.

## Document function families

Write public function contracts with `///` and module introductions with `//!`.
Use a blank `///` line between paragraphs. `fisher doc` extracts signatures
from parsed WESL and uses these comments to generate Markdown under `docs/lib/`.
Put code terms in backticks, following
[the contract guide](contracts.md#put-code-terms-in-backticks).

Add family metadata at the end of each specialized function's doc comment:

```jinja2
/// Returns the component-wise square of `value`.
///
/// Invocation-local; available in all shader stages. Uses no shared resources.
/// Requires finite inputs whose squares remain in the finite `f32` range.
{{ variant("square", type=t) }}
@must_use
public fn square_{{ t.name }}(value: {{ t.wgsl }}) -> {{ t.wgsl }} {
    return value * value;
}
```

The helper accepts numeric type records, matrix records, or registered type
names. It emits `@family` and `@variant type=...` doc tags; write these through
the helper so invalid axes and type names are rejected. Each family/type pair
must be unique. Workgroup sizes are pipeline configuration, not variant axes.
A module may contain several families, such as `div_euclid` and `rem_euclid`.
Public functions without tags are documented as standalone families.

A function that uses Fisher's shared workgroup scratch, directly or through a
call, also needs a `scratch(...)` tag listing its exact banks:

```jinja2
{{ variant("reduce_sum", type=t) }}
{{ scratch("1a") }}
public fn reduce_sum_{{ t.name }}(value: {{ t.wgsl }}, ctx: WorkgroupContext) -> {{ t.wgsl }} {
```

`{{ scratch("1a") }}` emits `/// @scratch 1a`, and
`{{ scratch("1a", "1b") }}` emits `/// @scratch 1a 1b`. The helper accepts
`1a`, `1b`, `2a`, `2b`, `4a`, and `4b`, each at most once. Both banks of a class
are separate allocations and count separately toward memory use. `fisher doc`
turns the tag into a sentence giving words and bytes per invocation and the
arrays used, so don't write the scratch size by hand. `fisher check` rejects a
public function whose tag does not list exactly the banks it uses, including
through calls. Bank selection is internal to the implementation; see
[internal bank ownership and nested calls](contracts.md#internal-bank-ownership-and-nested-calls)
for how to assign banks and extend beyond a/b when needed.

Paragraphs identical across every variant appear once in the family overview;
other paragraphs stay with their variant. Keep shared wording identical and
separate type-specific requirements into their own paragraphs. Avoid putting a
changing type name into an otherwise shared paragraph.

## Document structs

Document a public struct like a function: write `///` lines directly above
`public struct`, and add `{{ variant("Name", type=t) }}` at the end of that
comment when a loop specializes the struct by type. The reference lists struct
families after a module's constants and before its functions, with the same
shared paragraphs and type variants as function families. A struct family and a
function family can't share a name, and `scratch(...)` doesn't apply to structs.

Document each field with `///` lines directly above it. Put the comment above
the field's attributes, with no blank line in between:

```jinja2
/// A value paired with the lane that produced it.
{{ variant("Tagged", type=t) }}
public struct Tagged_{{ t.name }} {
    /// The value. Any `{{ t.wgsl }}` is valid.
    value: {{ t.wgsl }},

    /// Index of the invocation that wrote `value`.
    ///
    /// Supplied by the implementation when the struct is an entry-point parameter.
    @builtin(local_invocation_index)
    lane: u32,
}
```

The reference shows the struct's declaration with every field and its
attributes, without the comments. When at least one field is documented, a
field list follows, giving each field's attributes, name, type, and comment.
Undocumented fields appear in that list without text. Field comments can't
contain `variant(...)` or `scratch(...)` tags. Describe fields here instead of
in the `//!` module introduction.

Run `cargo run --locked -- doc` after changing public contracts or metadata,
and include the generated Markdown with the source changes. Plain Markdown
shows every variant. Run `mdbook build` from the repository root to render the
HTML book with type tabs; output goes to the ignored `target/book/` directory.
Install the version shown in the repository README first. The book contents
live in `docs/SUMMARY.md`, outside the generated directory. Add new sections
there when adding top-level shader modules.

The type tabs preserve generated order, support arrow keys and Home/End, and
reveal variants targeted by URL fragments. The link icon beside each variant
heading copies its fully qualified WESL name for imports; the heading itself
remains a page permalink. Copy controls report success or a clipboard failure.
All variants remain visible without
JavaScript and when printing. CSS/JS live in `docs/assets/`; changes to them
should be checked in a browser, including keyboard and no-JavaScript behavior.
GitHub Pages publishing remains planned.

## Work with matrices

`matrices` contains the nine `f32` matrix shapes, ordered by columns and then
rows: 2×2, 2×3, through 4×4. Each record exposes `name`, `wgsl`, `columns`,
`rows`, and `column`. The `column` field is the full vector registry record.

For example, this emits an all-ones constant for each matrix shape:

```jinja2
{% for m in matrices %}
const ones_{{ m.name }} = {{ m.wgsl }}(
{% for c in range(m.columns) %}
    {{ m.column.one }}{{ "," if not loop.last }}
{% endfor %}
);
{% endfor %}
```

`literal(m, values)` accepts a list of columns, each with exactly `m.rows`
components. Thus `literal("mat2x3f", [[1, 2, 3], [4, 5, 6]])` produces a
matrix with two columns of three values.

## Generate and inspect the result

Run `cargo run --locked -- generate` after changing templates or the registry.
Library `.wesl.j2` files map to `.wesl` files under `shaders/`, preserving
subdirectories. `.test.wesl.j2` files are rendered separately by the test
tooling; see [writing tests](testing.md).

Generation uses strict undefined-variable handling and emits UTF-8 text with
LF endings and a generated-source header. Every rendered module is formatted
by wgslfmt first; see [write templates for template authors](#write-templates-for-template-authors).

The entire output tree is generator-owned. Generation renders into a temporary
directory before updating changed files and removing obsolete files. Render
errors leave existing output untouched, and unchanged files retain their
modification times. The final filesystem update is not transactional against
I/O failures or concurrent generators. Symlinks are rejected in template and
output trees.

Workgroup dimensions are pipeline configuration, not type specializations.
Use the shared module described in [compute configuration](../compute_config.md)
when an algorithm needs workgroup sizes or scratch arrays.

## Write templates for template authors

Write each template so a template author can follow the algorithm and the
Jinja control flow. Don't contort a template to make its output look right.
Every rendered module, library and test alike, passes through wgslfmt before
Fisher writes, checks, documents, or tests it. wgslfmt is the formatter from
[wgsl-analyzer](https://github.com/wgsl-analyzer/wgsl-analyzer). It is pinned
to one commit in `Cargo.toml`, so the same templates always produce the same
output. It applies these changes to the generated WESL:

- It re-indents code to four spaces and wraps lines at 100 columns.
- It collapses runs of blank lines left by Jinja tags.
- It normalizes spacing around operators and punctuation.
- It places attributes such as `@must_use` on the same line as `public fn`.

It copies comments, including `///` and `//!` documentation and the `variant()`
metadata, exactly as written.

In practice:

- Put each Jinja block tag (`{% for %}`, `{% if %}`, `{% set %}`, `{% endfor %}`)
  on its own line, indented to match the WESL around it. wgslfmt removes the
  extra blank lines and indentation those tags leave behind.
- Keep one blank line before each declaration in a loop body. wgslfmt never
  adds blank lines between declarations, so without one, consecutive
  functions end up directly against each other.
- Use whitespace control (`{%-`, `-%}`) only where the output's text, not its
  layout, depends on it. The main case is inside a `///` comment block, where a
  leftover empty line would split one doc paragraph into two.
- Lay out WESL code in the template however reads best. wgslfmt decides the
  final layout, including how long expressions break across lines.
- Keep comment text readable as written. wgslfmt doesn't rewrap comments.

Rendering fails if a module isn't valid WESL that wgslfmt can parse. The error
names the template and quotes the offending line of rendered output. wgslfmt doesn't yet accept `public import`
re-exports, so generated modules can't use them. Hand-written consumer fixtures
under `tests/shaders/` aren't formatted and may use them.
