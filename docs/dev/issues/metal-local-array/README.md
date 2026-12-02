# Metal: wrong loop arithmetic beside a function-local array

Apple's Metal shader compiler produces a wrong result for a loop that reads
from a function-local array, when the array is between 65 and 128 bytes and
the surrounding arithmetic uses a value computed at run time. The Metal source
is valid, and the same source gives the right answer with a smaller array or a
constant in place of the run-time value.

The array reads are correct. What goes wrong is the running count in a later
inlined copy of the loop: it divides by the previous copy's count plus one.
See [What goes wrong](#what-goes-wrong).

This is not yet on the [known issues](../../../known_issues.md) page, and no
report has been filed with Apple.

## Status

- **Last reproduced:** 2026-12-01, Apple M1 Max, macOS 26.7.3 (25G342),
  Apple metal version 32023.883.
- **First seen:** 2026-11-30, same machine on macOS 26.5.2 (25F84).
- **Fix version:** none known.
- **Effect on Taadle:** none now. No library function is affected. Six
  `stats::online` tests failed on this adapter because their helpers pushed
  samples from a local array in a loop. Since 2026-12-01 the tests push each
  sample with a constant index instead (see
  [Workarounds](#workarounds-for-taadles-tests)), and they pass. These were
  the six:

  ```text
  test_online_stats_pushed_after_merge_mixed_vec3f
  test_online_stats_pushed_after_merge_mixed_vec4f
  test_online_covariance_merged_tree_mixed_vec2f
  test_online_covariance_merged_tree_mixed_vec3f
  test_online_covariance_merged_3_5_mixed_vec3f
  test_online_covariance_pushed_after_merge_mixed_vec3f
  ```

## The pattern

The shader computes the mean of `2, 4, 4, 4, 5, 5, 7, 9` in three steps: the
mean of the first three values, the mean of the next three, a weighted merge
of those two, then the last two values pushed on. The answer is `5.0`. On the
affected compiler it is `4.9140625`.

In WGSL ([`minimal_f32_32.wgsl`](minimal_f32_32.wgsl)):

```wgsl
struct S { count: u32, mean: f32 }

fn push(s: S, v: f32) -> S {
    let c = s.count + 1u;
    return S(c, s.mean + (v - s.mean) / f32(c));
}

fn over(s0: S, start: u32, end: u32) -> S {
    var local = data();              // array<f32, 32>: 2, 4, 4, 4, 5, 5, 7, 9, then zeros
    var r = s0;
    for (var i = start; i < end; i++) {
        r = push(r, local[i]);       // reads a wrong value
    }
    return r;
}

@compute @workgroup_size(1) fn main() {
    let a = over(S(0u, 0.0), 0u, 3u);
    let b = over(S(0u, 0.0), 3u, 6u);
    let w = f32(b.count) / f32(a.count + b.count);    // computed at run time
    let m = over(S(6u, a.mean + (b.mean - a.mean) * w), 6u, 8u).mean;
    out = vec4f(m, 0.0, 0.0, 0.0);
}
```

The Metal source Naga generates from it is
[`minimal_f32_32_restrict.metal`](minimal_f32_32_restrict.metal). The loop
body there is:

```metal
S _e9 = r;
uint _e10 = i;
float _e12 = local.inner[metal::min(unsigned(_e10), 31u)];
S _e13 = push(_e9, _e12);
r = _e13;
```

## What goes wrong

[`reduced.metal`](reduced.metal) also writes `a.mean`, `b.mean` and `b.count`
to the spare output slots. Its output on the affected machine:

```text
fast math: 4.984375 3.3333333 4.625 3.0
```

`b.mean` should be `14 / 3 = 4.6666665`. `4.625` is what the pushes of `4, 5,
5` give when the third divides by 4 instead of 3, while `b.count` still reads 3.
The final value follows from that `b.mean`.

A model of the computation on the CPU confirms this for every wrong output
seen so far. No single wrong array read reproduces any of them; a wrong divisor
in the second call reproduces all of them. With the data changed to `3, 11, 17,
29, 37, 53, 61, 79`, so that no value is repeated, the same divisors fit and no
wrong read does.

| Source | Final mean | Divisors in the second call (should be 1, 2, 3) |
| --- | --- | --- |
| `reduced.metal` | `4.984375` | 1, 2, 4 |
| `minimal_f32_32_restrict.metal` | `4.9140625` | 1, 4, 4 |

The bad divisor is 4, the first call's final count plus one. The second call's
pushes appear to read the first call's count in place of their own.

The trigger is fragile. In `reduced.metal` each of these changes alone gives
the correct `5.0`:

- an array of 16 floats instead of 32;
- `__attribute__((noinline))` on `over`;
- writing `if (i < end)` in place of the copy `uint _e7 = i; if (_e7 < end)`;
- a constant in place of the count-based merge weight, or any simpler merge
  expression that was tried.

Taking `start` and `end` from a buffer at run time does not fix it, so this
is not constant folding of the loop bounds.

Where the array lives also matters. These WGSL forms were converted with Naga
30.0.2 and run with `run.swift`, for `f32` ×32 and `vec4f` ×8:

| Array | Result |
| --- | --- |
| `var` copied inside the looping function (as in Taadle's tests) | wrong |
| `let` inside the looping function | wrong |
| `var` inside a wrapper, passed by `ptr<function>` to the loop | wrong |
| One `var` in the entry point, passed by `ptr<function>` to all three calls | correct |
| Three separate `var`s in the entry point, each passed by pointer | correct |
| Module-scope `var<private>` | correct |
| Module-scope `const` (Metal `constant` address space) | correct |

So the defect needs the array to be created inside the function that is
inlined more than once. The cause inside the compiler has not been identified.

## Reproduce

[`run.swift`](run.swift) compiles a Metal source file with `MTLCompileOptions`,
once with fast math and once with safe math, runs it as a one-thread compute
kernel, and prints the four output floats and the OS version. It needs Xcode's
command-line tools and no other dependency. wgpu and Naga are not involved.

```sh
cd docs/dev/issues/metal-local-array
xcrun swiftc -O run.swift -o run
./run minimal_f32_32_restrict.metal
```

Output on the affected machine:

```text
fast math: 4.9140625 0.0 0.0 0.0
safe math: 4.9140625 0.0 0.0 0.0
Apple M1 Max Version 26.7.3 (Build 25G342)
```

The expected first value is `5.0`. The `.metal` files declare their output as
`[[user(fake0)]]`, as Naga writes it; `run.swift` rewrites that to
`[[buffer(0)]]` before compiling. Delete the built `run` binary afterwards; it
is not part of the repository.

## Results

Measured on macOS 26.7.3. Fast math and safe math gave the same value in every
case, so this is not a fast-math effect.

| File | What differs | Result |
| --- | --- | --- |
| [`minimal_f32_32_restrict.metal`](minimal_f32_32_restrict.metal) | As generated: 32 floats, clamped index | `4.9140625`, wrong |
| [`minimal_f32_32_unclamped.metal`](minimal_f32_32_unclamped.metal) | Index is `local.inner[_e10]`, no clamp | `4.9140625`, wrong |
| [`minimal_const_weight.metal`](minimal_const_weight.metal) | Merge weight is the constant `0.5` | `5.0`, correct |
| [`minimal_f32_8.metal`](minimal_f32_8.metal) | Array has 8 floats | `5.0`, correct |
| [`probe_r.metal`](probe_r.metal) | `vec4f` array of 8, clamped index, the original Taadle test | `4.9140625 -4.9140625 102.45703 6.828125`, wrong |
| [`probe_u.metal`](probe_u.metal) | Same, index not clamped | `5.0 -5.0 102.5 7.0`, correct |

What the results establish:

- **A run-time value in the arithmetic is needed.** With a constant weight the
  result is correct.
- **The array size matters.** See the table below.
- **The index clamp is not needed.** Naga clamps every run-time index
  (`metal::min(i, N - 1)`) to keep reads in bounds. Removing the clamp fixes
  the `vec4f` case but not the 32-float case, so the clamp makes the defect
  more likely without being its cause.

### Array sizes

Measured on macOS 26.5.2 with the clamped index, by regenerating the shader
for each element type and count. Not repeated on 26.7.3.

| Array | Bytes | Result |
| --- | --- | --- |
| `f32` ×8, ×16 | 32, 64 | correct |
| `f32` ×24, ×32 | 96, 128 | wrong |
| `f32` ×40, ×64 | 160, 256 | correct |
| `vec2f` ×8 | 64 | correct |
| `vec2f` ×12, ×16 | 96, 128 | wrong |
| `vec2f` ×20, ×64 | 160, 512 | correct |
| `vec3f` ×8 (16-byte stride) | 128 | wrong |
| `vec3f` ×16, ×64 | 256, 1024 | correct |
| `vec4f` ×6, ×7, ×8 | 96, 112, 128 | wrong |
| `vec4f` ×9, ×10, ×16 | 144 and up | correct |

Every failing case is larger than 64 bytes and at most 128 bytes, whatever the
element type. That suggests a size threshold in an optimization pass. The cause
inside the compiler has not been identified.

## Through Taadle's test runner

The same pattern fails through wgpu 30.0.2 with no Taadle function involved, so
a caller's own shader can hit it.
[`taadle_test_probe.test.wesl.j2`](taadle_test_probe.test.wesl.j2) is an
ordinary Taadle test file containing it. On macOS 26.5.2: `f32` ×8 passed,
`f32` ×32 failed with `4.9140625`, `vec4f` ×8 failed with `4.9140625` in every
component, and `vec4f` ×16 passed. To run it, copy the file into
`src/shaders/`, run `cargo run --locked -- test`, and remove the copy.

## Workarounds for Taadle's tests

Two rewrites of the test helpers were tried in a scratch copy of the
repository on 2026-12-01, macOS 26.7.3. With either, all six affected tests
pass, `taadle check` passes, and the full suite reports 6212 passed and 4
failed. The 4 failures are the `lcm` tests of the
[unsigned division known issue](../../../known_issues.md#unsigned-division-and-remainder-on-apple-silicon).
The first, unrolled pushes, is applied in `online_stats.test.wesl.j2` and
`online_covariance.test.wesl.j2`.

To reproduce the original failure through Taadle, use
[`taadle_test_probe.test.wesl.j2`](taadle_test_probe.test.wesl.j2) as
described above, or check out a commit before the workaround.

- **Unrolled pushes (applied).** The `build` macro expands each range into nested
  `online_stats_push` or `online_covariance_push` calls with constant indices,
  such as `samples[6]`, and the `push_samples`, `stats_over`, `push_pairs` and
  `covariance_over` helpers are removed. There is no run-time index into a
  local array left. This removes the trigger, not just one form of it.
- **One array by pointer.** The test declares `var samples` (or `var xs`,
  `var ys`) once and passes `&samples` to the helpers, which index
  `(*samples)[i]` without copying. This keeps the loop but matches a form that
  only happens to compile correctly today, given how fragile the trigger is.

The same advice applies to callers' own shaders: avoid a run-time index into a
function-local array of 65 to 128 bytes inside a function that is called more
than once, or keep such data in a module-scope `const`.

## Files

| File | Contents |
| --- | --- |
| `run.swift` | The runner described above. |
| `reduced.metal` | Hand-reduced Metal source that also reports the intermediate values. |
| `minimal_f32_32.wgsl` | Smallest WGSL source, 32 floats. |
| `minimal_f32_32_restrict.metal` | Naga's Metal output for it. The primary reproduction. |
| `minimal_f32_32_unclamped.metal`, `minimal_const_weight.metal`, `minimal_f32_8.metal` | One-line variants of the primary reproduction, edited by hand. |
| `minimal_vec4f_8.wgsl` | The same source with a `vec4f` array of 8. |
| `probe.wgsl`, `probe_r.metal`, `probe_u.metal` | The original `stats::online` case, and Naga's Metal output with and without the index clamp. |
| `taadle_test_probe.test.wesl.j2` | The pattern as a Taadle test file. |

## Related reports

None matches this pattern exactly. These describe Apple's compiler mishandling
function-local arrays on macOS 26 and later. They were found by search on
2026-11-30 and have not been checked further.

- [waarm64 #321](https://github.com/gbl08ma/waarm64/issues/321): a local
  `u32` array of 33 to 240 elements read at a dynamic, clamped offset returns
  wrong words, through Chrome on an M4. Correct outside that size window.
- [woof PR #253](https://github.com/jacobbieker/woof/pull/253): on macOS
  26.5.2, a constant index into a local array of more than 32 elements reads
  `0` after a loop with a run-time trip count fills it.
- [tilelang #4415](https://github.com/tile-ai/tilelang/issues/4415): a local
  float array is corrupted in a loop on macOS 26.0.1, depending on thread
  count.
- [ocannl #2473](https://github.com/ahrefs/ocannl/issues/2473): local arrays
  miscompiled on macOS 27.2, with a different symptom.
