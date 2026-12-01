# Draft Feedback Assistant report

Not filed. Attach `U32DivModRepro.swift` and `repro.metal` when filing.

**Area:** Metal / GPU shader compiler

**Title:** Wrong result for `uint` division and remainder of a constant
dividend ≥ 0xFFFFFF80 by a run-time divisor (Apple M1 Max, macOS 26.7.3)

## Description

A compute kernel that divides a compile-time constant of `4294967168`
(`0xFFFFFF80`) or more by a `uint` read from a buffer returns a wrong quotient.
The remainder (`%`) is wrong in the same cases. The same dividend loaded from a
buffer gives the correct result.

```metal
uint one = inp[0];                 // 1, read from a buffer
out[0] = 4294967291u / one;        // expected 4294967291, observed 4294967294
uint three = inp[1];               // 3, read from a buffer
out[1] = 4294967291u / three;      // expected 1431655763, observed 1431655765
out[2] = 4294967291u % three;      // expected 2, observed 4294967292
```

## Steps to reproduce

1. Save `U32DivModRepro.swift`. It embeds the kernel source and takes no
   arguments.
2. `swiftc U32DivModRepro.swift -o U32DivModRepro`
3. `./U32DivModRepro`

## Expected results

Every line reports the expected value, and the program exits with status 0.

## Actual results

Lines using a constant dividend of `4294967168` or more report wrong values,
under every `MTLMathMode`, and the program exits with status 1:

```text
MTLMathMode.fast:
  4294967291u / 1 (1 from buffer)    expected 4294967291, observed 4294967294   WRONG
  4294967291u / 3 (3 from buffer)    expected 1431655763, observed 1431655765   WRONG
  4294967291u % 3 (3 from buffer)    expected 2, observed 4294967292   WRONG
  4294967168u / 3 (3 from buffer)    expected 1431655722, observed 1431655765   WRONG
  4294967167u / 3 (3 from buffer)    expected 1431655722, observed 1431655722
  4294967291 from buffer / 3         expected 1431655763, observed 1431655763
```

`MTLMathMode.relaxed` and `MTLMathMode.safe` print the same values.

## Configuration

- Apple M1 Max, macOS 26.7.3 (25G342). Also observed on macOS 26.5.2.
- Xcode 26.6 (17F113), Metal toolchain `metalfe-32023.883`.

## Analysis

- The AIR is correct. `xcrun metal -S -emit-llvm repro.metal` gives
  `udiv i32 -5, %d` and `urem i32 -5, %d`. A `.metallib` built offline with
  `-O0`, `-Os` or `-fno-fast-math` still returns wrong values at run time.
  With `-O0` the wrong values differ.
- `MTLCompileOptions.mathMode`, `fastMathEnabled = false`,
  `preserveInvariance` and language versions 3.2 and 4.0 make no difference.
- Constants from `4294967168` upward fail. No constant below that has failed.
- In a kernel with one division, constants up to `4294967294` fail, for
  divisors up to `255`. In a kernel with several divisions, `4294967295`
  fails too, and so do divisors up to at least `42350`. No divisor of `65537`
  or more has failed.
- Wrong quotients are close to `2^32 / d`. Wrong remainders are
  `dividend − quotient × d` computed from the wrong quotient.
- Adding a zero read from a buffer to the dividend gives correct results.
- Signed `int` division is correct.

## Related

Chromium's Dawn works around a `u32` division and remainder defect on Apple
Silicon with its `metal_fix_u32_div_mod` toggle (crbug.com/517225032). Dawn's
source says that defect was fixed in macOS 26.6 build 25G70, and turns the
workaround off from macOS 26.6.1. Dawn's regression pattern,
`((x * x) >> 16u) % 3u`, gives correct results on macOS 26.7.3; the
constant-dividend case above does not.
