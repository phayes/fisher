# Draft upstream issue: hexadecimal float exponent read as a power of 16

Draft issue for [webgpu-tools/wesl-rs](https://github.com/webgpu-tools/wesl-rs).
**Not yet posted.**

Upstream state, checked 2026-12-01:

- The default branch `main` was last pushed on 2026-11-28. The latest release
  is v0.6.0 (2026-10-04).
- The code below is unchanged on `main`: `crates/wgsl-parse/src/lexer.rs`,
  lines 64–68. That file was last changed in 518ef18 (2026-10-08, a dependency
  bump).
- No issue or pull request covers the exponent base. Searches were for "hex
  float", "hexadecimal", "exponent" and "0x1p". Two related issues are about
  something else, exact representability:
  - #52 (open): a test for exact representability of hexadecimal floats.
  - #38 (closed): hexadecimal literals must be exactly representable.

The details of how this was found are in
[the investigation](wesl-hex-float-literals/README.md).

## Title

Hexadecimal float literals apply the `p` exponent as a power of 16 instead of 2

## Body

In `wgsl-parse` (0.6.0, and `main` as of 2026-11-28), a hexadecimal float
literal's binary exponent is applied as a power of 16. WGSL defines the number
after `p` as a power of 2, so every hexadecimal float literal with a nonzero
exponent gets the wrong value; `0x1p0f` and `0x1.8` are unaffected.

Reproduction, one line of WGSL:

```wgsl
const x = 0x1p4f; // should be 16.0
```

Expected against actual, from values read back at run time after `wesl`
0.6.0 parsed the shader and Naga 30.0.2 compiled it:

| Literal | Expected | Actual |
| --- | --- | --- |
| `0x1p4f` | 16 | 65536 (16^4) |
| `0x1p-20f` | 2^-20 | 2^-80 (16^-20) |
| `0x1p-20` (abstract) | 2^-20 | 2^-80 |

In linked output the same cause produces `inff` for `0x1.fffffep+127f` (16^127
overflows), which is not a WGSL literal, and `0f` for `0x1p-126f`.

Cause: `crates/wgsl-parse/src/lexer.rs`, lines 64–68:

```rust
const HEX_FORMAT: u128 = lexical::NumberFormatBuilder::new()
    .mantissa_radix(16)
    .base_prefix(NonZeroU8::new(b'x'))
    .exponent_base(NonZeroU8::new(16))
    .exponent_radix(NonZeroU8::new(10))
    .build_unchecked();
```

The hexadecimal float parsers combine this format with `FLOAT_HEX_OPTIONS`,
which sets `.exponent(b'p')`, so `p4` scales by 16^4.

Suggested fix: WGSL's `p` exponent needs `exponent_base` 2. `HEX_FORMAT` is
also used by the hexadecimal integer parsers (`parse_hex_i32`, `parse_hex_u32`,
`parse_hex_i64`, `parse_hex_u64`, and the abstract integer parser). A separate
format for floats with exponent base 2 may be the safest change, so integer
parsing is left exactly as it is. We haven't tested this fix.
