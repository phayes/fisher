# Naga: `select` on a constant condition returning an override `let` fails specialization

Naga 30.0.2 rejects a valid shader when it specializes pipeline overrides. The
shader binds an override expression to a `let`, then passes that `let` to a
`select` whose condition is a constant, so that the `let` is the chosen value.
Parsing and validation succeed; `process_overrides` then fails with:

```text
Function [0] 'f' is invalid: Expression [N] can't be introduced - it's already in scope
```

wgpu calls `process_overrides` when it creates a compute pipeline, so the error
appears at pipeline creation for every override value.

This is on the [known issues](../../../known_issues.md#select-on-an-override-let-in-naga)
page.

## Status

- **Last reproduced:** 2026-12-01, Naga 30.0.2 (the version in `Cargo.lock`),
  with [`repro.rs`](repro.rs) and [`minimal.wgsl`](minimal.wgsl). Naga alone,
  no GPU needed.
- **Fix version:** none known.
- **Reported:** not separately. It matches the open upstream issue
  [gfx-rs/wgpu#7793](https://github.com/gfx-rs/wgpu/issues/7793), "`process_overrides`
  may produce invalid `Emit` statements". A draft comment adding this case is in
  [`../naga-select-override-upstream.md`](../naga-select-override-upstream.md),
  not yet posted.
- **Effect on Taadle:** none on the library. One test,
  `test_histogram_{16,256,lanes}_counts_in_sequence` in
  `src/shaders/compute/workgroup/histogram_accumulate.test.wesl.j2`, writes the
  override expression inside each `select` instead of binding it to a `let`.

## Reduced shader

[`minimal.wgsl`](minimal.wgsl):

```wgsl
@id(0) override W: u32 = 4u;
@group(0) @binding(0) var<storage, read_write> out: array<u32, 8>;

fn f() -> bool {
    let evens = (W + 1u) / 2u;
    let one_bin = 15u == 0u;
    return out[2] == select(evens, 0u, one_bin);
}

@compute @workgroup_size(1)
fn main() {
    out[0] = u32(f());
}
```

## Which shapes fail

[`repro.rs`](repro.rs) runs six variants through `process_overrides`:

| Case | Shape | Result |
| --- | --- | --- |
| A | The original test: several `let`s; the override `let` is the reject arm of one `select` and the accept arm of another | Fails |
| B | Override `let` as the reject arm, with a runtime `let` declared just before it | Passes |
| C | Override `let` as the reject arm, chosen by a constant `false` | Fails |
| D | Override `let` as the accept arm, chosen by a constant `true` | Passes |
| E | As C, with the `let` also used directly | Fails |
| F | As C, with the override expression written inside the `select` | Passes |

B and D passing shows the failure depends on where the folded expressions fall
in the function's expression arena, not on the arm alone.

## Cause

During `process_overrides`, constant evaluation folds the `select` with a
constant condition to the handle of its chosen argument
(`ConstantEvaluator::select`, `naga-30.0.2/src/proc/constant_evaluator.rs`,
around lines 3587–3608). When that argument is the override `let`, which
already has its own `Emit`, the result is a handle that is already in scope.

`process_overrides` then rebuilds each `Statement::Emit` range from its first
and last mapped handles only (`naga/src/back/pipeline_constants.rs`). Because
the folded `select` now maps to the earlier, already-emitted `let`, the
rebuilt range reaches back over it, and the validator sees the `let`'s
expression emitted twice. Upstream issue #7793 describes the same range
adjustment with other folds (`AccessIndex` on a `Splat`) and proposes
recording the newly appended handles for each original expression instead.

## How to work around it

Don't bind an override expression to a `let` that a constant-condition
`select` may return. Write the expression inside the `select`, as case F does,
or make the condition depend on a runtime value.
