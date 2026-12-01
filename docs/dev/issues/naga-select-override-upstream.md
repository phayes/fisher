# Draft upstream comment: `select` folding to an override `let` in `process_overrides`

Draft comment for [gfx-rs/wgpu#7793](https://github.com/gfx-rs/wgpu/issues/7793),
"`process_overrides` may produce invalid `Emit` statements".
**Not yet posted.**

Upstream state, checked 2026-12-01:

- #7793 is open. Its latest comment (2026-11-24) reproduces the bug on Naga
  30.0.1 with an `AccessIndex` fold and proposes a fix in
  `naga/src/back/pipeline_constants.rs`.
- The latest Naga release on crates.io is 30.0.2.
- No issue mentions `select` in this context. Searched for
  "ExpressionAlreadyInScope" and "select override already in scope".

The investigation is in
[`naga-select-override-let/README.md`](naga-select-override-let/README.md).

## Comment

Another fold that hits this: a `select` with a constant condition that returns
a `let` bound to an override expression. Naga 30.0.2, any value for `W`:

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

Parsing and `Validator::validate` succeed. `process_overrides` with `W` set
fails with:

```text
Function [0] 'f' is invalid: Expression [N] can't be introduced - it's already in scope
```

`ConstantEvaluator::select` returns the handle of the chosen argument, which
here is the already-emitted `evens`, so the adjusted `Emit` range stretches back
over it, as in the `AccessIndex` case above. Writing `(W + 1u) / 2u` inside the
`select` instead of through the `let` avoids it. With the accept arm and a
constant `true`, or with a runtime `let` declared before `evens`, it passes,
which fits the range explanation.
