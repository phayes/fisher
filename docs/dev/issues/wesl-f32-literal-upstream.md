# Draft upstream issue: `f32` literals in `wesl` linked output

Draft issue for [webgpu-tools/wesl-rs](https://github.com/webgpu-tools/wesl-rs).
Not yet posted.

A search of that tracker on 2026-11-30 found no issue describing this. Two
related ones exist: #52 (open, a failing `f32` representation test) and #38
(closed, hexadecimal literals must be exactly representable). The line quoted
below was unchanged on the main branch that day, and 0.6.0 was the latest
release.

The hexadecimal cases were observed through a scratch linker during the
investigation. Taadle has no hexadecimal float literals.

## Title

Linked output prints the largest `f32` literal out of range (rejected by
Tint), and misreads hexadecimal `f32` literals

## Body

`wesl` 0.6.0 (`wgsl-parse` 0.6.0) prints `f32` literals with Rust's `Display`
for `f32` (`LiteralExpression::F32(num) => write!(f, "{num}f")` in
`syntax_display.rs`). That is the shortest decimal that round-trips, written
without an exponent. For `f32::MAX` the shortest form is `3.4028235e38`, which
is larger than the real value (3.40282346638528859811704183484516925440e38).

Input:

```wgsl
@fragment fn main() -> @location(0) vec4f {
    return vec4f(3.4028234663852886e38f);
}
```

Linked output:

```wgsl
@fragment fn main() -> @location(0) vec4f {
    return vec4f(340282350000000000000000000000000000000f);
}
```

- Tint (Chrome 158.0.8127.37) accepts the input and rejects the output with
  `error: value cannot be represented as 'f32'`.
- Naga 30 accepts both.

So a shader that is valid WGSL before linking is no longer accepted by Chrome
after linking. `f32::MAX` and its negation are the only affected values; every
other `f32` prints as an in-range decimal with the same value.

Suggested fix: print the exact value, or enough digits that the decimal is not
above `f32::MAX` (for example `3.4028234663852886e38f`), or a hexadecimal float.

A second, separate problem seen while testing: hexadecimal `f32` literals are
read as the wrong value.

| Input | Linked output |
|---|---|
| `0x1.fffffep+127f` | `inff` |
| `0x1p-126f` | `0f` |

The first should be `f32::MAX` and the second the smallest normal `f32`.
`inff` is also not a WGSL literal.

Cause: `wgsl-parse`'s `src/lexer.rs` parses hexadecimal floats with a
`lexical` format whose `exponent_base` is 16, so the exponent after `p` is
applied as a power of 16 instead of 2 (`0x1p4f` reads as 65536). See
[the investigation](wesl-hex-float-literals/README.md).

Reproduced with `wesl = "=0.6.0"`, `Compiler::compile_module` with default
options and a file resolver.
