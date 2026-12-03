# Naga: a constant struct field passed to a function fails specialization

Naga 30.0.2 rejects a valid shader when it specializes pipeline overrides. A
function binds a constant struct to a `let` and passes one of its fields to a
user function, in a module that uses an override. Parsing and validation
succeed; `process_overrides` then fails with:

```text
Function [1] 'matches' is invalid: Call to [0] is invalid: Argument 0 expression is invalid:
Used by a statement before it was introduced into the scope by any of the dominating blocks
```

wgpu calls `process_overrides` when it creates a compute pipeline, so the error
appears at pipeline creation for every override value.

This is on the
[known issues](../../../known_issues.md#constant-struct-field-passed-to-a-function-in-naga-process_overrides)
page.

## Status

- **Last reproduced:** 2026-12-02, Naga 30.0.2 (the version in `Cargo.lock`),
  with [`repro.rs`](repro.rs) and [`minimal.wgsl`](minimal.wgsl). Naga alone,
  no GPU needed.
- **Fix version:** none known.
- **Reported:** already covered upstream. The latest comment on
  [gfx-rs/wgpu#7793](https://github.com/gfx-rs/wgpu/issues/7793), "`process_overrides`
  may produce invalid `Emit` statements", describes the same mechanism for an
  `AccessIndex` that folds back to an earlier handle, including the
  `NotInScope` error, and proposes a fix. No separate report is planned.
- **Effect on Nibe:** none on the library. One test helper,
  `matches_last_lane_*` in `src/shaders/stats/workgroup_moments.test.wesl.j2`,
  gets its expected accumulator from a helper function instead of a struct
  literal.

## Reduced shader

[`minimal.wgsl`](minimal.wgsl):

```wgsl
@id(0) override W: u32 = 4u;
struct Pair { a: u32, b: f32 }
@group(0) @binding(0) var<storage, read_write> out: array<u32, 1>;

fn near(x: f32, y: f32) -> bool {
    return abs(x - y) < 0.5;
}

fn matches(actual: Pair) -> bool {
    let want = Pair(5u, 1.0);
    return near(actual.b, want.b);
}

@compute @workgroup_size(1)
fn main() {
    out[0] = u32(matches(Pair(W, 1.0)));
}
```

## Which shapes fail

[`repro.rs`](repro.rs) runs four variants through `process_overrides`:

| Case | Shape | Result |
| --- | --- | --- |
| A | The reduced shader above | Fails |
| B | As A, with the override not used anywhere in the module | Passes |
| C | As A, with the field compared using builtins instead of a user function | Passes |
| D | As A, with the struct returned by a helper function instead of a literal | Passes |

## Cause

Not traced through Naga's source here; the cases fit the mechanism described
upstream. Constant evaluation folds `want.b`, an `AccessIndex` on the constant
`Compose`, to the handle of the literal `1.0`, which comes before the expressions of the
statement that uses it. `process_overrides` rebuilds each `Statement::Emit`
range from its first and last mapped handles only
(`naga/src/back/pipeline_constants.rs`), so the range no longer covers the
expressions the call argument needs. Case D avoids the fold because the struct
is a call result, not a constant.
