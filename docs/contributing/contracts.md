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
/// entry-point WorkgroupContext unchanged. Logical padding must contribute zero.
/// Requires a positive WORKGROUP_SIZE equal to the entry point's total
/// invocations. Supports one invocation and non-power-of-two sizes.
/// Internal workgroup barriers synchronize scratch reads and writes. A final
/// barrier permits sequential calls to reuse it; overlapping use is unsupported.
/// @scratch 1
```

The `@scratch 1` tag, written in the template as `{{ scratch(1) }}`, makes the
reference say that the function uses one word (4 bytes) per invocation of the
shared `fisher::scratch::scratch_1` array.

Fisher collectives do not declare their own workgroup arrays. They share the
size classes in `fisher::scratch`: `scratch_1`, `scratch_2`, and `scratch_4`
hold one, two, and four 32-bit words per lane, as `u32`, `vec2<u32>`, and
`vec4<u32>` arrays of `WORKGROUP_SIZE` elements. Store other 32-bit types with
`bitcast<u32>` and load them with `bitcast<T>`; bitcast preserves every bit,
including negative zero and subnormals. There is no three-word class, because
`vec3<u32>` has a 16-byte stride in arrays; three-word values use `scratch_4`.
An entry point pays only for the classes it statically uses, so calling
reductions of several types or operations costs one `scratch_1` allocation.
Subgroup reductions use only the prefix of that same allocation; they do not
shrink it or allocate a separate array. Pass the entry-point `WorkgroupContext`
unchanged and compile it and the collective with the same `subgroups` flag.
The subgroup mode requires a 1D workgroup with the pinned Naga toolchain;
the baseline supports all dimensional shapes. Neither mode needs a fixed
subgroup size. Floating-point results may differ between modes.

Every scratch user must follow these rules:

1. Call from workgroup-uniform control flow. WGSL's uniformity analysis
   enforces this through calls to functions containing barriers.
2. Document the layout for each stage. A per-invocation stage uses element
   `ctx.index`; a subgroup stage elects one writer for element `ctx.subgroup_id`.
   Initialize every element that will be read, separate cross-invocation reads
   and writes with barriers, and never read the unused tail of an allocation.
3. End every path that accesses scratch with a `workgroupBarrier()` after the
   last scratch read. The compiler
   cannot check this rule. Because every user ends with a barrier, no user
   needs a leading barrier.
4. Never keep intermediate scratch state across a call to another collective;
   that call may overwrite any class.
5. Use the smallest class that fits, and document the classes with the
   `scratch(...)` template helper, which generates the size sentence in the
   reference. `fisher check` fails when a public function's tag does not list
   exactly the classes it uses, directly or through calls. See
   [documenting function families](templates.md#document-function-families).

Device limits must cover the classes an entry point uses as well as the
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
