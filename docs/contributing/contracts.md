# Writing shader contracts

A caller should be able to use a Nibe function correctly without reading its
implementation.

Document supported types, parameter meanings, valid inputs, and result
ownership. State whether vectors operate component by component. Explain
failure or out-of-domain behavior where the function defines it; otherwise,
state a precondition. Do not imply that a precondition is checked at runtime
unless it actually is.

## State only what differs from the default

Unless its documentation says otherwise, a Nibe function:

- is invocation-local,
- is available in every shader stage,
- uses no buffers, textures, atomics, or workgroup storage, and
- accepts every value of its parameter types, except that NaNs and
  infinities are outside the supported input domain of every floating-point
  parameter, and
- follows the [library-wide floating-point rules](../floating_point.md):
  nonzero inputs and input differences from 2^-60 to 2^60 in magnitude are
  supported, fast math may change the last few bits and threshold choices
  within rounding, and subnormals may be treated as zero.

Do not restate these defaults on each function: leave out lines such as
“Invocation-local; available in all shader stages. Uses no shared resources.”,
“Accepts any `value`.”, “NaNs and infinities are outside the supported
input domain.”, a magnitude limit of 2^±60 or wider, and “Values below 2^-126
may be flushed to zero.” Document a scope, stage
restriction, resource, or precondition when a function departs from the
default. When a parameter accepts every value but some values behave
specially, such as a shift amount of `32` or more, describe that behavior.

Collectives also don't restate:

- scratch bank use, which the `scratch(...)` tag documents;
- that back-to-back calls are safe;
- how to enable `subgroups` and its limits, which
  [compute configuration](../compute_config.md) documents. Mention the feature
  only when it changes the result.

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
collective; compute stage only” or “invocation-local; compute stage only.”
Check the operations used by the implementation and its callees before making
that claim. Also name optional capabilities and how callers enable them.

### Participation and workgroup configuration

For a collective, explain whether calls and surrounding loops must be uniform
across the subgroup or workgroup. Specify lane numbering, workgroup dimensions,
minimum or maximum sizes, and any power-of-two or divisibility requirements.
Make clear whether a size is a pipeline override or a hardware property.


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

When a function declares its own workgroup variable, state both its size and
what it counts toward the device limit. WebGPU rounds each workgroup variable
up to a multiple of 16 bytes when it checks a pipeline against
`maxComputeWorkgroupStorageSize`, so a 4-byte variable counts as 16.

For **aliasing**, say whether input, output, and scratch may overlap, including
partial overlap. If in-place operation is supported, describe its limits and
how concurrent accesses remain safe. Do not leave overlap behavior implicit.

## Storage the caller owns

Some data structures, such as bitsets and hash tables, live in buffers that
the caller declares. Nibe functions can't take a pointer to storage until
Naga supports WGSL's `unrestricted_pointer_parameters` language feature. Until
then, Nibe offers value-level helpers for these structures:

- Helpers take and return plain values: buffer indices, masks, probe
  positions, row ranges, or the next value to try in a compare-exchange loop.
- The caller declares the buffer and binding and does every load, store, and
  atomic.

Write helpers so that later functions taking a storage pointer can be built
from them. A future complete insert should be a loop around the same helpers a
caller uses today, so both agree on where every key and bit lives.

Each module of such helpers documents what the caller needs to lay out and
share the storage correctly:

- **Layout, in words.** Units (`u32` words, entries, or bits), where each item
  lives, and what an offset parameter is measured from. A caller should be able
  to size and initialize the buffer from this alone.
- **Reserved values.** Each sentinel as a public constant, what it marks, how
  the caller initializes storage with it, and which inputs must never equal it.
- **Arithmetic limits.** The overflow precondition on every offset or count.
- **The caller's synchronization.** Which accesses must be atomic, which may
  run concurrently, how a retry loop makes progress, and when results become
  visible to other invocations. Follow the [atomics](#describe-every-resource-the-caller-must-provide)
  guidance above: a successful exchange doesn't publish other writes.

Give each module a short example of the caller's loop. This one inserts a key
into an open-addressing hash table with `nibe::collections::hash_probe`:

```wesl
import nibe::collections::hash_probe::{
    probe_empty_key,
    probe_entry_offset,
    probe_first,
    probe_next,
};
import nibe::hash::integer::lowbias32_u32;

@group(0) @binding(0) var<storage, read_write> table: array<atomic<u32>>;

// Adds `key` to a table of `capacity` one-word entries starting at `offset`.
// Returns false if the key was present or the table is full.
fn insert(offset: u32, capacity: u32, key: u32) -> bool {
    var slot = probe_first(lowbias32_u32(key), capacity);
    var probes = 0u;
    while (probes < capacity) {
        let at = probe_entry_offset(offset, slot, 1u);
        let claim = atomicCompareExchangeWeak(&table[at], probe_empty_key, key);
        if (claim.exchanged) { return true; }
        if (claim.old_value == key) { return false; }
        // A weak exchange can fail spuriously: retry the same entry.
        if (claim.old_value != probe_empty_key) {
            slot = probe_next(slot, capacity);
            probes++;
        }
    }
    return false;
}
```

The helpers compute where to look; the loop owns the atomics, the retry on a
spurious failure, and the bound on probes.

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

NaNs and infinities are outside the supported domain by default, so don't say
so on each function or module. Describe NaN or infinity behavior only when a
function handles them in a way its purpose doesn't make obvious, such as the
sentinel keys of `encode_ordered`.

#### Supported magnitudes

Every function supports nonzero inputs, and nonzero differences between inputs,
from 2^-60 to 2^60 in magnitude. In that range a product of two values stays
normal and a sum of a few such products stays finite. Check that your function
meets this default, and document a limit only when it is narrower: typically a
function that multiplies three or more inputs, such as a 3×3 determinant, or
converts positions to `i32` cells. Also document a limit on a computed result
that supported inputs can still break, such as “The weights must stay finite,
which a point far from a nearly degenerate triangle can exceed.” State a wider
range only when supporting it is the function's purpose, as for `hypot`.

Describe how a function behaves when a computed value, such as a length or an
area, falls below a threshold, even when that threshold is below 2^-60. Don't
describe behavior that occurs only for inputs outside the default range.

For bit encodings, distinguish properties of stored integer bit patterns from floating-point arithmetic on those patterns.

#### Subnormals and the sign of zero

Do not promise that an `f32` keeps a subnormal value or the sign of a zero. A
value that is exact as a `u32` bit pattern stops being exact once it is an
`f32`: an implementation may flush a subnormal to zero, including the result of
`bitcast<f32>` itself, and may treat positive and negative zero
interchangeably.

The library-wide rules already say this, so don't repeat generic lines such as
“Values below 2^-126 may be flushed to zero.” Mention subnormals only when they
change a result in a way the general rule doesn't make obvious: a bit encoding,
a fallback choice, or a value treated as zero by design.

Write contracts accordingly:

- Promise exact bits only for normal values. For a subnormal, state the
  permitted outcomes: the value itself or a zero. For a zero, either sign.
- Guarantee a relation between two results, such as ordering, only when it
  holds for every permitted outcome of both.
- When exact handling of every bit pattern matters, take or return the bits as
  `u32` (or the matching vector), as `is_nan_bits_u32` does, and say that the
  `f32` variant classifies whatever bits the implementation holds.

## Record known issues in two places

A known issue is platform behavior that makes a correct function miss its
contract: a compiler or driver defect, or a host setting such as fast math.
When you find one, record it twice.

- **On the function.** Add a "Known issue" paragraph to the doc comment of
  every affected function, so it appears in the generated reference. 
- **On the known issues page.** Add or extend the entry in
  [`docs/known_issues.md`](../known_issues.md). 

Fast math is the exception for most functions: the
[library-wide rules](../floating_point.md) already say that
it can change the last few bits, void ULP bounds, and change a threshold choice
for inputs within rounding of the threshold. Record a fast-math issue only when
its effect is larger:

- a guarantee stronger than a few ULP is lost, such as `hypot`'s overflow
  protection or the one-cell bound of `grid_cell`;
- the result of a test or an integer result can change, such as `approx_eq`
  matching values that differ, `round_to_multiple` landing one multiple away,
  or `point_in_triangle` for a point near an edge;
- a result can overflow where the source order cannot.
