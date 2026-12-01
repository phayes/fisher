# Writing shader contracts

[Contributor guide](index.md)

A caller should be able to use a Fisher function correctly without reading its
implementation. Put the public contract in `///` comments on the function;
use `//!` for module-level explanations and `//` for implementation details.
Start with what the operation returns or changes, then explain its requirements
in ordinary prose. Keep requirements close to the function even when a module
introduction supplies the broader context.

Document supported types, parameter meanings, valid inputs, and result
ownership. State whether vectors operate component by component. Explain
failure or out-of-domain behavior where the function defines it; otherwise,
state a precondition. Do not imply that a precondition is checked at runtime
unless it actually is.

Explain parameters in prose, not in `@param` or `@returns` tags. WESL doc
comments are Markdown with no parameter tags, and `fisher doc` already shows
each function's signature, so repeating names and types adds nothing. Give
every parameter whose meaning is not obvious from its name a sentence saying
what it is, its units or range, and how it relates to the other parameters.
For example, `remap` says that `in_a` maps to `out_a` and `in_b` to `out_b`,
and `add_carry` says what to pass as `carry_in` for the first word. The
operands of `midpoint(a, b)` need no sentences of their own.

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

## Describe execution scope separately from shader stage

Classify an operation by who must cooperate:

- An **invocation-local** function can be called by one invocation without
  requiring other invocations to participate. It may still access resources or
  perform atomics, so this classification alone does not mean it is pure.
- A **subgroup collective** combines or exchanges values within a subgroup.
  Specify which lanes must participate, how inactive lanes are treated, which
  lanes receive a valid result, and any subgroup-size assumptions.
- A **workgroup collective** requires cooperation within one workgroup.
  Specify whether every invocation must call it, the required call order and
  uniform control flow, and which invocations receive the result.
- A **device-wide algorithm** spans workgroups. Document its kernels and the
  host steps that connect them, including temporary storage and dispatch
  ordering. Do not present a multi-dispatch algorithm as a self-contained
  shader function.

Record shader-stage restrictions independently: for example, “workgroup
collective; compute stage only” or “invocation-local; all shader stages.”
Check the operations used by the implementation and its callees before making
that claim. Also name optional capabilities and how callers enable them.

### Participation and workgroup configuration

For a collective, explain whether calls and surrounding loops must be uniform
across the subgroup or workgroup. Specify lane numbering, workgroup dimensions,
minimum or maximum sizes, and any power-of-two or divisibility requirements.
Make clear whether a size is a pipeline override or a hardware property.

Use the shared configuration and validation helpers described in
[compute configuration](../compute_config.md). A function that needs only the
total should not require a particular dimensional shape. Require a power of
two only when the algorithm depends on it.

Inactive logical elements are different from invocations that do not
participate. For a sum, excess invocations can contribute zero while still
calling the collective. This complete entry point sums 50 contributions with
a host-configured workgroup size of 64:

```wesl
public import fisher::compute_config::WORKGROUP_SIZE;
import fisher::compute_config::WorkgroupContext;
import fisher::math::reduction::workgroup::reduce_sum_u32;

@group(0) @binding(0) var<storage, read_write> sums: array<u32>;

@compute @workgroup_size(WORKGROUP_SIZE)
fn main(ctx: WorkgroupContext) {
    let total = reduce_sum_u32(select(0u, 1u, ctx.index < 50u), ctx);
    if ctx.index == 0u {
        sums[0] = total;
    }
}
```

For this example, bind at least one `u32` output element and dispatch exactly
one workgroup. All 64 invocations reach the reduction; only the output write
is conditional. Putting the reduction inside `if ctx.index < 50u` or returning
from excess lanes first would violate its participation contract. With input
buffers, also guard out-of-range loads before the collective; `select` is not
a substitute for a bounds check around a load.

### Synchronization and scratch reuse

Name the memory being synchronized and the scope of that synchronization.
Describe barriers performed inside the function and barriers the caller must
provide. State when results become available to other participants and when
scratch can be reused.

For example, an appropriate contract for `reduce_sum_u32` is:

```wesl
/// Returns the sum to every invocation in the workgroup, modulo 2^32.
/// Workgroup collective; compute stage only.
/// All invocations must call in workgroup-uniform control flow, passing their
/// entry-point `WorkgroupContext` unchanged. Logical padding must contribute zero.
/// Requires a positive `WORKGROUP_SIZE` equal to the entry point's total
/// invocations. Supports one invocation and non-power-of-two sizes.
/// Internal workgroup barriers synchronize scratch reads and writes. A final
/// barrier permits sequential calls to reuse it; overlapping use is unsupported.
/// @scratch 1a
```

The `@scratch 1a` tag, written in the template as `{{ scratch("1a") }}`, makes
reference documentation name the exact `fisher::scratch::scratch_1a` allocation
and its size.

Fisher collectives share size classes in `fisher::scratch`. Each class has two
independent banks: `scratch_1a`/`scratch_1b`, `scratch_2a`/`scratch_2b`, and
`scratch_4a`/`scratch_4b`. These hold one, two, and four 32-bit words per lane,
as `u32`, `vec2<u32>`, and `vec4<u32>` arrays of `WORKGROUP_SIZE` elements.
There is no three-word class because `vec3<u32>` has a 16-byte array stride;
three-word values use the four-word class. Store other 32-bit types with
`bitcast<u32>` (or the matching vector) and load with `bitcast<T>` to preserve
their bits, including negative zero and subnormals.

An entry point pays only for banks it statically uses. All current reductions
share `scratch_1a`; retaining both `scratch_1a` and `scratch_1b` costs eight bytes
per invocation. Subgroup reductions use only the prefix of the same bank;
they do not shrink it or allocate another array, but they add 4 bytes of
private workgroup storage per entry point. Pass the entry-point
`WorkgroupContext` unchanged and compile it and the collective with the same
`subgroups` flag. Subgroup mode requires a 1D workgroup with the pinned Naga
toolchain; the baseline supports all dimensional shapes. Neither mode needs a
fixed subgroup size. Floating-point results may differ between modes.

### Internal bank ownership and nested calls

Scratch is private to Fisher's implementations. Application code must allocate
its own workgroup storage; callers do not choose banks through public function
arguments or bank-specific function variants. Contributors assign banks by
examining simultaneously live state in the call graph:

- Leaf collectives use bank **a** of the smallest class that fits.
- A parent that retains state while calling a collective using that allocation
  uses bank **b**. Check every bank the callee uses, including transitively.
- Helpers intentionally operating on their parent's state share its bank;
  independent collectives must not overwrite a bank whose contents the parent
  still needs.
- Sequential phases and sibling calls can reuse a bank after its last read and
  reuse barrier. Call depth alone does not consume a bank.

For example, a future scan can retain intermediate state in `scratch_1b`, call
`reduce_sum_u32` (which uses `scratch_1a`), then continue reading `scratch_1b`.
The scan declares `{{ scratch("1a", "1b") }}`. Retaining that state in
`scratch_1a` instead is invalid: the reduction may overwrite it, and inserting
barriers cannot preserve overwritten data.

There are currently two banks per size class. If an algorithm needs another
simultaneously live allocation, we can expand to **c**, then further banks as
needed. Add the bank declarations in `src/shaders/scratch.wesl.j2`, update
`src/scratch.rs`'s recognized arrays and diagnostics, and extend allocation,
validation, documentation, and nested-composition tests. Regenerate shaders
and the reference. Do not silently wrap back to a live bank. First consider
whether finishing a phase or retaining a few invocation-local values permits
reuse without an additional allocation.

Every scratch user must follow these rules:

1. Call from workgroup-uniform control flow. WGSL's uniformity analysis
   enforces this through calls to functions containing barriers.
2. Document the layout for each stage. A per-invocation stage uses element
   `ctx.index`; a subgroup stage elects one writer for element `ctx.subgroup_id`.
   Initialize every element that will be read, separate cross-invocation reads
   and writes with barriers, and never read the unused tail of an allocation.
3. End every path that accesses scratch with a `workgroupBarrier()` after the
   last scratch read, including when handing a bank to an independent callee.
   Because every owner releases its bank this way, the next owner needs no
   leading barrier. Helpers sharing an owner's state may rely on that owner's
   synchronization; the owning function must satisfy the complete contract.
4. Never retain intermediate state across an independent call that uses the
   same bank, directly or transitively. Reinitialize a released bank before
   reading it again. State in a disjoint bank may survive the call.
5. Use the smallest class that fits and document exact banks with `scratch(...)`.
   `fisher check` requires each public function's tag to list exactly the banks
   it reaches directly or through calls, in both subgroup modes. This checks
   resource declarations, **not lifetime safety or barrier placement**; review
   ownership and test nested behavior separately. See
   [documenting function families](templates.md#document-function-families).

Device limits must cover the banks an entry point uses as well as the
caller's own workgroup storage.

A workgroup barrier is not a device-wide rendezvous. For an algorithm spanning
workgroups, specify the host-side dependency between dispatches rather than
assuming a barrier or a spinning flag can synchronize all workgroups. See the
[WGSL memory model](https://www.w3.org/TR/WGSL/#memory-model).

## Describe every resource the caller must provide

A resource contract should let a caller allocate and bind the right storage
without inspecting indexing expressions. Cover the resources the function
uses directly and any requirements inherited from its callees.

For **buffers**, name the address space and access mode, element or struct
type, field offsets where relevant, alignment, array stride, required length,
and indexing convention. Say whether sizes are measured in bytes or elements.
Use WGSL layout rules when defining host representations; do not infer layout
from a host-language struct or a type's component count. Link to the
[WGSL layout rules](https://www.w3.org/TR/WGSL/#memory-layouts) when the layout
is part of the API.

For **textures**, specify dimensions, sample type or storage format, access
mode, mip and array-layer assumptions, and any sampler requirements. Explain
coordinate conventions and behavior at boundaries. If filtering or format
conversion affects the result, include it in the numerical contract.

For **atomics**, state the atomic type, initial value, meaning of each update,
returned value, overflow behavior, and which invocations may access the
location concurrently. WGSL atomics have relaxed ordering: updating a flag
does not by itself publish unrelated writes. Describe the synchronization
protocol explicitly, including retry or progress assumptions for a loop. See
[atomic built-in functions](https://www.w3.org/TR/WGSL/#atomic-builtin-functions).

For **scratch and lifetime**, identify who allocates, initializes, and owns the
storage. State its size formula, alignment, and how long its contents must
survive. Explain when the caller may clear, reuse, or release it. Distinguish
module-owned workgroup storage from host-provided temporary buffers.

For **aliasing**, say whether input, output, and scratch may overlap, including
partial overlap. If in-place operation is supported, describe its limits and
how concurrent accesses remain safe. Do not leave overlap behavior implicit.

### Example: a device-wide sum contract

A proposed multi-dispatch sum could specify: the first dispatch reads `N`
contiguous `u32` elements and writes one partial sum per workgroup. For
workgroup size `W`, the host allocates `ceil(N / W)` partial elements, each
four bytes with four-byte alignment. Input and partial storage must not
overlap. Each workgroup initializes its own output; no initial clear is needed.

The contract would then explain that the host schedules another dispatch over
the partials, repeating until one value remains. Each dispatch must observe
the preceding writes through the host API's synchronization rules. Two
alternating temporary buffers must remain alive until their submitted uses
complete. It must also define the empty-input case, such as producing zero
without dispatching. These are parts of the algorithm's API, even though they
are not expressed in a WESL function signature.

This is a contract example, not an implemented Fisher device-wide sum. Keep
host orchestration independent of the portable shader primitives.

## Define numerical behavior precisely

### Integers

State whether arithmetic wraps, saturates, or requires inputs that avoid
overflow. For division, specify the rounding direction, divisor restrictions,
and behavior at the signed minimum divided by `-1`. For vector operations,
apply those conditions to every component.

Preserve edge-case tests when refactoring. Include zero, one, minimum and
maximum values, overflow boundaries, exact and inexact quotients, and all
relevant sign combinations. Signed division needs explicit coverage of the
minimum value and negative divisors. If zero divisors are excluded by the
contract, test the valid boundary cases without promising a result for zero.
Use independent expected values or properties whose own arithmetic is valid;
a reference expression that overflows accidentally can hide the same bug.

For example, `div_ceil_u32` should return `1431655765u` for
`4294967295u / 3u`. This catches the overflow in the usual
`(value + divisor - 1u) / divisor` shortcut. Signed variants also need a case
for `(-2147483647i - 1i) / -1i`, whose documented result is the signed minimum.

### Floating point

Define an input domain and an accuracy expectation. Address cancellation,
overflow, underflow, signed zero, and reduction order where they matter. Finite
inputs alone do not ensure finite intermediate results; state any magnitude
constraints the algorithm needs.

Base claims on [WGSL floating-point evaluation](https://www.w3.org/TR/WGSL/#floating-point-evaluation),
not a blanket assumption of IEEE-754 behavior. WGSL's finite-math assumptions
allow implementations to assume runtime operands and results are finite;
NaN propagation and infinity behavior are not general portable guarantees.
Non-finite constant and override results cause creation errors. Subnormals may
be flushed to zero, and expression transformations can affect rounding.

If NaNs or infinities are outside the supported domain, say so. If a function
claims to handle them, justify that claim for the specific operations and
supported implementations. A test passing on one GPU does not establish a
portable guarantee. For bit encodings, distinguish properties of stored
integer bit patterns from floating-point arithmetic on those patterns.

#### Subnormals and the sign of zero

Do not promise that an `f32` keeps a subnormal value or the sign of a zero. A
value that is exact as a `u32` bit pattern stops being exact once it is an
`f32`: an implementation may flush a subnormal to zero, including the result of
`bitcast<f32>` itself, and may treat positive and negative zero
interchangeably. Using only `bitcast` and integer operations inside a function
does not avoid this, because the `f32` argument or return value is still an `f32`.
Separate expressions need not make the same choice, so observing that a value
survived in one place says nothing about another.

Write contracts and tests accordingly:

- Promise exact bits only for normal values. For a subnormal, state the
  permitted outcomes: the value itself or a zero. For a zero, either sign.
- Guarantee a relation between two results, such as ordering, only when it
  holds for every permitted outcome of both.
- When exact handling of every bit pattern matters, take or return the bits as
  `u32` (or the matching vector), as `is_nan_bits_u32` does, and say that the
  `f32` variant classifies whatever bits the implementation holds.
- In tests, keep exact expectations for normal values and for integer-typed
  variants. For subnormals and zeros passed through `f32`, accept each permitted
  outcome using literal expected values. Do not derive the expectation from
  the function under test or from a separate probe of whether the bits
  survived.
- Build non-finite and subnormal test inputs from bits at runtime, for example
  through a helper that takes the `u32` as a parameter; a constant `bitcast`
  to a non-finite value can be rejected when the shader is created.

`bits/float/classify.test.wesl.j2` and `bits/float/ordered.test.wesl.j2` show
these patterns.

Choose test inputs and tolerances that support the stated accuracy. Explain
why the tolerance is appropriate; do not loosen it merely to silence a
failure. A tree reduction can differ from a sequential CPU sum because its
addition order differs. Test cancellation and mixed magnitudes, and compare
against an independent reference with an appropriate error allowance. See
[floating-point comparisons](testing.md#floating-point-comparisons) for the
test runner's exact comparisons and explicit tolerance helpers.

## Test the contract as well as the result

Exercise every supported specialization and the meaningful boundaries of its
requirements. Collective tests should include size one, odd sizes where
supported, logically partial groups, result visibility on all promised lanes,
and repeated calls that reuse scratch. Add dimensional or resource-binding
fixtures when the contract depends on entry-point setup. The
[testing guide](testing.md#testing-a-workgroup) explains the current workgroup
configurations and how to write these tests.

Compilation establishes that code is accepted by the selected toolchain; GPU
execution supplies evidence about behavior on the tested adapter. Keep both
kinds of evidence, and describe their scope accurately.

## Record known issues in two places

A known issue is platform behavior that makes a correct function miss its
contract: a compiler or driver defect, or a host setting such as fast math.
When you find one, record it twice.

- **On the function.** Add a "Known issue" paragraph to the doc comment of
  every affected function, so it appears in the generated reference. Name the
  platform, say what the caller will see, and link to the entry on the
  [known issues](../known_issues.md) page. Keep the contract itself unchanged:
  it states what the function promises, and the note states where a platform
  breaks that promise.
- **On the known issues page.** Add or extend the entry in
  [`docs/known_issues.md`](../known_issues.md). Give the platforms and versions,
  the cause, the status, and a table of every affected function with its
  impact. Say for each function whether a failure was observed or only
  inferred from the operations it uses.

Do not work around the defect in the function, weaken its contract, or change a
test's expected value to match the faulty platform. Keep the correct test and
report the failing run with the adapter it failed on. Whether to add a
workaround is a separate decision to raise before writing one.

When a new function uses an operation named in an existing entry, such as
`u32` division, add the function to that entry and add the note to its doc
comment. Remove an entry, and the notes that point to it, once the affected
platform versions are no longer supported.
