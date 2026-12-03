# Writing collectives

[Contributor guide](index.md)

Nibe workgroup collectives share scratch storage. Choose banks so nested
calls preserve live state, and release each bank before another operation
reuses it.

Use the shared [workgroup configuration](../workgroup.md) for dimensions,
`WorkgroupContext`, and subgroup setup. Pass the entry-point context unchanged
and compile it and the collective with the same `subgroups` flag. Document
participation and result visibility in the [public contract](contracts.md).

## Choose scratch banks

`nibe_gpu::collectives::scratch` provides three size classes, each with independent **A**/**B** banks:

- `scratch_1a` and `scratch_1b`: one `u32` per invocation.
- `scratch_2a` and `scratch_2b`: one `vec2<u32>` per invocation.
- `scratch_4a` and `scratch_4b`: one `vec4<u32>` per invocation.

Separate banks let a function keep intermediate values while its dependencies
use scratch. If both used the same bank, a dependency could overwrite values
the caller still needs.

Assign banks starting from the dependencies: leaf collectives use **A**. A
function that keeps state while calling a dependency that uses **A** stores its
own state in **B**. Check indirect dependencies too. Use **A** when no dependency
needs that bank while your state is live; another call level alone does not
require **B**.

Adding **C** banks is optional. If a function needs to retain state while its
dependencies use both **A** and **B**, we can add **C**. First consider whether finishing
a phase or keeping a few values invocation-local would allow an existing bank
to be reused.

Each array has `WORKGROUP_SIZE` elements. Choose the smallest class that fits;
three-word values use the four-word class because `vec3<u32>` has a 16-byte
array stride. Use `bitcast` to store other 32-bit types. For floating-point
values, respect the [subnormal and signed-zero limits](contracts.md#subnormals-and-the-sign-of-zero).

Don't pass values between lanes through `scratch_2a` or `scratch_2b` for now.
On Apple Silicon, a lane that reads a two-word element another lane wrote can get
a wrong second word, in workgroups of 17 to 31 invocations; see
[known issues](../known_issues.md#two-word-workgroup-exchanges-on-apple-silicon).
Exchange such values one word at a time through a one-word bank instead, or pad
them into a four-word bank: four-word elements are
[not affected](../dev/issues/metal-vec2-threadgroup-exchange/README.md). Padding
doubles the memory but needs no extra barriers; the vector reductions and scans
use it. Each lane may still keep its own two-word value in its own slot.

An entry point pays for each bank it statically uses once. Both banks of a
class count separately. Device limits must cover these banks and any other
workgroup storage; see [workgroup integration](../workgroup.md#workgroupcontext-and-subgroups)
for subgroup storage costs and restrictions.

Banks are internal to Nibe. Application code allocates its own storage;
public callers do not select banks.

Public doc comments carry only the `scratch(...)` tag; see
[state only what differs from the default](contracts.md#state-only-what-differs-from-the-default).

## Preserve state across calls

Assign banks by simultaneous lifetimes, including transitive calls:

- Helpers operating on their parent's state may share its bank.
- Sequential phases and sibling calls may reuse a bank after its last read
  and release barrier. Call depth alone does not consume a bank.

For example, a parent can keep intermediate values in `scratch_1b`, call
`reduce_sum_u32` using `scratch_1a`, then read those intermediate values.
It declares `{{ scratch("1a", "1b") }}`. Keeping the parent values in
`scratch_1a` would let the reduction overwrite them; barriers cannot preserve
an overwritten value.

To add a bank, extend the declarations in
`src/shaders/collectives/scratch.wesl.j2`, the recognized banks in `src/scratch.rs`, and
the allocation, validation, documentation, and composition tests. Regenerate
shaders and the reference.

## Synchronize access and reuse

1. Call from workgroup-uniform control flow.
2. Describe the layout for each stage. A per-invocation stage uses `ctx.index`;
   a subgroup stage elects one writer for `ctx.subgroup_id`.
3. Initialize every element that will be read. Separate cross-invocation reads
   and writes with barriers, and never read the unused tail of an array.
4. End every path that accesses scratch with `workgroupBarrier()` after the
   last scratch read, including before handing the bank to an independent
   callee. This release lets the next owner start without a leading barrier.
5. Reinitialize a released bank before reading it again. State in a disjoint
   bank may survive the call.

Helpers sharing an owner's state may rely on that owner's synchronization.
The owning function must satisfy the complete protocol.

### Read shared values with `workgroupUniformLoad`

A barrier may only run where the compiler can prove every invocation reaches
it. A value read from workgroup memory with an ordinary load doesn't count as
the same everywhere, even when it is. Neither does any member of
`WorkgroupContext`.

Read a value with `workgroupUniformLoad` when it decides whether a barrier runs:

- The result a collective returns, because callers branch and loop on it.
- A count or flag that controls your own loop or branch around a barrier.
  One invocation writes it to a workgroup variable; all read it back.

Use an ordinary load for everything else.

- Follow it with `workgroupBarrier()` before the storage is reused, as in rule 4.
- Return the loaded value by itself. In a struct with per-invocation members,
  or replaced by an input parameter, it stops counting as uniform.

## Tune for 32-lane subgroups

When a subgroup path's performance depends on the subgroup size, for example a
cutoff between two algorithms, tune it for 32-lane subgroups, the size most GPUs
use. Results must stay correct for every subgroup size from 4 to 128; only the
speed may suffer at other sizes.

## Declare scratch banks

At the end of a public function's doc comment, list every bank it uses,
including through callees:

```jinja2
{{ variant("reduce_sum", type=t) }}
{{ scratch("1a") }}
```

`scratch("1a")` emits `/// @scratch 1a`. The helper accepts `1a`, `1b`, `2a`,
`2b`, `4a`, and `4b`, each at most once. Pass multiple banks as separate
arguments, as in `scratch("1a", "1b")`.

`nibe doc` reports the arrays and their words and bytes per invocation;
do not repeat these sizes by hand. `nibe check` requires tags to match the
banks reached directly or through calls in both subgroup modes.

This check validates declarations, not lifetimes or barriers. Test repeated
calls, shared-bank reuse, and preservation of parent state as described in
[testing a workgroup](testing.md#testing-a-workgroup).
