# Metal: wrong `u32` division and remainder of a large constant

Apple's Metal shader compiler produces a wrong result for `u32` division (`/`)
and remainder (`%`) when the dividend is a compile-time constant of
`4294967168` (`0xFFFFFF80`) or more and the divisor is known only at run time.
The shader source is valid. The same dividend read from a buffer gives the
right answer.

This is on the [known issues](../../../known_issues.md#unsigned-division-and-remainder-on-apple-silicon)
page. No report has been filed with Apple; [`apple_feedback.md`](apple_feedback.md)
is a draft.

## Status

- **Last reproduced:** 2026-12-01, Apple M1 Max, macOS 26.7.3 (25G342),
  Xcode 26.6 (17F113), Apple metal version 32023.883.
- **First seen:** on the same machine running macOS 26.5.2.
- **Fix version:** none known. See [Dawn's workaround](#dawns-workaround) for
  the claim that macOS 26.6 fixed it.
- **Effect on Taadle:** worked around. Taadle's unsigned divisions go through
  `floor_quotient` in `math::integer::division`, which halves the dividend
  before dividing so the division never sees a dividend of 2^31 or more. The
  affected functions and the workaround are listed on the known issues page.
  Tests that divide constants in the affected range by `lane + 1u` cover each
  affected function, and fail on this adapter without the workaround: 563
  failures across `div_floor`, `div_ceil`, `lcm`, `align_down`/`align_up`,
  `unflatten_*` and `dispatch_size_1d`.
- **Removing the workaround:** once a macOS release passes
  [`taadle_test_probe.test.wesl.j2`](#through-taadles-test-runner) and
  `U32DivModRepro.swift`, follow the `TODO` on `floor_quotient`.

## The pattern

In WGSL ([`minimal.wgsl`](minimal.wgsl)), with `inp[0]` equal to `1`:

```wgsl
let d = inp[0];
out[0] = 4294967291u / d;
```

The answer is `4294967291`. On the affected compiler it is `4294967294`.

[`minimal_naga.metal`](minimal_naga.metal) is the Metal source that wgpu 30.0.2
generates for it. Naga wraps the division in `naga_div`, which replaces a zero
divisor with one. [`repro.metal`](repro.metal) is hand-written Metal with no
wrapper and with controls. It fails the same way.

## Reproduce

[`run.swift`](run.swift) compiles a Metal source file with fast math and with
safe math, runs one kernel as a one-thread compute dispatch, and prints the
outputs and the OS version. It needs Xcode's command-line tools only; wgpu and
Naga are not involved.

```sh
cd docs/dev/issues/metal-u32-divmod
xcrun swiftc -O run.swift -o run
./run repro.metal probe "1 3 4294967291" 6
```

Output on the affected machine:

```text
fast math: 4294967294 1431655765 4294967292 1431655765 1431655722 1431655763
safe math: 4294967294 1431655765 4294967292 1431655765 1431655722 1431655763
Apple M1 Max Version 26.7.3 (Build 25G342)
```

The expected values are
`4294967291 1431655763 2 1431655722 1431655722 1431655763`. The comment at the
top of `repro.metal` says what each output computes.

[`U32DivModRepro.swift`](U32DivModRepro.swift) is the same test as a single
file with the kernel source embedded and no arguments, for an Apple report. It
prints expected and observed values for each `MTLMathMode` and exits with
status 1 when a value is wrong.

```sh
xcrun swiftc U32DivModRepro.swift -o U32DivModRepro
./U32DivModRepro
```

Delete the built binaries afterwards; they are not part of the repository.

## Results

All results are from macOS 26.7.3.

**Where the defect is.** The wrong value comes from Apple's compiler, after
its front end:

- Running `minimal_naga.metal` directly through Metal, without wgpu, gives
  the same wrong value as running `minimal.wgsl` through wgpu.
- `MTLMathMode` fast, relaxed and safe, `fastMathEnabled = false`, no
  `preserveInvariance`, and Metal language versions 3.2 and 4.0 all give the
  same result.
- The front end's output is correct. `xcrun metal -S -emit-llvm repro.metal`
  shows `udiv i32 -5, %d` and `urem i32 -5, %d`.
- A `.metallib` built offline with `-O0`, `-Os` or `-fno-fast-math` still
  fails at run time. With `-O0` the wrong values differ.

**Which values fail.** Probes swept constants from `4294966272` to
`4294967295`, plus spot values down to `0`, with `/` and `%`, scalars and
`vec2u` to `vec4u`:

- Every constant from `4294967168` to `4294967294` failed. No constant below
  `4294967168` failed.
- With one division per kernel, `4294967295` gave correct results, and only
  divisors up to `255` failed. At `4294967294`, only the divisors of `255`
  failed.
- With 16 divisions per kernel, `4294967295` failed too, and so did divisors
  up to at least `42350`.
- No divisor of `65537` or more failed.
- Wrong quotients are close to `2^32 / d`, as if the constant were rounded up
  to `2^32`. Wrong remainders are `dividend − quotient × d`, computed from the
  wrong quotient. The exact wrong value depends on the surrounding code.

**Controls.**

- The same dividends read from a buffer gave correct results in 7020 probes:
  every constant in the range, divisors `1` to `256` and spot values up to
  `4294967295`.
- `i32` division is correct.
- Adding a zero read from a buffer to the dividend gives correct results
  ([`workaround.metal`](workaround.metal)).

## Through Taadle's test runner

[`taadle_test_probe.test.wesl.j2`](taadle_test_probe.test.wesl.j2) is an
ordinary Taadle test file that uses no Taadle function. Each lane divides a
constant by `lane + 1u` and compares the result with binary long division,
which uses no `/` or `%`. To run it, copy the file into `src/shaders/`, run
`cargo run --locked -- test`, and remove the copy.

On macOS 26.7.3, the `/` and `%` probes for `4294967168` and `4294967291`
failed at all 17 workgroup sizes. For example, at 256 lanes, 30 lanes failed,
starting with lanes `0` to `6`. The probes for `4294967167` and `4294967295`
passed.

## Dawn's workaround

Dawn, the WebGPU implementation in Chromium, has a `metal_fix_u32_div_mod`
toggle described as a workaround for "a driver bug on Apple Silicon with u32
div and mod operations". It links [crbug.com/517225032](https://crbug.com/517225032),
which needs a sign-in and was not read.

- **Where it is turned on.** In
  [`PhysicalDeviceMTL.mm`](https://dawn.googlesource.com/dawn/+/refs/heads/main/src/dawn/native/metal/PhysicalDeviceMTL.mm),
  on Apple GPUs, only when the OS is below macOS 26.6.1. The comment there says
  the bug was "Confirmed to be fixed starting in macOS 26.6.0 build 25G70".
- **What it rewrites.** In
  [`fix_u32_div_mod.cc`](https://dawn.googlesource.com/dawn/+/refs/heads/main/src/tint/lang/msl/writer/raise/fix_u32_div_mod.cc),
  it adds a zero that the shader reads while it runs to the dividend of every
  `u32` `/` and `%`. An earlier version used a volatile zero instead.
- **Its regression test** (`ShaderTests.MetalMulShiftModOverflowBug` in
  `src/dawn/tests/end2end/ShaderTests.cpp`) computes `((x * x) >> 16u) % 3u`:
  a run-time dividend and a constant divisor. That pattern gives correct
  results on macOS 26.7.3 ([`dawn_pattern.metal`](dawn_pattern.metal)):

  ```sh
  ./run dawn_pattern.metal probe "65540" 2
  ```

  It was never run on this machine before 26.7.3, so this does not show that
  26.6 fixed it here.

So the "fixed in macOS 26.6" claim comes from Dawn and is about Dawn's
pattern. It does not cover the constant-dividend case, which still fails. As
Dawn's rewrite fixes this case too, Dawn on macOS 26.6.1 or later probably
lets it through. That was read from Dawn's code, not tested in Chrome.

Dawn sources were read on 2026-12-01 from the main branch. The toggle was
added in [a9a6ec35](https://dawn.googlesource.com/dawn/+/a9a6ec351486b901f0d1f6e6c46f256248bc90c0),
restricted to older macOS versions in
[8d154934](https://dawn.googlesource.com/dawn/+/8d1549345f2831963e69bc947fd172c83cade8db),
and changed to the run-time zero in
[558b50eb](https://dawn.googlesource.com/dawn/+/558b50eb644ca1cbeb9a2602e8222ac79480cd7b).

## wgpu and Naga

Neither has a workaround. As of 2026-12-01:

- The latest release of both is 30.0.2 (2026-11-12).
- Naga's `trunk` branch emits the same `naga_div` and `naga_mod` helpers, with
  no option to change the dividend.
- No wgpu issue, pull request or changelog entry mentions this defect.

Turning off `ShaderRuntimeChecks::int_div_checks` would not help:
`repro.metal`, which has no wrapper, fails the same way. An equivalent of
Dawn's rewrite in Naga's Metal writer would need a run-time zero, which Naga
has no existing input for.

## Files

| File | Contents |
| --- | --- |
| `minimal.wgsl` | Smallest WGSL source. |
| `minimal_naga.metal` | The Metal source wgpu 30.0.2 generates for it. |
| `repro.metal` | Hand-written Metal with controls. The primary reproduction. |
| `workaround.metal` | `repro.metal` with a run-time zero added to each dividend. All values correct. |
| `dawn_pattern.metal` | Dawn's regression pattern. Correct on macOS 26.7.3. |
| `run.swift` | The runner described above. |
| `U32DivModRepro.swift` | Self-contained reproduction for an Apple report. |
| `apple_feedback.md` | Draft Feedback Assistant report. Not filed. |
| `taadle_test_probe.test.wesl.j2` | The pattern as a Taadle test file. |

## Related reports

No Apple Feedback number, release note or other public report of this pattern
was found by search on 2026-12-01. The macOS 26.6 release notes do not mention
Metal.
