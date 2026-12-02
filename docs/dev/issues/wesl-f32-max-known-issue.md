# Draft known issue: largest `f32` literal after linking with `wesl`

Draft entry for [known issues](../../known_issues.md). Not yet placed there.

## Largest `f32` literal after linking with `wesl`

**Platforms:** any shader linked with `wesl` 0.6.0 (the version pinned in
`Cargo.lock`) and compiled by Tint, the WGSL compiler in Chrome and Dawn.
Seen with Chrome 158.0.8127.37. Naga 30 is not affected.

**Status:** open in `wesl`. Taadle avoids the literal in its own code.

The linker rewrites every `f32` literal in its output in the shortest decimal
form that still identifies the value. For the largest finite `f32` that form
is `340282350000000000000000000000000000000f`, which is slightly above the
`f32` range. Naga rounds it back to the largest `f32`. Tint rejects the shader:

    error: value cannot be represented as 'f32'

It does not matter how the source spells the literal. `3.4028234663852886e38f`
and `3.4028234e38f` are both accepted by Tint as written and both come out of
the linker in the rejected form.

**Trigger.** A literal with the `f` suffix whose value is the largest finite
`f32`, positive or negative. No other value is affected: every other `f32`
literal is reprinted as a decimal that is in range and has the same value.

**Impact.** Before Taadle changed its spelling, `exclusive_scan_min_f32` and
`exclusive_scan_max_f32` from `compute::workgroup::scan` did not compile in
Chrome. The identities documented for `reduce_min_f32`, `reduce_max_f32` and
the `f32` minimum and maximum scans had the same problem when copied into
calling code.

**What callers can do.** Build the value from its bits:

    bitcast<f32>(0x7f7fffffu)     // the largest finite f32
    -bitcast<f32>(0x7f7fffffu)    // the most negative finite f32

Use the expression inside a function body. Naga 30 cannot evaluate `bitcast`
in a constant expression, so `const BIG = bitcast<f32>(0x7f7fffffu);` is
rejected there ("Not implemented as constant expression: bitcast built-in
function").

Taadle's documentation gives the identities in this form. Do not use a
hexadecimal float literal such as `0x1.fffffep+127f` instead: the same linker
version turns it into `inff`.
