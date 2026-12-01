# WESL: hexadecimal float literals get the wrong value

`wgsl-parse` 0.6.0, the parser inside `wesl` 0.6.0, reads the exponent of a
hexadecimal float literal as a power of 16. WGSL defines it as a power of 2.
A hexadecimal float literal with a nonzero exponent, such as `0x1p4f`, therefore
gets the wrong value in a shader that `wesl` parses, before any backend sees it.
Literals with no exponent or `p0`, such as `0x1.8` and `0x1p0f`, are unaffected.

## Status

- **Last reproduced:** 2026-12-01, through Fisher's test runner (`wesl` 0.6.0,
  `wgsl-parse` 0.6.0, Naga 30.0.2) on an Apple M1 Max with Metal. Because the
  value is wrong after parsing, other backends are expected to show the same
  values; only Metal was run.
- **Fix version:** none known.
- **Reported:** not yet. The draft upstream issue is
  [`wesl-hex-float-upstream.md`](../wesl-hex-float-upstream.md). The earlier
  draft [`wesl-f32-literal-upstream.md`](../wesl-f32-literal-upstream.md) lists
  two hexadecimal cases seen through the linker and notes this cause.
- **Effect on Fisher:** none. Fisher's library uses no hexadecimal float
  literals. `spatial::grid` writes its paddings 2^-20 and 2^-19 in decimal.
- **Known issue entry:** [Hexadecimal float literals in WESL](../../../known_issues.md#hexadecimal-float-literals-in-wesl).

## Observed values

| Literal | Correct value | Value at run time |
| --- | --- | --- |
| `0x1p4f` | 16 | 65536 (2^16) |
| `0x1p-20f` | 2^-20 | 2^-80 |
| `0x1p-20` (abstract) | 2^-20 | 2^-80 |

The linker cases in the upstream draft fit the same cause: `0x1.fffffep+127f`
comes out as `inff` (about 2^508 overflows) and `0x1p-126f` as `0f` (2^-504
underflows).

## How it was found

`spatial::grid` first padded its cell ranges by `0x1p-20f`. The range tests
that depend on the padding failed, and a probe returning
`0x1p-20f * 1048576.0` gave `8.6736174e-19` (2^-60) instead of `1.0`.

## Cause

In `wgsl-parse` 0.6.0, `src/lexer.rs` parses every hexadecimal float (`f32`,
`f16`, `f64`, and abstract) with this `lexical` number format:

```rust
const HEX_FORMAT: u128 = lexical::NumberFormatBuilder::new()
    .mantissa_radix(16)
    .base_prefix(NonZeroU8::new(b'x'))
    .exponent_base(NonZeroU8::new(16))
    .exponent_radix(NonZeroU8::new(10))
    .build_unchecked();
```

`exponent_base` should be 2 for WGSL's `p` exponent. The same format serves
hexadecimal integers, where the exponent is unused, so a float-only format with
base 2 would fix floats without changing integers.

## Probe

[`fisher_test_probe.test.wesl.j2`](fisher_test_probe.test.wesl.j2) uses no
Fisher function. Copy it into `src/shaders/`, run
`cargo run --locked -- test -v hex_float_probe`, and remove the copy. Each
component checks one literal against its decimal spelling; on the affected
parser all four fail.
