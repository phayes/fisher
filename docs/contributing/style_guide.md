# Style guide

[Contributor guide](index.md)

How to write comments and documentation in Fisher: which comment goes where,
how to word it, and how to mark up code terms. What a contract must *say* is
in [writing shader contracts](contracts.md); this page is about how to say it.

## Choose the right kind of comment

Put the public contract in `///` comments on the function; use `//!` for
module-level explanations and `//` for implementation details. Start with what
the operation returns or changes, then explain its requirements. Keep
requirements close to the function even when a module introduction supplies
the broader context.

The mechanics of doc comments, such as blank `///` lines between paragraphs
and the `variant(...)` and `scratch(...)` tags, are in
[writing shader templates](templates.md#document-function-families).

## Write for the caller, briefly

A doc comment answers three questions: what does this do, what must I pass,
and what should I know about the result. Write that, in that order, and stop.
A reader should find the answer by scanning, not by reading paragraphs.

- **Lead with use.** The first sentence of a `///` comment says what the
  function returns or changes. The first sentence of a `//!` introduction says
  what the module is for.
- **Use lists for parallel facts.** A module introduction lists its functions,
  one line each. A function with several requirements lists them. Keep prose
  for the one or two things that need a sentence.
- **Keep every contract fact.** Preconditions, edge-case results, overflow and
  rounding behavior, the execution scope line, and known-issue notes all stay.
  Shorter is good; dropping something a caller relies on is not.
- **Leave out how it works.** Storage layout, algorithm steps, internal
  invariants, and where barriers sit belong in `//` comments beside the code,
  and only when they help a maintainer. Mention an internal detail in a doc
  comment only when the caller needs it to use the function correctly. A
  one-line credit for a named method or paper is fine.
- **Say when to use something else.** If another function or a WGSL builtin
  suits a nearby case better, point to it in a sentence.
- **Show functions that work together.** When a module's functions only make
  sense in combination, such as creating a generator and drawing from it, or
  encoding and decoding, give the module introduction a short example in a
  fenced `wesl` block. Add a test that runs the same sequence, or keep the
  example as a consumer fixture under `tests/shaders/` when it needs bindings
  or a dispatch the test format cannot express, so the example cannot drift
  from the API.

For example, this introduction describes the generator's internals before the
reader knows how to use it:

```wesl
//! Each member of `Pcg32` stores a 64-bit number as `vec2u(lo, hi)`: the low 32 bits
//! are in `x` and the high 32 bits in `y`. The `state` member tracks the position in
//! the sequence; the odd `increment` selects one of 2^63 independent streams.
//! Use the creation functions to ensure that `increment` is odd.
```

A caller needs none of that to draw a number. This version tells them what to
call:

```wesl
//! Create a `Pcg32` with `pcg32_from_seed`, or `pcg32_from_seed_stream` to also pick a
//! stream, and keep it in a function-scope `var`. Then pass `&rng` to each function:
//!
//! - `pcg32_next_u32`: any `u32`.
//! - `pcg32_next_f32`: an `f32` in [0, 1).
//! - `pcg32_advance`: skip ahead without drawing.
```

The same applies to members and parameters. "Position in the sequence. Every
draw moves it forward." serves a caller better than a description of how the
position is stored.

## Explain parameters in prose

Explain parameters in prose, not in `@param` or `@returns` tags. WESL doc
comments are Markdown with no parameter tags, and `fisher doc` already shows
each function's signature, so repeating names and types adds nothing. Give
every parameter whose meaning is not obvious from its name a sentence saying
what it is, its units or range, and how it relates to the other parameters.
For example, `remap` says that `in_a` maps to `out_a` and `in_b` to `out_b`,
and `add_carry` says what to pass as `carry_in` for the first word. The
operands of `midpoint(a, b)` need no sentences of their own.

## Put code terms in backticks

Wrap anything a reader could type into a shader in backticks. This applies to
every comment in a template: `//!`, `///`, ordinary `//`, and Jinja `{# #}`
comments, in library and test files alike.

Backtick these:

- Type names: `f32`, `vec3u`, `vec2<bool>`, `mat4x4f`, `atomic<u32>`.
- Names of functions, constants, parameters, struct members, modules, and
  files: `div_ceil_u32`, `WORKGROUP_SIZE`, `carry_in`, `ctx.index`,
  `fisher::math::consts`, `docs/compute_config.md`. Family names without a
  type suffix count too, such as `div_ceil`.
- WGSL and WESL builtins, keywords, attributes, and feature flags used as code:
  `bitcast`, `select`, `@must_use`, `public import`, `subgroups`.
- Values a caller passes or receives, and code expressions: `0`, `true`,
  `-0.0`, `0xFFFFFFFF`, `n = 4`, `amount % 32`, `floor(log2(value))`, `0..=31`.
  An exact value a caller can pass or receive is backticked even when it is a
  long decimal, such as `0.99999994`.
- Bit positions, which a reader uses in shifts and masks: "bits `0` to `15`",
  "sign in bit `31`".
- Expressions that contain a parameter or other identifier, even when they
  read like mathematics: `2^count`, `dims - 1`, `2^21 * step`.
- Template expressions that render to any of the above: `` `{{ t.wgsl }}` ``,
  `` `{{ t.min }}` ``.

Leave these as plain text:

- Purely numeric mathematical quantities and bounds, however they are spelled:
  2^32, 2^-126, "wraps modulo 2^32", "within 2.5 ULP", "in [-1, 1]". When a
  power of two is paired with the value a caller sees, backtick only the
  value: "above 2^31 = `2147483648`".
- Approximate decimals given for a mathematical quantity: "about 5.96e-8",
  "about 3.4e38".
- Counts and sizes with a unit: "32 bits", "four bytes", "128 invocations",
  "a 16-byte stride", "32-bit words".
- Numbers written as words, and ordinary words that happen to match an
  identifier: "returns zero", "a positive value", "the divisor's sign". Use
  backticks only when the sentence names the parameter itself: "the sign of
  `divisor`".
- Proper names and standards: WGSL, IEEE-754, NaN, ULP, Naga, PCG.
- Licence notices and text quoted from an upstream source. Keep them verbatim.

The `variant(...)` and `scratch(...)` helpers write their own tag lines; do
not add backticks to those. The same convention applies to this guide and to
Rust doc comments in the tooling, except the command descriptions in
`src/cli.rs`, which `fisher --help` prints as plain text.

## Describe current behavior

Keep documentation about the current behavior. Fisher is in greenfield
development: update examples and contracts when behavior changes instead of
adding migration notes. Planned work belongs in the [roadmap](../dev/roadmap.md).
